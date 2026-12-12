Set-StrictMode -Version Latest

<#
    Portable Utility Manager-style two-pane layout (compact console form):
    cyan rounded title bar, left action/list panel + right details/status
    panel side by side, and a rounded hint footer box. Border glyphs are
    rounded lines in UTF-8 and solid block elements in OEM codepages, so
    panels stay solid in every console font.
#>

function Get-TuiGlyphs {
    [CmdletBinding()]
    param()

    # Panel border glyphs by output encoding:
    # - UTF-8 (65001; forced by the Start scripts): thin rounded lines
    #   (╭─╮│╰─╯), the Pi look, solid in modern terminal fonts.
    # - OEM codepages (437/850/...): solid block elements (▀▄▌▐▛▜▙▟),
    #   which render as solid lines even in legacy raster fonts.
    # - Anything else: 7-bit ASCII fallback.
    $mode = 'ascii'
    try {
        $cp = [Console]::OutputEncoding.CodePage
        if ($cp -eq 65001) {
            $mode = 'utf8'
        } elseif ($cp -in @(437, 720, 737, 775, 850, 852, 855, 857, 858, 860, 861, 862, 863, 864, 865, 866, 869)) {
            $mode = 'oem'
        }
    } catch {
        $mode = 'ascii'
    }

    if ($mode -eq 'utf8') {
        return [pscustomobject]@{
            TL      = [string][char]0x250C
            TR      = [string][char]0x2510
            BL      = [string][char]0x2514
            BR      = [string][char]0x2518
            H       = [string][char]0x2500
            V       = [string][char]0x2502
            ML      = [string][char]0x251C
            MR      = [string][char]0x2524
            BTop    = [string][char]0x2500
            BBottom = [string][char]0x2500
            BLeft   = [string][char]0x2502
            BRight  = [string][char]0x2502
            TLq     = [string][char]0x256D
            TRq     = [string][char]0x256E
            BLq     = [string][char]0x2570
            BRq     = [string][char]0x256F
            BarFull = [string][char]0x2588
            BarEmpty = [string][char]0x2591
            Ptr     = [string][char]0x25B8
            Chk     = [string][char]0x25A0
            Unch    = [string][char]0x25A1
            Arr     = [string][char]0x2192
            Dot     = [string][char]0x2022
        }
    }

    if ($mode -eq 'oem') {
        return [pscustomobject]@{
            TL      = [string][char]0x250C
            TR      = [string][char]0x2510
            BL      = [string][char]0x2514
            BR      = [string][char]0x2518
            H       = [string][char]0x2500
            V       = [string][char]0x2502
            ML      = [string][char]0x251C
            MR      = [string][char]0x2524
            BTop    = [string][char]0x2580
            BBottom = [string][char]0x2584
            BLeft   = [string][char]0x258C
            BRight  = [string][char]0x2590
            TLq     = [string][char]0x259B
            TRq     = [string][char]0x259C
            BLq     = [string][char]0x2599
            BRq     = [string][char]0x259F
            BarFull = [string][char]0x2588
            BarEmpty = [string][char]0x2591
            Ptr     = [string][char]0x25BA
            Chk     = [string][char]0x25A0
            Unch    = ' '
            Arr     = [string][char]0x2192
            Dot     = [string][char]0x2022
        }
    }

    return [pscustomobject]@{
        TL      = '+'
        TR      = '+'
        BL      = '+'
        BR      = '+'
        H       = '-'
        V       = '|'
        ML      = '+'
        MR      = '+'
        BTop    = '-'
        BBottom = '-'
        BLeft   = '|'
        BRight  = '|'
        TLq     = '+'
        TRq     = '+'
        BLq     = '+'
        BRq     = '+'
        BarFull = '#'
        BarEmpty = '.'
        Ptr     = '>'
        Chk     = 'x'
        Unch    = ' '
        Arr     = '->'
        Dot     = '*'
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

function Write-TuiPanelTop {
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Title = '',
        [int]$Width = 0,
        [ConsoleColor]$BorderColor = [ConsoleColor]::Cyan,
        [ConsoleColor]$TitleColor = [ConsoleColor]::Cyan
    )

    $g = Get-TuiGlyphs
    if ($Width -le 0) { $Width = (Get-ConsoleDimensions).Width }
    if (-not $Title) {
        Write-Host ($g.TLq + ($g.BTop * [Math]::Max(0, $Width - 2)) + $g.TRq) -ForegroundColor $BorderColor
        return
    }
    $titleFit = Format-TruncatedText -Text $Title -MaxLength ([Math]::Max(0, $Width - 6))
    Write-Host ($g.TLq + $g.BTop + ' ') -NoNewline -ForegroundColor $BorderColor
    Write-Host $titleFit -NoNewline -ForegroundColor $TitleColor
    Write-Host (' ' + ($g.BTop * [Math]::Max(0, $Width - 5 - $titleFit.Length)) + $g.TRq) -ForegroundColor $BorderColor
}

function Write-TuiPanelBottom {
    [CmdletBinding()]
    param(
        [int]$Width = 0,
        [ConsoleColor]$BorderColor = [ConsoleColor]::Cyan
    )

    $g = Get-TuiGlyphs
    if ($Width -le 0) { $Width = (Get-ConsoleDimensions).Width }
    Write-Host ($g.BLq + ($g.BBottom * [Math]::Max(0, $Width - 2)) + $g.BRq) -ForegroundColor $BorderColor
}

function Write-TuiPanelEmptyRow {
    [CmdletBinding()]
    param(
        [int]$Width = 0,
        [ConsoleColor]$BorderColor = [ConsoleColor]::Cyan
    )

    $g = Get-TuiGlyphs
    if ($Width -le 0) { $Width = (Get-ConsoleDimensions).Width }
    $inner = [Math]::Max(0, $Width - 2)
    Write-Host $g.BLeft -NoNewline -ForegroundColor $BorderColor
    Write-Host (' ' * $inner) -NoNewline
    Write-Host $g.BRight -ForegroundColor $BorderColor
}

function Write-TuiPanelTextRow {
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Text = '',
        [ConsoleColor]$ForegroundColor = [ConsoleColor]::Gray,
        [ConsoleColor]$BackgroundColor = [ConsoleColor]::Black,
        [ConsoleColor]$BorderColor = [ConsoleColor]::Cyan,
        [int]$Width = 0
    )

    $g = Get-TuiGlyphs
    if ($Width -le 0) { $Width = (Get-ConsoleDimensions).Width }
    $inner = [Math]::Max(1, $Width - 2)
    $fit = Format-TruncatedText -Text $Text -MaxLength ([Math]::Max(0, $inner - 2))
    $line = ' ' + $fit
    if ($line.Length -lt $inner) { $line = $line + (' ' * ($inner - $line.Length)) }

    Write-Host $g.BLeft -NoNewline -ForegroundColor $BorderColor -BackgroundColor $BackgroundColor
    Write-Host $line -NoNewline -ForegroundColor $ForegroundColor -BackgroundColor $BackgroundColor
    Write-Host $g.BRight -ForegroundColor $BorderColor -BackgroundColor $BackgroundColor
}

function Write-TuiHeader {
    [CmdletBinding()]
    param(
        [string]$ViewTitle = 'Dashboard',
        [psobject]$Capabilities,
        [string]$AppTitle = ''
    )

    Clear-Host
    $g = Get-TuiGlyphs
    $dim = Get-ConsoleDimensions
    $w = $dim.Width
    $borderColor = [ConsoleColor]::Cyan

    # Title bar (Portable Utility Manager style): app + view left, env right.
    # Sky cyan border/title from the HELIX gradient (#38BDF8 -> #818CF8 -> #F43F5E).
    $appTitle = $AppTitle
    if (-not $appTitle) {
        $appTitle = 'WINDOWS MKLINK TUI'
        try {
            $repoDir = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
            $versionFile = Join-Path $repoDir 'VERSION'
            if (Test-Path -LiteralPath $versionFile) {
                $versionText = (Get-Content -LiteralPath $versionFile -Raw).Trim()
                if ($versionText) { $appTitle = "WINDOWS MKLINK TUI v$versionText" }
            }
        } catch { }
    }
    $psBadge = "PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)"
    $privText = if ($Capabilities) { $Capabilities.PrivilegeLabel } else { 'STANDARD' }
    $privColor = if ($Capabilities -and $Capabilities.IsAdministrator) {
        [ConsoleColor]::Gray
    } elseif ($Capabilities -and $Capabilities.DeveloperModeEnabled) {
        [ConsoleColor]::Cyan
    } else {
        [ConsoleColor]::Yellow
    }
    $rightPlain = "$psBadge | $privText"
    $inner = [Math]::Max(1, $w - 2)
    $viewMax = [Math]::Max(0, $inner - 2 - $appTitle.Length - 3 - $rightPlain.Length - 1)
    $viewFit = Format-TruncatedText -Text $ViewTitle -MaxLength $viewMax
    $leftLen = 1 + $appTitle.Length + 3 + $viewFit.Length
    $padLen = [Math]::Max(1, $inner - $leftLen - $rightPlain.Length - 1)

    Write-Host ($g.TLq + ($g.BTop * [Math]::Max(0, $w - 2)) + $g.TRq) -ForegroundColor $borderColor
    Write-Host $g.BLeft -NoNewline -ForegroundColor $borderColor
    Write-Host (' ' + $appTitle) -NoNewline -ForegroundColor Cyan
    Write-Host ' | ' -NoNewline -ForegroundColor DarkGray
    Write-Host $viewFit -NoNewline -ForegroundColor White
    Write-Host (' ' * $padLen) -NoNewline
    Write-Host $psBadge -NoNewline -ForegroundColor Gray
    Write-Host ' | ' -NoNewline -ForegroundColor DarkGray
    Write-Host ($privText + ' ') -NoNewline -ForegroundColor $privColor
    Write-Host $g.BRight -ForegroundColor $borderColor
    Write-Host ($g.BLq + ($g.BBottom * [Math]::Max(0, $w - 2)) + $g.BRq) -ForegroundColor $borderColor
}

function Write-TuiFooter {
    [CmdletBinding()]
    param([string]$HintText)

    $g = Get-TuiGlyphs
    $dim = Get-ConsoleDimensions
    $w = $dim.Width
    $inner = [Math]::Max(1, $w - 2)
    $gray = [ConsoleColor]::Gray

    Write-TuiPanelTop -Width $w -BorderColor $gray

    # Segmented hints: [Key] in sky cyan, labels gray, dot separators dim.
    $segments = @($HintText -split ' {2,}' | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() })
    $plain = ($segments -join " $($g.Dot) ")
    if ($plain.Length -gt $inner - 2) {
        Write-TuiPanelTextRow -Text $plain -ForegroundColor Cyan -BorderColor $gray -Width $w
    } else {
        Write-Host $g.BLeft -NoNewline -ForegroundColor $gray
        Write-Host ' ' -NoNewline
        $written = 1
        for ($s = 0; $s -lt $segments.Count; $s++) {
            if ($s -gt 0) {
                Write-Host " $($g.Dot) " -NoNewline -ForegroundColor DarkGray
                $written += 3
            }
            $seg = $segments[$s]
            if ($seg -match '^\[([^\]]+)\]\s*(.*)$') {
                $keyText = $Matches[1]
                $labelText = $Matches[2]
                Write-Host "[$keyText]" -NoNewline -ForegroundColor Cyan
                $written += $keyText.Length + 2
                if ($labelText) {
                    Write-Host " $labelText" -NoNewline -ForegroundColor Gray
                    $written += 1 + $labelText.Length
                }
            } else {
                Write-Host $seg -NoNewline -ForegroundColor Gray
                $written += $seg.Length
            }
        }
        $padLen = [Math]::Max(1, $inner - $written)
        Write-Host (' ' * $padLen) -NoNewline
        Write-Host $g.BRight -ForegroundColor $gray
    }
    Write-TuiPanelBottom -Width $w -BorderColor $gray
}

Export-ModuleMember -Function @(
    'Get-TuiGlyphs',
    'Get-ConsoleDimensions',
    'Format-TruncatedText',
    'Get-LinkBadgeColor',
    'Get-LinkShortTag',
    'Write-TuiPanelTop',
    'Write-TuiPanelBottom',
    'Write-TuiPanelEmptyRow',
    'Write-TuiPanelTextRow',
    'Write-TuiHeader',
    'Write-TuiFooter'
)
