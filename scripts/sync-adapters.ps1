<#
.SYNOPSIS
    One-way sync from the single source of truth (.agent/skills/) plus optional external skill
    directories (-ExtraSkillDirs or .agent/local.config.json) to IDE auto-discovery folders
    (.agents/skills, .claude/skills, .cursor/skills, .github/skills).
    NEVER edit files directly inside synced adapter folders.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1
    powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -ExtraSkillDirs "D:\Shared-Skills","D:\Temp-Skills"
    powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -Targets agents,claude,cursor,github
#>
[CmdletBinding()]
param(
    [ValidateSet('agents', 'claude', 'cursor', 'github')]
    [string[]]$Targets = @('agents', 'claude', 'cursor', 'github'),

    [string[]]$ExtraSkillDirs = @()
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$sourceSkills = Join-Path $repoRoot '.agent\skills'
$localConfigPath = Join-Path $repoRoot '.agent\local.config.json'

if (-not (Test-Path $sourceSkills)) {
    throw "Source skills folder not found: $sourceSkills"
}

# Merge external skill directories from .agent/local.config.json (gitignored) + -ExtraSkillDirs param
$allExtraDirs = New-Object System.Collections.Generic.List[string]
if (Test-Path $localConfigPath) {
    try {
        $cfg = Get-Content -Path $localConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($cfg.extraSkillDirs) {
            foreach ($d in $cfg.extraSkillDirs) {
                if (-not [string]::IsNullOrWhiteSpace($d)) { $allExtraDirs.Add($d) }
            }
        }
    } catch {
        Write-Host "[WARN] Failed to parse .agent/local.config.json: $_" -ForegroundColor Yellow
    }
}
foreach ($d in $ExtraSkillDirs) {
    if (-not [string]::IsNullOrWhiteSpace($d) -and -not $allExtraDirs.Contains($d)) {
        $allExtraDirs.Add($d)
    }
}

$targetMap = @{
    'agents' = Join-Path $repoRoot '.agents\skills'
    'claude' = Join-Path $repoRoot '.claude\skills'
    'cursor' = Join-Path $repoRoot '.cursor\skills'
    'github' = Join-Path $repoRoot '.github\skills'
}

Write-Host "=== Sync Skills Adapter (Core: .agent/skills/ + External Dirs) ===" -ForegroundColor Cyan

foreach ($t in $Targets) {
    $dest = $targetMap[$t]
    if (Test-Path $dest) {
        Remove-Item -Path $dest -Recurse -Force
    }
    New-Item -ItemType Directory -Path $dest -Force | Out-Null

    # 1. Copy core project skills first
    $coreSkillNames = @()
    Get-ChildItem -Path $sourceSkills -Directory | ForEach-Object {
        Copy-Item -Path $_.FullName -Destination (Join-Path $dest $_.Name) -Recurse -Force
        $coreSkillNames += $_.Name
    }

    # 2. Overlay external/temporary skills (core project skills take precedence on name collision)
    $extCount = 0
    foreach ($extDir in $allExtraDirs) {
        if (-not (Test-Path $extDir)) {
            Write-Host "[WARN] Extra skill dir not found (skipped): $extDir" -ForegroundColor Yellow
            continue
        }
        Get-ChildItem -Path $extDir -Directory | ForEach-Object {
            if ($coreSkillNames -contains $_.Name) {
                Write-Host "[SKIP] External skill '$($_.Name)' skipped (core project skill takes precedence)." -ForegroundColor Yellow
            } else {
                Copy-Item -Path $_.FullName -Destination (Join-Path $dest $_.Name) -Recurse -Force
                $extCount++
            }
        }
    }

    $total = (Get-ChildItem -Path $dest -Directory).Count
    Write-Host "[SYNC] -> $dest ($total total: $($coreSkillNames.Count) core + $extCount external)" -ForegroundColor Green
}

Write-Host "Done. Edit core skills in .agent/skills/ or configure external paths in .agent/local.config.json." -ForegroundColor Cyan
