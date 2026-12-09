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

        # Summary + Filter bar
        $filterDisplay = if ($inSearch) { "/ $filterText" + '_' } elseif ($filterText) { "Filter: '$filterText'" } else { 'Filter: (press /)' }
        Write-Host ("  Items: $($filteredIdx.Count)/$($Items.Count)  |  Selected: $($selectedSet.Count)  |  $filterDisplay") -ForegroundColor DarkGray
        Write-Host (' ' + ($g.H * ($dim.Width - 2))) -ForegroundColor DarkGray

        if ($filteredIdx.Count -eq 0) {
            Write-Host ''
            Write-Host '  (No items match the current view or filter.)' -ForegroundColor DarkGray
            for ($p = 2; $p -lt $pageSize; $p++) { Write-Host '' }
        } else {
            $end = [Math]::Min($filteredIdx.Count, $scroll + $pageSize)
            for ($v = $scroll; $v -lt $end; $v++) {
                $origIdx = $filteredIdx[$v]
                $item = $Items[$origIdx]
                $row = & $FormatRow $item
                $isCur = ($v -eq $cursor)
                $isSel = $selectedSet.Contains($origIdx)

                $ptr = if ($isCur) { $g.Ptr } else { ' ' }
                $box = if ($isSel) { "[$($g.Chk)]" } else { "[$($g.Unch)]" }
                $badgeStr = ($row.Badge).PadRight(10)
                $avail = [Math]::Max(16, $dim.Width - 21)
                $label = Format-TruncatedText -Text $row.Label -MaxLength $avail -FromLeft:([bool]$row.TruncateLeft)

                Write-Host " $ptr $box " -NoNewline -ForegroundColor $(if ($isCur) { 'Cyan' } elseif ($isSel) { 'Green' } else { 'Gray' })
                Write-Host $badgeStr -NoNewline -ForegroundColor $row.BadgeColor
                Write-Host ' ' -NoNewline
                if ($isCur) {
                    Write-Host $label -ForegroundColor White -BackgroundColor DarkBlue
                } else {
                    Write-Host $label -ForegroundColor White
                }
            }
            for ($p = ($end - $scroll); $p -lt $pageSize; $p++) { Write-Host '' }
        }

        # Detail bar for highlighted item
        Write-Host (' ' + ($g.H * ($dim.Width - 2))) -ForegroundColor DarkGray
        if ($filteredIdx.Count -gt 0 -and $FormatDetail) {
            $curItem = $Items[$filteredIdx[$cursor]]
            $detail = & $FormatDetail $curItem
            Write-Host ('  ' + (Format-TruncatedText -Text $detail -MaxLength ($dim.Width - 4))) -ForegroundColor Gray
        } else {
            Write-Host ''
        }

        $hints = "[Up/Dn] Move  [Space] Toggle  [A/N] All/None  [/] Filter  [Enter] $PrimaryActionLabel"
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
            ([ConsoleKey]::PageUp)    { $cursor = [Math]::Max(0, $cursor - $pageSize) }
            ([ConsoleKey]::PageDown)  { $cursor = [Math]::Min([Math]::Max(0, $filteredIdx.Count - 1), $cursor + $pageSize) }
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
