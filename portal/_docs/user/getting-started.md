---
title: "Getting Started"
description: "Operating System: Windows 10 or Windows 11 (NTFS or ReFS volume for junctions/hardlinks). - Shell: Windows PowerShell 5.1 (built into Windows) or PowerShell 7+."
slug: "user/getting-started"
category: "User"
weight: 1
---

## Requirements

- **Operating System:** Windows 10 or Windows 11 (NTFS or ReFS volume for junctions/hardlinks).
- **Shell:** Windows PowerShell **5.1** (built into Windows) or **PowerShell 7+**.
- **Privileges:**
  - **Directory Junctions (`/J`)** and **File Hardlinks (`/H`)** require only standard user privileges.
  - **File & Directory Symbolic Links (`/D`)** require either **Administrator privileges** or **Windows Developer Mode** (`Settings -> System -> For developers -> Developer Mode`).

## Launching the TUI

### Option 1: Double-Click Launcher

Run `Start-MklinkTui.cmd` from File Explorer or `cmd.exe`. It automatically uses PowerShell 7 (`pwsh.exe`) when available and falls back to Windows PowerShell 5.1 (`powershell.exe`).

### Option 2: PowerShell Terminal

```powershell
.\Start-MklinkTui.ps1
```

The top header immediately displays your capability badge:

- **`ADMIN`** — Full support for all 4 `mklink` types.
- **`DEV MODE`** — Full support for all 4 `mklink` types without needing UAC elevation.
- **`STANDARD`** — Junctions (`/J`) and Hardlinks (`/H`) work immediately; press `[E]` on the Dashboard to relaunch elevated for Symlinks.

## Data Locations

| Purpose | Path |
| --- | --- |
| User Preferences (`config/app.ini`) | Project-root `config\app.ini` (legacy AppData `settings.json` read as fallback) |
| Link Manifest Backups | `%LOCALAPPDATA%\HELIX Origin\Windows MKLink TUI\Backups\` |
| Logs | `%LOCALAPPDATA%\HELIX Origin\Windows MKLink TUI\Logs\` |
