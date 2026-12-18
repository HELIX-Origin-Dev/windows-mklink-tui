Set-StrictMode -Version Latest

# Controls.psm1 — input/dialog controls on the shared three-pane frame
# (Frame.psm1). Interaction contracts and return shapes are preserved from
# the pre-three-pane version; rendering goes through Draw-ThreePane.

function Read-TuiKey {
    [CmdletBinding()]
    param()
    return [Console]::ReadKey($true)
}

function Get-TuiRightText {
    param([psobject]$Capabilities)
    $psBadge = "PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)"
    $privText = if ($Capabilities -and $Capabilities.IsAdministrator) { $Capabilities.PrivilegeLabel } elseif ((Get-Command Test-ElevatedBrokerActive -ErrorAction SilentlyContinue) -and (Test-ElevatedBrokerActive)) { 'WORKER' } elseif ($Capabilities) { $Capabilities.PrivilegeLabel } else { 'STANDARD' }
    return "$psBadge | $privText"
}

function Read-TuiConfirmation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Prompt,
        [string]$Detail = ''
    )

    $detailLines = @($Prompt)
    if ($Detail) { $detailLines += $Detail }
    $detailLines += @('', '[Y] Yes', '[N] No')
    $null = Draw-ThreePane -Key 'confirm' -Title 'Please Confirm' -LeftTitle 'CONFIRM' `
        -LeftLines @('Confirmation required') -DetailLines $detailLines `
        -BottomLeft '[Y] Yes  [N] No  [Esc] No' -BottomRight 'Confirm'
    while ($true) {
        $k = Read-TuiKey
        if ($k.Key -eq [ConsoleKey]::Y) { return $true }
        if ($k.Key -eq [ConsoleKey]::N -or $k.Key -eq [ConsoleKey]::Escape) { return $false }
    }
}

function Read-TuiTextInput {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Prompt,
        [string]$DefaultValue = ''
    )

    $buffer = ''
    while ($true) {
        $detailLines = @($Prompt)
        if ($DefaultValue) { $detailLines += "[$DefaultValue]" }
        $detailLines += @('', "> $buffer")
        $null = Draw-ThreePane -Key 'textinput' -Title 'Enter Value' -LeftTitle 'INPUT' `
            -LeftLines @($Prompt) -DetailLines $detailLines `
            -BottomLeft '[Enter] Confirm  [Esc] Use default' -BottomRight 'Input'
        $k = Read-TuiKey
        if ($k.Key -eq [ConsoleKey]::Enter) {
            $line = $buffer.Trim().Trim('"')
            if ([string]::IsNullOrWhiteSpace($line)) { return $DefaultValue }
            return $line
        }
        if ($k.Key -eq [ConsoleKey]::Escape) { return $DefaultValue }
        if ($k.Key -eq [ConsoleKey]::Backspace) {
            if ($buffer.Length -gt 0) { $buffer = $buffer.Substring(0, $buffer.Length - 1) }
        } elseif ($k.KeyChar -and -not [char]::IsControl($k.KeyChar)) {
            $buffer += $k.KeyChar
        }
    }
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
        Reset-TuiFrame
        if ($res -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dlg.SelectedPath
        }
        return $null
    } catch {
        Reset-TuiFrame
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
        Reset-TuiFrame
        if ($res -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dlg.FileName
        }
        return $null
    } catch {
        Reset-TuiFrame
        return $null
    }
}

function Invoke-TuiMultiSelectList {
    <#
    .SYNOPSIS
      Compact scrollable multi-select table with live / search filter, Space/A/N toggles, and custom hotkeys.
      Three-pane rendering: items left, details/status right, console tail below.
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
        $size = Get-TuiSize
        $geo0 = Get-TuiGeometry -TermWidth $size.Width -TermHeight $size.Height
        $pageSize = [Math]::Max(1, $geo0.PaneHeight - 2)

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
        $end = [Math]::Min($filteredIdx.Count, $scroll + $pageSize)

        $filterDisplay = if ($inSearch) { "/ $filterText" } elseif ($filterText) { "Filter: '$filterText'" } else { 'Filter: (press /)' }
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

        $detailLines += ''
        $detailLines += "Selected: $($selectedSet.Count)"
        $detailLines += "Visible: $($filteredIdx.Count)/$($Items.Count)"
        $detailLines += "Filter: $filterVal"
        $detailLines += ''
        $detailLines += 'COMPACT PROGRESS:'
        $detailLines += 'Selected items'
        $detailLines += @(Format-ProgressLines -Percent $percent -Activity '' -ElapsedSec 0 -Width ([Math]::Max(10, $geo0.DetailWidth - 4)))

        $leftLines = @()
        for ($v = $scroll; $v -lt $end; $v++) {
            $origIdx = $filteredIdx[$v]
            $item = $Items[$origIdx]
            $row = & $FormatRow $item
            $isCur = ($v -eq $cursor)
            $isSel = $selectedSet.Contains($origIdx)
            $ptr = if ($isCur) { [string]$g.Ptr } else { ' ' }
            $box = if ($isSel) { "[$($g.Chk)]" } else { "[$($g.Unch)]" }
            $badgeStr = ([string]$row.Badge).PadRight(10)
            $prefix = " $ptr $box $badgeStr "
            $avail = [Math]::Max(8, $geo0.ListWidth - 4 - $prefix.Length)
            $label = Format-TruncatedText -Text ([string]$row.Label) -MaxLength $avail -FromLeft:([bool]$row.TruncateLeft)
            $leftLines += ($prefix + $label)
        }
        if ($leftLines.Count -eq 0) { $leftLines += '  (no items)' }
        if ($inSearch) { $leftLines += "/ $filterText" }

        $hints = "[Up/Dn] Move  [Left/Right] Page  [Space] Toggle  [A/N] All/None  [/] Filter  [Enter] $PrimaryActionLabel"
        if ($ExtraHints) { $hints += "  $ExtraHints" }
        $hints += '  [Esc] Back'
        $null = Draw-ThreePane -Key "list|$ViewTitle" -Title $ViewTitle -RightText (Get-TuiRightText -Capabilities $Capabilities) `
            -LeftTitle (Format-TruncatedText -Text $ViewTitle -MaxLength ([Math]::Max(4, $geo0.ListWidth - 6))) `
            -LeftLines $leftLines -DetailLines $detailLines -BottomLeft $hints -BottomRight $ViewTitle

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
    'Invoke-TuiMultiSelectList',
    'Get-TuiRightText'
)
