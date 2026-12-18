# ── 5. Hidden Elevated Worker (minimized separate process, piped progress) ──
# Start-Process is stubbed: this suite must never trigger a real UAC
# prompt (org rule). The stub plays the elevated worker: it reads the
# plan file, writes one progress line and the result JSON the parent
# then merges.
Write-Host '[5] Hidden Elevated Worker' -ForegroundColor Yellow

$script:capturedStart = $null
$script:workerPlanSeen = $null
function Start-Process {
    param([string]$FilePath, [string]$ArgumentList, [string]$Verb, [string]$WindowStyle, [switch]$Wait, [switch]$PassThru)
    $script:capturedStart = @{ FilePath = $FilePath; ArgumentList = $ArgumentList; Verb = $Verb; WindowStyle = $WindowStyle }
    if ($ArgumentList -like '*-ElevatedWorker*') {
        $quoted = [regex]::Matches($ArgumentList, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value }
        $planPath = $quoted | Where-Object { $_ -like '*mklink-elev-plan-*' } | Select-Object -First 1
        $resultPath = $quoted | Where-Object { $_ -like '*mklink-elev-result-*' } | Select-Object -First 1
        $progressPath = $quoted | Where-Object { $_ -like '*mklink-elev-progress-*' } | Select-Object -First 1
        $script:workerPlanSeen = Get-Content -LiteralPath $planPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($progressPath) {
            [pscustomobject]@{ pct = 0; status = 'Running NewEntry elevated...'; detail = '' } |
                ConvertTo-Json -Compress | Set-Content -LiteralPath $progressPath -Encoding UTF8
        }
        @{ Success = $true; Return = @{ Success = $true; ExitCode = 0; Output = 'worker created link'; Command = 'mklink /D "C:\link" "C:\target"' } } |
            ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $resultPath -Encoding UTF8
        return [pscustomobject]@{ ExitCode = 0; HasExited = $true }
    }
    return [pscustomobject]@{ ExitCode = 0; HasExited = $true }
}

$script:workerCbSeen = @()
$workerCb = {
    param($pct, $status, $detailPath)
    $script:workerCbSeen += "$pct|$status|$detailPath"
}

# Helper level: minimized launch, plan out, progress piped, result merged.
$directReturn = Invoke-MklinkElevatedWorker -Op 'NewEntry' -Plan @{ LinkType = 'DirSymlink'; LinkPath = 'C:\link'; TargetPath = 'C:\target' } -ProgressCallback $workerCb
Assert-Test -Name 'Hidden worker launches minimized with RunAs' -Condition ($script:capturedStart.WindowStyle -eq 'Minimized' -and $script:capturedStart.Verb -eq 'RunAs')
Assert-Test -Name 'Hidden worker receives the full plan via temp file' -Condition ([string]$script:workerPlanSeen.LinkType -eq 'DirSymlink' -and [string]$script:workerPlanSeen.LinkPath -eq 'C:\link')
Assert-Test -Name 'Worker progress piped back to parent callback' -Condition (@($script:workerCbSeen) -contains '0|Running NewEntry elevated...|')
Assert-Test -Name 'Hidden worker result merges back to parent' -Condition ([bool]$directReturn.Success -and [string]$directReturn.Output -eq 'worker created link')

# Engine level: New-MklinkEntry for a symlink from a token that cannot
# create symlinks delegates to the hidden worker (probe-first).
$capsStub = Get-MklinkCapabilityStatus
if (-not $capsStub.CanCreateSymlink) {
    $probeScratch = Join-Path ([IO.Path]::GetTempPath()) ("mklink-worker-probe-" + $PID)
    try {
        New-Item -ItemType Directory -Path $probeScratch -Force | Out-Null
        $targetDir = Join-Path $probeScratch 'target'
        New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
        $linkPath = Join-Path $probeScratch 'linkdir'
        $delegated = New-MklinkEntry -LinkType 'DirSymlink' -LinkPath $linkPath -TargetPath $targetDir
        Assert-Test -Name 'Symlink create without privilege delegates to hidden worker' -Condition ([bool]$delegated.Success -and [string]$delegated.Output -eq 'worker created link')
    } finally {
        if (Test-Path -LiteralPath $probeScratch) { Remove-Item -LiteralPath $probeScratch -Recurse -Force }
    }
} else {
    Assert-Test -Name 'Symlink create without privilege delegates to hidden worker (skipped: host can create symlinks)' -Condition $true
}

$leftovers = @(Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Filter 'mklink-elev-*' -ErrorAction SilentlyContinue)
Assert-Test -Name 'Hidden worker temp files cleaned up' -Condition ($leftovers.Count -eq 0)
