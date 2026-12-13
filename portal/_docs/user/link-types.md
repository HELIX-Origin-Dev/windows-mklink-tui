---
title: "Link Types & Pre-Flight Rules"
description: "Before executing native cmd.exe /d /c mklink, Windows MKLink TUI runs Test-MklinkPreconditions to catch invalid combinations before anything touches disk."
slug: "user/link-types"
category: "User"
weight: 2
---

Before executing native `cmd.exe /d /c mklink`, Windows MKLink TUI runs `Test-MklinkPreconditions` to catch invalid combinations before anything touches disk.

```mermaid
flowchart TD
    A["Link Type + Link Path + Target Path"] --> B{"Type == Symlink?"}
    B -- Yes --> C{"Admin or Dev Mode?"}
    C -- No --> X["BLOCKED: Need Admin or Dev Mode"]
    B -- No --> D{"Type == Junction (/J)?"}
    C -- Yes --> E{"Parent exists & Link unused?"}
    D -- Yes --> F{"Local NTFS Dir Target?"}
    F -- No --> X2["BLOCKED: Local NTFS Dir Required"]
    F -- Yes --> E
    D -- No --> G{"Hardlink (/H): Same NTFS Vol File?"}
    G -- No --> X3["BLOCKED: Same NTFS Volume File Required"]
    G -- Yes --> E
    E -- No --> X4["BLOCKED: Collision or Missing Parent"]
    E -- Yes --> OK["READY: Execute Native mklink"]
```

## Choosing the Right Link Type

- **Use Directory Junction (`/J`)** when linking one local folder to another on Windows (e.g., moving large game folders, SDK caches, or `node_modules` to a secondary SSD). Junctions work without Administrator privileges and are transparently resolved by nearly all Windows apps.
- **Use Directory Symlink (`/D`)** when you need **relative targets** (`..\shared\assets`) or **UNC network share targets** (`\\nas\media`).
- **Use File Symlink** when pointing to a single file across drives, relative paths, or network shares.
- **Use File Hardlink (`/H`)** when you want two directory entries on the **same NTFS volume** sharing the exact same underlying file data (deleting one entry keeps the file intact until the last hardlink is removed).
