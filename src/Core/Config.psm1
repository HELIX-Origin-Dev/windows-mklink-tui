Set-StrictMode -Version Latest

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

function Get-MklinkSettings {
    [CmdletBinding()]
    param()

    $defaults = Get-DefaultMklinkSettings
    $dirs = Get-MklinkAppDirs
    try {
        if (-not (Test-Path -LiteralPath $dirs.SettingsFile -ErrorAction SilentlyContinue)) {
            return $defaults
        }
    } catch {
        return $defaults
    }

    try {
        $raw = Get-Content -LiteralPath $dirs.SettingsFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($prop in $defaults.PSObject.Properties) {
            if ($null -ne $raw.PSObject.Properties[$prop.Name]) {
                $defaults.($prop.Name) = $raw.($prop.Name)
            }
        }
    } catch {
        # Fallback cleanly to defaults if settings JSON is corrupt
    }
    return $defaults
}

function Save-MklinkSettings {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$Settings
    )

    $dirs = Get-MklinkAppDirs
    $json = $Settings | ConvertTo-Json -Depth 4
    Set-Content -LiteralPath $dirs.SettingsFile -Value $json -Encoding UTF8
}

Export-ModuleMember -Function @(
    'Get-MklinkAppMeta',
    'Get-MklinkAppDirs',
    'Get-DefaultMklinkSettings',
    'Get-MklinkSettings',
    'Save-MklinkSettings'
)
