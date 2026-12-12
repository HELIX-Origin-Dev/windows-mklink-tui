Set-StrictMode -Version Latest

function Show-PauseMessage {
    param(
        [string]$Message,
        [ConsoleColor]$Color = 'Green',
        [string]$Detail = ''
    )
    Write-Host ''
    Write-Host "  $Message" -ForegroundColor $Color
    if ($Detail) {
        Write-Host "  $Detail" -ForegroundColor DarkGray
    }
    Write-Host '  Press any key to continue...' -ForegroundColor DarkGray
    $null = Read-TuiKey
}

function Show-CreateLinkWizardView {
    [CmdletBinding()]
    param(
        [psobject]$Capabilities,
        [psobject]$Settings
    )

    $linkTypes = @(
        @{ Id = 'Junction';    Label = 'Directory Junction   (/J)'; Note = 'No Admin needed. Local NTFS directory target only.' },
        @{ Id = 'DirSymlink';  Label = 'Directory Symlink    (/D)'; Note = 'Supports relative & UNC targets. Requires Admin or Dev Mode.' },
        @{ Id = 'FileSymlink'; Label = 'File Symlink         (  )'; Note = 'Supports relative & UNC targets. Requires Admin or Dev Mode.' },
        @{ Id = 'Hardlink';    Label = 'File Hardlink        (/H)'; Note = 'No Admin needed. Same NTFS volume file target only.' }
    )

    $typeIdx = 0
    $linkPath = ''
    $targetPath = ''
    $forceReplace = $false

    while ($true) {
        $selectedType = $linkTypes[$typeIdx]
        $isDirType = ($selectedType.Id -in @('Junction', 'DirSymlink'))

        Write-TuiHeader -ViewTitle 'Create Link — Native mklink Wizard' -Capabilities $Capabilities
        Write-Host ''

        Write-Host '  [1] Link Type  : ' -NoNewline -ForegroundColor Cyan
        Write-Host $selectedType.Label -ForegroundColor White
        Write-Host "                   $($selectedType.Note)" -ForegroundColor DarkGray
        Write-Host ''

        Write-Host '  [2] Link Path  : ' -NoNewline -ForegroundColor Cyan
        Write-Host $(if ($linkPath) { $linkPath } else { '(not set — new link location to create)' }) -ForegroundColor $(if ($linkPath) { 'White' } else { 'DarkGray' })

        Write-Host '  [3] Target Path: ' -NoNewline -ForegroundColor Cyan
        Write-Host $(if ($targetPath) { $targetPath } else { '(not set — existing destination file or folder)' }) -ForegroundColor $(if ($targetPath) { 'White' } else { 'DarkGray' })

        Write-Host '  [4] Replace Existing Link: ' -NoNewline -ForegroundColor Cyan
        Write-Host $(if ($forceReplace) { 'YES (links only; never regular files/folders)' } else { 'NO' }) -ForegroundColor $(if ($forceReplace) { 'Yellow' } else { 'Gray' })
        Write-Host ''

        # Live Pre-flight Check & Native Command Preview
        $pre = $null
        if ($linkPath -and $targetPath) {
            $pre = Test-MklinkPreconditions `
                -LinkType $selectedType.Id `
                -LinkPath $linkPath `
                -TargetPath $targetPath `
                -Capabilities $Capabilities `
                -RequireExistingTarget:([bool]$Settings.RequireExistingTarget) `
                -AllowReplaceExistingLink:$forceReplace

            Write-Host '  Command Preview:' -ForegroundColor DarkCyan
            Write-Host "    $($pre.MklinkCommandPreview)" -ForegroundColor Yellow
            Write-Host ''

            if ($pre.CanCreate) {
                Write-Host '  Pre-flight: [READY] All Windows/NTFS preconditions satisfied.' -ForegroundColor Green
            } else {
                Write-Host '  Pre-flight: [BLOCKED]' -ForegroundColor Red
                foreach ($e in $pre.Errors) {
                    Write-Host "    - $e" -ForegroundColor Red
                }
            }
            foreach ($w in $pre.Warnings) {
                Write-Host "    ! $w" -ForegroundColor Yellow
            }
        } else {
            Write-Host '  Fill in Link Path [2] and Target Path [3] to run pre-flight checks.' -ForegroundColor DarkGray
        }

        Write-Host ''
        Write-TuiFooter -HintText '[1] Cycle Type  [2] Set Link  [3] Set Target  [B] Browse Target  [4] Toggle Replace  [C] Create  [Esc] Back'

        $k = Read-TuiKey
        if ($k.Key -eq [ConsoleKey]::Escape -or $k.Key -eq [ConsoleKey]::Q) { return }

        switch ($k.KeyChar) {
            '1' { $typeIdx = ($typeIdx + 1) % $linkTypes.Count }
            '2' {
                $val = Read-TuiTextInput -Prompt 'Enter new Link Path (e.g. C:\Links\MyLink)' -DefaultValue $linkPath
                if ($null -ne $val) { $linkPath = $val }
            }
            '3' {
                $val = Read-TuiTextInput -Prompt 'Enter Target Path (existing file or folder)' -DefaultValue $targetPath
                if ($null -ne $val) { $targetPath = $val }
            }
            '4' { $forceReplace = -not $forceReplace }
            'b' {
                $picked = if ($isDirType) {
                    Show-FolderPickerDialog -Description "Select target folder for $($selectedType.Id)" -InitialPath $targetPath
                } else {
                    Show-FilePickerDialog -Title "Select target file for $($selectedType.Id)"
                }
                if ($picked) { $targetPath = $picked }
            }
            'B' {
                $picked = if ($isDirType) {
                    Show-FolderPickerDialog -Description "Select target folder for $($selectedType.Id)" -InitialPath $targetPath
                } else {
                    Show-FilePickerDialog -Title "Select target file for $($selectedType.Id)"
                }
                if ($picked) { $targetPath = $picked }
            }
            'c' {
                if (-not $pre -or (-not $pre.CanCreate)) {
                    Show-PauseMessage -Message 'Cannot create link yet — resolve pre-flight errors first.' -Color Red
                    continue
                }
                if (Read-TuiConfirmation -Prompt "Run: $($pre.MklinkCommandPreview) ?") {
                    $res = New-MklinkEntry `
                        -LinkType $selectedType.Id `
                        -LinkPath $linkPath `
                        -TargetPath $targetPath `
                        -RequireExistingTarget:([bool]$Settings.RequireExistingTarget) `
                        -ForceReplace:$forceReplace
                    if ($res.Success) {
                        Show-PauseMessage -Message 'Link created successfully!' -Color Green -Detail $res.Output
                        $linkPath = ''
                    } else {
                        Show-PauseMessage -Message "mklink failed: $($res.Output)" -Color Red
                    }
                }
            }
            'C' {
                if (-not $pre -or (-not $pre.CanCreate)) {
                    Show-PauseMessage -Message 'Cannot create link yet — resolve pre-flight errors first.' -Color Red
                    continue
                }
                if (Read-TuiConfirmation -Prompt "Run: $($pre.MklinkCommandPreview) ?") {
                    $res = New-MklinkEntry `
                        -LinkType $selectedType.Id `
                        -LinkPath $linkPath `
                        -TargetPath $targetPath `
                        -RequireExistingTarget:([bool]$Settings.RequireExistingTarget) `
                        -ForceReplace:$forceReplace
                    if ($res.Success) {
                        Show-PauseMessage -Message 'Link created successfully!' -Color Green -Detail $res.Output
                        $linkPath = ''
                    } else {
                        Show-PauseMessage -Message "mklink failed: $($res.Output)" -Color Red
                    }
                }
            }
        }
    }
}

function Show-ScanAndManageLinksView {
    [CmdletBinding()]
    param(
        [psobject]$Capabilities,
        [psobject]$Settings,
        [psobject]$Dirs,
        [switch]$BrokenOnlyMode
    )

    $titleBase = if ($BrokenOnlyMode) { 'Broken Links Audit & Repair' } else { 'Scan & Manage Links' }
    Write-TuiHeader -ViewTitle $titleBase -Capabilities $Capabilities
    Write-Host ''
    Write-Host '  Choose folder to scan for Symlinks, Junctions, and Hardlinks:' -ForegroundColor White
    Write-Host '    [1] Open native Windows Folder Picker dialog' -ForegroundColor Cyan
    Write-Host '    [2] Type or paste a folder path manually' -ForegroundColor Cyan
    Write-Host ''
    Write-TuiFooter -HintText '[1] Browse Folder  [2] Type Path  [Esc] Back'

    $k = Read-TuiKey
    $scanRoot = $null
    if ($k.Key -eq [ConsoleKey]::Escape -or $k.Key -eq [ConsoleKey]::Q) { return }
    if ($k.KeyChar -eq '1') {
        $scanRoot = Show-FolderPickerDialog -Description 'Select root directory to scan for links'
    } elseif ($k.KeyChar -eq '2') {
        $scanRoot = Read-TuiTextInput -Prompt 'Enter folder path to scan'
    } else {
        return
    }

    if ([string]::IsNullOrWhiteSpace($scanRoot) -or (-not (Test-Path -LiteralPath $scanRoot -PathType Container))) {
        Show-PauseMessage -Message 'Scan cancelled or folder does not exist.' -Color Yellow
        return
    }

    $includeHardlinks = [bool]$Settings.IncludeHardlinksInScan
    if ($BrokenOnlyMode) { $includeHardlinks = $false }
    $g = Get-TuiGlyphs

    while ($true) {
        Write-TuiHeader -ViewTitle "$titleBase — Scanning..." -Capabilities $Capabilities
        Write-Host ''
        Write-Host "  Scanning $scanRoot (max depth $($Settings.ScanRecursiveMaxDepth), hardlinks=$includeHardlinks)..." -ForegroundColor Cyan

        $links = @(Find-MklinkEntries `
            -DirectoryPath $scanRoot `
            -MaxDepth ([int]$Settings.ScanRecursiveMaxDepth) `
            -IncludeHardlinks:$includeHardlinks `
            -IncludeHidden:([bool]$Settings.IncludeHiddenItems) `
            -BrokenOnly:$BrokenOnlyMode)

        $extraHints = if ($BrokenOnlyMode) {
            '[R] Retarget Highlighted  [E] Export Manifest'
        } else {
            "[R] Retarget  [H] Hardlinks:$(if ($includeHardlinks) {'ON'} else {'OFF'})  [E] Export"
        }
        $customKeys = if ($BrokenOnlyMode) { @([char]'R', [char]'E') } else { @([char]'R', [char]'H', [char]'E') }

        $res = Invoke-TuiMultiSelectList `
            -ViewTitle "$titleBase — $(Format-TruncatedText -Text $scanRoot -MaxLength 38 -FromLeft)" `
            -Capabilities $Capabilities `
            -Items $links `
            -PrimaryActionLabel 'Unlink Selected (Safe)' `
            -ExtraHints $extraHints `
            -CustomKeys $customKeys `
            -FormatRow {
                param($it)
                $badge = if ($it.Status -eq 'BROKEN') { '[BROKEN]' } else { "[$(Get-LinkShortTag -LinkType $it.LinkType)]" }
                $color = if ($it.Status -eq 'BROKEN') { [ConsoleColor]::Red } else { Get-LinkBadgeColor -Badge $it.LinkType }
                $dest = if ($it.LinkType -eq 'Hardlink') { "($($it.HardlinkCount) links)" } else { "$($g.Arr) $($it.RawTarget)" }
                return [pscustomobject]@{
                    Badge        = $badge
                    BadgeColor   = $color
                    Label        = "$($it.Path)  $dest"
                    TruncateLeft = $false
                    SearchText   = "$($it.Status) $($it.LinkType) $($it.Path) $($it.RawTarget) $($it.ResolvedTarget)"
                }
            } `
            -FormatDetail {
                param($it)
                if ($it.LinkType -eq 'Hardlink') {
                    return "Hardlink | LinkCount: $($it.HardlinkCount) | Path: $($it.Path)"
                }
                return "$($it.LinkType) [$($it.Status)] | Target: $($it.ResolvedTarget)"
            }

        if ($res.Action -eq 'Back') { return }

        if ($res.Action -eq 'CustomKey' -and $res.Key -eq 'H') {
            $includeHardlinks = -not $includeHardlinks
            continue
        }

        if ($res.Action -eq 'CustomKey' -and $res.Key -eq 'E') {
            if ($links.Count -eq 0) {
                Show-PauseMessage -Message 'No links discovered to export.' -Color Yellow
                continue
            }
            $exp = Export-MklinkManifest -Links $links -BackupDir $Dirs.BackupDir -RootFolder $scanRoot -Label 'scan'
            Show-PauseMessage -Message "Exported $($exp.Count) link(s) to manifest." -Color Green -Detail $exp.FilePath
            continue
        }

        if ($res.Action -eq 'CustomKey' -and $res.Key -eq 'R') {
            if (-not $res.Current) { continue }
            $cur = $res.Current
            if ($cur.LinkType -notin @('FileSymlink', 'DirSymlink', 'Junction')) {
                Show-PauseMessage -Message 'Only Symlinks and Junctions can be retargeted (not Hardlinks).' -Color Yellow
                continue
            }
            $newTarget = Read-TuiTextInput -Prompt "New target for $($cur.LinkType) '$($cur.Name)'" -DefaultValue $cur.RawTarget
            if ([string]::IsNullOrWhiteSpace($newTarget)) { continue }
            if ($Settings.AutoBackupBeforeChanges) {
                $null = Export-MklinkManifest -Links @($cur) -BackupDir $Dirs.BackupDir -RootFolder $scanRoot -Label 'pre-retarget'
            }
            $rep = Repair-MklinkTarget -LinkPath $cur.Path -NewTargetPath $newTarget -RequireExistingTarget:([bool]$Settings.RequireExistingTarget)
            Show-PauseMessage -Message $rep.Message -Color $(if ($rep.Success) { 'Green' } else { 'Red' })
            continue
        }

        if ($res.Action -eq 'Confirm') {
            if ($res.Selected.Count -eq 0) {
                Show-PauseMessage -Message 'No links selected. Use Space to select links to unlink safely.' -Color Yellow
                continue
            }
            if (Read-TuiConfirmation -Prompt "Safely unlink $($res.Selected.Count) selected link(s)?" -Detail 'Only the link entries are removed; target files and folder contents are NEVER deleted.') {
                if ($Settings.AutoBackupBeforeChanges) {
                    $null = Export-MklinkManifest -Links $res.Selected -BackupDir $Dirs.BackupDir -RootFolder $scanRoot -Label 'pre-unlink'
                }
                $okCount = 0
                $failCount = 0
                foreach ($sel in $res.Selected) {
                    $rem = Remove-MklinkEntrySafe -LinkPath $sel.Path
                    if ($rem.Success) { $okCount++ } else { $failCount++ }
                }
                Show-PauseMessage -Message "Unlinked $okCount link(s) safely (failed: $failCount). Target contents untouched." -Color $(if ($failCount -eq 0) { 'Green' } else { 'Yellow' })
            }
        }
    }
}

function Show-InspectPathView {
    [CmdletBinding()]
    param([psobject]$Capabilities)

    while ($true) {
        Write-TuiHeader -ViewTitle 'Inspect Single Path & Hardlink Siblings' -Capabilities $Capabilities
        Write-Host ''
        Write-Host '  Inspect any file, symlink, junction, or hardlink:' -ForegroundColor White
        Write-Host '    [1] Type or paste path' -ForegroundColor Cyan
        Write-Host '    [2] Browse folder' -ForegroundColor Cyan
        Write-Host '    [3] Browse file' -ForegroundColor Cyan
        Write-Host ''
        Write-TuiFooter -HintText '[1] Type Path  [2] Browse Folder  [3] Browse File  [Esc] Back'

        $k = Read-TuiKey
        if ($k.Key -eq [ConsoleKey]::Escape -or $k.Key -eq [ConsoleKey]::Q) { return }

        $target = $null
        switch ($k.KeyChar) {
            '1' { $target = Read-TuiTextInput -Prompt 'Path to inspect' }
            '2' { $target = Show-FolderPickerDialog -Description 'Select folder or junction to inspect' }
            '3' { $target = Show-FilePickerDialog -Title 'Select file or hardlink to inspect' }
            default { continue }
        }
        if ([string]::IsNullOrWhiteSpace($target)) { continue }

        $info = Get-LinkItemInfo -Path $target -IncludeSiblings
        $vol = Get-VolumeFileSystem -Path $target

        Write-TuiHeader -ViewTitle 'Path Inspection Details' -Capabilities $Capabilities
        Write-Host ''
        Write-Host "  Path           : $($info.Path)" -ForegroundColor White
        Write-Host "  Exists         : $($info.Exists)  |  Directory: $($info.IsDirectory)" -ForegroundColor Gray
        Write-Host "  Link Type      : " -NoNewline -ForegroundColor Gray
        Write-Host $info.LinkType -ForegroundColor (Get-LinkBadgeColor -Badge $info.LinkType)
        Write-Host "  Status         : " -NoNewline -ForegroundColor Gray
        Write-Host $info.Status -ForegroundColor (Get-LinkBadgeColor -Badge $info.Status)
        Write-Host "  Volume / FS    : $($vol.DriveLetter) ($($vol.FileSystem))" -ForegroundColor Gray

        if ($info.RawTarget) {
            Write-Host "  Raw Target     : $($info.RawTarget)" -ForegroundColor Cyan
            Write-Host "  Resolved Target: $($info.ResolvedTarget)" -ForegroundColor Cyan
            Write-Host "  Target Exists  : $($info.TargetExists)" -ForegroundColor $(if ($info.TargetExists) { 'Green' } else { 'Red' })
        }

        if ($info.HardlinkCount -gt 1) {
            Write-Host "  Hardlink Count : $($info.HardlinkCount)" -ForegroundColor Magenta
            if ($info.Siblings.Count -gt 0) {
                Write-Host '  Hardlink Siblings:' -ForegroundColor Magenta
                foreach ($sib in $info.Siblings) {
                    Write-Host "    - $sib" -ForegroundColor Gray
                }
            }
        }

        Show-PauseMessage -Message 'Inspection complete.' -Color Cyan
    }
}

function Show-ManifestsView {
    [CmdletBinding()]
    param(
        [psobject]$Capabilities,
        [psobject]$Dirs
    )

    while ($true) {
        $backups = @(Get-MklinkBackups -BackupDir $Dirs.BackupDir)
        $res = Invoke-TuiMultiSelectList `
            -ViewTitle 'Link Manifests — Backups & Restore' `
            -Capabilities $Capabilities `
            -Items $backups `
            -PrimaryActionLabel 'Restore Highlighted Manifest' `
            -FormatRow {
                param($it)
                return [pscustomobject]@{
                    Badge        = "[$($it.Count) lnk]"
                    BadgeColor   = [ConsoleColor]::Cyan
                    Label        = "$($it.FileName)  ($($it.Label))"
                    TruncateLeft = $false
                    SearchText   = "$($it.FileName) $($it.Label) $($it.RootFolder)"
                }
            } `
            -FormatDetail {
                param($it)
                return "Created: $($it.CreatedAt) | Root: $($it.RootFolder) | Links: $($it.Count)"
            }

        if ($res.Action -eq 'Back') { return }
        if ($res.Action -eq 'Confirm' -and $res.Current) {
            $m = $res.Current
            if (Read-TuiConfirmation -Prompt "Restore $($m.Count) link(s) from '$($m.FileName)'?" -Detail 'Existing paths will be skipped cleanly without overwriting.') {
                $out = Import-MklinkManifest -ManifestFile $m.FilePath
                $msg = "Restored: $($out.Created) | Skipped existing: $($out.Skipped) | Failed: $($out.Failed)"
                $detail = if ($out.Errors.Count -gt 0) { $out.Errors[0] } else { '' }
                Show-PauseMessage -Message $msg -Color $(if ($out.Failed -eq 0) { 'Green' } else { 'Yellow' }) -Detail $detail
            }
        }
    }
}

function Show-SettingsView {
    [CmdletBinding()]
    param(
        [psobject]$Capabilities,
        [psobject]$Settings,
        [psobject]$Dirs
    )

    while ($true) {
        Write-TuiHeader -ViewTitle 'Settings & Windows Symlink Capabilities' -Capabilities $Capabilities
        Write-Host ''
        Write-Host '  System Capabilities:' -ForegroundColor White
        Write-Host "    Administrator Token : $($Capabilities.IsAdministrator)" -ForegroundColor $(if ($Capabilities.IsAdministrator) { 'Green' } else { 'Yellow' })
        Write-Host "    Windows Dev Mode    : $($Capabilities.DeveloperModeEnabled)" -ForegroundColor $(if ($Capabilities.DeveloperModeEnabled) { 'Green' } else { 'Gray' })
        Write-Host "    Can Create Symlinks : $($Capabilities.CanCreateSymlink)  (Junctions & Hardlinks always allowed)" -ForegroundColor $(if ($Capabilities.CanCreateSymlink) { 'Green' } else { 'Yellow' })
        if (-not $Capabilities.CanCreateSymlink) {
            Write-Host '    Tip: Enable Settings -> System -> For developers -> Developer Mode for non-admin symlinks.' -ForegroundColor DarkGray
        }
        Write-Host ''
        Write-Host '  Preferences (saved to config/app.ini):' -ForegroundColor White
        Write-Host "    [1] Require Existing Target on Create : $($Settings.RequireExistingTarget)" -ForegroundColor Cyan
        Write-Host "    [2] Include Hardlinks in Folder Scans : $($Settings.IncludeHardlinksInScan)" -ForegroundColor Cyan
        Write-Host "    [3] Include Hidden Files/Folders      : $($Settings.IncludeHiddenItems)" -ForegroundColor Cyan
        Write-Host "    [4] Auto-Backup Before Unlink/Retarget: $($Settings.AutoBackupBeforeChanges)" -ForegroundColor Cyan
        Write-Host "    [5] Scan Recursive Max Depth          : $($Settings.ScanRecursiveMaxDepth)" -ForegroundColor Cyan
        Write-Host ''
        Write-Host "  Config: $(Join-Path (Get-MklinkConfigRoot) 'app.ini')" -ForegroundColor DarkGray
        Write-Host "  Backup: $($Dirs.BackupDir)" -ForegroundColor DarkGray
        Write-Host ''
        Write-TuiFooter -HintText '[1-5] Toggle / Edit Setting  [Esc] Back'

        $k = Read-TuiKey
        if ($k.Key -eq [ConsoleKey]::Escape -or $k.Key -eq [ConsoleKey]::Q) { return }

        $changed = $false
        switch ($k.KeyChar) {
            '1' { $Settings.RequireExistingTarget = -not $Settings.RequireExistingTarget; $changed = $true }
            '2' { $Settings.IncludeHardlinksInScan = -not $Settings.IncludeHardlinksInScan; $changed = $true }
            '3' { $Settings.IncludeHiddenItems = -not $Settings.IncludeHiddenItems; $changed = $true }
            '4' { $Settings.AutoBackupBeforeChanges = -not $Settings.AutoBackupBeforeChanges; $changed = $true }
            '5' {
                $val = Read-TuiTextInput -Prompt 'Max recursive scan depth (1-20)' -DefaultValue ([string]$Settings.ScanRecursiveMaxDepth)
                $parsed = 0
                if ([int]::TryParse($val, [ref]$parsed) -and $parsed -ge 1 -and $parsed -le 20) {
                    $Settings.ScanRecursiveMaxDepth = $parsed
                    $changed = $true
                }
            }
        }
        if ($changed) {
            Save-MklinkSettings -Settings $Settings
        }
    }
}

function Start-MklinkTuiLoop {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$EntryScriptPath
    )

    $g = Get-TuiGlyphs
    $settings = Get-MklinkSettings
    $dirs = Get-MklinkAppDirs

    $menuItems = @(
        @{ Key = '1'; Title = 'Create Link — Native mklink Wizard';       Desc = 'Create /D Dir Symlink, File Symlink, /J Junction, or /H Hardlink with validation' },
        @{ Key = '2'; Title = 'Scan & Manage Existing Links';             Desc = 'Recursively inspect links, retarget [R], export manifests, or safely unlink' },
        @{ Key = '3'; Title = 'Broken Links Audit & Repair';              Desc = 'Find dangling symlinks/junctions and repair or bulk-remove safely' },
        @{ Key = '4'; Title = 'Inspect Single Path & Hardlink Siblings';  Desc = 'Inspect link type, resolved target, NTFS volume, and hardlink count' },
        @{ Key = '5'; Title = 'Link Manifests — Backups & Restore';       Desc = 'Restore previously exported JSON link layouts cleanly' },
        @{ Key = '6'; Title = 'Settings & Windows Capabilities';          Desc = 'Configure scan defaults and check Admin / Developer Mode symlink status' }
    )

    $cursor = 0
    while ($true) {
        $caps = Get-MklinkCapabilityStatus
        Write-TuiHeader -ViewTitle 'Dashboard' -Capabilities $caps

        # Two-pane dashboard: ACTIONS (left) + DETAILS & STATUS (right)
        $dimDash = Get-ConsoleDimensions
        $leftW = [Math]::Max(32, [Math]::Min(56, [Math]::Floor($dimDash.Width * 0.44)))
        $rightW = [Math]::Max(24, $dimDash.Width - $leftW - 1)
        $leftInner = [Math]::Max(1, $leftW - 2)
        $rightInner = [Math]::Max(1, $rightW - 2)
        $leftBorder = [ConsoleColor]::Cyan
        $rightBorder = [ConsoleColor]::Gray
        $highlightBg = [ConsoleColor]::DarkBlue

        $privValue = [string]$caps.PrivilegeLabel
        $privColor = if ($caps.IsAdministrator) { 'Green' } elseif ($caps.DeveloperModeEnabled) { 'Cyan' } else { 'Yellow' }
        $devValue = if ($caps.DeveloperModeEnabled) { 'Enabled' } else { 'Disabled' }
        $symValue = if ($caps.CanCreateSymlink) { 'OK' } else { 'Admin/DevMode' }
        $symColor = if ($caps.CanCreateSymlink) { 'Green' } else { 'Yellow' }
        $rightLines = @(
            @{ Kind = 'kv'; Label = 'Privilege'; Value = $privValue; ValueColor = $privColor },
            @{ Kind = 'kv'; Label = 'Dev Mode'; Value = $devValue; ValueColor = 'White' },
            @{ Kind = 'kv'; Label = 'Symlink Cap'; Value = $symValue; ValueColor = $symColor },
            @{ Kind = 'kv'; Label = 'Junction /J'; Value = 'OK'; ValueColor = 'Green' },
            @{ Kind = 'kv'; Label = 'Hardlink /H'; Value = 'OK'; ValueColor = 'Green' },
            @{ Kind = 'kv'; Label = 'PowerShell'; Value = "PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)"; ValueColor = 'White' },
            @{ Kind = 'sep' },
            @{ Kind = 'text'; Text = 'NOTES:'; Fg = 'White' }
        )
        if (-not $caps.CanCreateSymlink) {
            $rightLines += @{ Kind = 'text'; Text = 'Junctions (/J) & Hardlinks (/H) work now.'; Fg = 'Yellow' }
            $rightLines += @{ Kind = 'text'; Text = 'Press [E] for Admin to create Symlinks.'; Fg = 'Yellow' }
        } else {
            $rightLines += @{ Kind = 'text'; Text = 'All mklink modes available.'; Fg = 'Green' }
        }

        $totalLines = [Math]::Max($menuItems.Count + 2, $rightLines.Count + 2)
        $kvLabelW = 12

        for ($i = 0; $i -lt $totalLines; $i++) {
            if ($i -eq 0) {
                Write-Host ($g.TLq + $g.BTop + ' ') -NoNewline -ForegroundColor $leftBorder
                Write-Host 'ACTIONS' -NoNewline -ForegroundColor Cyan
                Write-Host (' ' + ($g.BTop * [Math]::Max(0, $leftW - 12)) + $g.TRq) -NoNewline -ForegroundColor $leftBorder
            } elseif ($i -eq $totalLines - 1) {
                Write-Host ($g.BLq + ($g.BBottom * [Math]::Max(0, $leftW - 2)) + $g.BRq) -NoNewline -ForegroundColor $leftBorder
            } elseif (($i - 1) -lt $menuItems.Count) {
                $m = $menuItems[$i - 1]
                $isCur = (($i - 1) -eq $cursor)
                $ptr = if ($isCur) { $g.Ptr } else { ' ' }
                $keySeg = " $ptr [$($m.Key)] "
                $avail = [Math]::Max(10, $leftInner - $keySeg.Length)
                $titleFit = Format-TruncatedText -Text $m.Title -MaxLength $avail
                $descFit = ''
                $descRoom = $avail - $titleFit.Length - 3
                if ($descRoom -ge 8) {
                    $descFit = Format-TruncatedText -Text " — $($m.Desc)" -MaxLength $descRoom
                }
                $trailLen = [Math]::Max(0, $leftInner - $keySeg.Length - $titleFit.Length - $descFit.Length)
                $trail = ' ' * $trailLen

                Write-Host $g.BLeft -NoNewline -ForegroundColor $leftBorder
                if ($isCur) {
                    Write-Host $keySeg -NoNewline -ForegroundColor White -BackgroundColor $highlightBg
                    Write-Host $titleFit -NoNewline -ForegroundColor White -BackgroundColor $highlightBg
                    Write-Host ($descFit + $trail) -NoNewline -ForegroundColor Gray -BackgroundColor $highlightBg
                } else {
                    Write-Host $keySeg -NoNewline -ForegroundColor DarkCyan
                    Write-Host $titleFit -NoNewline -ForegroundColor White
                    Write-Host ($descFit + $trail) -NoNewline -ForegroundColor DarkGray
                }
                Write-Host $g.BRight -NoNewline -ForegroundColor $leftBorder
            } else {
                Write-Host $g.BLeft -NoNewline -ForegroundColor $leftBorder
                Write-Host (' ' * $leftInner) -NoNewline
                Write-Host $g.BRight -NoNewline -ForegroundColor $leftBorder
            }

            Write-Host ' ' -NoNewline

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
                    Write-Host $valFit -NoNewline -ForegroundColor $rl.ValueColor
                    $usedLen = $labelSeg.Length + $valFit.Length
                    if ($usedLen -lt $rightInner) { Write-Host (' ' * ($rightInner - $usedLen)) -NoNewline }
                } else {
                    $fit = Format-TruncatedText -Text ([string]$rl.Text) -MaxLength ([Math]::Max(0, $rightInner - 2))
                    $line = ' ' + $fit
                    if ($line.Length -lt $rightInner) { $line = $line + (' ' * ($rightInner - $line.Length)) }
                    Write-Host $line -NoNewline -ForegroundColor $rl.Fg
                }
                Write-Host $g.BRight -ForegroundColor $rightBorder
            }
        }
        $elevHint = if (-not $caps.IsAdministrator) { '[E] Elevate Admin  ' } else { '' }
        Write-TuiFooter -HintText "[Up/Dn] Navigate  [Enter / 1-6] Open  $elevHint[R] Refresh  [Q] Quit"

        $k = Read-TuiKey
        $selectedKey = ''
        switch ($k.Key) {
            ([ConsoleKey]::UpArrow)   { $cursor = if ($cursor -gt 0) { $cursor - 1 } else { $menuItems.Count - 1 } }
            ([ConsoleKey]::DownArrow) { $cursor = ($cursor + 1) % $menuItems.Count }
            ([ConsoleKey]::Enter)     { $selectedKey = $menuItems[$cursor].Key }
            ([ConsoleKey]::Q)         { Clear-Host; return }
            ([ConsoleKey]::Escape)    { Clear-Host; return }
            ([ConsoleKey]::R)         { continue }
            ([ConsoleKey]::E)         {
                if (-not $caps.IsAdministrator) {
                    try {
                        Request-ElevatedRestart -EntryScriptPath $EntryScriptPath
                        return
                    } catch {
                        Show-PauseMessage -Message "Elevation cancelled or failed: $($_.Exception.Message)" -Color Yellow
                    }
                }
            }
            default {
                if ($k.KeyChar -ge '1' -and $k.KeyChar -le '6') {
                    $selectedKey = [string]$k.KeyChar
                    $cursor = [int]$selectedKey - 1
                }
            }
        }

        switch ($selectedKey) {
            '1' { Show-CreateLinkWizardView -Capabilities $caps -Settings $settings }
            '2' { Show-ScanAndManageLinksView -Capabilities $caps -Settings $settings -Dirs $dirs }
            '3' { Show-ScanAndManageLinksView -Capabilities $caps -Settings $settings -Dirs $dirs -BrokenOnlyMode }
            '4' { Show-InspectPathView -Capabilities $caps }
            '5' { Show-ManifestsView -Capabilities $caps -Dirs $dirs }
            '6' { Show-SettingsView -Capabilities $caps -Settings $settings -Dirs $dirs }
        }
    }
}

Export-ModuleMember -Function @('Start-MklinkTuiLoop')
