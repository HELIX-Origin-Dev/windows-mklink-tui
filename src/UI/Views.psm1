Set-StrictMode -Version Latest

# Views.psm1 — screen logic on the shared three-pane frame (Frame.psm1).
# View logic, key handling, and flows are preserved from the pre-three-pane
# version; rendering goes through Draw-ThreePane (left actions/list,
# DETAILS & STATUS right, CONSOLE tail below, framed bottom bar).

function Show-PauseMessage {
    param(
        [string]$Message,
        [ConsoleColor]$Color = 'Green',
        [string]$Detail = ''
    )
    Add-TuiConsoleLine -Line $Message
    $detailLines = @($Message)
    if ($Detail) { $detailLines += $Detail }
    $detailLines += @('', 'Press any key to continue...')
    $null = Draw-ThreePane -Key "pause|$Message" -Title 'WMTUI' -LeftTitle 'MESSAGE' `
        -LeftLines @('Press any key to continue...') -DetailLines $detailLines `
        -BottomLeft 'Press any key to continue' -BottomRight 'Message'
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

        $pre = $null
        if ($linkPath -and $targetPath) {
            $pre = Test-MklinkPreconditions `
                -LinkType $selectedType.Id `
                -LinkPath $linkPath `
                -TargetPath $targetPath `
                -Capabilities $Capabilities `
                -RequireExistingTarget:([bool]$Settings.RequireExistingTarget) `
                -AllowReplaceExistingLink:$forceReplace
        }

        $leftLines = @(
            "[1] Link Type: $($selectedType.Label)",
            "    $($selectedType.Note)",
            '',
            "[2] Link Path: $(if ($linkPath) { $linkPath } else { '(not set — new link location to create)' })",
            "[3] Target Path: $(if ($targetPath) { $targetPath } else { '(not set — existing destination file or folder)' })",
            "[4] Replace Existing Link: $(if ($forceReplace) { 'YES (links only; never regular files/folders)' } else { 'NO' })"
        )

        $detailLines = @()
        if ($pre) {
            $detailLines += 'Command Preview:'
            $detailLines += $pre.MklinkCommandPreview
            $detailLines += ''
            if ($pre.CanCreate) {
                $detailLines += 'Pre-flight: [READY] All Windows/NTFS preconditions satisfied.'
            } else {
                $detailLines += 'Pre-flight: [BLOCKED]'
                foreach ($e in $pre.Errors) {
                    $detailLines += "  - $e"
                }
            }
            foreach ($w in $pre.Warnings) {
                $detailLines += "  ! $w"
            }
        } else {
            $detailLines += 'Fill in Link Path [2] and Target Path [3] to run pre-flight checks.'
        }

        $null = Draw-ThreePane -Key 'wizard' -Title 'Create Link — Native mklink Wizard' `
            -RightText (Get-TuiRightText -Capabilities $Capabilities) -LeftTitle 'LINK DETAILS' `
            -LeftLines $leftLines -DetailLines $detailLines `
            -BottomLeft '[1] Cycle Type  [2] Set Link  [3] Set Target  [B] Browse Target  [4] Toggle Replace  [C] Create  [Esc] Back' `
            -BottomRight 'Create Link'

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
    $null = Draw-ThreePane -Key 'scan-choose' -Title $titleBase `
        -RightText (Get-TuiRightText -Capabilities $Capabilities) -LeftTitle 'SCAN SOURCE' `
        -LeftLines @('[1] Open native Windows Folder Picker dialog', '[2] Type or paste a folder path manually') `
        -DetailLines @('Choose folder to scan for Symlinks, Junctions, and Hardlinks:', '', "Root will be scanned recursively (max depth $($Settings.ScanRecursiveMaxDepth)).") `
        -BottomLeft '[1] Browse Folder  [2] Type Path  [Esc] Back' -BottomRight $titleBase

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
        $null = Draw-ThreePane -Key 'scan-progress' -Title "$titleBase — Scanning..." `
            -RightText (Get-TuiRightText -Capabilities $Capabilities) -LeftTitle 'SCAN SOURCE' `
            -LeftLines @('Scanning...', $scanRoot) `
            -DetailLines @("Scanning $scanRoot (max depth $($Settings.ScanRecursiveMaxDepth), hardlinks=$includeHardlinks)...") `
            -BottomLeft 'Working - please wait' -BottomRight $titleBase

        $links = @(Find-MklinkEntries `
            -DirectoryPath $scanRoot `
            -MaxDepth ([int]$Settings.ScanRecursiveMaxDepth) `
            -IncludeHardlinks:$includeHardlinks `
            -IncludeHidden:([bool]$Settings.IncludeHiddenItems) `
            -BrokenOnly:$BrokenOnlyMode)
        Add-TuiConsoleLine -Line "Scanned $scanRoot — $($links.Count) link(s) found"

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
        $null = Draw-ThreePane -Key 'inspect-choose' -Title 'Inspect Single Path & Hardlink Siblings' `
            -RightText (Get-TuiRightText -Capabilities $Capabilities) -LeftTitle 'INSPECT SOURCE' `
            -LeftLines @('[1] Type or paste path', '[2] Browse folder', '[3] Browse file') `
            -DetailLines @('Inspect any file, symlink, junction, or hardlink:') `
            -BottomLeft '[1] Type Path  [2] Browse Folder  [3] Browse File  [Esc] Back' -BottomRight 'Inspect Path'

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

        $detailLines = @(
            "Path: $($info.Path)",
            "Exists: $($info.Exists)  |  Directory: $($info.IsDirectory)",
            "Link Type: $($info.LinkType)",
            "Status: $($info.Status)",
            "Volume / FS: $($vol.DriveLetter) ($($vol.FileSystem))"
        )
        if ($info.RawTarget) {
            $detailLines += "Raw Target: $($info.RawTarget)"
            $detailLines += "Resolved Target: $($info.ResolvedTarget)"
            $detailLines += "Target Exists: $($info.TargetExists)"
        }
        if ($info.HardlinkCount -gt 1) {
            $detailLines += "Hardlink Count: $($info.HardlinkCount)"
            if ($info.Siblings.Count -gt 0) {
                $detailLines += 'Hardlink Siblings:'
                foreach ($sib in $info.Siblings) {
                    $detailLines += "  - $sib"
                }
            }
        }

        $null = Draw-ThreePane -Key 'inspect-detail' -Title 'Path Inspection Details' `
            -RightText (Get-TuiRightText -Capabilities $Capabilities) -LeftTitle 'INSPECTION' `
            -LeftLines @('Inspection', $target) -DetailLines $detailLines `
            -BottomLeft 'Inspection complete' -BottomRight 'Inspect Path'
        Add-TuiConsoleLine -Line "Inspected: $target"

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
        $tipLine = if (-not $Capabilities.CanCreateSymlink) {
            'Tip: Enable Settings -> System -> For developers -> Developer Mode for non-admin symlinks.'
        } else { '' }
        $detailLines = @(
            'System Capabilities:',
            "Administrator Token: $($Capabilities.IsAdministrator)",
            "Windows Dev Mode: $($Capabilities.DeveloperModeEnabled)",
            "Can Create Symlinks: $($Capabilities.CanCreateSymlink) (Junctions & Hardlinks always allowed)",
            $tipLine,
            '',
            "Config: $(Join-Path (Get-MklinkConfigRoot) 'app.ini')",
            "Backup: $($Dirs.BackupDir)"
        )
        $leftLines = @(
            'Preferences (saved to config/app.ini):',
            "[1] Require Existing Target on Create: $($Settings.RequireExistingTarget)",
            "[2] Include Hardlinks in Folder Scans: $($Settings.IncludeHardlinksInScan)",
            "[3] Include Hidden Files/Folders: $($Settings.IncludeHiddenItems)",
            "[4] Auto-Backup Before Unlink/Retarget: $($Settings.AutoBackupBeforeChanges)",
            "[5] Scan Recursive Max Depth: $($Settings.ScanRecursiveMaxDepth)"
        )
        $null = Draw-ThreePane -Key 'settings' -Title 'Settings & Windows Symlink Capabilities' `
            -RightText (Get-TuiRightText -Capabilities $Capabilities) -LeftTitle 'SETTINGS' `
            -LeftLines $leftLines -DetailLines $detailLines `
            -BottomLeft '[1-5] Toggle / Edit Setting  [Esc] Back' -BottomRight 'Settings'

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

    $appTitle = 'WMTUI'
    try {
        $repoDir = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $versionFile = Join-Path $repoDir 'VERSION'
        if (Test-Path -LiteralPath $versionFile) {
            $versionText = (Get-Content -LiteralPath $versionFile -Raw).Trim()
            if ($versionText) { $appTitle = "WMTUI v$versionText" }
        }
    } catch { }

    $menuItems = @(
        @{ Key = '1'; Title = 'Create Link — Native mklink Wizard';       Desc = 'Create /D Dir Symlink, File Symlink, /J Junction, or /H Hardlink with validation' },
        @{ Key = '2'; Title = 'Scan & Manage Existing Links';             Desc = 'Recursively inspect links, retarget [R], export manifests, or safely unlink' },
        @{ Key = '3'; Title = 'Broken Links Audit & Repair';              Desc = 'Find dangling symlinks/junctions and repair or bulk-remove safely' },
        @{ Key = '4'; Title = 'Inspect Single Path & Hardlink Siblings';  Desc = 'Inspect link type, resolved target, NTFS volume, and hardlink count' },
        @{ Key = '5'; Title = 'Link Manifests — Backups & Restore';       Desc = 'Restore previously exported JSON link layouts cleanly' },
        @{ Key = '6'; Title = 'Settings & Windows Capabilities';          Desc = 'Configure scan defaults and check Admin / Developer Mode symlink status' }
    )

    try { [Console]::CursorVisible = $false } catch { }
    $cursor = 0
    try {
        while ($true) {
            $caps = Get-MklinkCapabilityStatus

            $privValue = [string]$caps.PrivilegeLabel
            $devValue = if ($caps.DeveloperModeEnabled) { 'Enabled' } else { 'Disabled' }
            $symValue = if ($caps.CanCreateSymlink) { 'OK' } else { 'Admin/DevMode' }
            $detailLines = @(
                "Privilege: $privValue",
                "Dev Mode: $devValue",
                "Symlink Cap: $symValue",
                'Junction /J: OK',
                'Hardlink /H: OK',
                "PowerShell: PS $($PSVersionTable.PSVersion.Major).$($PSVersionTable.PSVersion.Minor)",
                '',
                'NOTES:'
            )
            if (Test-ElevatedBrokerActive) {
                $detailLines += 'Symlink ops run via the hidden elevated worker in this window.'
            } elseif (-not $caps.CanCreateSymlink) {
                $detailLines += 'Junctions (/J) & Hardlinks (/H) work now.'
                $detailLines += 'Press [E] to start the hidden elevated worker for Symlinks.'
            } else {
                $detailLines += 'All mklink modes available.'
            }

            $leftLines = @()
            for ($i = 0; $i -lt $menuItems.Count; $i++) {
                $mark = if ($i -eq $cursor) { [string]$g.Ptr } else { ' ' }
                $leftLines += "$mark [$($menuItems[$i].Key)] $($menuItems[$i].Title)"
            }
            $leftLines += ''
            $leftLines += $menuItems[$cursor].Desc

            $elevHint = if (-not $caps.IsAdministrator -and -not (Test-ElevatedBrokerActive)) { '[E] Elevate Admin  ' } else { '' }
            $null = Draw-ThreePane -Key 'dashboard' -Title "$appTitle - Dashboard" `
                -RightText (Get-TuiRightText -Capabilities $caps) -LeftTitle 'ACTIONS' `
                -LeftLines $leftLines -DetailLines $detailLines `
                -BottomLeft "[Up/Dn] Navigate  [Enter / 1-6] Open  $elevHint[R] Refresh  [Q] Quit" -BottomRight 'Dashboard'

            $k = Read-TuiKey
            $selectedKey = ''
            switch ($k.Key) {
                ([ConsoleKey]::UpArrow)   { $cursor = if ($cursor -gt 0) { $cursor - 1 } else { $menuItems.Count - 1 } }
                ([ConsoleKey]::DownArrow) { $cursor = ($cursor + 1) % $menuItems.Count }
                ([ConsoleKey]::Enter)     { $selectedKey = $menuItems[$cursor].Key }
                ([ConsoleKey]::Q)         { Stop-ElevatedBroker; Clear-Host; return }
                ([ConsoleKey]::Escape)    { Stop-ElevatedBroker; Clear-Host; return }
                ([ConsoleKey]::R)         { continue }
                ([ConsoleKey]::E)         {
                    if (-not $caps.IsAdministrator -and -not (Test-ElevatedBrokerActive)) {
                        try {
                            if (Start-ElevatedBroker -EntryScriptPath $EntryScriptPath) {
                                Reset-TuiFrame
                            } else {
                                Show-PauseMessage -Message 'Elevation cancelled or failed: broker did not signal ready (UAC declined or timed out).' -Color Yellow
                            }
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
            if ($selectedKey) { Reset-TuiFrame }
        }
    } catch {
        $errText = ($_ | Out-String)
        $logPath = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'logs\mklink-tui.log'
        try {
            $null = New-Item -ItemType Directory -Path (Split-Path -Parent $logPath) -Force
            $nl = [Environment]::NewLine
            ('[' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ']' + $nl + $errText + $nl + '---' + $nl) | Out-File -LiteralPath $logPath -Append -Encoding utf8
        } catch { }
        try { [Console]::CursorVisible = $true } catch { }
        Clear-Host
        Write-Host 'Windows MKLink TUI — crashed. Error:' -ForegroundColor Red
        Write-Host $errText -ForegroundColor Yellow
        Write-Host "Full error logged to: $logPath" -ForegroundColor Gray
        Write-Host 'Press any key to exit...'
        try { $null = [Console]::ReadKey($true) } catch { }
        exit 1
    } finally {
        try { [Console]::CursorVisible = $true } catch { }
    }
}

Export-ModuleMember -Function @('Start-MklinkTuiLoop')
