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

Export-ModuleMember -Function @(
    'Test-IsAdministrator',
    'Test-DeveloperModeEnabled',
    'Get-MklinkCapabilityStatus',
    'Request-ElevatedRestart'
)
