<#
.SYNOPSIS
    Automated zero-dependency test suite for Windows MKLink TUI (PowerShell 5.1 & 7+).
    Tests AST syntax, PS 5.1 operator rules, real Junction (/J) & Hardlink (/H) creation,
    safe target-preserving unlink, broken link repair/retarget, pre-flight guards, and JSON manifests.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$passed = 0
$failed = 0

function Assert-Test {
    param(
        [string]$Name,
        [bool]$Condition,
        [string]$Detail = ''
    )
    if ($Condition) {
        $script:passed++
        Write-Host "  [PASS] $Name" -ForegroundColor Green
    } else {
        $script:failed++
        Write-Host "  [FAIL] $Name" -ForegroundColor Red
        if ($Detail) {
            Write-Host "         $Detail" -ForegroundColor DarkRed
        }
    }
}

Write-Host ''
Write-Host "Windows MKLink TUI Test Suite — PowerShell $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))" -ForegroundColor Cyan
Write-Host ('-' * 74) -ForegroundColor DarkGray

# ── 1. AST Parse & PS 5.1 Syntax Compatibility ──────────────────────────────
Write-Host '[1] AST Parse & PS 5.1 Compatibility' -ForegroundColor Yellow
$psFiles = @(Get-ChildItem -Path $repoRoot -Recurse -Include '*.ps1', '*.psm1' -File)
Assert-Test -Name "Discovered PowerShell source files ($($psFiles.Count) files)" -Condition ($psFiles.Count -ge 8)

foreach ($f in $psFiles) {
    $tokens = $null
    $errors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
    $rel = $f.FullName.Substring($repoRoot.Length).TrimStart('\')
    $errMsg = if ($errors -and $errors.Count -gt 0) { ($errors | ForEach-Object { $_.Message }) -join '; ' } else { '' }
    Assert-Test -Name "AST parse clean: $rel" -Condition ($null -eq $errors -or $errors.Count -eq 0) -Detail $errMsg

    $ps7OnlyTokens = @($tokens | Where-Object { $_.Kind -in @('AndAnd', 'OrOr', 'QuestionQuestion', 'QuestionQuestionEquals') })
    Assert-Test -Name "No PS7-only operators: $rel" -Condition ($ps7OnlyTokens.Count -eq 0) -Detail "Found $($ps7OnlyTokens.Count) PS7-only token(s)"
}

# ── 2. Module Imports ───────────────────────────────────────────────────────
Write-Host '[2] Module Imports' -ForegroundColor Yellow
$modules = @(
    'src\Core\Config.psm1',
    'src\Core\Elevation.psm1',
    'src\Core\MklinkEngine.psm1',
    'src\UI\Theme.psm1',
    'src\UI\Controls.psm1',
    'src\UI\Views.psm1'
)
foreach ($m in $modules) {
    $full = Join-Path $repoRoot $m
    $loaded = $false
    $err = ''
    try {
        Import-Module -Name $full -Force -DisableNameChecking
        $loaded = $true
    } catch {
        $err = $_.Exception.Message
    }
    Assert-Test -Name "Import module: $m" -Condition $loaded -Detail $err
}

# ── 3. Real Filesystem Tests (Junction, Hardlink, Safe Unlink, Retarget) ────
Write-Host '[3] Native mklink Engine (Isolated Temp NTFS Sandbox)' -ForegroundColor Yellow
$sandbox = Join-Path ([System.IO.Path]::GetTempPath()) ("mklink-tui-test-" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $sandbox -Force

$origAppData = $env:APPDATA
$origLocalAppData = $env:LOCALAPPDATA

try {
    $env:APPDATA      = Join-Path $sandbox 'Roaming'
    $env:LOCALAPPDATA = Join-Path $sandbox 'Local'

    $targetDir1 = Join-Path $sandbox 'TargetDir1'
    $targetDir2 = Join-Path $sandbox 'TargetDir2'
    $linksDir   = Join-Path $sandbox 'Links'
    $null = New-Item -ItemType Directory -Path $targetDir1, $targetDir2, $linksDir -Force

    $payloadFile1 = Join-Path $targetDir1 'important.txt'
    $payloadFile2 = Join-Path $targetDir2 'retargeted.txt'
    Set-Content -LiteralPath $payloadFile1 -Value 'DO_NOT_DELETE_PAYLOAD' -Encoding UTF8
    Set-Content -LiteralPath $payloadFile2 -Value 'NEW_TARGET_PAYLOAD' -Encoding UTF8

    # 3a. Command formatting check
    $cmdJ = Format-MklinkCommand -LinkType 'Junction' -LinkPath 'C:\A' -TargetPath 'C:\B'
    $cmdD = Format-MklinkCommand -LinkType 'DirSymlink' -LinkPath 'C:\A' -TargetPath 'C:\B'
    $cmdH = Format-MklinkCommand -LinkType 'Hardlink' -LinkPath 'C:\A' -TargetPath 'C:\B'
    $cmdF = Format-MklinkCommand -LinkType 'FileSymlink' -LinkPath 'C:\A' -TargetPath 'C:\B'
    Assert-Test -Name 'Formats native mklink /J, /D, /H, and File Symlink commands' -Condition (
        $cmdJ -eq 'mklink /J "C:\A" "C:\B"' -and
        $cmdD -eq 'mklink /D "C:\A" "C:\B"' -and
        $cmdH -eq 'mklink /H "C:\A" "C:\B"' -and
        $cmdF -eq 'mklink "C:\A" "C:\B"'
    )

    # 3b. Pre-flight guards
    $badJuncToFile = Test-MklinkPreconditions -LinkType 'Junction' -LinkPath (Join-Path $linksDir 'BadJunc') -TargetPath $payloadFile1 -RequireExistingTarget
    Assert-Test -Name 'Pre-flight blocks Junction (/J) pointing to a file' -Condition (-not $badJuncToFile.CanCreate)

    $badHardToDir = Test-MklinkPreconditions -LinkType 'Hardlink' -LinkPath (Join-Path $linksDir 'BadHard') -TargetPath $targetDir1 -RequireExistingTarget
    Assert-Test -Name 'Pre-flight blocks Hardlink (/H) pointing to a directory' -Condition (-not $badHardToDir.CanCreate)

    $badSelf = Test-MklinkPreconditions -LinkType 'Junction' -LinkPath $targetDir1 -TargetPath $targetDir1 -RequireExistingTarget
    Assert-Test -Name 'Pre-flight blocks identical Link and Target path' -Condition (-not $badSelf.CanCreate)

    $badUncJunc = Test-MklinkPreconditions -LinkType 'Junction' -LinkPath (Join-Path $linksDir 'UncJunc') -TargetPath '\\server\share\dir'
    Assert-Test -Name 'Pre-flight blocks Junction (/J) pointing to UNC path' -Condition (-not $badUncJunc.CanCreate)

    # 3c. WhatIf dry-run & regular-folder refusal safety (works in every environment, including sandboxes)
    $juncPath = Join-Path $linksDir 'MyJunction'
    $whatIfCreate = New-MklinkEntry -LinkType 'Junction' -LinkPath $juncPath -TargetPath $targetDir1 -RequireExistingTarget -WhatIfMode
    Assert-Test -Name 'New-MklinkEntry -WhatIfMode simulates without touching disk' -Condition ($whatIfCreate.Success -and $whatIfCreate.DryRun -and (-not (Test-Path -LiteralPath $juncPath)))

    $regInfo = Get-LinkItemInfo -Path $targetDir1
    Assert-Test -Name 'Get-LinkItemInfo classifies normal folder as Regular (IsLink=false)' -Condition ($regInfo.Exists -and (-not $regInfo.IsLink) -and $regInfo.LinkType -eq 'Regular')

    $refuseReg = Remove-MklinkEntrySafe -LinkPath $targetDir1
    Assert-Test -Name 'Remove-MklinkEntrySafe REFUSES to delete regular directory' -Condition ((-not $refuseReg.Success) -and (Test-Path -LiteralPath $payloadFile1))

    $refuseRegFile = Remove-MklinkEntrySafe -LinkPath $payloadFile1
    Assert-Test -Name 'Remove-MklinkEntrySafe REFUSES to delete regular single-link file' -Condition ((-not $refuseRegFile.Success) -and (Test-Path -LiteralPath $payloadFile1))

    # 3d. Manifest export & reload roundtrip (synthetic + empty)
    $dirs = Get-MklinkAppDirs
    $syntheticLinks = @(
        [pscustomobject]@{ LinkType = 'Junction'; Path = $juncPath; RawTarget = $targetDir1; ResolvedTarget = $targetDir1 }
    )
    $exp = Export-MklinkManifest -Links $syntheticLinks -BackupDir $dirs.BackupDir -RootFolder $linksDir -Label 'test'
    $backups = @(Get-MklinkBackups -BackupDir $dirs.BackupDir)
    Assert-Test -Name 'Exports and reloads JSON link manifest cleanly' -Condition ($exp.Count -eq 1 -and $backups.Count -eq 1 -and $backups[0].Count -eq 1)

    $whatIfRestore = Import-MklinkManifest -ManifestFile $exp.FilePath -WhatIfMode
    Assert-Test -Name 'Import-MklinkManifest -WhatIfMode simulates manifest restore' -Condition ($whatIfRestore.Created -eq 1 -and $whatIfRestore.Failed -eq 0 -and $whatIfRestore.DryRun)

    # 3e. Config settings save/load roundtrip (modular INI, sandboxed root)
    $cfgRoot = Join-Path $sandbox 'config'
    $cfg = Get-DefaultMklinkSettings
    $cfg.ScanRecursiveMaxDepth = 9
    $cfg.IncludeHardlinksInScan = $true
    Save-MklinkSettings -Settings $cfg -ConfigRoot $cfgRoot
    $cfgReloaded = Get-MklinkSettings -ConfigRoot $cfgRoot
    Assert-Test -Name 'Persists and reloads modular config/app.ini cleanly' -Condition ((Test-Path -LiteralPath (Join-Path $cfgRoot 'app.ini')) -and $cfgReloaded.ScanRecursiveMaxDepth -eq 9 -and $cfgReloaded.IncludeHardlinksInScan -eq $true)

    # 3f. Live NTFS mklink integration (runs on normal Windows sessions & CI; skips gracefully if restricted sandbox denies reparse creation)
    $jRes = New-MklinkEntry -LinkType 'Junction' -LinkPath $juncPath -TargetPath $targetDir1 -RequireExistingTarget
    $sandboxDenied = ((-not $jRes.Success) -and ($jRes.Output -match 'Access is denied') -and ($env:CI -ne 'true'))
    if ($sandboxDenied) {
        Write-Host '  [SKIP] Live NTFS mklink /J & /H tests skipped (restricted sandbox token denied reparse creation; enforced on normal shells & CI)' -ForegroundColor DarkYellow
    } else {
        Assert-Test -Name 'Creates real Directory Junction (/J) via native mklink' -Condition ($jRes.Success -and (Test-Path -LiteralPath (Join-Path $juncPath 'important.txt'))) -Detail $jRes.Output

        $jInfo = Get-LinkItemInfo -Path $juncPath
        Assert-Test -Name 'Get-LinkItemInfo identifies Junction as HEALTHY' -Condition ($jInfo.IsLink -and $jInfo.LinkType -eq 'Junction' -and $jInfo.Status -eq 'HEALTHY') -Detail "Type=$($jInfo.LinkType) Status=$($jInfo.Status)"

        $hardPath = Join-Path $linksDir 'hard-copy.txt'
        $hRes = New-MklinkEntry -LinkType 'Hardlink' -LinkPath $hardPath -TargetPath $payloadFile1 -RequireExistingTarget
        Assert-Test -Name 'Creates real File Hardlink (/H) via native mklink' -Condition ($hRes.Success -and (Test-Path -LiteralPath $hardPath)) -Detail $hRes.Output

        $hInfo = Get-LinkItemInfo -Path $hardPath
        Assert-Test -Name 'Get-LinkItemInfo detects Hardlink with HardlinkCount == 2' -Condition ($hInfo.IsLink -and $hInfo.LinkType -eq 'Hardlink' -and $hInfo.HardlinkCount -eq 2) -Detail "Type=$($hInfo.LinkType) Count=$($hInfo.HardlinkCount)"

        $scanNoHard = @(Find-MklinkEntries -DirectoryPath $linksDir)
        $scanWithHard = @(Find-MklinkEntries -DirectoryPath $linksDir -IncludeHardlinks)
        Assert-Test -Name 'Find-MklinkEntries discovers Junction without hardlinks (1)' -Condition ($scanNoHard.Count -eq 1 -and $scanNoHard[0].LinkType -eq 'Junction') -Detail "Count=$($scanNoHard.Count)"
        Assert-Test -Name 'Find-MklinkEntries with -IncludeHardlinks discovers both (2)' -Condition ($scanWithHard.Count -eq 2) -Detail "Count=$($scanWithHard.Count)"

        # Broken link detection + Repair/Retarget
        $tempTarget3 = Join-Path $sandbox 'TempTarget3'
        $null = New-Item -ItemType Directory -Path $tempTarget3 -Force
        $juncBroken = Join-Path $linksDir 'WillBreak'
        $null = New-MklinkEntry -LinkType 'Junction' -LinkPath $juncBroken -TargetPath $tempTarget3 -RequireExistingTarget
        Remove-Item -LiteralPath $tempTarget3 -Force

        $brokenScan = @(Find-MklinkEntries -DirectoryPath $linksDir -BrokenOnly)
        Assert-Test -Name 'Detects dangling/broken Junction via -BrokenOnly' -Condition ($brokenScan.Count -eq 1 -and $brokenScan[0].Status -eq 'BROKEN') -Detail "Found=$($brokenScan.Count)"

        $rep = Repair-MklinkTarget -LinkPath $juncBroken -NewTargetPath $targetDir2 -RequireExistingTarget
        $repInfo = Get-LinkItemInfo -Path $juncBroken
        Assert-Test -Name 'Repair-MklinkTarget retargets broken Junction to HEALTHY target' -Condition ($rep.Success -and $repInfo.Status -eq 'HEALTHY' -and (Test-Path -LiteralPath (Join-Path $juncBroken 'retargeted.txt'))) -Detail $rep.Message

        $unlinkJunc = Remove-MklinkEntrySafe -LinkPath $juncPath
        Assert-Test -Name 'Remove-MklinkEntrySafe unlinks Junction WITHOUT touching target contents' -Condition (
            $unlinkJunc.Success -and
            (-not (Test-Path -LiteralPath $juncPath)) -and
            (Test-Path -LiteralPath $targetDir1) -and
            ((Get-Content -LiteralPath $payloadFile1 -Raw).Trim() -eq 'DO_NOT_DELETE_PAYLOAD')
        ) -Detail $unlinkJunc.Message

        $restored = Import-MklinkManifest -ManifestFile $exp.FilePath
        Assert-Test -Name 'Import-MklinkManifest recreates unlinked Junction from backup' -Condition ($restored.Created -eq 1 -and $restored.Failed -eq 0 -and (Test-Path -LiteralPath (Join-Path $juncPath 'important.txt')))

        $null = Remove-MklinkEntrySafe -LinkPath $juncPath
        $null = Remove-MklinkEntrySafe -LinkPath $juncBroken
        $null = Remove-MklinkEntrySafe -LinkPath $hardPath
    }
} finally {
    $env:APPDATA      = $origAppData
    $env:LOCALAPPDATA = $origLocalAppData
    if (Test-Path -LiteralPath $sandbox) {
        Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ── 4. Theme Helpers ────────────────────────────────────────────────────────
Write-Host '[4] Theme & TUI Helpers' -ForegroundColor Yellow
$g = Get-TuiGlyphs
Assert-Test -Name 'Get-TuiGlyphs returns box-drawing set' -Condition (-not [string]::IsNullOrEmpty($g.TL) -and -not [string]::IsNullOrEmpty($g.Arr))
$versionText = (Get-Content -LiteralPath (Join-Path $repoRoot 'VERSION') -Raw).Trim()
Assert-Test -Name 'VERSION is the single well-formed version source' -Condition ($versionText -match '^\d+\.\d+\.\d+$') -Detail "Got: '$versionText'"
Assert-Test -Name 'Format-TruncatedText left truncation respects MaxLength' -Condition ((Format-TruncatedText -Text 'C:\Very\Long\Path\To\Link' -MaxLength 14 -FromLeft).Length -eq 14)
Assert-Test -Name 'Get-LinkBadgeColor maps BROKEN to Red' -Condition ((Get-LinkBadgeColor -Badge 'BROKEN') -eq [ConsoleColor]::Red)

# ── Summary ─────────────────────────────────────────────────────────────────
Write-Host ('-' * 74) -ForegroundColor DarkGray
Write-Host "Passed: $passed | Failed: $failed" -ForegroundColor $(if ($failed -eq 0) { 'Green' } else { 'Red' })
if ($failed -gt 0) {
    exit 1
}
exit 0
