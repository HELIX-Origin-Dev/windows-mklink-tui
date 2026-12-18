---
title: "Windows MKLink TUI Documentation"
description: "User and developer documentation for Windows MKLink TUI — compact PowerShell 5.1 & 7+ TUI and CLI for native Windows mklink (Symlinks, Junctions, and Hardlinks)."
permalink: /
layout: docs
book: docs
modal: false
hero:
  eyebrow: HELIX Origin • Documentation
  title: "Windows MKLink TUI"
  lead: "Windows MKLink TUI is a compact, keyboard-driven PowerShell 5.1 & 7+ TUI and CLI built by HELIX Origin for managing every feature of the native Windows mklink command safely."
  actions:
    - label: "Getting Started"
      url: /user/getting-started/
      style: primary
    - label: GitHub Repository
      url: https://github.com/HELIX-Origin-Dev/windows-mklink-tui
---

**Windows MKLink TUI** is a compact, keyboard-driven **PowerShell 5.1 & 7+ TUI and CLI** built by **HELIX Origin** for managing every feature of the native Windows **`mklink`** command safely.

Working directly with `cmd /c mklink` can be error-prone—it is easy to swap the `<Link>` and `<Target>` arguments, hit silent privilege errors, create dangling links, or accidentally delete a target directory's contents when trying to remove a junction. Windows MKLink TUI eliminates those hazards with pre-flight validation, live command previews, broken-link auditing, rollback-safe retargeting, JSON manifest backups, and target-preserving link removal.

```mermaid
flowchart LR
    Create["Create wizard<br/>(link type + paths)"] --> Preflight["Pre-flight checks<br/>(privileges, target kind,<br/>volume rules)"]
    Preflight --> Preview["Live command preview<br/>(exact mklink line)"]
    Preview --> Exec["Execute mklink"]
    Scan["Scan folder"] --> Audit["Broken-link audit"]
    Audit --> Repair["Repair / retarget<br/>(rollback-safe)"]
    Scan --> Manifest["Export JSON manifest<br/>(backup + restore)"]
```

> [!TIP]
> The preview is the point: you always see the exact `mklink` command line — with `<Link>` and `<Target>` already validated — before anything touches the filesystem.

![Windows MKLink TUI — three-pane dashboard](/assets/img/tui-preview.png)
## Supported `mklink` Modes

| Link Type | Native Flag | Target Kind | Privileges Required | Scope |
| --- | --- | --- | --- | --- |
| **Directory Junction** | `/J` | Directory | Standard user | Local NTFS / ReFS volumes |
| **Directory Symlink** | `/D` | Directory | Admin **or** Windows Developer Mode | Local, relative, or UNC paths |
| **File Symlink** | *(none)* | File | Admin **or** Windows Developer Mode | Local, relative, or UNC paths |
| **File Hardlink** | `/H` | File | Standard user | Same NTFS volume only |

## Where to Start

- **New users:** Read [Getting Started](/user/getting-started/) and [Link Types & Pre-Flight Rules](/user/link-types/).
- **Daily workflows:** Explore [TUI Navigation & Views](/user/tui/) and [Headless CLI Reference](/user/cli-reference/).
- **Contributors:** See [Architecture & Native Interop](/developer/architecture/) and [Testing & CI](/developer/testing-and-ci/).
