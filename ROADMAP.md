# Roadmap

This roadmap tracks feature milestones for **Windows MKLink TUI** by **HELIX Origin**. Version numbers are assigned only at release time.

## Milestone 1 — Native `mklink` Engine & Safety Guardrails (Complete)

- [x] Dual-compatible PowerShell 5.1 & 7+ modular architecture (`Set-StrictMode -Version Latest`).
- [x] Full native `mklink` support: File Symlinks, Directory Symlinks (`/D`), Directory Junctions (`/J`), and File Hardlinks (`/H`).
- [x] Administrator + Windows Developer Mode capability detection (`AllowDevelopmentWithoutDevLicense`).
- [x] Pre-flight NTFS, volume, UNC, target-type, and circular-link validation with live command preview.
- [x] Target-preserving safe link removal (`RemoveDirectoryW` / `File.Delete`) and rollback-safe retargeting.
- [x] Loop-safe recursive scanner, Win32 hardlink count & sibling inspection, and JSON manifest export/restore.

## Milestone 2 — Compact Interactive TUI & Headless CLI (Complete)

- [x] Compact keyboard TUI with adaptive Unicode/ASCII glyphs, native File/Folder picker dialogs, and live `/` search filter.
- [x] Six interactive views: Create Link Wizard, Scan & Manage Links, Broken Links Audit & Repair, Single Path Inspector, Manifest Backups/Restore, and Settings/Capabilities.
- [x] Scriptable headless CLI switches (`-Create`, `-ScanFolder`, `-BrokenOnly`, `-Inspect`, `-RemoveLink`, `-Retarget`, `-ExportManifest`, `-RestoreManifest`, `-WhatIf`, `-Json`) and `app.cmd`.

## Milestone 3 — Verification, CI & Documentation (Complete)

- [x] Zero-dependency automated NTFS test suite (`tests/Run-Tests.ps1`) verifying AST parsing, PS 5.1 compatibility, real Junction & Hardlink creation, target-preserving unlink safety, broken-link repair, and manifest restore.
- [x] GitHub Actions CI running on both Windows PowerShell 5.1 and PowerShell 7+.
- [x] Modular mdBook documentation (`docs/user/*`, `docs/developer/*`) deployed to `https://windows-mklink-tui.helix-origin.club/`.

## Milestone 4 — Advanced Power-User Workflows (Planned)

- [ ] Bulk "Move & Link" wizard (relocate a folder to another drive and transparently leave a `/J` Junction or `/D` Symlink behind).
- [ ] Relative-path auto-calculator for portable Directory & File Symlinks.
- [ ] Bulk retarget search-and-replace (e.g., remap all broken links pointing to `D:\OldDrive\` -> `E:\NewDrive\`).
- [ ] Packaged PowerShell module (`WindowsMklinkTui.psd1`) for PowerShell Gallery / Scoop / WinGet distribution.
