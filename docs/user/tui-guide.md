# TUI Navigation & Views

The compact TUI adapts cleanly to both Windows Terminal (UTF-8 box drawing) and legacy `conhost.exe` (7-bit ASCII fallback).

## Multi-Select List Controls

| Key | Action |
| --- | --- |
| `Up` / `Down` | Move highlight one row |
| `PgUp` / `PgDn` | Jump one page |
| `Home` / `End` | Jump to top or bottom |
| `Space` | Toggle selection on current link |
| `A` / `N` | Select all visible links / Clear selection |
| `/` | Live substring filter (`Enter` to keep, `Esc` to clear) |
| `R` | Retarget / repair highlighted Symlink or Junction |
| `H` | Toggle NTFS Hardlink discovery in Scan view |
| `E` | Export discovered links to JSON manifest |
| `Enter` | Safely unlink selected links (with confirmation) |
| `Esc` / `Q` | Return to Dashboard (or quit from Dashboard) |

## Dashboard Views

1. **`[1]` Create Link — Native `mklink` Wizard:** Cycle link types, type or browse paths via native Windows File/Folder dialogs, review live pre-flight checks and the exact `mklink` command preview, and execute cleanly.
2. **`[2]` Scan & Manage Existing Links:** Recursively scan any folder for Symlinks, Junctions, and optional Hardlinks; filter, retarget (`[R]`), export (`[E]`), or safely unlink (`Enter`).
3. **`[3]` Broken Links Audit & Repair:** Filters exclusively for dangling/broken Symlinks and Junctions whose targets no longer exist, letting you repair targets or bulk-clean stale links.
4. **`[4]` Inspect Single Path & Hardlink Siblings:** Displays exact reparse tag type, raw vs. resolved target, NTFS volume, hardlink count (`NumberOfLinks`), and all hardlink sibling paths via `fsutil`.
5. **`[5]` Link Manifests — Backups & Restore:** Browse saved JSON manifests and recreate link structures cleanly (existing paths are skipped by default).
6. **`[6]` Settings & Windows Capabilities:** View Admin and Windows Developer Mode status and adjust persistent `settings.json` options.
