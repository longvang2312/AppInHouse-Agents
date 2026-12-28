<#
.SYNOPSIS
    Validates SKILL.md files in .agent/skills/ (and optional external dirs) and performs a
    one-way sync to IDE auto-discovery folders (.agents/skills, .claude/skills, .cursor/skills, .github/skills).
    Supports explicit -Sync and -Check modes (defaults to -Sync when neither is specified).
    Note: .github/skills/ is committed to Git for GitHub Copilot cloud/CI and receives CORE skills ONLY.
          External skills (local.config.json / -ExtraSkillDirs) are synced ONLY to local gitignored mirrors.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -Sync
    powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -Check
    powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -Check -Targets github
    powershell -ExecutionPolicy Bypass -File scripts\sync-adapters.ps1 -Sync -ExtraSkillDirs "D:\Shared-Skills"
#>
[CmdletBinding()]
param(
    [ValidateSet('agents', 'claude', 'cursor', 'github')]
    [string[]]$Targets = @('agents', 'claude', 'cursor', 'github'),

    [string[]]$ExtraSkillDirs = @(),

    [switch]$Sync,
    [switch]$Check
)

$ErrorActionPreference = 'Stop'
if ($Sync -and $Check) {
    throw "Cannot combine -Sync and -Check in the same invocation. Run one mode at a time."
}
if (-not $Check) {
    $Sync = $true
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$sourceSkills = Join-Path $repoRoot '.agent\skills'
$localConfigPath = Join-Path $repoRoot '.agent\local.config.json'

if (-not (Test-Path $sourceSkills)) {
    throw "Source skills folder not found: $sourceSkills"
}

function Get-NormalizedContentHash {
    param([string]$FilePath)
    $text = (Get-Content -Path $FilePath -Raw -Encoding UTF8) -replace "`r`n", "`n"
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '')
    } finally {
        $sha.Dispose()
    }
}

function Test-ValidSkillDir {
    param([string]$DirPath)
    $skillFile = Join-Path $DirPath 'SKILL.md'
    if (-not (Test-Path $skillFile)) {
        return "Missing SKILL.md in '$DirPath'"
    }
    $raw = Get-Content -Path $skillFile -Raw -Encoding UTF8
    if ($raw -notmatch '(?s)\A---\r?\n(.*?)\r?\n---') {
        return "Missing YAML frontmatter in '$skillFile'"
    }
    $yaml = $Matches[1]
    if ($yaml -notmatch '(?m)^name\s*:\s*\S+') {
        return "Missing 'name' in frontmatter of '$skillFile'"
    }
    if ($yaml -notmatch '(?m)^description\s*:\s*\S+') {
        return "Missing 'description' in frontmatter of '$skillFile'"
    }
    return $null
}

# Build authoritative maps:
# - $coreSkillMap: core skills in .agent/skills/ (used for ALL targets, and EXCLUSIVELY for 'github')
# - $localSkillMap: core + external skills (used ONLY for local gitignored mirrors: agents, claude, cursor)
$coreSkillMap = [ordered]@{}
$localSkillMap = [ordered]@{}
$validationErrors = New-Object System.Collections.Generic.List[string]

Get-ChildItem -Path $sourceSkills -Directory | Sort-Object Name | ForEach-Object {
    $err = Test-ValidSkillDir -DirPath $_.FullName
    if ($err) {
        $validationErrors.Add($err)
    } else {
        $coreSkillMap[$_.Name] = $_.FullName
        $localSkillMap[$_.Name] = $_.FullName
    }
}

# Merge external skill directories (local.config.json + -ExtraSkillDirs) for local mirrors only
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

$coreCount = $coreSkillMap.Count
$extCount = 0
foreach ($extDir in $allExtraDirs) {
    if (-not (Test-Path $extDir)) {
        Write-Host "[WARN] Extra skill dir not found (skipped): $extDir" -ForegroundColor Yellow
        continue
    }
    Get-ChildItem -Path $extDir -Directory | Sort-Object Name | ForEach-Object {
        if ($localSkillMap.Contains($_.Name)) {
            Write-Host "[SKIP] External skill '$($_.Name)' skipped (core project skill takes precedence)." -ForegroundColor Yellow
        } else {
            $err = Test-ValidSkillDir -DirPath $_.FullName
            if ($err) {
                $validationErrors.Add($err)
            } else {
                $localSkillMap[$_.Name] = $_.FullName
                $extCount++
            }
        }
    }
}

if ($validationErrors.Count -gt 0) {
    Write-Host "=== Skill Validation FAILED ===" -ForegroundColor Red
    foreach ($e in $validationErrors) { Write-Host "  - $e" -ForegroundColor Red }
    exit 1
}

$targetMap = @{
    'agents' = Join-Path $repoRoot '.agents\skills'
    'claude' = Join-Path $repoRoot '.claude\skills'
    'cursor' = Join-Path $repoRoot '.cursor\skills'
    'github' = Join-Path $repoRoot '.github\skills'
}

if ($Check) {
    Write-Host "=== Check Skills Sync & Schema (Core: $coreCount | External: $extCount | Targets: $($Targets -join ', ')) ===" -ForegroundColor Cyan
    $driftCount = 0
    foreach ($t in $Targets) {
        $dest = $targetMap[$t]
        $expectedMap = if ($t -eq 'github') { $coreSkillMap } else { $localSkillMap }
        $targetDrift = 0
        if (-not (Test-Path $dest)) {
            Write-Host "[DRIFT] Target folder missing: $dest (run scripts/sync-adapters.ps1 -Sync)" -ForegroundColor Red
            $driftCount++
            continue
        }
        $destDirs = @(Get-ChildItem -Path $dest -Directory | Select-Object -ExpandProperty Name)
        foreach ($dName in $destDirs) {
            if (-not $expectedMap.Contains($dName)) {
                $reason = if ($t -eq 'github') { "(github target accepts core skills only)" } else { "in source" }
                Write-Host "[DRIFT] Stale/unexpected skill '$dName' exists in $dest $reason." -ForegroundColor Red
                $driftCount++
                $targetDrift++
            }
        }
        foreach ($sName in $expectedMap.Keys) {
            $srcFile = Join-Path $expectedMap[$sName] 'SKILL.md'
            $dstFile = Join-Path (Join-Path $dest $sName) 'SKILL.md'
            if (-not (Test-Path $dstFile)) {
                Write-Host "[DRIFT] Missing '$sName/SKILL.md' in $dest." -ForegroundColor Red
                $driftCount++
                $targetDrift++
            } else {
                $srcHash = Get-NormalizedContentHash -FilePath $srcFile
                $dstHash = Get-NormalizedContentHash -FilePath $dstFile
                if ($srcHash -ne $dstHash) {
                    Write-Host "[DRIFT] Content mismatch for '$sName/SKILL.md' in $dest." -ForegroundColor Red
                    $driftCount++
                    $targetDrift++
                }
            }
        }
        if ($targetDrift -eq 0) {
            Write-Host "[PASS] $dest is in sync ($($expectedMap.Count) skill(s))." -ForegroundColor Green
        }
    }
    if ($driftCount -gt 0) {
        Write-Host "`nSkill sync check FAILED ($driftCount drift issue(s)). Run scripts/sync-adapters.ps1 -Sync." -ForegroundColor Red
        exit 1
    }
    Write-Host "`nAll requested skill adapters are valid and in sync." -ForegroundColor Green
    exit 0
}

Write-Host "=== Sync Skills Adapter (Core: .agent/skills/ + Local External Dirs) ===" -ForegroundColor Cyan

foreach ($t in $Targets) {
    $dest = $targetMap[$t]
    $mapToCopy = if ($t -eq 'github') { $coreSkillMap } else { $localSkillMap }
    if (Test-Path $dest) {
        Remove-Item -Path $dest -Recurse -Force
    }
    New-Item -ItemType Directory -Path $dest -Force | Out-Null

    foreach ($sName in $mapToCopy.Keys) {
        Copy-Item -Path $mapToCopy[$sName] -Destination (Join-Path $dest $sName) -Recurse -Force
    }

    if ($t -eq 'github') {
        Write-Host "[SYNC] -> $dest ($($mapToCopy.Count) core only; external skills excluded)" -ForegroundColor Green
    } else {
        Write-Host "[SYNC] -> $dest ($($mapToCopy.Count) total: $coreCount core + $extCount external)" -ForegroundColor Green
    }
}

Write-Host "Done. Edit core skills in .agent/skills/ or configure external paths in .agent/local.config.json." -ForegroundColor Cyan
exit 0
