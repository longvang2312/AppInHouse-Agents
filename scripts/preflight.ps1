<#
.SYNOPSIS
    Generic Preflight Check: verifies Git working tree state, Handoff validation, and the project-configured commands
    in 3 layers: 1. Static/Lint (lintCommand), 2. Build & Test (buildCommand, testCommand with -Test),
    3. End-to-End (e2eCommand with -E2E; skipped when an earlier check failed).
    Safe by design: NEVER runs git reset, git clean, or deletes user changes.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1
    powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1 -Test -RequireCleanWorkingTree
    powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1 -Test -E2E
#>
[CmdletBinding()]
param(
    [switch]$Test,

    [switch]$E2E,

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
$LintCommand  = $config.lintCommand
$BuildCommand = $config.buildCommand
$TestCommand  = $config.testCommand
$E2ECommand   = $config.e2eCommand

# Code of the child process that runs one configured command, passed in $env:HARNESS_COMMAND.
# It may only add a failure, never turn one into a success: a tool can also report it with $host.SetShouldExit(n).
# - SetShouldExit instead of 'exit': 'exit' drops tables of objects that are not printed yet.
# - 'finally' and 'foreach': 'break' in the command must not skip the last check.
# - A script or tool that ends with a multiple of 256 gives 1: Linux keeps only the low 8 bits, so 256 would arrive as 0.
#   Known limit: 'exit 256' or $host.SetShouldExit(256) in the command itself still arrives as 0 on Linux.
# No double quotes in this text: Windows PowerShell removes them when it starts a program.
$isolatedRunner = @'
$ErrorActionPreference = 'Stop'
$global:LASTEXITCODE = 0
$HARNESS_COMMAND = $env:HARNESS_COMMAND
$env:HARNESS_COMMAND = $null
try {
    foreach ($once in 1) {
        try { Invoke-Expression $HARNESS_COMMAND } catch { Write-Host ([string]$_) -ForegroundColor Red; $global:LASTEXITCODE = 1 }
    }
} finally {
    if ($global:LASTEXITCODE -ne 0) { $host.SetShouldExit($(if ($global:LASTEXITCODE % 256) { $global:LASTEXITCODE } else { 1 })) }
}
'@

# Runs one configured command in its own PowerShell process and sets $script:commandExitCode. An 'exit', a 'cd',
# or a missing tool in the command can then not stop or change the checks after it.
# The output is not piped or captured: a pipe would wait for background processes the command leaves behind.
# -Command with plain text, not -EncodedCommand: that makes Windows PowerShell write CLIXML to a redirected stderr.
function Invoke-IsolatedCommand {
    param([string]$Command)
    # With 'Stop', Windows PowerShell fails on the first stderr line when the caller redirects stderr
    $ErrorActionPreference = 'Continue'
    $previousValue = $env:HARNESS_COMMAND
    # The same PowerShell as this one; from PATH when it is not in $PSHOME (e.g. installed as a .NET tool)
    $name = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh' } else { 'powershell' }
    $shell = @("$name.exe", $name | ForEach-Object { Join-Path $PSHOME $_ } | Where-Object { Test-Path $_ -PathType Leaf }) + $name | Select-Object -First 1
    $script:commandExitCode = 1
    try {
        $env:HARNESS_COMMAND = $Command
        & $shell -NoProfile -NonInteractive -Command $isolatedRunner
        $script:commandExitCode = $LASTEXITCODE
    } catch {
        # e.g. the command is longer than the system allows
        Write-Host "$($_.Exception.Message)" -ForegroundColor Red
    } finally {
        $env:HARNESS_COMMAND = $previousValue
    }
}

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

    # 3. Layer 1 - Static/Lint (optional: skipped when lintCommand is empty)
    if (-not [string]::IsNullOrWhiteSpace($LintCommand)) {
        Write-Host "`n[LINT]  $LintCommand" -ForegroundColor Cyan
        Invoke-IsolatedCommand $LintCommand
        if ($commandExitCode -ne 0) {
            Write-Host "[FAIL] Lint failed (exit code $commandExitCode). Code must pass lintCommand from harness.config.json before review. Fix the findings above and run preflight again." -ForegroundColor Red
            $failed = $true
        } else {
            Write-Host "[PASS] Lint clean." -ForegroundColor Green
        }
    }

    # 4. Layer 2 - Build
    if (-not [string]::IsNullOrWhiteSpace($BuildCommand)) {
        Write-Host "`n[BUILD] $BuildCommand" -ForegroundColor Cyan
        Invoke-IsolatedCommand $BuildCommand
        if ($commandExitCode -ne 0) {
            Write-Host "[FAIL] Build failed (exit code $commandExitCode)." -ForegroundColor Red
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

    # 5. Layer 2 - Test (optional -Test)
    if ($Test) {
        if (-not [string]::IsNullOrWhiteSpace($TestCommand)) {
            Write-Host "`n[TEST]  $TestCommand" -ForegroundColor Cyan
            Invoke-IsolatedCommand $TestCommand
            if ($commandExitCode -ne 0) {
                Write-Host "[FAIL] Tests failed (exit code $commandExitCode)." -ForegroundColor Red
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

    # 6. Layer 3 - End-to-End (optional -E2E)
    if ($E2E) {
        if ([string]::IsNullOrWhiteSpace($E2ECommand)) {
            if ($isTemplateMode) {
                Write-Host "`n[WARN] e2eCommand is not configured in harness.config.json (Template Mode: skipped)." -ForegroundColor Yellow
                $skippedSteps.Add('E2E')
            } else {
                Write-Host "`n[FAIL] e2eCommand is not configured in harness.config.json (required with -E2E outside Template Mode). Set e2eCommand, or run preflight without -E2E." -ForegroundColor Red
                $failed = $true
            }
        } elseif ($failed) {
            Write-Host "`n[SKIP] End-to-end tests were not run because an earlier check failed. Fix it and run preflight -E2E again." -ForegroundColor Yellow
        } else {
            Write-Host "`n[E2E]   $E2ECommand" -ForegroundColor Cyan
            Invoke-IsolatedCommand $E2ECommand
            if ($commandExitCode -ne 0) {
                Write-Host "[FAIL] End-to-end tests failed (exit code $commandExitCode). The user flows in e2eCommand must work before release. Fix the failures above and run preflight -E2E again." -ForegroundColor Red
                $failed = $true
            } else {
                Write-Host "[PASS] End-to-end tests passed." -ForegroundColor Green
            }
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
