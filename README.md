<p align="center">
  <img src=".github/branding/banners/readme-banner-1280x320.png" alt="Windows MKLink TUI Banner" width="100%" />
</p>

# Windows MKLink TUI

<p>
  <a href="https://github.com/HELIX-Origin-Dev/windows-mklink-tui/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/HELIX-Origin-Dev/windows-mklink-tui/ci.yml?branch=main&amp;label=CI&amp;style=plastic&amp;labelColor=090b12" alt="CI" height="22" /></a>
  <a href="https://windows-mklink-tui.helix-origin.club/"><img src="https://img.shields.io/github/actions/workflow/status/HELIX-Origin-Dev/windows-mklink-tui/pages.yml?branch=main&amp;label=Docs&amp;style=plastic&amp;labelColor=090b12" alt="Docs" height="22" /></a>
  <a href="https://github.com/HELIX-Origin-Dev/windows-mklink-tui/releases"><img src="https://img.shields.io/github/v/release/HELIX-Origin-Dev/windows-mklink-tui?display_name=tag&amp;label=Release&amp;style=plastic&amp;labelColor=090b12&amp;color=f43f5e" alt="Release" height="22" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-38bdf8?style=plastic&amp;labelColor=090b12" alt="License: MIT" height="22" /></a>
</p>

A professional, compact **PowerShell 5.1 & 7+ TUI (and headless CLI)** by **HELIX Origin** for managing every feature of the native Windows **`mklink`** command safely and effortlessly.

Create **File Symbolic Links**, **Directory Symbolic Links (`/D`)**, **Directory Junctions (`/J`)**, and **File Hardlinks (`/H`)** with live pre-flight validation and exact command previews—plus scan directory trees for existing or broken links, inspect NTFS hardlink siblings, retarget broken links with automatic rollback, export/restore JSON link manifests, and safely unlink entries without ever risking target contents.

- **Documentation:** [windows-mklink-tui.helix-origin.club](https://windows-mklink-tui.helix-origin.club/)
- **HELIX Origin Portal:** [www.helix-origin.club](https://www.helix-origin.club/)

---

## Key Features

- **All 4 Native `mklink` Link Types:**
  - `FileSymlink` (`mklink <Link> <Target>`)
  - `DirSymlink` (`mklink /D <Link> <Target>`)
  - `Junction` (`mklink /J <Link> <Target>`) — no Admin required
  - `Hardlink` (`mklink /H <Link> <Target>`) — no Admin required
- **Dual-Shell Native:** Zero-dependency PowerShell modules supporting both **Windows PowerShell 5.1** and **PowerShell 7+**.
- **Smart Privilege & Developer Mode Detection:** Automatically detects Administrator tokens *and* Windows Developer Mode (`AllowDevelopmentWithoutDevLicense`), so you immediately know whether Symlinks can be created without elevating.
- **Pre-Flight Validation & Command Preview:** Verifies NTFS filesystem/same-volume rules, UNC limitations, file vs. directory target matching, and self-link collisions before executing `mklink`.
- **Target-Preserving Safe Unlink:** Uses non-recursive Win32 `RemoveDirectoryW` (`[System.IO.Directory]::Delete($path, $false)`) so unlinking a Junction or Symlink **never** deletes target files—and strictly refuses to delete regular non-link files or directories.
- **Broken Link Audit & Rollback-Safe Retargeting:** Finds dangling links recursively (without traversing into reparse loops) and lets you retarget them safely (`[R]`) or bulk-unlink them.
- **JSON Manifest Backups & Restore:** Export directory link layouts to `%LOCALAPPDATA%\HELIX Origin\Windows MKLink TUI\Backups` and restore them cleanly.

---

## Quick Start

### Launch Interactive TUI

Double-click `Start-MklinkTui.cmd`, or run from PowerShell 5.1 / 7+:

```powershell
.\Start-MklinkTui.ps1
```

> Directory Junctions (`/J`) and File Hardlinks (`/H`) work immediately without Administrator rights. For Symlinks (`/D` and File), either enable **Windows Developer Mode** or press `E` on the Dashboard to relaunch elevated via UAC.

### Headless CLI Examples

```powershell
# Create a Directory Junction (/J) with pre-flight validation
.\Start-MklinkTui.ps1 -Create -Type Junction -Link "C:\Links\Projects" -Target "D:\Projects"

# Audit a folder for broken/dangling links
.\Start-MklinkTui.ps1 -ScanFolder "C:\Links" -BrokenOnly

# Inspect a file or folder (including NTFS hardlink count & siblings)
.\Start-MklinkTui.ps1 -Inspect "C:\Links\Projects"

# Safely unlink a junction without touching target contents
.\Start-MklinkTui.ps1 -RemoveLink "C:\Links\Projects"

# Retarget an existing or broken link
.\Start-MklinkTui.ps1 -Retarget "C:\Links\Projects" -Target "E:\Projects"

# Scan and export discovered links as a JSON manifest
.\Start-MklinkTui.ps1 -ScanFolder "C:\Links" -ExportManifest
```

---

## Project Structure

```text
windows-mklink-tui/
├── Start-MklinkTui.ps1           # Interactive TUI & headless CLI entrypoint
├── Start-MklinkTui.cmd           # Double-click launcher (prefers pwsh, falls back to powershell)
├── src/
│   ├── Core/
│   │   ├── Config.psm1           # App metadata, modular config/app.ini, AppData paths
│   │   ├── Elevation.psm1        # Admin token + Windows Developer Mode check, UAC relaunch
│   │   └── MklinkEngine.psm1     # Native mklink wrapper, Win32 hardlink/reparse inspector, safe unlink, retarget, manifests
│   └── UI/
│       ├── Theme.psm1            # TUI glyphs (canonical standard), badge colors
│       ├── Frame.psm1            # Three-pane frame: boxes/bars/console, diff updates
│       ├── Controls.psm1         # Keyboard reader, multi-select list, WinForms file/folder pickers
│       └── Views.psm1            # Dashboard and 6 interactive views
├── tests/
│   ├── Run-Tests.ps1             # Modular test runner (-Filter targeted runs, -ListSuites)
│   ├── _harness.ps1              # Shared Assert-Test harness + module pre-imports
│   └── *.Tests.ps1               # Per-area suites (AST, imports, filesystem links, Theme)
└── portal/                       # Obsidian-theme documentation site (source in portal/_docs/)
```

---

## Testing

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1

# Targeted suites only
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Filter FilesystemLinks
```

---

## License

MIT License — Copyright © 2026 **HELIX Origin**. See [LICENSE](LICENSE).
