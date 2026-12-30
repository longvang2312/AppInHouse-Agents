<#
.SYNOPSIS
    All checks of a task with one command. Has no rules of its own: it runs the existing scripts one after another, also
    when an earlier one failed, and passes only when every one of them passed.
    - Default: check-adapters, verify-features, status (-CheckProgress), validate-handoff (owned_paths and commits), preflight -Test.
    - -Quick: only validate-handoff. No build and no tests, so it is fast enough for the Stop hook.
    - -RequireApproved: pass -RequireApproved to validate-handoff and -Strict to status -CheckProgress.
    CI keeps one step per script instead, so a failed step is visible on its own.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\verify.ps1
    powershell -ExecutionPolicy Bypass -File .harness\scripts\verify.ps1 -E2E
    powershell -ExecutionPolicy Bypass -File .harness\scripts\verify.ps1 -RequireApproved
    powershell -ExecutionPolicy Bypass -File .harness\scripts\verify.ps1 -Quick
#>
[CmdletBinding()]
param(
    [switch]$Quick,

    # Also run e2eCommand
    [switch]$E2E,

    # Merge-gate mode: require APPROVED handoffs and strict progress.md sync
    [switch]$RequireApproved,

    [string]$BaseRef = ''
)

$ErrorActionPreference = 'Stop'
if ($Quick -and $E2E) {
    Write-Host '[FAIL] -Quick runs no tests, so it cannot be used together with -E2E.' -ForegroundColor Red
    exit 1
}
$base = if ([string]::IsNullOrWhiteSpace($BaseRef)) { @{} } else { @{ BaseRef = $BaseRef } }

$checks = @(
    if (-not $Quick) {
        @{ Script = 'check-adapters.ps1'; Arguments = @{} }
        @{ Script = 'verify-features.ps1'; Arguments = @{} }
        @{ Script = 'status.ps1'; Arguments = @{ CheckProgress = $true; Strict = [bool]$RequireApproved } }
    }
    @{ Script = 'validate-handoff.ps1'; Arguments = @{ CheckGitDiff = $true; CheckCommit = $true; RequireApproved = [bool]$RequireApproved } + $base }
    if (-not $Quick) { @{ Script = 'preflight.ps1'; Arguments = @{ Test = $true; E2E = [bool]$E2E } + $base } }
)

$failed = New-Object System.Collections.Generic.List[string]
foreach ($check in $checks) {
    $arguments = $check.Arguments
    $global:LASTEXITCODE = 1 # a script that ends without an exit code of its own did not pass
    try {
        & (Join-Path $PSScriptRoot $check.Script) @arguments
        if ($LASTEXITCODE -ne 0) { $failed.Add($check.Script) }
    } catch {
        Write-Host "[FAIL] $($check.Script) stopped with an error: $_" -ForegroundColor Red
        $failed.Add($check.Script)
    }
}

if ($failed.Count -gt 0) {
    Write-Host "`nVerification FAILED: $($failed -join ', '). See the messages above." -ForegroundColor Red
    exit 1
}
Write-Host "`nVerification PASSED ($($checks.Count) of $($checks.Count) checks)." -ForegroundColor Green
exit 0
