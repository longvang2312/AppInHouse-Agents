<#
.SYNOPSIS
    One-command workspace bootstrapper:
    1. Syncs local IDE skill adapters (.agents/skills, .claude/skills, .cursor/skills, .github/skills).
    2. Runs adapter smoke verification (check-adapters.ps1).
    3. Runs preflight validation (preflight.ps1).
    4. Reminds of project knowledge placeholders and of an empty buildCommand/testCommand (information only).
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\init.ps1
#>
[CmdletBinding()]
param(
    [string[]]$ExtraSkillDirs = @()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\harness-paths.ps1')
. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')
$repoRoot = $HarnessRoot

$version = (Get-Content -Path (Join-Path $HarnessRoot $HarnessPaths.Version) -Raw).Trim()
Write-Host "=== AppInHouse-Agents v$version Workspace Init ===" -ForegroundColor Cyan

# 1. Sync all IDE skill adapters
Write-Host "`n[1/3] Syncing IDE skill adapters..." -ForegroundColor Cyan
if ($ExtraSkillDirs.Count -gt 0) {
    & (Join-Path $PSScriptRoot 'sync-adapters.ps1') -Sync -ExtraSkillDirs $ExtraSkillDirs
} else {
    & (Join-Path $PSScriptRoot 'sync-adapters.ps1') -Sync
}
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# 2. Verify all adapters
Write-Host "`n[2/3] Verifying IDE adapters..." -ForegroundColor Cyan
if ($ExtraSkillDirs.Count -gt 0) {
    & (Join-Path $PSScriptRoot 'check-adapters.ps1') -ExtraSkillDirs $ExtraSkillDirs
} else {
    & (Join-Path $PSScriptRoot 'check-adapters.ps1')
}
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# 3. Run Preflight
Write-Host "`n[3/3] Running Preflight..." -ForegroundColor Cyan
& (Join-Path $PSScriptRoot 'preflight.ps1')
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# 4. Friendly onboarding check for template placeholders
$overview = Join-Path $repoRoot $HarnessPaths.Overview
if ((Test-Path $overview) -and ((Get-Content -Path $overview -Raw -Encoding UTF8) -match '<Project Name>')) {
    Write-Host "`n[TODO] Fill in $($HarnessPaths.Overview) and $($HarnessPaths.TechStack), including its readiness checklist, before you leave Template Mode." -ForegroundColor Yellow
}

# 5. Commands still missing in .harness/config.json. Information only: preflight decides what fails.
$config = Get-HarnessConfig -Root $repoRoot
$missing = @(@('buildCommand', 'testCommand') | Where-Object { -not $config[$_] })
if ($missing.Count -gt 0) {
    Write-Host "`n[TODO] Not set in $($HarnessPaths.Config): $($missing -join ', '). Outside Template Mode, preflight fails without buildCommand, and with -Test also without testCommand." -ForegroundColor Yellow
}

Write-Host "`nWorkspace initialization complete." -ForegroundColor Green
exit 0
