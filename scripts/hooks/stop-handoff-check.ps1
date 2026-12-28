<#
.SYNOPSIS
    Stop Hook: Reminds the agent to update Handoff & PROGRESS.md if uncommitted changes exist.
#>
$ErrorActionPreference = 'SilentlyContinue'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

if (Test-Path (Join-Path $repoRoot '.git')) {
    $dirty = @(& git -C $repoRoot status --short)
    if ($dirty.Count -gt 0) {
        $hasHandoff = $dirty | Where-Object { $_ -match 'docs/handoffs/' }
        if (-not $hasHandoff) {
            Write-Host "[REMINDER] $($dirty.Count) uncommitted file(s) detected without a Handoff update. Run scripts/preflight.ps1 and update Section 4/5 before ending the session." -ForegroundColor Yellow
        }
    }
}
exit 0
