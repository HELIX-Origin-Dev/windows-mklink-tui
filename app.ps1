<#
.SYNOPSIS
    Windows MKLink TUI — Compact PowerShell 5.1 & 7+ TUI and CLI for native Windows mklink.

.DESCRIPTION
    Provides an interactive compact TUI and scriptable CLI for managing all native Windows mklink
    features: File Symbolic Links, Directory Symbolic Links (/D), Directory Junctions (/J), and
    File Hardlinks (/H), along with recursive link auditing, broken link repair/retargeting,
    safe target-preserving unlinking, and JSON manifest backup/restore.

.PARAMETER Create
    Create a new link using native Windows mklink (requires -Type, -Link, and -Target).

.PARAMETER Type
    Link type for -Create: FileSymlink, DirSymlink (/D), Junction (/J), or Hardlink (/H).

.PARAMETER Link
    Destination path of the new link to create (used with -Create).

.PARAMETER Target
    Target file or directory path for the link (used with -Create or -Retarget).

.PARAMETER ScanFolder
    Recursively scan a directory for Symlinks, Junctions, and (with -IncludeHardlinks) Hardlinks.

.PARAMETER IncludeHardlinks
    Include NTFS hardlinks (NumberOfLinks > 1) during -ScanFolder scans.

.PARAMETER BrokenOnly
    Return only broken/dangling symlinks and junctions during -ScanFolder scans.

.PARAMETER Inspect
    Inspect a single path for link type, resolved target, status, and hardlink siblings.

.PARAMETER RemoveLink
    Safely remove ONLY the specified symlink, junction, or hardlink (never deletes target contents).

.PARAMETER Retarget
    Retarget an existing symlink or junction at this path to -Target.

.PARAMETER ExportManifest
    Used with -ScanFolder. Save discovered links as a JSON manifest in LocalAppData Backups.

.PARAMETER RestoreManifest
    Restore links from a previously exported JSON manifest file path.

.PARAMETER ForceReplace
    Allow replacing an existing link (never overwrites regular non-link files/folders).

.PARAMETER AllowDangling
    Allow creating a symlink/junction even when the target does not yet exist.

.PARAMETER WhatIf
    Simulate write operations without modifying the filesystem.

.PARAMETER Json
    Output headless CLI results as formatted JSON.

.EXAMPLE
    .\app.ps1
    Launches the interactive compact TUI.

.EXAMPLE
    .\app.ps1 -Create -Type Junction -Link "C:\Links\Docs" -Target "D:\Data\Docs"
    Creates a Directory Junction (/J) with pre-flight validation.

.EXAMPLE
    .\app.ps1 -ScanFolder "C:\Projects" -BrokenOnly -Json
    Audits a directory tree for broken links and outputs JSON.
#>
[CmdletBinding()]
param(
    [switch]$Create,
    [ValidateSet('FileSymlink', 'DirSymlink', 'Junction', 'Hardlink')]
    [string]$Type = 'Junction',
    [string]$Link = '',
    [string]$Target = '',
    [string]$ScanFolder = '',
    [switch]$IncludeHardlinks,
    [switch]$BrokenOnly,
    [string]$Inspect = '',
    [string]$RemoveLink = '',
    [string]$Retarget = '',
    [switch]$ExportManifest,
    [string]$RestoreManifest = '',
    [switch]$ForceReplace,
    [switch]$AllowDangling,
    [switch]$WhatIf,
    [switch]$Json,
    [switch]$ElevatedWorker,
    [string]$WorkerOp = '',
    [string]$WorkerPlanFile = '',
    [string]$WorkerResultFile = '',
    [string]$WorkerProgressFile = '',
    [switch]$ElevatedBroker,
    [string]$BrokerDir = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Solid block-element borders need a Unicode-capable output encoding.
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path

$modulePaths = @(
    (Join-Path $scriptRoot 'src\Core\Config.psm1'),
    (Join-Path $scriptRoot 'src\Core\Elevation.psm1'),
    (Join-Path $scriptRoot 'src\Core\MklinkEngine.psm1'),
    (Join-Path $scriptRoot 'src\UI\Theme.psm1'),
    (Join-Path $scriptRoot 'src\UI\Frame.psm1'),
    (Join-Path $scriptRoot 'src\UI\Controls.psm1'),
    (Join-Path $scriptRoot 'src\UI\Views.psm1')
)

foreach ($mod in $modulePaths) {
    if (-not (Test-Path -LiteralPath $mod)) {
        throw "Required module missing: $mod"
    }
    Import-Module -Name $mod -Force -DisableNameChecking
}

if ($ElevatedBroker) {
    # Resident hidden broker (separate minimized process): hide own
    # console, signal ready, then loop taking ops from cmd.json in the
    # broker dir — each op executes its engine function elevated with
    # progress piped (JSONL) to the parent and the result merged there.
    try {
        if (-not ('HelixWin32.ConsoleWindow' -as [type])) {
            Add-Type -Namespace HelixWin32 -Name ConsoleWindow -MemberDefinition '
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
        [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
      '
        }
        $workerHwnd = [HelixWin32.ConsoleWindow]::GetConsoleWindow()
        if ($workerHwnd -ne [IntPtr]::Zero) { $null = [HelixWin32.ConsoleWindow]::ShowWindow($workerHwnd, 0) }
    } catch { }
    $null = New-Item -ItemType Directory -Path $BrokerDir -Force
    Set-Content -LiteralPath (Join-Path $BrokerDir 'broker.pid') -Value $PID -Encoding ASCII
    Set-Content -LiteralPath (Join-Path $BrokerDir 'broker-ready.flag') -Value '' -Encoding ASCII
    $script:MklinkInElevatedWorker = $true
    $stopFile = Join-Path $BrokerDir 'broker-stop.flag'
    $cmdFile = Join-Path $BrokerDir 'cmd.json'
    while (-not (Test-Path -LiteralPath $stopFile)) {
        if (Test-Path -LiteralPath $cmdFile) {
            $cmd = $null
            $cmdResultObj = $null
            try {
                $cmd = Get-Content -LiteralPath $cmdFile -Raw -Encoding UTF8 | ConvertFrom-Json
                Remove-Item -LiteralPath $cmdFile -Force -ErrorAction SilentlyContinue
                $brokerPlan = Get-Content -LiteralPath ([string]$cmd.PlanFile) -Raw -Encoding UTF8 | ConvertFrom-Json
                $brokerProgressPath = [string]$cmd.ProgressFile
                [pscustomobject]@{ pct = 0; status = "Running $($cmd.Op) elevated..."; detail = '' } |
                    ConvertTo-Json -Compress | Set-Content -LiteralPath $brokerProgressPath -Encoding UTF8
                $ret = switch ([string]$cmd.Op) {
                    'NewEntry' { New-MklinkEntry -LinkType ([string]$brokerPlan.LinkType) -LinkPath ([string]$brokerPlan.LinkPath) -TargetPath ([string]$brokerPlan.TargetPath) -RequireExistingTarget:([bool]$brokerPlan.RequireExistingTarget) -ForceReplace:([bool]$brokerPlan.ForceReplace) }
                    'RemoveEntry' { Remove-MklinkEntrySafe -LinkPath ([string]$brokerPlan.LinkPath) }
                    'RepairTarget' { Repair-MklinkTarget -LinkPath ([string]$brokerPlan.LinkPath) -NewTargetPath ([string]$brokerPlan.NewTargetPath) -RequireExistingTarget:([bool]$brokerPlan.RequireExistingTarget) }
                    'ImportManifest' { Import-MklinkManifest -ManifestFile ([string]$brokerPlan.ManifestFile) -ForceReplace:([bool]$brokerPlan.ForceReplace) }
                    default { throw "unknown broker op '$($cmd.Op)'" }
                }
                if ($null -eq $ret) { $retObj = @{} } else { $retObj = $ret }
                $cmdResultObj = [pscustomobject]@{ Success = $true; Return = $retObj }
                [pscustomobject]@{ pct = 100; status = 'Worker done'; detail = '' } |
                    ConvertTo-Json -Compress | Add-Content -LiteralPath $brokerProgressPath -Encoding UTF8
            } catch {
                $cmdResultObj = [pscustomobject]@{ Success = $false; Error = $_.Exception.Message }
            }
            if ($null -ne $cmd) {
                try {
                    $tmpResult = ([string]$cmd.ResultFile) + '.tmp'
                    $cmdResultObj | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $tmpResult -Encoding UTF8
                    Move-Item -LiteralPath $tmpResult -Destination ([string]$cmd.ResultFile) -Force
                } catch { }
            }
        }
        Start-Sleep -Milliseconds 200
    }
    exit 0
}

if ($ElevatedWorker) {
    # Hidden elevated worker (separate process): hide own console, run
    # one engine op elevated, pipe progress (JSONL) + result (JSON) back
    # to the parent. The parent session survives untouched.
    try {
        if (-not ('HelixWin32.ConsoleWindow' -as [type])) {
            Add-Type -Namespace HelixWin32 -Name ConsoleWindow -MemberDefinition '
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
        [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
      '
        }
        $workerHwnd = [HelixWin32.ConsoleWindow]::GetConsoleWindow()
        if ($workerHwnd -ne [IntPtr]::Zero) { $null = [HelixWin32.ConsoleWindow]::ShowWindow($workerHwnd, 0) }
    } catch { }
    $script:MklinkInElevatedWorker = $true
    $workerResultObj = $null
    try {
        if ($WorkerProgressFile) {
            [pscustomobject]@{ pct = 0; status = "Running $WorkerOp elevated..."; detail = '' } |
                ConvertTo-Json -Compress | Set-Content -LiteralPath $WorkerProgressFile -Encoding UTF8
        }
        $workerPlan = Get-Content -LiteralPath $WorkerPlanFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $ret = switch ($WorkerOp) {
            'NewEntry' { New-MklinkEntry -LinkType ([string]$workerPlan.LinkType) -LinkPath ([string]$workerPlan.LinkPath) -TargetPath ([string]$workerPlan.TargetPath) -RequireExistingTarget:([bool]$workerPlan.RequireExistingTarget) -ForceReplace:([bool]$workerPlan.ForceReplace) }
            'RemoveEntry' { Remove-MklinkEntrySafe -LinkPath ([string]$workerPlan.LinkPath) }
            'RepairTarget' { Repair-MklinkTarget -LinkPath ([string]$workerPlan.LinkPath) -NewTargetPath ([string]$workerPlan.NewTargetPath) -RequireExistingTarget:([bool]$workerPlan.RequireExistingTarget) }
            'ImportManifest' { Import-MklinkManifest -ManifestFile ([string]$workerPlan.ManifestFile) -ForceReplace:([bool]$workerPlan.ForceReplace) }
            default { throw "unknown worker op '$WorkerOp'" }
        }
        if ($null -eq $ret) { $retObj = @{} } else { $retObj = $ret }
        $workerResultObj = [pscustomobject]@{ Success = $true; Return = $retObj }
        if ($WorkerProgressFile) {
            [pscustomobject]@{ pct = 100; status = 'Worker done'; detail = '' } |
                ConvertTo-Json -Compress | Add-Content -LiteralPath $WorkerProgressFile -Encoding UTF8
        }
    } catch {
        $workerResultObj = [pscustomobject]@{ Success = $false; Error = $_.Exception.Message }
    }
    $workerResultObj | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $WorkerResultFile -Encoding UTF8
    exit $(if ([bool]$workerResultObj.Success) { 0 } else { 1 })
}

$settings = Get-MklinkSettings
$dirs     = Get-MklinkAppDirs

# ── Headless CLI Modes ──────────────────────────────────────────────────────
if ($Create) {
    if ([string]::IsNullOrWhiteSpace($Link) -or [string]::IsNullOrWhiteSpace($Target)) {
        Write-Error '-Create requires both -Link and -Target parameters.'
        exit 1
    }
    $reqTarget = (-not $AllowDangling)
    $res = New-MklinkEntry -LinkType $Type -LinkPath $Link -TargetPath $Target -RequireExistingTarget:$reqTarget -ForceReplace:$ForceReplace -WhatIfMode:$WhatIf
    if ($Json) {
        $res | ConvertTo-Json -Depth 4
    } else {
        Write-Host "Command: $($res.Command)" -ForegroundColor DarkCyan
        if ($res.Success) {
            Write-Host "[OK] $($res.Output)" -ForegroundColor Green
        } else {
            Write-Host "[ERR] $($res.Output)" -ForegroundColor Red
        }
    }
    exit $(if ($res.Success) { 0 } else { 1 })
}

if (-not [string]::IsNullOrWhiteSpace($Inspect)) {
    $info = Get-LinkItemInfo -Path $Inspect -IncludeSiblings
    if ($Json) {
        $info | ConvertTo-Json -Depth 4
    } else {
        Write-Host "Path           : $($info.Path)" -ForegroundColor White
        Write-Host "LinkType       : $($info.LinkType)" -ForegroundColor (Get-LinkBadgeColor -Badge $info.LinkType)
        Write-Host "Status         : $($info.Status)" -ForegroundColor (Get-LinkBadgeColor -Badge $info.Status)
        if ($info.RawTarget) {
            Write-Host "RawTarget      : $($info.RawTarget)" -ForegroundColor Cyan
            Write-Host "ResolvedTarget : $($info.ResolvedTarget)" -ForegroundColor Cyan
            Write-Host "TargetExists   : $($info.TargetExists)" -ForegroundColor Gray
        }
        if ($info.HardlinkCount -gt 1) {
            Write-Host "HardlinkCount  : $($info.HardlinkCount)" -ForegroundColor Magenta
            foreach ($s in $info.Siblings) {
                Write-Host "  Sibling: $s" -ForegroundColor Gray
            }
        }
    }
    exit 0
}

if (-not [string]::IsNullOrWhiteSpace($RemoveLink)) {
    $rem = Remove-MklinkEntrySafe -LinkPath $RemoveLink -WhatIfMode:$WhatIf
    if ($Json) {
        $rem | ConvertTo-Json -Depth 4
    } else {
        $col = if ($rem.Success) { 'Green' } else { 'Red' }
        Write-Host $rem.Message -ForegroundColor $col
    }
    exit $(if ($rem.Success) { 0 } else { 1 })
}

if (-not [string]::IsNullOrWhiteSpace($Retarget)) {
    if ([string]::IsNullOrWhiteSpace($Target)) {
        Write-Error '-Retarget requires -Target specifying the new destination path.'
        exit 1
    }
    $rep = Repair-MklinkTarget -LinkPath $Retarget -NewTargetPath $Target -RequireExistingTarget:(-not $AllowDangling) -WhatIfMode:$WhatIf
    if ($Json) {
        $rep | ConvertTo-Json -Depth 4
    } else {
        $col = if ($rep.Success) { 'Green' } else { 'Red' }
        Write-Host $rep.Message -ForegroundColor $col
    }
    exit $(if ($rep.Success) { 0 } else { 1 })
}

if (-not [string]::IsNullOrWhiteSpace($RestoreManifest)) {
    $out = Import-MklinkManifest -ManifestFile $RestoreManifest -ForceReplace:$ForceReplace -WhatIfMode:$WhatIf
    if ($Json) {
        $out | ConvertTo-Json -Depth 4
    } else {
        Write-Host "Restored: $($out.Created) | Skipped: $($out.Skipped) | Failed: $($out.Failed)" -ForegroundColor $(if ($out.Failed -eq 0) { 'Green' } else { 'Yellow' })
        foreach ($e in $out.Errors) { Write-Host "  ERR: $e" -ForegroundColor Red }
    }
    exit $(if ($out.Failed -eq 0) { 0 } else { 1 })
}

if (-not [string]::IsNullOrWhiteSpace($ScanFolder)) {
    if (-not (Test-Path -LiteralPath $ScanFolder -PathType Container)) {
        Write-Error "Folder not found: $ScanFolder"
        exit 1
    }

    $links = @(Find-MklinkEntries `
        -DirectoryPath $ScanFolder `
        -MaxDepth ([int]$settings.ScanRecursiveMaxDepth) `
        -IncludeHardlinks:$IncludeHardlinks `
        -IncludeHidden:([bool]$settings.IncludeHiddenItems) `
        -BrokenOnly:$BrokenOnly)

    $manifest = $null
    if ($ExportManifest -and $links.Count -gt 0) {
        $manifest = Export-MklinkManifest -Links $links -BackupDir $dirs.BackupDir -RootFolder $ScanFolder -Label 'cli-scan'
    }

    if ($Json) {
        [pscustomobject]@{
            RootFolder = (Resolve-Path -LiteralPath $ScanFolder).Path
            Count      = $links.Count
            Links      = $links
            Manifest   = $manifest
        } | ConvertTo-Json -Depth 5
    } else {
        Write-Host "Windows MKLink TUI — Link Scan" -ForegroundColor Cyan
        Write-Host "Root: $ScanFolder | Found: $($links.Count) link(s)" -ForegroundColor Gray
        Write-Host ''
        foreach ($l in $links) {
            $badge = if ($l.Status -eq 'BROKEN') { 'BROKEN' } else { $l.LinkType }
            $col = Get-LinkBadgeColor -Badge $badge
            Write-Host ("  [{0,-11}] " -f $badge) -NoNewline -ForegroundColor $col
            Write-Host $l.Path -ForegroundColor White
            if ($l.RawTarget) {
                Write-Host "                -> $($l.ResolvedTarget)" -ForegroundColor DarkGray
            } elseif ($l.HardlinkCount -gt 1) {
                Write-Host "                HardlinkCount=$($l.HardlinkCount)" -ForegroundColor DarkGray
            }
        }
        if ($manifest) {
            Write-Host ''
            Write-Host "[OK] Exported manifest: $($manifest.FilePath)" -ForegroundColor Green
        }
    }
    exit 0
}

# ── Interactive Compact TUI Mode ────────────────────────────────────────────
if (-not [Environment]::UserInteractive -or [Console]::IsOutputRedirected) {
    Write-Warning 'Non-interactive host detected. Use -Create, -ScanFolder, -Inspect, -RemoveLink, or -Retarget for CLI usage.'
    exit 1
}

try {
    $host.UI.RawUI.WindowTitle = 'Windows MKLink TUI — HELIX Origin'
} catch {
    # Ignore hosts restricting WindowTitle
}

Start-MklinkTuiLoop -EntryScriptPath $MyInvocation.MyCommand.Path
