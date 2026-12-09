================================================================================
  WINDOWS MKLINK TUI — Packaged Release Guide
  Publisher : HELIX Origin (https://www.helix-origin.club/)
  Repository: https://github.com/HELIX-Origin-Dev/windows-mklink-tui
  Online Docs: https://windows-mklink-tui.helix-origin.club/
  License   : MIT License (see LICENSE)
================================================================================

1. OVERVIEW
--------------------------------------------------------------------------------
Windows MKLink TUI is a compact PowerShell 5.1 & 7+ TUI (and headless CLI)
for safely creating, inspecting, repairing, backing up, and unlinking all
native Windows mklink link types:

  - Directory Junction   (/J) : Local NTFS folders (no Admin required)
  - Directory Symlink    (/D) : Local, relative, or UNC folders (Admin/DevMode)
  - File Symlink         (  ) : Local, relative, or UNC files (Admin/DevMode)
  - File Hardlink        (/H) : Same NTFS volume files (no Admin required)

2. SYSTEM REQUIREMENTS
--------------------------------------------------------------------------------
  - Windows 10 or Windows 11 (NTFS/ReFS for junctions and hardlinks)
  - Windows PowerShell 5.1 (built-in) or PowerShell 7+ (pwsh)
  - Junctions (/J) and Hardlinks (/H) work with standard user privileges.
  - Symlinks (/D and File) require Administrator privileges OR Windows
    Developer Mode (Settings -> System -> For developers -> Developer Mode).

3. QUICK START
--------------------------------------------------------------------------------
Interactive TUI:
  1. Extract this release archive to any permanent folder (e.g. C:\Tools\MKLink).
  2. Double-click "Start-MklinkTui.cmd"
     (or run ".\Start-MklinkTui.ps1" from PowerShell 5.1 or PowerShell 7+).
  3. The header shows your active capability pill (ADMIN, DEV MODE, or
     STANDARD). Press [E] on the Dashboard to relaunch elevated via UAC.

4. TUI KEYBOARD CONTROLS
--------------------------------------------------------------------------------
  Up / Down     : Move highlight
  PgUp / PgDn   : Scroll one page
  Home / End    : Jump to first / last item
  Space         : Toggle selection on current link
  A / N         : Select all visible links / Clear selection
  /             : Live substring search filter (Enter to keep, Esc to clear)
  R             : Retarget / repair highlighted Symlink or Junction
  H             : Toggle NTFS Hardlink discovery (Scan view)
  E             : Export discovered links to JSON manifest (Scan view)
                  or Elevate to Administrator (Dashboard)
  Enter         : Safely unlink selected links (with confirmation prompt)
  Esc / Q       : Back / Quit

5. SAFETY GUARANTEES
--------------------------------------------------------------------------------
  - Target-Preserving Unlink: Directory Junctions and Symlinks are unlinked
    exclusively via non-recursive Win32 RemoveDirectoryW so target directory
    contents are NEVER deleted. Regular non-link files/folders are strictly
    refused.
  - Pre-Flight Validation: Verifies NTFS volume rules, UNC limits, file vs.
    directory target matching, self-link prevention, and exact native mklink
    command preview before execution.
  - Loop-Safe Scanning: Recursive scans never traverse inside reparse points.
  - Rollback-Safe Retargeting: If recreating a retargeted link fails, the
    original target is automatically restored.

6. HEADLESS CLI USAGE
--------------------------------------------------------------------------------
  Create a Directory Junction (/J) with dry-run preview:
    .\Start-MklinkTui.ps1 -Create -Type Junction -Link "C:\Links\Data" -Target "D:\Data" -WhatIf

  Create a Directory Junction (/J):
    .\Start-MklinkTui.ps1 -Create -Type Junction -Link "C:\Links\Data" -Target "D:\Data"

  Scan a directory tree for broken links (optional JSON output):
    .\Start-MklinkTui.ps1 -ScanFolder "C:\Links" -BrokenOnly -Json

  Inspect a single path (reparse type, resolved target, hardlink siblings):
    .\Start-MklinkTui.ps1 -Inspect "C:\Links\Data"

  Safely unlink a link without touching target contents:
    .\Start-MklinkTui.ps1 -RemoveLink "C:\Links\Data"

  Retarget an existing or broken link:
    .\Start-MklinkTui.ps1 -Retarget "C:\Links\Data" -Target "E:\Data"

  Export / restore a JSON link manifest:
    .\Start-MklinkTui.ps1 -ScanFolder "C:\Links" -ExportManifest
    .\Start-MklinkTui.ps1 -RestoreManifest "<path-to-manifest.json>"

7. DATA & BACKUP LOCATIONS
--------------------------------------------------------------------------------
  Settings      : %APPDATA%\HELIX Origin\Windows MKLink TUI\settings.json
  JSON Manifests: %LOCALAPPDATA%\HELIX Origin\Windows MKLink TUI\Backups\
  Logs          : %LOCALAPPDATA%\HELIX Origin\Windows MKLink TUI\Logs\

================================================================================
  Copyright (c) 2026 HELIX Origin — Released under the MIT License
================================================================================
