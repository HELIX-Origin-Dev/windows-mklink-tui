Set-StrictMode -Version Latest

function Get-TuiGlyphs {
    [CmdletBinding()]
    param()

    $useUnicode = $false
    try {
        if ([Console]::OutputEncoding.CodePage -eq 65001 -or $env:WT_SESSION) {
            $useUnicode = $true
        }
    } catch {
        $useUnicode = $false
    }

    if ($useUnicode) {
        return [pscustomobject]@{
            TL   = [string][char]0x250C
            TR   = [string][char]0x2510
            BL   = [string][char]0x2514
            BR   = [string][char]0x2518
            H    = [string][char]0x2500
            V    = [string][char]0x2502
            Ptr  = [string][char]0x25B8
            Chk  = [string][char]0x25A0
            Unch = [string][char]0x25A1
            Arr  = [string][char]0x2192
            Dot  = [string][char]0x2022
        }
    }

    return [pscustomobject]@{
        TL   = '+'
        TR   = '+'
        BL   = '+'
        BR   = '+'
        H    = '-'
        V    = '|'
        Ptr  = '>'
        Chk  = 'x'
        Unch = ' '
        Arr  = '->'
        Dot  = '*'
    }
}

function Get-ConsoleDimensions {
    [CmdletBinding()]
    param()

    $w = 100
    $h = 30
    try {
        $w = [Math]::Max(76, [Math]::Min(160, [Console]::WindowWidth))
        $h = [Math]::Max(22, [Console]::WindowHeight)
    } catch {
        # Fallback for redirected or non-standard hosts
    }
    return [pscustomobject]@{ Width = $w; Height = $h }
}

function Format-TruncatedText {
    [CmdletBinding()]
    param(
        [string]$Text = '',
        [int]$MaxLength = 40,
        [switch]$FromLeft
    )

    if ([string]::IsNullOrEmpty($Text)) { return '' }
    if ($MaxLength -le 3) { return $Text.Substring(0, [Math]::Min($MaxLength, $Text.Length)) }
    if ($Text.Length -le $MaxLength) { return $Text }

    if ($FromLeft) {
        return '...' + $Text.Substring($Text.Length - ($MaxLength - 3))
    }
    return $Text.Substring(0, $MaxLength - 3) + '...'
}

function Get-LinkBadgeColor {
    [CmdletBinding()]
    param([string]$Badge)

    switch ($Badge) {
        'BROKEN'      { return [ConsoleColor]::Red }
        'MISSING'     { return [ConsoleColor]::Red }
        'DirSymlink'  { return [ConsoleColor]::Cyan }
        'FileSymlink' { return [ConsoleColor]::Blue }
        'Junction'    { return [ConsoleColor]::Green }
        'Hardlink'    { return [ConsoleColor]::Magenta }
        'HEALTHY'     { return [ConsoleColor]::Green }
        default       { return [ConsoleColor]::Gray }
    }
}

function Get-LinkShortTag {
    [CmdletBinding()]
    param([string]$LinkType)

    switch ($LinkType) {
        'DirSymlink'  { return '/D SYM ' }
        'FileSymlink' { return 'F-SYM  ' }
        'Junction'    { return '/J JUNC' }
        'Hardlink'    { return '/H HARD' }
        default       { return 'OTHER  ' }
    }
}

function Write-TuiHeader {
    [CmdletBinding()]
    param(
        [string]$ViewTitle = 'Dashboard',
        [psobject]$Capabilities
    )

    Clear-Host
    $g = Get-TuiGlyphs
    $dim = Get-ConsoleDimensions
    $inner = $dim.Width - 2

    $psTag = "PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)"
    $privTag = if ($Capabilities) { $Capabilities.PrivilegeLabel } else { 'STANDARD' }
    $privColor = if ($Capabilities -and $Capabilities.IsAdministrator) {
        [ConsoleColor]::Green
    } elseif ($Capabilities -and $Capabilities.DeveloperModeEnabled) {
        [ConsoleColor]::Cyan
    } else {
        [ConsoleColor]::Yellow
    }

    $symCap = if ($Capabilities -and $Capabilities.CanCreateSymlink) { 'Sym:OK' } else { 'Sym:Admin/DevMode' }

    Write-Host ($g.TL + ($g.H * $inner) + $g.TR) -ForegroundColor DarkCyan

    # Line 1: App Brand + View Title + PS/Privilege pill
    $left = " HELIX Origin $($g.Dot) Windows MKLink TUI  $($g.V)  $ViewTitle"
    $right = "[$psTag | $privTag] "
    $padLen = [Math]::Max(1, $inner - $left.Length - $right.Length)
    $leftFit = Format-TruncatedText -Text $left -MaxLength ([Math]::Max(20, $inner - $right.Length - 1))
    $padLen = [Math]::Max(1, $inner - $leftFit.Length - $right.Length)

    Write-Host $g.V -NoNewline -ForegroundColor DarkCyan
    Write-Host $leftFit -NoNewline -ForegroundColor White
    Write-Host (' ' * $padLen) -NoNewline
    Write-Host $right -NoNewline -ForegroundColor $privColor
    Write-Host $g.V -ForegroundColor DarkCyan

    # Line 2: Native mklink capability summary
    $statusLine = " Native mklink: [$symCap]  [/J Junction:OK]  [/H Hardlink:OK]  [Safe Unlink Guard:ON]"
    $statusFit = Format-TruncatedText -Text $statusLine -MaxLength $inner
    $spad = [Math]::Max(0, $inner - $statusFit.Length)

    Write-Host $g.V -NoNewline -ForegroundColor DarkCyan
    Write-Host ($statusFit + (' ' * $spad)) -NoNewline -ForegroundColor Gray
    Write-Host $g.V -ForegroundColor DarkCyan

    Write-Host ($g.BL + ($g.H * $inner) + $g.BR) -ForegroundColor DarkCyan
}

function Write-TuiFooter {
    [CmdletBinding()]
    param([string]$HintText)

    $g = Get-TuiGlyphs
    $dim = Get-ConsoleDimensions
    Write-Host ($g.H * $dim.Width) -ForegroundColor DarkGray
    Write-Host (' ' + (Format-TruncatedText -Text $HintText -MaxLength ($dim.Width - 2))) -ForegroundColor DarkCyan
}

Export-ModuleMember -Function @(
    'Get-TuiGlyphs',
    'Get-ConsoleDimensions',
    'Format-TruncatedText',
    'Get-LinkBadgeColor',
    'Get-LinkShortTag',
    'Write-TuiHeader',
    'Write-TuiFooter'
)
