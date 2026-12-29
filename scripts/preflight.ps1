<#
.SYNOPSIS
    Generic Preflight Check: verifies Git working tree state, Handoff validation, and project-configured Build and Test commands.
    Safe by design: NEVER runs git reset, git clean, or deletes user changes.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1
    powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1 -Test -RequireCleanWorkingTree
#>
[CmdletBinding()]
param(
    [switch]$Test,

    [Alias('CleanExit')]
    [switch]$RequireCleanWorkingTree,

    [string]$BaseRef = ''
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot

. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')

# Project-specific commands live in harness.config.json, so harness updates never overwrite them
$config = Get-HarnessConfig -Root $repoRoot
$BuildCommand = $config.buildCommand
$TestCommand  = $config.testCommand

try {
    Write-Host "=== Coding Agent Preflight ===" -ForegroundColor Cyan
    $failed = $false
    $skippedSteps = New-Object System.Collections.Generic.List[string]
    $templateRefs = if ([string]::IsNullOrWhiteSpace($BaseRef)) { @("origin/$($config.mainBranch)", $config.mainBranch) } else { @($BaseRef) }
    $isTemplateMode = Test-TemplateMode -Root $repoRoot -BaseRefs $templateRefs
    # 1. Git working tree
    if (Test-Path (Join-Path $repoRoot '.git')) {
        $branch  = (& git branch --show-current 2>&1)
        $headSha = (Invoke-GitQuiet rev-parse --short HEAD)
        $dirty   = @(& git status --porcelain -uall)
        Write-Host "Branch : $branch (HEAD: $headSha)"

        if (-not [string]::IsNullOrWhiteSpace($BaseRef)) {
            $null = Invoke-GitQuiet rev-parse --verify $BaseRef
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[FAIL] BaseRef '$BaseRef' does not exist in Git." -ForegroundColor Red
                $failed = $true
            }
        }

        if ($dirty.Count -gt 0) {
            $color = if ($RequireCleanWorkingTree) { 'Red' } else { 'Yellow' }
            Write-Host "Dirty  : $($dirty.Count) modified/untracked path(s)" -ForegroundColor $color
            if ($RequireCleanWorkingTree) {
                $dirty | ForEach-Object { Write-Host "         $_" -ForegroundColor Red }
                Write-Host "[FAIL] -RequireCleanWorkingTree requires a clean working tree (no files were auto-modified)." -ForegroundColor Red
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
        $global:LASTEXITCODE = 0
        Invoke-Expression $BuildCommand
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[FAIL] Build failed." -ForegroundColor Red
            $failed = $true
        } else {
            Write-Host "[PASS] Build clean." -ForegroundColor Green
        }
    } elseif ($isTemplateMode) {
        Write-Host "`n[WARN] buildCommand is not configured in harness.config.json (Template Mode: skipped)." -ForegroundColor Yellow
        $skippedSteps.Add('Build')
    } else {
        Write-Host "`n[FAIL] buildCommand is not configured in harness.config.json (required outside Template Mode)." -ForegroundColor Red
        $failed = $true
    }

    # 4. Test check (optional -Test)
    if ($Test) {
        if (-not [string]::IsNullOrWhiteSpace($TestCommand)) {
            Write-Host "`n[TEST]  $TestCommand" -ForegroundColor Cyan
            $global:LASTEXITCODE = 0
            Invoke-Expression $TestCommand
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[FAIL] Tests failed." -ForegroundColor Red
                $failed = $true
            } else {
                Write-Host "[PASS] All tests passed." -ForegroundColor Green
            }
        } elseif ($isTemplateMode) {
            Write-Host "[WARN] testCommand is not configured in harness.config.json (Template Mode: skipped)." -ForegroundColor Yellow
            $skippedSteps.Add('Test')
        } else {
            Write-Host "[FAIL] testCommand is not configured in harness.config.json (required with -Test outside Template Mode)." -ForegroundColor Red
            $failed = $true
        }
    }

    if ($failed) {
        Write-Host "`nPreflight FAILED." -ForegroundColor Red
        exit 1
    }
    if ($skippedSteps.Count -gt 0) {
        Write-Host "`nPreflight PASSED WITH WARNINGS (skipped: $($skippedSteps -join ', '))." -ForegroundColor Yellow
        exit 0
    }
    Write-Host "`nPreflight PASSED." -ForegroundColor Green
    exit 0
}
finally {
    Pop-Location
}
