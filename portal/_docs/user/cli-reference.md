---
title: "Headless CLI Reference"
description: "Start-MklinkTui.ps1 exposes every engine operation as scriptable parameters with optional -WhatIf dry-runs and -Json output."
slug: "user/cli-reference"
category: "User"
weight: 4
---

`Start-MklinkTui.ps1` exposes every engine operation as scriptable parameters with optional `-WhatIf` dry-runs and `-Json` output.

## Parameters

| Parameter | Type | Description |
| --- | --- | --- |
| `-Create` | Switch | Creates a link using native `mklink` (requires `-Type`, `-Link`, `-Target`). |
| `-Type` | String | `FileSymlink`, `DirSymlink`, `Junction`, or `Hardlink` (default: `Junction`). |
| `-Link <Path>` | String | New link path to create. |
| `-Target <Path>` | String | Target path (for `-Create` or `-Retarget`). |
| `-ScanFolder <Path>` | String | Recursively scans `<Path>` for links (loop-safe). |
| `-IncludeHardlinks` | Switch | Includes NTFS hardlinks (`LinkCount > 1`) during `-ScanFolder`. |
| `-BrokenOnly` | Switch | Returns only broken/dangling links during `-ScanFolder`. |
| `-Inspect <Path>` | String | Inspects link type, target resolution, and hardlink siblings for a single path. |
| `-RemoveLink <Path>` | String | Safely unlinks only the link entry (refuses regular files/folders). |
| `-Retarget <Path>` | String | Retargets an existing Symlink or Junction to `-Target` with rollback protection. |
| `-ExportManifest` | Switch | Used with `-ScanFolder` to save a JSON backup manifest. |
| `-RestoreManifest <File>` | String | Restores links from a saved JSON manifest file. |
| `-ForceReplace` | Switch | Replaces existing links during `-Create` or `-RestoreManifest` (never overwrites real data). |
| `-AllowDangling` | Switch | Permits creating a Symlink/Junction when the target does not yet exist. |
| `-WhatIf` | Switch | Simulates changes without modifying the filesystem. |
| `-Json` | Switch | Formats CLI output as JSON. |

## Examples

```powershell
# Preview creating a Directory Junction without modifying disk
.\Start-MklinkTui.ps1 -Create -Type Junction -Link "C:\Links\Data" -Target "D:\Data" -WhatIf

# Find all broken links under a workspace as JSON
.\Start-MklinkTui.ps1 -ScanFolder "C:\Workspace" -BrokenOnly -Json

# Inspect a hardlinked file and list all sibling paths
.\Start-MklinkTui.ps1 -Inspect "C:\Data\shared.bin"

# Retarget a broken junction safely
.\Start-MklinkTui.ps1 -Retarget "C:\Links\Data" -Target "E:\Data"
```
