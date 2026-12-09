# Contributing to Windows MKLink TUI

Thank you for contributing to **Windows MKLink TUI** by **HELIX Origin**.

## Compatibility & Safety Requirements

Every PowerShell file (`.ps1` and `.psm1`) **must** run cleanly on both:

- **Windows PowerShell 5.1** (`Desktop` edition)
- **PowerShell 7+** (`Core` edition)

Rules:

- Do **not** use PowerShell 7-only operators (`??`, `??=`, `?:`, `&&`, `||`, `ForEach-Object -Parallel`).
- Keep `Set-StrictMode -Version Latest` enabled in every script and module.
- **Never** use `Remove-Item -Recurse` on symbolic links or directory junctions—always route link deletion through `Remove-MklinkEntrySafe`, which uses non-recursive `[System.IO.Directory]::Delete($path, $false)` so target files can never be deleted.
- Always skip reparse points during recursive directory scans to prevent infinite directory loops.

## Running Tests Locally

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1
```

## Pull Request Checklist

1. Keep changes modular under `src/Core` or `src/UI`.
2. Add or update automated assertions in `tests/Run-Tests.ps1`.
3. Update `docs/` and `CHANGELOG.md` (under `[Unreleased]`) when user-facing behavior changes.
4. Confirm CI passes on both Windows PowerShell 5.1 and PowerShell 7+.
