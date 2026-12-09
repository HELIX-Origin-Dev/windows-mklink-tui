# Security Policy

## Filesystem Safety Guarantees

Windows MKLink TUI operates directly on NTFS reparse points and hardlinks, where careless scripts can accidentally delete target directory trees or overwrite real data. To prevent data loss:

- **Target-Preserving Unlinking:** `Remove-MklinkEntrySafe` verifies that the path is a real symlink, junction, or hardlink (`LinkCount > 1`), refuses to touch regular files/directories, and unlinks directory links exclusively via non-recursive `[System.IO.Directory]::Delete($path, $false)` (`RemoveDirectoryW`).
- **Pre-Flight Validation:** Before invoking native `cmd.exe /d /c mklink`, `Test-MklinkPreconditions` verifies target/link type compatibility, volume/NTFS rules, UNC constraints, self-link prevention, and Admin/Developer Mode permissions.
- **No Overwriting Real Data:** Even with `-ForceReplace`, existing regular files or directories are never deleted.
- **Loop-Safe Scanning:** Recursive directory scanners never traverse inside reparse-point directories.
- **Automatic Manifest Backups:** Saves JSON link manifests before bulk unlinking or retargeting.

## Reporting a Vulnerability

If you discover a safety bug—such as a case where link removal could affect target files, command-quoting injection in `mklink` invocation, or privilege handling issues—please report it privately via [GitHub Security Advisories](https://github.com/HELIX-Origin-Dev/windows-mklink-tui/security/advisories/new).
