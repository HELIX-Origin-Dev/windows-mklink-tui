---
title: "The TUI"
description: "The compact TUI adapts cleanly to both Windows Terminal (UTF-8) and legacy conhost.exe (7-bit ASCII fallback)."
slug: "user/tui"
category: "User"
weight: 3
---

The compact TUI adapts cleanly to both Windows Terminal (UTF-8) and legacy `conhost.exe` (7-bit ASCII fallback).

## Layout

![Windows MKLink TUI — three-pane dashboard](/assets/img/tui-preview.png)

The TUI uses the three-pane layout shared by HELIX Origin console tools (reuse this `Theme`/`Frame`/`Controls` pattern):

- **Title bar:** a full-width rounded bar with the app name/version and current view (left) and environment (`PS x.y | ADMIN`/`STANDARD`) on the right.
- **Three panes:** a sky-bordered list/action panel (left) beside a gray **DETAILS & STATUS** panel (right), with a wide **CONSOLE** pane below tailing output and results — dashboard `mklink` capabilities, or for list views the highlighted link's details, selection counts/filter, and a compact selection progress bar. The highlighted row is marked with the cursor glyph inside the list panel. Frames render once and update in place (no flicker), and the window is never auto-maximized — the layout fits terminal/cmd windows as they are.
- **Bottom bar:** a framed hint bar directly under the console pane, with segmented `[Key] Label` hints in sky/gray.

Borders use rounded line glyphs in UTF-8 and solid block elements in OEM codepages so they render as solid lines in every console font; the Start scripts/launchers force UTF-8 output.

![Windows MKLink TUI — three-pane dashboard](/assets/img/tui-preview.png)

```mermaid
flowchart TD
    Dash["Dashboard"] --> Create["[1] Create Link wizard<br/>pre-flight + live preview"]
    Dash --> Scan["[2] Scan & Manage<br/>filter, retarget, export, unlink"]
    Dash --> Broken["[3] Broken Links Audit<br/>repair or bulk-clean"]
    Dash --> Inspect["[4] Inspect Path<br/>reparse tag, hardlink siblings"]
    Dash --> Manifests["[5] Link Manifests<br/>backup + restore"]
    Dash --> Settings["[6] Settings & Capabilities<br/>Admin / Developer Mode"]
    Scan -->|"Enter"| Unlink["Safe unlink<br/>(confirmation)"]
    Scan -->|"R / E"| RepairExport["Retarget / export manifest"]
```

## Keybindings

| Key | Action |
| --- | --- |
| `Up` / `Down` | Move highlight one row |
| `PgUp` / `PgDn` | Jump one page |
| `Left` / `Right` | Jump one page (lists are sized to fit the pane; arrows page through them) |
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
6. **`[6]` Settings & Windows Capabilities:** View Admin and Windows Developer Mode status and adjust persistent `config/app.ini` options.
