# ── 4. Theme Helpers ────────────────────────────────────────────────────────
Write-Host '[4] Theme & TUI Helpers' -ForegroundColor Yellow
$g = Get-TuiGlyphs
Assert-Test -Name 'Get-TuiGlyphs returns box-drawing set' -Condition (-not [string]::IsNullOrEmpty($g.TL) -and -not [string]::IsNullOrEmpty($g.Arr))
$versionText = (Get-Content -LiteralPath (Join-Path $repoRoot 'VERSION') -Raw).Trim()
Assert-Test -Name 'VERSION is the single well-formed version source' -Condition ($versionText -match '^\d+\.\d+\.\d+$') -Detail "Got: '$versionText'"
Assert-Test -Name 'Format-TruncatedText left truncation respects MaxLength' -Condition ((Format-TruncatedText -Text 'C:\Very\Long\Path\To\Link' -MaxLength 14 -FromLeft).Length -eq 14)
Assert-Test -Name 'Get-LinkBadgeColor maps BROKEN to Red' -Condition ((Get-LinkBadgeColor -Badge 'BROKEN') -eq [ConsoleColor]::Red)

