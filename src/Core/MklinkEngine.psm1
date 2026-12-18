Set-StrictMode -Version Latest

# Load lightweight Win32 helper once for NTFS Hardlink count (nNumberOfLinks) & accurate reparse tag inspection.
# Works cleanly in both Windows PowerShell 5.1 (.NET Framework) and PowerShell 7+ (.NET 6/8+).
if (-not ('HelixMklinkNative.Win32Fs' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace HelixMklinkNative {
    public static class Win32Fs {
        [StructLayout(LayoutKind.Sequential)]
        public struct BY_HANDLE_FILE_INFORMATION {
            public uint FileAttributes;
            public System.Runtime.InteropServices.ComTypes.FILETIME CreationTime;
            public System.Runtime.InteropServices.ComTypes.FILETIME LastAccessTime;
            public System.Runtime.InteropServices.ComTypes.FILETIME LastWriteTime;
            public uint VolumeSerialNumber;
            public uint FileSizeHigh;
            public uint FileSizeLow;
            public uint NumberOfLinks;
            public uint FileIndexHigh;
            public uint FileIndexLow;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct WIN32_FIND_DATA {
            public uint dwFileAttributes;
            public System.Runtime.InteropServices.ComTypes.FILETIME ftCreationTime;
            public System.Runtime.InteropServices.ComTypes.FILETIME ftLastAccessTime;
            public System.Runtime.InteropServices.ComTypes.FILETIME ftLastWriteTime;
            public uint nFileSizeHigh;
            public uint nFileSizeLow;
            public uint dwReserved0;
            public uint dwReserved1;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)]
            public string cFileName;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 14)]
            public string cAlternateFileName;
        }

        private const uint GENERIC_READ = 0x80000000;
        private const uint FILE_SHARE_READ = 0x00000001;
        private const uint FILE_SHARE_WRITE = 0x00000002;
        private const uint FILE_SHARE_DELETE = 0x00000004;
        private const uint OPEN_EXISTING = 3;
        private const uint FILE_FLAG_BACKUP_SEMANTICS = 0x02000000;
        private const uint FILE_FLAG_OPEN_REPARSE_POINT = 0x00200000;

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern SafeFileHandle CreateFile(
            string lpFileName,
            uint dwDesiredAccess,
            uint dwShareMode,
            IntPtr lpSecurityAttributes,
            uint dwCreationDisposition,
            uint dwFlagsAndAttributes,
            IntPtr hTemplateFile);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GetFileInformationByHandle(
            SafeFileHandle hFile,
            out BY_HANDLE_FILE_INFORMATION lpFileInformation);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern IntPtr FindFirstFile(string lpFileName, out WIN32_FIND_DATA lpFindFileData);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool FindClose(IntPtr hFindFile);

        public static uint GetHardlinkCount(string filePath) {
            using (SafeFileHandle handle = CreateFile(
                filePath,
                0,
                FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                IntPtr.Zero,
                OPEN_EXISTING,
                FILE_FLAG_BACKUP_SEMANTICS,
                IntPtr.Zero)) {
                if (handle.IsInvalid) return 1;
                BY_HANDLE_FILE_INFORMATION info;
                if (GetFileInformationByHandle(handle, out info)) {
                    return info.NumberOfLinks;
                }
                return 1;
            }
        }

        public static uint GetReparseTag(string path) {
            string trimmed = path.TrimEnd('\\');
            WIN32_FIND_DATA data;
            IntPtr h = FindFirstFile(trimmed, out data);
            if (h == IntPtr.Zero || h == new IntPtr(-1)) return 0;
            try {
                if ((data.dwFileAttributes & 0x0400) != 0) {
                    return data.dwReserved0;
                }
                return 0;
            } finally {
                FindClose(h);
            }
        }
    }
}
'@
}

# Reparse tags:
# 0xA000000C = IO_REPARSE_TAG_SYMLINK
# 0xA0000003 = IO_REPARSE_TAG_MOUNT_POINT (Directory Junction)
$script:REPARSE_TAG_SYMLINK     = [uint32]2684354572
$script:REPARSE_TAG_MOUNT_POINT = [uint32]2684354563

function Get-MklinkTypeFlag {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('FileSymlink', 'DirSymlink', 'Junction', 'Hardlink')]
        [string]$LinkType
    )

    switch ($LinkType) {
        'FileSymlink' { return '' }
        'DirSymlink'  { return '/D' }
        'Junction'    { return '/J' }
        'Hardlink'    { return '/H' }
    }
}

function Format-MklinkCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('FileSymlink', 'DirSymlink', 'Junction', 'Hardlink')]
        [string]$LinkType,
        [Parameter(Mandatory = $true)]
        [string]$LinkPath,
        [Parameter(Mandatory = $true)]
        [string]$TargetPath
    )

    $flag = Get-MklinkTypeFlag -LinkType $LinkType
    if ($flag) {
        return "mklink $flag `"$LinkPath`" `"$TargetPath`""
    }
    return "mklink `"$LinkPath`" `"$TargetPath`""
}

function Get-VolumeFileSystem {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $clean = $Path.Trim().Trim('"')
    if ($clean.StartsWith('\\')) {
        return [pscustomobject]@{ Root = ''; FileSystem = 'UNC'; IsUnc = $true; DriveLetter = '' }
    }

    try {
        $full = [System.IO.Path]::GetFullPath($clean)
        $root = [System.IO.Path]::GetPathRoot($full)
        $di = New-Object System.IO.DriveInfo($root)
        $fs = if ($di.IsReady) { $di.DriveFormat } else { 'Unknown' }
        $letter = if ($root.Length -ge 2 -and $root[1] -eq ':') { $root.Substring(0, 2).ToUpperInvariant() } else { '' }
        return [pscustomobject]@{
            Root        = $root
            FileSystem  = $fs
            IsUnc       = $false
            DriveLetter = $letter
        }
    } catch {
        return [pscustomobject]@{ Root = ''; FileSystem = 'Unknown'; IsUnc = $false; DriveLetter = '' }
    }
}

function Resolve-LinkTargetAbsolute {
    param(
        [string]$LinkPath,
        [string]$RawTarget
    )

    if ([string]::IsNullOrWhiteSpace($RawTarget)) { return '' }
    $t = $RawTarget.Trim()
    # Strip Win32 NT prefix (\??\C:\...) if present
    if ($t.StartsWith('\??\')) {
        $t = $t.Substring(4)
    }
    if ([System.IO.Path]::IsPathRooted($t)) {
        return $t
    }
    $parent = [System.IO.Path]::GetDirectoryName($LinkPath)
    if ($parent) {
        try {
            return [System.IO.Path]::GetFullPath((Join-Path $parent $t))
        } catch {
            return $t
        }
    }
    return $t
}

function Get-HardlinkSiblings {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    $siblings = New-Object System.Collections.Generic.List[string]
    try {
        $root = [System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($FilePath)).TrimEnd('\')
        $out = & fsutil.exe hardlink list "$FilePath" 2>$null
        if ($LASTEXITCODE -eq 0 -and $out) {
            foreach ($line in $out) {
                $trimmed = $line.Trim()
                if (-not $trimmed) { continue }
                if ($trimmed.StartsWith('\')) {
                    $siblings.Add("$root$trimmed")
                } else {
                    $siblings.Add($trimmed)
                }
            }
        }
    } catch {
        # fsutil may be unavailable or denied on some volumes
    }
    return @($siblings)
}

function Get-LinkItemInfo {
    <#
    .SYNOPSIS
      Inspects any file or directory path and returns structured link metadata (Symlink, Junction, Hardlink, or Regular).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [switch]$IncludeSiblings
    )

    $clean = $Path.Trim().Trim('"')
    if (-not (Test-Path -LiteralPath $clean)) {
        return [pscustomobject]@{
            Path           = $clean
            Name           = [System.IO.Path]::GetFileName($clean)
            Exists         = $false
            IsDirectory    = $false
            IsLink         = $false
            LinkType       = 'Missing'
            RawTarget      = ''
            ResolvedTarget = ''
            TargetExists   = $false
            Status         = 'MISSING'
            HardlinkCount  = 0
            Siblings       = @()
        }
    }

    $item = Get-Item -LiteralPath $clean -Force -ErrorAction Stop
    $isDir = $item.PSIsContainer
    $isReparse = (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)

    $linkType = 'Regular'
    $rawTarget = ''
    $resolvedTarget = ''
    $targetExists = $false
    $status = 'REGULAR'
    $hardlinkCount = 1
    $siblings = @()

    if ($isReparse) {
        $tag = [HelixMklinkNative.Win32Fs]::GetReparseTag($item.FullName)
        if ($tag -eq $script:REPARSE_TAG_MOUNT_POINT) {
            $linkType = 'Junction'
        } elseif ($tag -eq $script:REPARSE_TAG_SYMLINK) {
            $linkType = if ($isDir) { 'DirSymlink' } else { 'FileSymlink' }
        } else {
            # Fallback using PowerShell's LinkType property when available
            $psLinkType = if ($null -ne $item.PSObject.Properties['LinkType']) { [string]$item.LinkType } else { '' }
            if ($psLinkType -eq 'Junction') {
                $linkType = 'Junction'
            } elseif ($psLinkType -eq 'SymbolicLink') {
                $linkType = if ($isDir) { 'DirSymlink' } else { 'FileSymlink' }
            } else {
                $linkType = 'OtherReparse'
            }
        }

        if ($null -ne $item.PSObject.Properties['Target'] -and $item.Target) {
            $tVal = @($item.Target)
            if ($tVal.Count -gt 0) {
                $rawTarget = [string]$tVal[0]
            }
        }
        $resolvedTarget = Resolve-LinkTargetAbsolute -LinkPath $item.FullName -RawTarget $rawTarget

        if ($linkType -in @('Junction', 'DirSymlink', 'FileSymlink')) {
            if ($resolvedTarget) {
                $targetExists = Test-Path -LiteralPath $resolvedTarget
            }
            $status = if ($targetExists) { 'HEALTHY' } else { 'BROKEN' }
        } else {
            $status = 'REPARSE'
        }
    } elseif (-not $isDir) {
        $hardlinkCount = [int][HelixMklinkNative.Win32Fs]::GetHardlinkCount($item.FullName)
        if ($hardlinkCount -gt 1) {
            $linkType = 'Hardlink'
            $status = 'HEALTHY'
            $targetExists = $true
            if ($IncludeSiblings) {
                $siblings = @(Get-HardlinkSiblings -FilePath $item.FullName)
            }
        }
    }

    return [pscustomobject]@{
        Path           = $item.FullName
        Name           = $item.Name
        Exists         = $true
        IsDirectory    = $isDir
        IsLink         = ($linkType -in @('FileSymlink', 'DirSymlink', 'Junction', 'Hardlink'))
        LinkType       = $linkType
        RawTarget      = $rawTarget
        ResolvedTarget = $resolvedTarget
        TargetExists   = $targetExists
        Status         = $status
        HardlinkCount  = $hardlinkCount
        Siblings       = $siblings
    }
}

function Test-MklinkPreconditions {
    <#
    .SYNOPSIS
      Validates all Windows & NTFS preconditions before invoking native mklink.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('FileSymlink', 'DirSymlink', 'Junction', 'Hardlink')]
        [string]$LinkType,
        [Parameter(Mandatory = $true)]
        [string]$LinkPath,
        [Parameter(Mandatory = $true)]
        [string]$TargetPath,
        [psobject]$Capabilities,
        [switch]$RequireExistingTarget,
        [switch]$AllowReplaceExistingLink
    )

    if (-not $Capabilities) {
        $Capabilities = Get-MklinkCapabilityStatus
    }

    $errors = New-Object System.Collections.Generic.List[string]
    $warnings = New-Object System.Collections.Generic.List[string]

    $cleanLink = $LinkPath.Trim().Trim('"')
    $cleanTarget = $TargetPath.Trim().Trim('"')

    if ([string]::IsNullOrWhiteSpace($cleanLink)) {
        $errors.Add('Link path cannot be empty.')
    }
    if ([string]::IsNullOrWhiteSpace($cleanTarget)) {
        $errors.Add('Target path cannot be empty.')
    }

    $cmdPreview = if ($cleanLink -and $cleanTarget) {
        Format-MklinkCommand -LinkType $LinkType -LinkPath $cleanLink -TargetPath $cleanTarget
    } else {
        ''
    }

    if ($errors.Count -gt 0) {
        return [pscustomobject]@{
            CanCreate            = $false
            Errors               = $errors.ToArray()
            Warnings             = $warnings.ToArray()
            MklinkCommandPreview = $cmdPreview
        }
    }

    $fullLink = $cleanLink
    try { $fullLink = [System.IO.Path]::GetFullPath($cleanLink) } catch { }

    $resolvedTarget = Resolve-LinkTargetAbsolute -LinkPath $fullLink -RawTarget $cleanTarget

    # 1. Privilege checks for symlinks
    if ($LinkType -in @('FileSymlink', 'DirSymlink') -and (-not $Capabilities.CanCreateSymlink)) {
        $errors.Add('Creating symbolic links requires Administrator privileges OR Windows Developer Mode enabled.')
    }

    # 2. Parent directory of link must exist
    $parentDir = [System.IO.Path]::GetDirectoryName($fullLink)
    if ($parentDir -and (-not (Test-Path -LiteralPath $parentDir -PathType Container))) {
        $errors.Add("Parent directory for link does not exist: $parentDir")
    }

    # 3. Existing link path collision check
    if (Test-Path -LiteralPath $fullLink) {
        if ($AllowReplaceExistingLink) {
            $existingInfo = Get-LinkItemInfo -Path $fullLink
            if (-not $existingInfo.IsLink) {
                $errors.Add('Link path already exists and is a regular file/folder (will not overwrite real data).')
            } else {
                $warnings.Add("Will replace existing $($existingInfo.LinkType) at link path.")
            }
        } else {
            $errors.Add("Link path already exists: $fullLink")
        }
    }

    # 4. Target existence & type checks
    $targetExists = Test-Path -LiteralPath $resolvedTarget
    $targetIsDir = $false
    if ($targetExists) {
        $targetItem = Get-Item -LiteralPath $resolvedTarget -Force -ErrorAction SilentlyContinue
        if ($targetItem) { $targetIsDir = $targetItem.PSIsContainer }
    } else {
        if ($LinkType -eq 'Hardlink') {
            $errors.Add("Hardlink (/H) requires an existing target file: $resolvedTarget")
        } elseif ($RequireExistingTarget) {
            $errors.Add("Target does not exist: $resolvedTarget")
        } else {
            $warnings.Add("Target does not currently exist (will create a dangling link until target exists).")
        }
    }

    if ($targetExists) {
        if ($LinkType -in @('DirSymlink', 'Junction') -and (-not $targetIsDir)) {
            $errors.Add("$LinkType requires a directory target, but target is a file.")
        }
        if ($LinkType -in @('FileSymlink', 'Hardlink') -and $targetIsDir) {
            $errors.Add("$LinkType requires a file target, but target is a directory.")
        }
    }

    # 5. Self-referential / circular directory check
    if ($fullLink.TrimEnd('\') -ieq $resolvedTarget.TrimEnd('\')) {
        $errors.Add('Link path and Target path cannot be identical.')
    } elseif ($LinkType -in @('DirSymlink', 'Junction')) {
        $normTarget = $resolvedTarget.TrimEnd('\') + '\'
        $normLink   = $fullLink.TrimEnd('\') + '\'
        if ($normLink.StartsWith($normTarget, [System.StringComparison]::OrdinalIgnoreCase)) {
            $warnings.Add('Link is placed inside its own target tree (potential directory recursion loop).')
        }
    }

    # 6. Filesystem / Volume rules
    $linkVol   = Get-VolumeFileSystem -Path $fullLink
    $targetVol = Get-VolumeFileSystem -Path $resolvedTarget

    if ($LinkType -eq 'Junction') {
        if ($targetVol.IsUnc) {
            $errors.Add('Directory Junction (/J) cannot point to a UNC network share. Use Directory Symlink (/D) instead.')
        }
        if ($linkVol.FileSystem -notin @('NTFS', 'ReFS', 'Unknown')) {
            $errors.Add("Directory Junction (/J) requires NTFS/ReFS volume (detected: $($linkVol.FileSystem)).")
        }
    }

    if ($LinkType -eq 'Hardlink') {
        if ($targetVol.IsUnc -or $linkVol.IsUnc) {
            $errors.Add('File Hardlink (/H) cannot be created on UNC network paths.')
        } elseif ($linkVol.DriveLetter -and $targetVol.DriveLetter -and ($linkVol.DriveLetter -ne $targetVol.DriveLetter)) {
            $errors.Add("File Hardlink (/H) requires Link ($($linkVol.DriveLetter)) and Target ($($targetVol.DriveLetter)) on the same NTFS volume.")
        }
        if ($linkVol.FileSystem -notin @('NTFS', 'Unknown')) {
            $errors.Add("File Hardlink (/H) requires an NTFS volume (detected: $($linkVol.FileSystem)).")
        }
    }

    return [pscustomobject]@{
        CanCreate            = ($errors.Count -eq 0)
        Errors               = $errors.ToArray()
        Warnings             = $warnings.ToArray()
        MklinkCommandPreview = $cmdPreview
    }
}

function Remove-MklinkEntrySafe {
    <#
    .SYNOPSIS
      Safely removes ONLY a symlink, junction, or hardlink without EVER deleting target directory contents.
      Refuses to remove regular non-link files or directories.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$LinkPath,
        [switch]$WhatIfMode
    )

    $info = Get-LinkItemInfo -Path $LinkPath
    if (-not $info.Exists) {
        return [pscustomobject]@{ Success = $false; Path = $LinkPath; LinkType = 'Missing'; Message = 'Path does not exist.' }
    }
    if (-not $info.IsLink) {
        return [pscustomobject]@{
            Success  = $false
            Path     = $info.Path
            LinkType = $info.LinkType
            Message  = "Safety refusal: '$($info.Path)' is a regular $($info.LinkType), not a link."
        }
    }

    if ($WhatIfMode) {
        return [pscustomobject]@{
            Success  = $true
            Path     = $info.Path
            LinkType = $info.LinkType
            Message  = "[WHATIF] Would unlink $($info.LinkType) safely without touching target."
            DryRun   = $true
        }
    }

    try {
        if ($info.IsDirectory) {
            # Non-recursive Directory.Delete calls Win32 RemoveDirectoryW, unlinking ONLY the reparse point!
            [System.IO.Directory]::Delete($info.Path, $false)
        } else {
            [System.IO.File]::Delete($info.Path)
        }
        return [pscustomobject]@{
            Success  = $true
            Path     = $info.Path
            LinkType = $info.LinkType
            Message  = "Unlinked $($info.LinkType) safely (target untouched)."
            DryRun   = $false
        }
    } catch {
        $inElevatedWorker = $false
        try { $inElevatedWorker = [bool]$script:MklinkInElevatedWorker } catch { }
        if (-not $inElevatedWorker) {
            try {
                return Invoke-MklinkElevatedWorker -Op 'RemoveEntry' -Plan @{ LinkPath = [string]$info.Path }
            } catch {
                return [pscustomobject]@{
                    Success  = $false
                    Path     = $info.Path
                    LinkType = $info.LinkType
                    Message  = "Failed to unlink (elevated worker): $($_.Exception.Message)"
                    DryRun   = $false
                }
            }
        }
        return [pscustomobject]@{
            Success  = $false
            Path     = $info.Path
            LinkType = $info.LinkType
            Message  = "Failed to unlink: $($_.Exception.Message)"
            DryRun   = $false
        }
    }
}

function New-MklinkEntry {
    <#
    .SYNOPSIS
      Creates a symbolic link, directory junction, or hardlink using native Windows cmd.exe mklink.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('FileSymlink', 'DirSymlink', 'Junction', 'Hardlink')]
        [string]$LinkType,
        [Parameter(Mandatory = $true)]
        [string]$LinkPath,
        [Parameter(Mandatory = $true)]
        [string]$TargetPath,
        [switch]$RequireExistingTarget,
        [switch]$ForceReplace,
        [switch]$WhatIfMode
    )

    $inElevatedWorker = $false
    try { $inElevatedWorker = [bool]$script:MklinkInElevatedWorker } catch { }
    if (-not $WhatIfMode -and -not $inElevatedWorker -and $LinkType -in @('FileSymlink', 'DirSymlink')) {
        $capsNow = Get-MklinkCapabilityStatus
        if (-not $capsNow.CanCreateSymlink) {
            return Invoke-MklinkElevatedWorker -Op 'NewEntry' -Plan @{
                LinkType = [string]$LinkType; LinkPath = [string]$LinkPath; TargetPath = [string]$TargetPath
                RequireExistingTarget = [bool]$RequireExistingTarget; ForceReplace = [bool]$ForceReplace
            }
        }
    }

    $check = Test-MklinkPreconditions `
        -LinkType $LinkType `
        -LinkPath $LinkPath `
        -TargetPath $TargetPath `
        -RequireExistingTarget:$RequireExistingTarget `
        -AllowReplaceExistingLink:$ForceReplace

    if (-not $check.CanCreate) {
        return [pscustomobject]@{
            Success        = $false
            Command        = $check.MklinkCommandPreview
            Output         = ($check.Errors -join ' ')
            Errors         = $check.Errors
            Warnings       = $check.Warnings
            DryRun         = [bool]$WhatIfMode
        }
    }

    if ($WhatIfMode) {
        return [pscustomobject]@{
            Success  = $true
            Command  = $check.MklinkCommandPreview
            Output   = "[WHATIF] Would run: $($check.MklinkCommandPreview)"
            Errors   = @()
            Warnings = $check.Warnings
            DryRun   = $true
        }
    }

    $cleanLink = $LinkPath.Trim().Trim('"')
    $cleanTarget = $TargetPath.Trim().Trim('"')

    if ($ForceReplace -and (Test-Path -LiteralPath $cleanLink)) {
        $rem = Remove-MklinkEntrySafe -LinkPath $cleanLink
        if (-not $rem.Success) {
            return [pscustomobject]@{
                Success  = $false
                Command  = $check.MklinkCommandPreview
                Output   = $rem.Message
                Errors   = @($rem.Message)
                Warnings = $check.Warnings
                DryRun   = $false
            }
        }
    }

    $flag = Get-MklinkTypeFlag -LinkType $LinkType
    $cmdArgs = if ($flag) {
        "/d /c mklink $flag `"$cleanLink`" `"$cleanTarget`""
    } else {
        "/d /c mklink `"$cleanLink`" `"$cleanTarget`""
    }

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
    $psi.Arguments = $cmdArgs
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true

    $proc = [System.Diagnostics.Process]::Start($psi)
    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()

    $combined = (($stdout + "`n" + $stderr).Trim())
    $ok = ($proc.ExitCode -eq 0)

    return [pscustomobject]@{
        Success  = $ok
        ExitCode = $proc.ExitCode
        Command  = $check.MklinkCommandPreview
        Output   = $combined
        Errors   = if ($ok) { @() } else { @($combined) }
        Warnings = $check.Warnings
        DryRun   = $false
    }
}

function Repair-MklinkTarget {
    <#
    .SYNOPSIS
      Safely retargets an existing Symlink or Junction to a new target path, with automatic rollback on failure.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$LinkPath,
        [Parameter(Mandatory = $true)]
        [string]$NewTargetPath,
        [switch]$RequireExistingTarget,
        [switch]$WhatIfMode
    )

    $info = Get-LinkItemInfo -Path $LinkPath
    if (-not $info.Exists -or ($info.LinkType -notin @('FileSymlink', 'DirSymlink', 'Junction'))) {
        return [pscustomobject]@{
            Success = $false
            Message = "Only existing Symlinks and Junctions can be retargeted (found: $($info.LinkType))."
        }
    }

    $inElevatedWorker = $false
    try { $inElevatedWorker = [bool]$script:MklinkInElevatedWorker } catch { }
    if (-not $WhatIfMode -and -not $inElevatedWorker -and $info.LinkType -in @('FileSymlink', 'DirSymlink')) {
        $capsNow = Get-MklinkCapabilityStatus
        if (-not $capsNow.CanCreateSymlink) {
            return Invoke-MklinkElevatedWorker -Op 'RepairTarget' -Plan @{
                LinkPath = [string]$info.Path; NewTargetPath = [string]$NewTargetPath
                RequireExistingTarget = [bool]$RequireExistingTarget
            }
        }
    }

    $oldTarget = if ($info.RawTarget) { $info.RawTarget } else { $info.ResolvedTarget }
    $pre = Test-MklinkPreconditions `
        -LinkType $info.LinkType `
        -LinkPath $info.Path `
        -TargetPath $NewTargetPath `
        -RequireExistingTarget:$RequireExistingTarget `
        -AllowReplaceExistingLink

    if (-not $pre.CanCreate) {
        return [pscustomobject]@{
            Success = $false
            Message = ($pre.Errors -join ' ')
        }
    }

    if ($WhatIfMode) {
        return [pscustomobject]@{
            Success = $true
            Message = "[WHATIF] Would retarget $($info.LinkType) '$($info.Path)' -> '$NewTargetPath'."
            DryRun  = $true
        }
    }

    $rem = Remove-MklinkEntrySafe -LinkPath $info.Path
    if (-not $rem.Success) {
        return [pscustomobject]@{ Success = $false; Message = $rem.Message }
    }

    $created = New-MklinkEntry -LinkType $info.LinkType -LinkPath $info.Path -TargetPath $NewTargetPath -RequireExistingTarget:$RequireExistingTarget
    if (-not $created.Success) {
        # Best-effort rollback to previous target
        if ($oldTarget) {
            $null = New-MklinkEntry -LinkType $info.LinkType -LinkPath $info.Path -TargetPath $oldTarget
        }
        return [pscustomobject]@{
            Success = $false
            Message = "Retarget failed (rolled back): $($created.Output)"
        }
    }

    return [pscustomobject]@{
        Success   = $true
        Message   = "Retargeted $($info.LinkType) to '$NewTargetPath'."
        OldTarget = $oldTarget
        NewTarget = $NewTargetPath
        Command   = $created.Command
    }
}

function Find-MklinkEntries {
    <#
    .SYNOPSIS
      Recursively discovers Symlinks, Junctions, and (optionally) Hardlinks without traversing into reparse points.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$DirectoryPath,
        [int]$MaxDepth = 5,
        [switch]$IncludeHardlinks,
        [switch]$IncludeHidden,
        [switch]$BrokenOnly
    )

    if (-not (Test-Path -LiteralPath $DirectoryPath -PathType Container)) {
        throw "Directory not found: $DirectoryPath"
    }

    $results = New-Object System.Collections.Generic.List[psobject]
    $queue = New-Object 'System.Collections.Generic.Queue[psobject]'
    $queue.Enqueue([pscustomobject]@{ Dir = (Resolve-Path -LiteralPath $DirectoryPath).Path; Depth = 0 })

    while ($queue.Count -gt 0) {
        $node = $queue.Dequeue()
        $entries = @()
        try {
            if ($IncludeHidden) {
                $entries = @(Get-ChildItem -LiteralPath $node.Dir -Force -ErrorAction SilentlyContinue)
            } else {
                $entries = @(Get-ChildItem -LiteralPath $node.Dir -ErrorAction SilentlyContinue)
            }
        } catch {
            continue
        }

        foreach ($entry in $entries) {
            $isReparse = (($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)

            if ($isReparse) {
                $info = Get-LinkItemInfo -Path $entry.FullName
                if ($info.IsLink) {
                    if (-not $BrokenOnly -or $info.Status -eq 'BROKEN') {
                        $results.Add($info)
                    }
                }
                # NEVER enqueue reparse directories (prevents infinite recursion loops)
                continue
            }

            if ($entry.PSIsContainer) {
                if ($node.Depth -lt $MaxDepth) {
                    $queue.Enqueue([pscustomobject]@{ Dir = $entry.FullName; Depth = ($node.Depth + 1) })
                }
            } elseif ($IncludeHardlinks -and (-not $BrokenOnly)) {
                $hlCount = [int][HelixMklinkNative.Win32Fs]::GetHardlinkCount($entry.FullName)
                if ($hlCount -gt 1) {
                    $results.Add([pscustomobject]@{
                        Path           = $entry.FullName
                        Name           = $entry.Name
                        Exists         = $true
                        IsDirectory    = $false
                        IsLink         = $true
                        LinkType       = 'Hardlink'
                        RawTarget      = ''
                        ResolvedTarget = ''
                        TargetExists   = $true
                        Status         = 'HEALTHY'
                        HardlinkCount  = $hlCount
                        Siblings       = @()
                    })
                }
            }
        }
    }

    # Sort BROKEN first, then by LinkType, then Path
    return @($results | Sort-Object @{ Expression = { if ($_.Status -eq 'BROKEN') { 0 } else { 1 } } }, LinkType, Path)
}

function Export-MklinkManifest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [psobject[]]$Links,
        [Parameter(Mandatory = $true)]
        [string]$BackupDir,
        [string]$RootFolder = '',
        [string]$Label = 'export'
    )

    if (-not (Test-Path -LiteralPath $BackupDir)) {
        $null = New-Item -ItemType Directory -Path $BackupDir -Force
    }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $safeLabel = ($Label -replace '[^A-Za-z0-9_-]', '-').Trim('-')
    if (-not $safeLabel) { $safeLabel = 'export' }

    $file = Join-Path $BackupDir "mklink-backup-$stamp-$safeLabel.json"
    $entries = New-Object System.Collections.Generic.List[psobject]
    foreach ($l in $Links) {
        if ($l.LinkType -in @('FileSymlink', 'DirSymlink', 'Junction')) {
            $entries.Add([pscustomobject]@{
                linkType = $l.LinkType
                linkPath = $l.Path
                target   = if ($l.RawTarget) { $l.RawTarget } else { $l.ResolvedTarget }
            })
        }
    }

    $payload = [pscustomobject]@{
        schemaVersion = 1
        createdAt     = (Get-Date).ToString('o')
        label         = $safeLabel
        rootFolder    = $RootFolder
        count         = $entries.Count
        links         = $entries.ToArray()
    }

    $payload | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $file -Encoding UTF8
    return [pscustomobject]@{
        FilePath = $file
        FileName = [System.IO.Path]::GetFileName($file)
        Count    = $entries.Count
    }
}

function Get-MklinkBackups {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$BackupDir
    )

    if (-not (Test-Path -LiteralPath $BackupDir)) { return @() }
    $items = New-Object System.Collections.Generic.List[psobject]

    foreach ($f in (Get-ChildItem -LiteralPath $BackupDir -Filter 'mklink-backup-*.json' -File | Sort-Object LastWriteTime -Descending)) {
        try {
            $data = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $linkList = @($data.links)
            $items.Add([pscustomobject]@{
                FilePath   = $f.FullName
                FileName   = $f.Name
                CreatedAt  = $data.createdAt
                Label      = $data.label
                RootFolder = $data.rootFolder
                Count      = $linkList.Count
                Links      = $linkList
            })
        } catch {
            # Ignore corrupt manifest files
        }
    }
    return @($items)
}

function Import-MklinkManifest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ManifestFile,
        [switch]$ForceReplace,
        [switch]$WhatIfMode
    )

    if (-not (Test-Path -LiteralPath $ManifestFile -PathType Leaf)) {
        throw "Manifest file not found: $ManifestFile"
    }

    $inElevatedWorker = $false
    try { $inElevatedWorker = [bool]$script:MklinkInElevatedWorker } catch { }
    if (-not $WhatIfMode -and -not $inElevatedWorker) {
        $capsNow = Get-MklinkCapabilityStatus
        if (-not $capsNow.CanCreateSymlink) {
            $peek = Get-Content -LiteralPath $ManifestFile -Raw -Encoding UTF8 | ConvertFrom-Json
            $hasSymlink = $false
            foreach ($e in @($peek.links)) { if ($e.linkType -in @('FileSymlink', 'DirSymlink')) { $hasSymlink = $true; break } }
            if ($hasSymlink) {
                return Invoke-MklinkElevatedWorker -Op 'ImportManifest' -Plan @{ ManifestFile = [string]$ManifestFile; ForceReplace = [bool]$ForceReplace }
            }
        }
    }

    $data = Get-Content -LiteralPath $ManifestFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $created = 0
    $skipped = 0
    $failed  = 0
    $errors  = New-Object System.Collections.Generic.List[string]

    foreach ($entry in @($data.links)) {
        if (-not $entry.linkPath -or -not $entry.target -or -not $entry.linkType) { continue }
        if ((Test-Path -LiteralPath $entry.linkPath) -and (-not $ForceReplace)) {
            $skipped++
            continue
        }
        $res = New-MklinkEntry -LinkType $entry.linkType -LinkPath $entry.linkPath -TargetPath $entry.target -ForceReplace:$ForceReplace -WhatIfMode:$WhatIfMode
        if ($res.Success) {
            $created++
        } else {
            $failed++
            $errors.Add("$($entry.linkPath): $($res.Output)")
        }
    }

    return [pscustomobject]@{
        Created = $created
        Skipped = $skipped
        Failed  = $failed
        Errors  = $errors.ToArray()
        DryRun  = [bool]$WhatIfMode
    }
}

Export-ModuleMember -Function @(
    'Get-MklinkTypeFlag',
    'Format-MklinkCommand',
    'Get-VolumeFileSystem',
    'Get-HardlinkSiblings',
    'Get-LinkItemInfo',
    'Test-MklinkPreconditions',
    'New-MklinkEntry',
    'Remove-MklinkEntrySafe',
    'Repair-MklinkTarget',
    'Find-MklinkEntries',
    'Export-MklinkManifest',
    'Get-MklinkBackups',
    'Import-MklinkManifest'
)
