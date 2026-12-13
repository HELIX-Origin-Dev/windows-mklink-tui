---
title: "Safe Unlink, Repair & Manifests"
description: "In Windows PowerShell 5.1, running Remove-Item -Recurse on a Directory Junction or Directory Symlink could traverse into the target directory and delete real files."
slug: "user/safety-and-manifests"
category: "User"
weight: 5
---

## Why Target-Preserving Unlinking Matters

In Windows PowerShell 5.1, running `Remove-Item -Recurse` on a Directory Junction or Directory Symlink could traverse into the target directory and delete real files. **Windows MKLink TUI** eliminates that risk completely:

1. `Remove-MklinkEntrySafe` inspects the path with Win32 `FindFirstFile` / `GetFileInformationByHandle` and **refuses to touch regular files or folders**.
2. For Directory Junctions and Directory Symlinks, it calls non-recursive `[System.IO.Directory]::Delete($path, $false)` (Win32 `RemoveDirectoryW`), which removes **only** the reparse point entry and leaves the target folder 100% untouched.
3. For File Symlinks and Hardlinks (`NumberOfLinks > 1`), it calls `[System.IO.File]::Delete($path)`.

```mermaid
flowchart TD
    Path["Path to unlink / retarget"] --> Inspect["Inspect reparse point<br/>FindFirstFile / GetFileInformationByHandle"]
    Inspect --> Regular{"Regular file<br/>or folder?"}
    Regular -->|yes| Refuse["Refuse — never touch<br/>real data"]
    Regular -->|no: directory link| DirDel["Directory::Delete(path, false)<br/>non-recursive"]
    Regular -->|no: file link / hardlink| FileDel["File::Delete(path)"]
    DirDel --> Done["Link entry removed<br/>target 100% untouched"]
    FileDel --> Done
```

> [!WARNING]
> The dangerous operation this guards against is `Remove-Item -Recurse` on a junction: under Windows PowerShell 5.1 it traverses into the **target** and deletes real files. Every unlink path in this tool goes through the safe deletion above instead — there is no recursive-delete code path for links.

## Rollback-Safe Retargeting

When retargeting a broken or active Symlink/Junction (`Repair-MklinkTarget`), Windows MKLink TUI validates the new target first, saves an automatic manifest backup (when enabled), safely unlinks the old reparse point, and recreates the exact same link type pointing to the new target. If `mklink` fails for any reason, it automatically rolls back to the original target.

## JSON Manifest Backups

Manifests are saved under `%LOCALAPPDATA%\HELIX Origin\Windows MKLink TUI\Backups\mklink-backup-YYYYMMDD-HHmmss-<label>.json`:

```json
{
  "schemaVersion": 1,
  "createdAt": "2026-12-09T12:00:00.0000000+00:00",
  "label": "scan",
  "rootFolder": "C:\\Links",
  "count": 1,
  "links": [
    {
      "linkType": "Junction",
      "linkPath": "C:\\Links\\Data",
      "target": "D:\\Data"
    }
  ]
}
```
