---
title: "Testing & CI"
description: "The suite is modular: tests/Run-Tests.ps1 is a thin runner over per-area suites ( 01-AstCompatibility, 02-ModuleImports, 03-FilesystemLinks, 04-ThemeHelpers ) sharing harness.ps1."
slug: "developer/testing-and-ci"
category: "Developer"
weight: 8
---

## Running the Test Suite Locally

The suite is **modular**: `tests/Run-Tests.ps1` is a thin runner over per-area suites (`01-AstCompatibility`, `02-ModuleImports`, `03-FilesystemLinks`, `04-ThemeHelpers`) sharing `_harness.ps1`. Run everything or target one area with `-Filter`:

```powershell
# Windows PowerShell 5.1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1

# PowerShell 7+
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1

# Targeted suites only (-ListSuites lists them)
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Filter FilesystemLinks
```

## Coverage Summary

1. **AST Parse & PS 5.1 Compatibility:** Verifies zero syntax errors and zero PowerShell 7-only operator tokens across every `.ps1` and `.psm1`.
2. **Module Imports:** Loads all 6 modules in dependency order under `Set-StrictMode -Version Latest`.
3. **Pre-Flight Validation & Dry-Runs:** Validates command formatting (`/J`, `/D`, `/H`, File Symlink), rejects invalid target types (Junction -> file, Hardlink -> directory, self-links, UNC Junctions), verifies `-WhatIfMode` dry-runs, and confirms `Remove-MklinkEntrySafe` refuses to delete regular files or folders.
4. **Live NTFS Sandbox Integration:** On standard Windows sessions and GitHub Actions CI (`windows-latest`), creates real Directory Junctions (`/J`) and File Hardlinks (`/H`) via native `mklink`, verifies Win32 hardlink counts (`NumberOfLinks == 2`), detects dangling links with `-BrokenOnly`, repairs them with `Repair-MklinkTarget`, proves target contents survive unlinking 100% intact, and restores links from JSON manifests.
5. **Config & Theme Helpers:** Verifies isolated modular `config/app.ini` persistence, manifest serialization, and TUI truncation/badge helpers.

## GitHub Actions Workflows

- **`.github/workflows/ci.yml`:** Runs `tests/Run-Tests.ps1` (with full live NTFS integration enforced) and a headless `-Inspect` smoke test on `windows-latest` under both `powershell` (5.1) and `pwsh` (7+).
- **`.github/workflows/pages.yml`:** Builds and deploys the mdBook site with `mdbook-mermaid`, `docs/CNAME`, and `docs/health` to `windows-mklink-tui.helix-origin.club`.
