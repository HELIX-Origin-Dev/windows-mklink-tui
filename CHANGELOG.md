# Changelog

All notable changes to **Windows MKLink TUI** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.1] - 2026-12-11

### Changed
- Standardized the master logo border to the org-wide frame (rounded rect inset 40, radius 220, 28px gradient stroke @1024) via the new `scripts/assets/standardize-master-border.mjs`, and regenerated all branding icons (PNG size set and ICOs) via the new `scripts/assets/generate-icons.mjs`.
- Regenerated all social cards (GitHub, OpenGraph, X/Twitter) and platform banners as **brand-only assets** with no UI screenshots or version numbers, via per-repo `generate-social-preview.mjs`/`generate-banners.mjs` generators.

## [0.1.0] - 2026-12-09

### Added

- Modular PowerShell 5.1 & 7+ codebase (`src/Core`, `src/UI`) driving native Windows `mklink`.
- Full support for all 4 Windows `mklink` modes: File Symbolic Links, Directory Symbolic Links (`/D`), Directory Junctions (`/J`), and File Hardlinks (`/H`).
- Real-time capability detection (`ADMIN`, `DEV MODE`, or `STANDARD`) checking both Administrator token and Windows Developer Mode (`AllowDevelopmentWithoutDevLicense`).
- Pre-flight validator (`Test-MklinkPreconditions`) verifying NTFS/volume rules, UNC constraints, file vs. directory target matching, circular self-link prevention, and exact native `mklink` command previews.
- Safe target-preserving link deletion (`Remove-MklinkEntrySafe`) using non-recursive `[System.IO.Directory]::Delete($path, $false)` so target contents are never touched and regular files/folders are strictly protected.
- Loop-safe recursive link scanner (`Find-MklinkEntries`), broken link detection (`-BrokenOnly`), hardlink count/sibling inspection via Win32 `GetFileInformationByHandle` and `fsutil hardlink list`, and rollback-safe retargeting (`Repair-MklinkTarget`).
- JSON link manifest export & restore stored under `%LOCALAPPDATA%\HELIX Origin\Windows MKLink TUI\Backups`.
- Compact keyboard TUI with adaptive Unicode/ASCII glyphs, native Windows File/Folder pickers, live `/` search filter, and 6 management views.
- Scriptable headless CLI (`-Create`, `-ScanFolder`, `-BrokenOnly`, `-Inspect`, `-RemoveLink`, `-Retarget`, `-ExportManifest`, `-RestoreManifest`, `-WhatIf`, `-Json`) and `Start-MklinkTui.cmd` launcher.
- Automated NTFS sandbox test suite (`tests/Run-Tests.ps1`), dual-shell CI workflow (Windows PowerShell 5.1 & PowerShell 7+), and modular mdBook documentation (`windows-mklink-tui.helix-origin.club`).
- Plain-text packaged release documentation (`README.txt`), complete `.github/branding/` brand kit (26 assets), and `.github/workflows/release.yml` packaging strictly runtime scripts, `README.txt`, and `LICENSE` (excluding all `.md` and non-script files).
