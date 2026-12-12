Set-StrictMode -Version Latest

function Read-TuiKey {
    [CmdletBinding()]
    param()
    return [Console]::ReadKey($true)
}

function Read-TuiConfirmation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Prompt,
        [string]$Detail = ''
    )

    Write-Host ''
    if ($Detail) {
        Write-Host "  $Detail" -ForegroundColor DarkGray
    }
    Write-Host "  $Prompt [Y/N]: " -NoNewline -ForegroundColor Yellow
    while ($true) {
        $k = Read-TuiKey
        if ($k.Key -eq [ConsoleKey]::Y) {
            Write-Host 'Y' -ForegroundColor Green
            return $true
        }
        if ($k.Key -eq [ConsoleKey]::N -or $k.Key -eq [ConsoleKey]::Escape) {
            Write-Host 'N' -ForegroundColor Red
            return $false
        }
    }
}

function Read-TuiTextInput {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Prompt,
        [string]$DefaultValue = ''
    )

    Write-Host ''
    if ($DefaultValue) {
        Write-Host "  $Prompt [$DefaultValue]: " -NoNewline -ForegroundColor Cyan
    } else {
        Write-Host "  $Prompt`: " -NoNewline -ForegroundColor Cyan
    }
    $val = Read-Host
    if ([string]::IsNullOrWhiteSpace($val)) {
        return $DefaultValue
    }
    return $val.Trim().Trim('"')
}

function Show-FolderPickerDialog {
    [CmdletBinding()]
    param(
        [string]$Description = 'Select folder',
        [string]$InitialPath = ''
    )

    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = $Description
        $dlg.ShowNewFolderButton = $true
        if ($InitialPath -and (Test-Path -LiteralPath $InitialPath -PathType Container)) {
            $dlg.SelectedPath = $InitialPath
        }
        $res = $dlg.ShowDialog()
        if ($res -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dlg.SelectedPath
        }
        return $null
    } catch {
        return $null
    }
}

function Show-FilePickerDialog {
    [CmdletBinding()]
    param(
        [string]$Title = 'Select file',
        [string]$InitialDirectory = ''
    )

    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = $Title
        $dlg.Filter = 'All files (*.*)|*.*'
        $dlg.DereferenceLinks = $false
        if ($InitialDirectory -and (Test-Path -LiteralPath $InitialDirectory -PathType Container)) {
            $dlg.InitialDirectory = $InitialDirectory
        }
        $res = $dlg.ShowDialog()
        if ($res -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dlg.FileName
        }
        return $null
    } catch {
        return $null
    }
}

function Invoke-TuiMultiSelectList {
    <#
    .SYNOPSIS
      Compact scrollable multi-select table with live / search filter, Space/A/N toggles, and custom hotkeys.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ViewTitle,
        [psobject]$Capabilities,
        [AllowEmptyCollection()]
        [psobject[]]$Items = @(),
        [Parameter(Mandatory = $true)]
        [scriptblock]$FormatRow,
        [scriptblock]$FormatDetail,
        [string]$PrimaryActionLabel = 'Apply Selected',
        [string]$ExtraHints = '',
        [char[]]$CustomKeys = @()
    )

    $g = Get-TuiGlyphs
    $selectedSet = New-Object 'System.Collections.Generic.HashSet[int]'
    $cursor = 0
    $scroll = 0
    $filterText = ''
    $inSearch = $false

    while ($true) {
        $dim = Get-ConsoleDimensions
        $pageSize = [Math]::Max(6, $dim.Height - 13)

        $filteredIdx = New-Object System.Collections.Generic.List[int]
        for ($i = 0; $i -lt $Items.Count; $i++) {
            $row = & $FormatRow $Items[$i]
            if ([string]::IsNullOrWhiteSpace($filterText) -or ($row.SearchText -and $row.SearchText.IndexOf($filterText, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)) {
                $filteredIdx.Add($i)
            }
        }

        if ($filteredIdx.Count -eq 0) {
            $cursor = 0
            $scroll = 0
        } else {
            if ($cursor -ge $filteredIdx.Count) { $cursor = $filteredIdx.Count - 1 }
            if ($cursor -lt 0) { $cursor = 0 }
            if ($cursor -lt $scroll) { $scroll = $cursor }
            if ($cursor -ge ($scroll + $pageSize)) { $scroll = $cursor - $pageSize + 1 }
        }

        Write-TuiHeader -ViewTitle $ViewTitle -Capabilities $Capabilities

        # Two-pane layout: list panel (left, sky border) + details/status
        # panel (right, gray border) with compact selection progress.
        $leftW = [Math]::Max(32, [Math]::Min(56, [Math]::Floor($dim.Width * 0.44)))
        $rightW = [Math]::Max(24, $dim.Width - $leftW - 1)
        $leftInner = [Math]::Max(1, $leftW - 2)
        $rightInner = [Math]::Max(1, $rightW - 2)
        $leftBorder = [ConsoleColor]::Cyan
        $rightBorder = [ConsoleColor]::Gray
        $highlightBg = [ConsoleColor]::DarkBlue
        $end = [Math]::Min($filteredIdx.Count, $scroll + $pageSize)

        $filterDisplay = if ($inSearch) { "/ $filterText" + '_' } elseif ($filterText) { "Filter: '$filterText'" } else { 'Filter: (press /)' }
        $detailLines = @()
        if ($filteredIdx.Count -gt 0 -and $FormatDetail) {
            $detailText = & $FormatDetail $Items[$filteredIdx[$cursor]]
            $detailLines = @($detailText -split '\|' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        }
        if ($detailLines.Count -eq 0) { $detailLines = @('No item highlighted.') }
        $percent = 0
        if ($filteredIdx.Count -gt 0) { $percent = [int][Math]::Round(100 * $selectedSet.Count / $filteredIdx.Count) }
        $filterVal = if ($filterText) { $filterText } else { '(none)' }
        if ($inSearch) { $filterVal = "$filterText (typing)" }

        $rightLines = @()
        foreach ($seg in $detailLines) { $rightLines += @{ Kind = 'text'; Text = $seg; Fg = 'Gray' } }
        $rightLines += @{ Kind = 'sep' }
        $rightLines += @{ Kind = 'kv'; Label = 'Selected'; Value = [string]$selectedSet.Count }
        $rightLines += @{ Kind = 'kv'; Label = 'Visible'; Value = "$($filteredIdx.Count)/$($Items.Count)" }
        $rightLines += @{ Kind = 'kv'; Label = 'Filter'; Value = $filterVal }
        $rightLines += @{ Kind = 'sep' }
        $rightLines += @{ Kind = 'text'; Text = 'COMPACT PROGRESS:'; Fg = 'White' }
        $rightLines += @{ Kind = 'text'; Text = 'Selected items'; Fg = 'Gray' }
        $rightLines += @{ Kind = 'progress'; Percent = $percent }

        $totalLines = [Math]::Max($pageSize + 2, $rightLines.Count + 2)
        $leftTitle = Format-TruncatedText -Text $ViewTitle -MaxLength ([Math]::Max(0, $leftW - 6))
        $kvLabelW = 10

        for ($i = 0; $i -lt $totalLines; $i++) {
            # Left pane segment
            if ($i -eq 0) {
                Write-Host ($g.TLq + $g.BTop + ' ') -NoNewline -ForegroundColor $leftBorder
                Write-Host $leftTitle -NoNewline -ForegroundColor Cyan
                Write-Host (' ' + ($g.BTop * [Math]::Max(0, $leftW - 5 - $leftTitle.Length)) + $g.TRq) -NoNewline -ForegroundColor $leftBorder
            } elseif ($i -eq $totalLines - 1) {
                Write-Host ($g.BLq + ($g.BBottom * [Math]::Max(0, $leftW - 2)) + $g.BRq) -NoNewline -ForegroundColor $leftBorder
            } elseif ($i -le $pageSize -and ($scroll + $i - 1) -lt $end) {
                $v = $scroll + $i - 1
                $origIdx = $filteredIdx[$v]
                $item = $Items[$origIdx]
                $row = & $FormatRow $item
                $isCur = ($v -eq $cursor)
                $isSel = $selectedSet.Contains($origIdx)

                $ptr = if ($isCur) { $g.Ptr } else { ' ' }
                $box = if ($isSel) { "[$($g.Chk)]" } else { "[$($g.Unch)]" }
                $badgeStr = ($row.Badge).PadRight(10)
                $prefixLen = 8 + $badgeStr.Length
                $avail = [Math]::Max(8, $leftInner - $prefixLen)
                $label = Format-TruncatedText -Text $row.Label -MaxLength $avail -FromLeft:([bool]$row.TruncateLeft)
                $trailLen = [Math]::Max(0, $leftInner - $prefixLen - $label.Length)
                $trail = ' ' * $trailLen
                $boxColor = if ($isSel) { 'Green' } elseif ($isCur) { 'White' } else { 'Gray' }

                Write-Host $g.BLeft -NoNewline -ForegroundColor $leftBorder
                if ($isCur) {
                    Write-Host " $ptr $box " -NoNewline -ForegroundColor $boxColor -BackgroundColor $highlightBg
                    Write-Host "$badgeStr " -NoNewline -ForegroundColor $row.BadgeColor -BackgroundColor $highlightBg
                    Write-Host ($label + $trail) -NoNewline -ForegroundColor White -BackgroundColor $highlightBg
                } else {
                    Write-Host " $ptr $box " -NoNewline -ForegroundColor $boxColor
                    Write-Host "$badgeStr " -NoNewline -ForegroundColor $row.BadgeColor
                    Write-Host ($label + $trail) -NoNewline -ForegroundColor White
                }
                Write-Host $g.BRight -NoNewline -ForegroundColor $leftBorder
            } else {
                Write-Host $g.BLeft -NoNewline -ForegroundColor $leftBorder
                Write-Host (' ' * $leftInner) -NoNewline
                Write-Host $g.BRight -NoNewline -ForegroundColor $leftBorder
            }

            Write-Host ' ' -NoNewline

            # Right pane segment
            if ($i -eq 0) {
                $rTitle = 'DETAILS & STATUS'
                Write-Host ($g.TLq + $g.BTop + ' ') -NoNewline -ForegroundColor $rightBorder
                Write-Host $rTitle -NoNewline -ForegroundColor White
                Write-Host (' ' + ($g.BTop * [Math]::Max(0, $rightW - 5 - $rTitle.Length)) + $g.TRq) -ForegroundColor $rightBorder
            } elseif ($i -eq $totalLines - 1) {
                Write-Host ($g.BLq + ($g.BBottom * [Math]::Max(0, $rightW - 2)) + $g.BRq) -ForegroundColor $rightBorder
            } else {
                $rl = $null
                if (($i - 1) -lt $rightLines.Count) { $rl = $rightLines[$i - 1] }

                Write-Host $g.BLeft -NoNewline -ForegroundColor $rightBorder
                if ($null -eq $rl) {
                    Write-Host (' ' * $rightInner) -NoNewline
                } elseif ($rl.Kind -eq 'sep') {
                    Write-Host (' ' + ($g.BTop * [Math]::Max(0, $rightInner - 2)) + ' ') -NoNewline -ForegroundColor DarkGray
                } elseif ($rl.Kind -eq 'kv') {
                    $valFit = Format-TruncatedText -Text ([string]$rl.Value) -MaxLength ([Math]::Max(0, $rightInner - 2 - $kvLabelW - 3))
                    $labelSeg = ' ' + ([string]$rl.Label).PadRight($kvLabelW) + ' : '
                    Write-Host $labelSeg -NoNewline -ForegroundColor Gray
                    Write-Host $valFit -NoNewline -ForegroundColor White
                    $usedLen = $labelSeg.Length + $valFit.Length
                    if ($usedLen -lt $rightInner) { Write-Host (' ' * ($rightInner - $usedLen)) -NoNewline }
                } elseif ($rl.Kind -eq 'progress') {
                    $pct = [int]$rl.Percent
                    $pctText = ("$pct%").PadLeft(4)
                    $barW = [Math]::Max(4, $rightInner - 9)
                    $filled = [int][Math]::Round($barW * $pct / 100)
                    Write-Host ' [' -NoNewline -ForegroundColor Gray
                    if ($filled -gt 0) { Write-Host ($g.BarFull * $filled) -NoNewline -ForegroundColor White }
                    if ($filled -lt $barW) { Write-Host ($g.BarEmpty * ($barW - $filled)) -NoNewline -ForegroundColor DarkGray }
                    Write-Host ('] ' + $pctText) -NoNewline -ForegroundColor Green
                    $usedLen = 2 + $barW + 2 + $pctText.Length
                    $padLen = [Math]::Max(1, $rightInner - $usedLen)
                    Write-Host (' ' * $padLen) -NoNewline
                } else {
                    $fit = Format-TruncatedText -Text ([string]$rl.Text) -MaxLength ([Math]::Max(0, $rightInner - 2))
                    $line = ' ' + $fit
                    if ($line.Length -lt $rightInner) { $line = $line + (' ' * ($rightInner - $line.Length)) }
                    Write-Host $line -NoNewline -ForegroundColor $rl.Fg
                }
                Write-Host $g.BRight -ForegroundColor $rightBorder
            }
        }

        $hints = "[Up/Dn] Move  [Left/Right] Page  [Space] Toggle  [A/N] All/None  [/] Filter  [Enter] $PrimaryActionLabel"
        if ($ExtraHints) { $hints += "  $ExtraHints" }
        $hints += '  [Esc] Back'
        Write-TuiFooter -HintText $hints

        $k = Read-TuiKey

        if ($inSearch) {
            if ($k.Key -eq [ConsoleKey]::Enter) {
                $inSearch = $false
            } elseif ($k.Key -eq [ConsoleKey]::Escape) {
                $filterText = ''
                $inSearch = $false
            } elseif ($k.Key -eq [ConsoleKey]::Backspace) {
                if ($filterText.Length -gt 0) {
                    $filterText = $filterText.Substring(0, $filterText.Length - 1)
                }
            } elseif ($k.KeyChar -ge ' ' -and [int]$k.KeyChar -le 126) {
                $filterText += $k.KeyChar
            }
            continue
        }

        switch ($k.Key) {
            ([ConsoleKey]::UpArrow)   { if ($cursor -gt 0) { $cursor-- } }
            ([ConsoleKey]::DownArrow) { if ($cursor -lt ($filteredIdx.Count - 1)) { $cursor++ } }
            ([ConsoleKey]::PageUp)     { $cursor = [Math]::Max(0, $cursor - $pageSize) }
            ([ConsoleKey]::PageDown)   { $cursor = [Math]::Min([Math]::Max(0, $filteredIdx.Count - 1), $cursor + $pageSize) }
            ([ConsoleKey]::LeftArrow)  { $cursor = [Math]::Max(0, $cursor - $pageSize) }
            ([ConsoleKey]::RightArrow) { $cursor = [Math]::Min([Math]::Max(0, $filteredIdx.Count - 1), $cursor + $pageSize) }
            ([ConsoleKey]::Home)      { $cursor = 0 }
            ([ConsoleKey]::End)       { $cursor = [Math]::Max(0, $filteredIdx.Count - 1) }
            ([ConsoleKey]::Spacebar)  {
                if ($filteredIdx.Count -gt 0) {
                    $origIdx = $filteredIdx[$cursor]
                    if ($selectedSet.Contains($origIdx)) {
                        $null = $selectedSet.Remove($origIdx)
                    } else {
                        $null = $selectedSet.Add($origIdx)
                    }
                }
            }
            ([ConsoleKey]::A) {
                foreach ($idx in $filteredIdx) { $null = $selectedSet.Add($idx) }
            }
            ([ConsoleKey]::N) {
                $selectedSet.Clear()
            }
            ([ConsoleKey]::Enter) {
                $selItems = New-Object System.Collections.Generic.List[psobject]
                foreach ($idx in $selectedSet) { $selItems.Add($Items[$idx]) }
                $curObj = if ($filteredIdx.Count -gt 0) { $Items[$filteredIdx[$cursor]] } else { $null }
                return [pscustomobject]@{ Action = 'Confirm'; Selected = $selItems.ToArray(); Current = $curObj; Key = '' }
            }
            ([ConsoleKey]::Escape) {
                if ($filterText) {
                    $filterText = ''
                } else {
                    return [pscustomobject]@{ Action = 'Back'; Selected = @(); Current = $null; Key = '' }
                }
            }
            ([ConsoleKey]::Q) {
                return [pscustomobject]@{ Action = 'Back'; Selected = @(); Current = $null; Key = '' }
            }
            default {
                if ($k.KeyChar -eq '/') {
                    $inSearch = $true
                } elseif ($CustomKeys.Count -gt 0) {
                    $chUpper = [char]::ToUpperInvariant($k.KeyChar)
                    if ($CustomKeys -contains $chUpper) {
                        $selItems = New-Object System.Collections.Generic.List[psobject]
                        foreach ($idx in $selectedSet) { $selItems.Add($Items[$idx]) }
                        $curObj = if ($filteredIdx.Count -gt 0) { $Items[$filteredIdx[$cursor]] } else { $null }
                        return [pscustomobject]@{ Action = 'CustomKey'; Key = [string]$chUpper; Selected = $selItems.ToArray(); Current = $curObj }
                    }
                }
            }
        }
    }
}

Export-ModuleMember -Function @(
    'Read-TuiKey',
    'Read-TuiConfirmation',
    'Read-TuiTextInput',
    'Show-FolderPickerDialog',
    'Show-FilePickerDialog',
    'Invoke-TuiMultiSelectList'
)
