---
title: "PowerShell 5.1 & 7+ Standards"
description: "Every.ps1 and.psm1 file in Windows MKLink TUI targets both Windows PowerShell 5.1 ( Desktop ) and PowerShell 7+ ( Core )."
slug: "developer/powershell-compatibility"
category: "Developer"
weight: 7
---

Every `.ps1` and `.psm1` file in Windows MKLink TUI targets both **Windows PowerShell 5.1 (`Desktop`)** and **PowerShell 7+ (`Core`)**.

## Key Conventions

- **Strict Mode:** All scripts and modules declare `Set-StrictMode -Version Latest`.
- **Zero PS 7-Only Operators:** Avoid `??`, `??=`, `?:`, `&&`, `||`, and `ForEach-Object -Parallel`. The test suite validates all files using PowerShell's AST parser.
- **Safe Unlinking Across Shells:** Never call `Remove-Item -Recurse` on reparse points. Always use `[System.IO.Directory]::Delete($path, $false)` for directory links and `[System.IO.File]::Delete($path)` for file links via `Remove-MklinkEntrySafe`.
- **Reparse Tag Accuracy:** Windows PowerShell 5.1's `FileSystemInfo.LinkType` can vary across Windows builds, so `MklinkEngine.psm1` inspects the Win32 `dwReserved0` reparse tag directly and falls back to `LinkType`.
- **Loop Prevention:** Recursive folder scans check `[System.IO.FileAttributes]::ReparsePoint` before enqueueing child directories, ensuring circular junctions or symlinks can never cause infinite traversal.

## Forbidden constructs

| Construct | PowerShell 5.1 | PowerShell 7+ | Rule instead |
| --- | --- | --- | --- |
| `&&` / `||` pipeline chains | ✗ parse error | ✓ | Sequence statements, or nest `if` blocks |
| `??` / `??=` null operators | ✗ parse error | ✓ | Explicit `$null` checks and assignment |
| Ternary `cond ? a : b` | ✗ parse error | ✓ | `if`/`else` assignment |
| `ForEach-Object -Parallel` | ✗ unavailable | ✓ | Sequential pipeline in this codebase |

> [!IMPORTANT]
> The test suite validates every file with PowerShell's AST parser, so a PS7-only construct fails CI even when it runs cleanly on a developer's `pwsh` — dual-shell cleanliness is a hard gate, not a style preference.

## Safe unlinking rules

```mermaid
flowchart TD
    Path["Candidate path"] --> Inspect["Inspect via FindFirstFile /<br/>GetFileInformationByHandle"]
    Inspect --> Regular{"Regular file<br/>or folder?"}
    Regular -->|yes| Refuse["Refuse — never touch<br/>real data"]
    Regular -->|no: directory link| DirDel["Directory::Delete(path, false)<br/>non-recursive RemoveDirectoryW"]
    Regular -->|no: file link / hardlink| FileDel["File::Delete(path)"]
    DirDel --> Gone["Reparse point removed<br/>target untouched"]
    FileDel --> Gone
```

> [!WARNING]
> Never call `Remove-Item -Recurse` on a junction or directory symlink: under Windows PowerShell 5.1 it can recurse **into the target** and delete real files. All unlinking goes through `Remove-MklinkEntrySafe`, which deletes only the link entry itself — see [Safe Unlink, Repair & Manifests](/user/safety-and-manifests/).

## Reparse tag inspection

Windows PowerShell 5.1's `FileSystemInfo.LinkType` can vary across Windows builds, so `MklinkEngine.psm1` inspects the Win32 `dwReserved0` reparse tag directly and falls back to `LinkType`. Combined with the loop-prevention check above (skip reparse-point directories before enqueueing children), scans classify every link from the tag itself rather than trusting display strings — circular junctions and symlinks can never cause infinite traversal.
