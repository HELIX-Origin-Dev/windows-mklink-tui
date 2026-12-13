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
