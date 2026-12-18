Set-StrictMode -Version Latest

function Test-IsAdministrator {
    [CmdletBinding()]
    param()
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Test-DeveloperModeEnabled {
    <#
    .SYNOPSIS
      Checks whether Windows Developer Mode is enabled (allows non-admin symbolic link creation on Win 10/11).
    #>
    [CmdletBinding()]
    param()
    try {
        $regPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock'
        if (-not (Test-Path -LiteralPath $regPath)) { return $false }
        $props = Get-ItemProperty -LiteralPath $regPath -ErrorAction Stop
        if ($null -ne $props.PSObject.Properties['AllowDevelopmentWithoutDevLicense']) {
            return ([int]$props.AllowDevelopmentWithoutDevLicense -eq 1)
        }
        return $false
    } catch {
        return $false
    }
}

function Get-MklinkCapabilityStatus {
    [CmdletBinding()]
    param()

    $isAdmin = Test-IsAdministrator
    $devMode = Test-DeveloperModeEnabled
    $canSymlink = ($isAdmin -or $devMode)

    $label = 'STANDARD'
    if ($isAdmin) {
        $label = 'ADMIN'
    } elseif ($devMode) {
        $label = 'DEV MODE'
    }

    return [pscustomobject]@{
        IsAdministrator      = $isAdmin
        DeveloperModeEnabled = $devMode
        CanCreateSymlink     = $canSymlink
        CanCreateJunction    = $true
        CanCreateHardlink    = $true
        PrivilegeLabel       = $label
    }
}

function Request-ElevatedRestart {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$EntryScriptPath,
        [string[]]$ForwardArgs = @()
    )

    $psExe = if ($PSVersionTable.PSEdition -eq 'Core') {
        $cmd = Get-Command 'pwsh.exe' -ErrorAction SilentlyContinue
        if ($cmd) { $cmd.Source } else { 'pwsh.exe' }
    } else {
        Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    }

    $argList = New-Object System.Collections.Generic.List[string]
    $argList.Add('-NoProfile')
    $argList.Add('-ExecutionPolicy')
    $argList.Add('Bypass')
    $argList.Add('-File')
    $argList.Add("`"$EntryScriptPath`"")
    foreach ($a in $ForwardArgs) {
        $argList.Add($a)
    }

    Start-Process -FilePath $psExe -ArgumentList ($argList -join ' ') -Verb RunAs
}

# Hidden elevated worker (org PS TUI standard, DDCM reference): run one
# engine op in a SEPARATE minimized elevated process that hides its own
# console; plan goes out via temp JSON, progress streams back via a
# JSONL temp file (polled here into ProgressCallback), result comes
# back via temp JSON and merges into this parent session untouched.
# Throws when elevation is cancelled or no result comes back.
function Invoke-MklinkElevatedWorker {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Op,
        [Parameter(Mandatory = $true)][hashtable]$Plan,
        [scriptblock]$ProgressCallback
    )

    $psExe = if ($PSVersionTable.PSEdition -eq 'Core') {
        $cmd = Get-Command 'pwsh.exe' -ErrorAction SilentlyContinue
        if ($cmd) { $cmd.Source } else { 'pwsh.exe' }
    } else {
        Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    }
    $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $entryScriptPath = Join-Path $repoRoot 'app.ps1'

    $token = [Guid]::NewGuid().ToString('N')
    $planFile = Join-Path ([IO.Path]::GetTempPath()) "mklink-elev-plan-$token.json"
    $resultFile = Join-Path ([IO.Path]::GetTempPath()) "mklink-elev-result-$token.json"
    $progressFile = Join-Path ([IO.Path]::GetTempPath()) "mklink-elev-progress-$token.jsonl"
    try {
        ($Plan | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $planFile -Encoding UTF8
        $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$entryScriptPath`"", '-ElevatedWorker', '-WorkerOp', $Op, '-WorkerPlanFile', "`"$planFile`"", '-WorkerResultFile', "`"$resultFile`"", '-WorkerProgressFile', "`"$progressFile`"")
        $proc = Start-Process -FilePath $psExe -ArgumentList ($argList -join ' ') -Verb RunAs -WindowStyle Minimized -PassThru

        $seenLines = 0
        $drainProgress = {
            if ($ProgressCallback -and (Test-Path -LiteralPath $progressFile)) {
                $lines = @(Get-Content -LiteralPath $progressFile -ErrorAction SilentlyContinue)
                for ($li = $seenLines; $li -lt $lines.Count; $li++) {
                    try {
                        $o = $lines[$li] | ConvertFrom-Json
                        $null = & $ProgressCallback ([int]$o.pct) ([string]$o.status) ([string]$o.detail)
                    } catch { }
                }
                $seenLines = $lines.Count
            }
        }
        while (-not $proc.HasExited) {
            & $drainProgress
            Start-Sleep -Milliseconds 250
            $proc.Refresh()
        }
        & $drainProgress

        if (-not (Test-Path -LiteralPath $resultFile)) {
            throw "elevated worker produced no result (exit $($proc.ExitCode))"
        }
        $res = Get-Content -LiteralPath $resultFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not [bool]$res.Success) { throw [string]$res.Error }
        return $res.Return
    } finally {
        if (Test-Path -LiteralPath $planFile) { Remove-Item -LiteralPath $planFile -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $resultFile) { Remove-Item -LiteralPath $resultFile -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $progressFile) { Remove-Item -LiteralPath $progressFile -Force -ErrorAction SilentlyContinue }
    }
}


Export-ModuleMember -Function @(
    'Test-IsAdministrator',
    'Test-DeveloperModeEnabled',
    'Get-MklinkCapabilityStatus',
    'Request-ElevatedRestart',
    'Invoke-MklinkElevatedWorker'
)
