Set-StrictMode -Version Latest

<#
    Modular config (HELIX TUI standard): project-root `config/` folder with
    `app.ini` ([app] section, hand-editable; legacy `app.ini` still read as fallback). Runtime data (backups/logs)
    stays in AppData. A legacy settings.json in the AppData config dir is
    still read as a fallback under app.ini values.
#>

function Get-MklinkConfigRoot {
    [CmdletBinding()]
    param([string]$RepoRoot = '')

    if ($RepoRoot) {
        return (Join-Path $RepoRoot 'config')
    }
    $moduleDir = $PSScriptRoot
    $repoDir = Split-Path -Parent (Split-Path -Parent $moduleDir)
    return (Join-Path $repoDir 'config')
}

function Read-MklinkIniFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $sections = @{}
    if (-not (Test-Path -LiteralPath $Path)) { return $sections }

    $currentSection = ''
    $sections[$currentSection] = @{}
    foreach ($rawLine in (Get-Content -LiteralPath $Path)) {
        $line = $rawLine.Trim()
        if (-not $line -or $line.StartsWith(';') -or $line.StartsWith('#')) { continue }
        if ($line -match '^\[(.+)\]$') {
            $currentSection = $Matches[1].Trim()
            if (-not $sections.ContainsKey($currentSection)) {
                $sections[$currentSection] = @{}
            }
            continue
        }
        $eqIndex = $line.IndexOf('=')
        if ($eqIndex -lt 1) { continue }
        $key = $line.Substring(0, $eqIndex).Trim()
        $value = $line.Substring($eqIndex + 1).Trim()
        $sections[$currentSection][$key] = $value
    }
    return $sections
}

function Write-MklinkIniFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [Parameter(Mandatory = $true)]
        [object]$Sections
    )

    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($sectionName in $Sections.Keys) {
        if ($sectionName) {
            $lines.Add("[$sectionName]")
        }
        $section = $Sections[$sectionName]
        foreach ($key in $section.Keys) {
            $lines.Add("$key=$($section[$key])")
        }
        if ($sectionName) { $lines.Add('') }
    }
    $parentDir = Split-Path -Parent $Path
    if ($parentDir -and -not (Test-Path -LiteralPath $parentDir)) {
        $null = New-Item -ItemType Directory -Path $parentDir -Force
    }
    Set-Content -LiteralPath $Path -Value $lines.ToArray() -Encoding UTF8
}

function ConvertTo-MklinkBool {
    param([AllowEmptyString()][string]$Value = '')
    return ($Value -in @('true', 'yes', 'on', '1'))
}

function Get-MklinkAppMeta {
    [CmdletBinding()]
    param()
    return [pscustomobject]@{
        Name      = 'Windows MKLink TUI'
        ShortName = 'MKLink TUI'
        Publisher = 'HELIX Origin'
        Org       = 'HELIX-Origin-Dev'
        RepoUrl   = 'https://github.com/HELIX-Origin-Dev/windows-mklink-tui'
        DocsUrl   = 'https://windows-mklink-tui.helix-origin.club/'
        PsEdition = $PSVersionTable.PSEdition
        PsVersion = $PSVersionTable.PSVersion.ToString()
    }
}

function Get-MklinkAppDirs {
    [CmdletBinding()]
    param()

    $roamingBase = if ($env:APPDATA) { $env:APPDATA } else { Join-Path $HOME 'AppData\Roaming' }
    $localBase   = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME 'AppData\Local' }

    $configDir = Join-Path (Join-Path $roamingBase 'HELIX Origin') 'Windows MKLink TUI'
    $dataDir   = Join-Path (Join-Path $localBase 'HELIX Origin') 'Windows MKLink TUI'
    $backupDir = Join-Path $dataDir 'Backups'
    $logDir    = Join-Path $dataDir 'Logs'

    foreach ($d in @($configDir, $dataDir, $backupDir, $logDir)) {
        try {
            if (-not (Test-Path -LiteralPath $d -ErrorAction SilentlyContinue)) {
                $null = New-Item -ItemType Directory -Path $d -Force -ErrorAction SilentlyContinue
            }
        } catch {
            # Non-fatal in read-only or restricted user profiles
        }
    }

    return [pscustomobject]@{
        ConfigDir    = $configDir
        DataDir      = $dataDir
        BackupDir    = $backupDir
        LogDir       = $logDir
        SettingsFile = Join-Path $configDir 'settings.json'
    }
}

function Get-DefaultMklinkSettings {
    [CmdletBinding()]
    param()

    return [pscustomobject]@{
        ScanRecursiveMaxDepth     = 5
        IncludeHardlinksInScan    = $false
        IncludeHiddenItems        = $false
        RequireExistingTarget     = $true
        AutoBackupBeforeChanges   = $true
        ConfirmBeforeUnlink       = $true
    }
}

function Get-MklinkConfigIniPath {
    param([string]$ConfigDir)
    return (Join-Path $ConfigDir 'app.ini')
}

function Get-MklinkSettings {
    [CmdletBinding()]
    param([string]$ConfigRoot = '')

    $defaults = Get-DefaultMklinkSettings

    # Legacy fallback: settings.json in the AppData config dir.
    try {
        $dirs = Get-MklinkAppDirs
        if (Test-Path -LiteralPath $dirs.SettingsFile -ErrorAction SilentlyContinue) {
            $raw = Get-Content -LiteralPath $dirs.SettingsFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($prop in $defaults.PSObject.Properties) {
                if ($null -ne $raw.PSObject.Properties[$prop.Name]) {
                    $defaults.($prop.Name) = $raw.($prop.Name)
                }
            }
        }
    } catch {
        # Fallback cleanly to defaults if legacy settings JSON is corrupt
    }

    # Project-root modular INI wins.
    $iniDirLoad = if ($ConfigRoot -and (Split-Path -Leaf $ConfigRoot) -eq 'config') { $ConfigRoot } else { Get-MklinkConfigRoot -RepoRoot $ConfigRoot }
    $iniPath = Get-MklinkConfigIniPath -ConfigDir $iniDirLoad
    if (Test-Path -LiteralPath $iniPath) {
        try {
            $sections = Read-MklinkIniFile -Path $iniPath
            $appSection = @{}
            if ($sections.ContainsKey('app')) { $appSection = $sections['app'] }
            foreach ($prop in $defaults.PSObject.Properties) {
                if ($appSection.ContainsKey($prop.Name)) {
                    if ($prop.Name -eq 'ScanRecursiveMaxDepth') {
                        $parsedDepth = 0
                        if ([int]::TryParse($appSection[$prop.Name], [ref]$parsedDepth)) {
                            $defaults.($prop.Name) = $parsedDepth
                        }
                    } else {
                        $defaults.($prop.Name) = ConvertTo-MklinkBool $appSection[$prop.Name]
                    }
                }
            }
        } catch {
            # Fall back to defaults/legacy values on INI parse issues.
        }
    }

    return $defaults
}

function Save-MklinkSettings {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$Settings,
        [string]$ConfigRoot = ''
    )

    $iniDirSave = if ($ConfigRoot -and (Split-Path -Leaf $ConfigRoot) -eq 'config') { $ConfigRoot } else { Get-MklinkConfigRoot -RepoRoot $ConfigRoot }
    $iniPath = Join-Path $iniDirSave 'app.ini'

    $boolText = {
        param([bool]$Value)
        if ($Value) { return 'true' } else { return 'false' }
    }

    $section = @{}
    foreach ($prop in $Settings.PSObject.Properties) {
        if ($prop.Name -eq 'ScanRecursiveMaxDepth') {
            $section[$prop.Name] = [string]$prop.Value
        } else {
            $section[$prop.Name] = (& $boolText ([bool]$prop.Value))
        }
    }
    Write-MklinkIniFile -Path $iniPath -Sections @{ 'app' = $section }
}

Export-ModuleMember -Function @(
    'Get-MklinkConfigRoot',
    'Read-MklinkIniFile',
    'Write-MklinkIniFile',
    'ConvertTo-MklinkBool',
    'Get-MklinkAppMeta',
    'Get-MklinkAppDirs',
    'Get-DefaultMklinkSettings',
    'Get-MklinkSettings',
    'Save-MklinkSettings'
)
