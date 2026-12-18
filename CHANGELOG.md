# Changelog

All notable changes to **Windows MKLink TUI** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.4.0] - 2026-12-18

### Added

- **Hidden elevated worker for privileged link operations:** symlink create/repair/import operations that need privilege run in a separate minimized elevated process with progress piped back into the parent TUI; unlink falls back to the worker when access fails. A resident broker started once from `[E]` (one UAC consent) serves later operations silently — no visible worker window, no session loss.
- **WMTUI shorthand** in title bars and identifier contexts (test banners, window title) per the org naming scheme, carried into portal catalog cards.

### Changed

- **Config layout standardized:** main ini stays the generic `config/app.ini` (org config-layout standard: purpose-named ini files inside `config\`).
- **Uniform TUI padding:** title bar, bottom bar, and the left actions/list pane now inset text 1 inside their borders, matching the DETAILS/CONSOLE panes (org TUI padding standard).
- **Entry/launcher renamed to the generic scheme:** `Start-MklinkTui.ps1`/`Start-MklinkTui.cmd` are now `app.ps1`/`app.cmd` (org naming standard: purpose-generic names, never tool-named). Launchers resolve portable PS7 (`config\powershell.ini`) → installed PS7 → Windows PowerShell 5.1.

### Fixed

- UTF-8 BOM on the elevation module for the org global gate (PowerShell 5.1 misreads non-ASCII without BOM).

## [0.3.0] - 2026-12-17

### Changed

- **Three-pane TUI rewrite:** dashboard, create-link wizard, scan/manage, inspect, manifests, and settings now render on the org three-pane design — framed title bar (app/version + view, PS/privilege right), aligned actions/list pane beside a wrapped, colorized DETAILS & STATUS pane, a CONSOLE pane tailing tool output and results, and a framed segmented hint bar. Frames draw once per view+size with content-only updates on navigation (no flicker, no full redraws); pane text is inset from borders; the terminal is never auto-maximized and fits terminal or cmd windows as-is. New `src/UI/Frame.psm1` carries the shared frame primitives adapted to this project's Theme glyphs; confirmation and text-input dialogs render in-pane (buffered editor replaces loose `Read-Host` prompts); folder/file pickers force a clean redraw on return. View logic, engine (`src/Core`), key handling, and all return shapes are unchanged.

### Fixed

- Removed a duplicate `Get-TuiGlyphs` definition from the new frame module that shadowed Theme's glyph object and crashed the first launch (`TLq` property not found); Theme remains the single glyph source.
- Shared frame denoiser: plugin-timings block exit now terminates at its footer line, so real output following the block is no longer swallowed.
- **Windows PowerShell 5.1 parsing:** UTF-8 BOMs added to the new frame/control scripts (and Theme). Without a BOM, 5.1 ANSI-decodes UTF-8 literals and byte `0x91` in block glyphs becomes a smart quote that breaks string parsing (`Frame.psm1` AST parse); all scripts parse clean under real 5.1.

## [0.2.0] - 2026-12-11

### Changed
- **Two-pane TUI redesign**: cyan rounded title bar (app/version + view left, `PS x.y | ADMIN`/`STANDARD` right), a sky-bordered action/list panel beside a gray DETAILS & STATUS panel (dashboard `mklink` capabilities, or highlighted-link details with selection counts/filter and a compact progress bar), blue full-width cursor band, and a rounded segmented hint footer — in the Portable Utility Manager style, mapped to the HELIX gradient palette (sky `#38BDF8`, indigo `#818CF8`, crimson `#F43F5E`). Borders use rounded line glyphs in UTF-8 and solid block elements in OEM codepages so they render solid in every console font, with UTF-8 output forced by the Start scripts/launchers. This `Theme`/`Controls` pattern is the shared HELIX Origin console TUI design for future TUIs. Investigated using Pi (`@earendil-works/pi-tui`, TypeScript) natively and rejected it: Pi is an AI coding agent, not a PowerShell TUI, and adopting it would require a Node/TypeScript rewrite.
- **Modular INI config (HELIX TUI standard):** Settings now persist to project-root `config/app.ini` instead of AppData `settings.json`, which remains a read-only legacy fallback. Manifest backups/logs stay in AppData. Release zips now stage the `config/` folder. List paging aligned: Left/Right arrows jump one page alongside PgUp/PgDn.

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
