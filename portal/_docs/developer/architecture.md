---
title: "Architecture & Native Interop"
description: "Windows MKLink TUI separates core Windows/NTFS logic from console UI rendering across 7 single-responsibility PowerShell modules loaded in dependency order by Start-MklinkTui.ps1."
slug: "developer/architecture"
category: "Developer"
weight: 6
---

Windows MKLink TUI separates core Windows/NTFS logic from console UI rendering across 7 single-responsibility PowerShell modules loaded in dependency order by `Start-MklinkTui.ps1`.

```mermaid
flowchart LR
    Entry["Start-MklinkTui.ps1"] --> Config["Core/Config.psm1"]
    Entry --> Elev["Core/Elevation.psm1"]
    Entry --> Engine["Core/MklinkEngine.psm1"]
    Entry --> Theme["UI/Theme.psm1"]
    Entry --> Frame["UI/Frame.psm1"]
    Entry --> Controls["UI/Controls.psm1"]
    Entry --> Views["UI/Views.psm1"]
    Engine --> Win32["Kernel32 P/Invoke (HelixMklinkNative.Win32Fs)"]
    Engine --> Cmd["cmd.exe /d /c mklink"]
    Views --> Controls
    Views --> Frame
    Views --> Theme
    Views --> Engine
    Views --> Elev
    Views --> Config
```

## Module Responsibilities

| Module | Path | Responsibilities |
| --- | --- | --- |
| **Config** | `src/Core/Config.psm1` | App metadata (`HELIX Origin`), modular INI config at project root `config/app.ini` (legacy AppData `settings.json` fallback), AppData/LocalAppData paths for backups/logs. |
| **Elevation** | `src/Core/Elevation.psm1` | Administrator token check, Windows Developer Mode registry check (`AllowDevelopmentWithoutDevLicense`), capability summary, and UAC `runas` relaunch. |
| **MklinkEngine** | `src/Core/MklinkEngine.psm1` | Native `cmd.exe /d /c mklink` wrapper, pre-flight NTFS/volume validator, Win32 P/Invoke hardlink count & reparse tag inspection, loop-safe recursive scanner, target-preserving unlink (`RemoveDirectoryW`), rollback-safe retargeting, and JSON manifest export/import. |
| **Theme** | `src/UI/Theme.psm1` | Canonical glyph standard (adaptive Unicode/OEM/ASCII sets), console bounds, truncation helpers, and badge colors. |
| **Frame** | `src/UI/Frame.psm1` | Three-pane rendering (framed title/console/bottom bars, aligned panes, content-diff updates, wrap/colorize/denoise helpers); glyphs via Theme + `ConvertTo-FrameGlyphs`. |
| **Controls** | `src/UI/Controls.psm1` | Keyboard input, confirmation/text prompts, native WinForms File & Folder dialogs, and scrollable `/` filterable multi-select lists. |
| **Views** | `src/UI/Views.psm1` | Dashboard loop (`Start-MklinkTuiLoop`) and all 6 interactive views. |

## Win32 P/Invoke Helper

`MklinkEngine.psm1` compiles a tiny C# helper (`HelixMklinkNative.Win32Fs`) once per session via `Add-Type` (compatible with both .NET Framework 4.x in PowerShell 5.1 and .NET 6/8+ in PowerShell 7+):

- `GetHardlinkCount(path)` — Calls `CreateFile(..., FILE_FLAG_BACKUP_SEMANTICS)` + `GetFileInformationByHandle` to read exact `NumberOfLinks`.
- `GetReparseTag(path)` — Calls `FindFirstFile` to distinguish `IO_REPARSE_TAG_MOUNT_POINT` (`0xA0000003`, Junction) from `IO_REPARSE_TAG_SYMLINK` (`0xA000000C`, Symlink) reliably across PowerShell 5.1 and 7+.
