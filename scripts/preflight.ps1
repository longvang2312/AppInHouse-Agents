<#
.SYNOPSIS
    Generic Preflight Check (v2.1): verifies 01_Input/ immutability, Git working tree,
    Handoff validation, CleanExit, and project-configured Build and Test commands.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1
    powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1 -Test -CleanExit
#>
[CmdletBinding()]
param(
    [switch]$Test,
    [switch]$CleanExit
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot

# === CONFIGURE FOR YOUR PROJECT ===
$BuildCommand = ''   # e.g., 'dotnet build --no-incremental' or 'npm run build'
$TestCommand  = ''   # e.g., 'dotnet test --no-build' or 'npm test'
# ==================================

try {
    Write-Host "=== Coding Agent v2.1 Preflight ===" -ForegroundColor Cyan
    $failed = $false

    # 1. Git working tree & 01_Input/ read-only verification
    if (Test-Path (Join-Path $repoRoot '.git')) {
        $branch = (& git branch --show-current 2>&1)
        $dirty  = @(& git status --short)
        Write-Host "Branch : $branch"

        $inputDirty = @($dirty | Where-Object { $_ -imatch '\s01_Input/' })
        if ($inputDirty.Count -gt 0) {
            Write-Host "[FAIL] 01_Input/ is READ-ONLY! Detected unauthorized changes:" -ForegroundColor Red
            $inputDirty | ForEach-Object { Write-Host "       $_" -ForegroundColor Red }
            $failed = $true
        } else {
            Write-Host "Input  : 01_Input/ untouched (OK)" -ForegroundColor Green
        }

        if ($dirty.Count -gt 0) {
            $color = if ($CleanExit) { 'Red' } else { 'Yellow' }
            Write-Host "Dirty  : $($dirty.Count) modified/untracked path(s)" -ForegroundColor $color
            if ($CleanExit) {
                $dirty | ForEach-Object { Write-Host "         $_" -ForegroundColor Red }
                Write-Host "[FAIL] -CleanExit requires a spotless working tree." -ForegroundColor Red
                $failed = $true
            }
        } else {
            Write-Host "Dirty  : clean" -ForegroundColor Green
        }
    } else {
        Write-Host "Git    : not initialized (.git not found)" -ForegroundColor Yellow
    }

    # 2. Handoff schema & state-machine validation
    $validateScript = Join-Path $PSScriptRoot 'validate-handoff.ps1'
    if (Test-Path $validateScript) {
        Write-Host "`n[CHECK] Validating Handoffs..." -ForegroundColor Cyan
        & $validateScript
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[FAIL] Handoff validation failed." -ForegroundColor Red
            $failed = $true
        }
    }

    # 3. Build check
    if (-not [string]::IsNullOrWhiteSpace($BuildCommand)) {
        Write-Host "`n[BUILD] $BuildCommand" -ForegroundColor Cyan
        Invoke-Expression $BuildCommand
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[FAIL] Build failed." -ForegroundColor Red
            $failed = $true
        } else {
            Write-Host "[PASS] Build clean." -ForegroundColor Green
        }
    } else {
        Write-Host "`n[SKIP] `$BuildCommand is not configured in scripts/preflight.ps1" -ForegroundColor Yellow
    }

    # 4. Test check (optional -Test)
    if ($Test) {
        if (-not [string]::IsNullOrWhiteSpace($TestCommand)) {
            Write-Host "`n[TEST]  $TestCommand" -ForegroundColor Cyan
            Invoke-Expression $TestCommand
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[FAIL] Tests failed." -ForegroundColor Red
                $failed = $true
            } else {
                Write-Host "[PASS] All tests passed." -ForegroundColor Green
            }
        } else {
            Write-Host "[SKIP] `$TestCommand is not configured in scripts/preflight.ps1" -ForegroundColor Yellow
        }
    }

    if ($failed) {
        Write-Host "`nPreflight FAILED." -ForegroundColor Red
        exit 1
    }
    Write-Host "`nPreflight PASSED." -ForegroundColor Green
}
finally {
    Pop-Location
}
