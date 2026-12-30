<#
.SYNOPSIS
    Generates the skills of the AI tools, one way: each role file .harness/roles/<file>.md becomes <name>/SKILL.md, with
    <name> from its front matter, in .agents/skills, .claude/skills, .cursor/skills and .github/skills. Optional external
    skills are folders with a SKILL.md and are copied as they are.
    Supports explicit -Sync and -Check modes (defaults to -Sync when neither is specified).
    Note: .github/skills/ is committed to Git for GitHub Copilot cloud/CI and receives CORE skills ONLY.
          External skills (local.config.json / -ExtraSkillDirs) are synced ONLY to local gitignored mirrors.
          Skills the project keeps in these folders itself are never changed or removed.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\sync-adapters.ps1 -Sync
    powershell -ExecutionPolicy Bypass -File .harness\scripts\sync-adapters.ps1 -Check
    powershell -ExecutionPolicy Bypass -File .harness\scripts\sync-adapters.ps1 -Check -Targets github
    powershell -ExecutionPolicy Bypass -File .harness\scripts\sync-adapters.ps1 -Sync -ExtraSkillDirs "D:\Shared-Skills"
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

. (Join-Path $PSScriptRoot 'lib\harness-paths.ps1')
. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')
$repoRoot = $HarnessRoot
$rolesRoot = Join-Path $repoRoot $HarnessPaths.Roles
$localConfigPath = Join-Path $repoRoot $HarnessPaths.LocalConfig

if (-not (Test-Path $rolesRoot)) {
    throw "Folder with the role files not found: $rolesRoot"
}

# Line endings do not matter in text files; a file with a zero byte is binary and compared as it is
function Get-NormalizedContentHash {
    param([string]$FilePath)
    $bytes = [System.IO.File]::ReadAllBytes($FilePath)
    if ([Array]::IndexOf($bytes, [byte]0) -lt 0) {
        $latin1 = [System.Text.Encoding]::GetEncoding(28591) # one character per byte
        $bytes = $latin1.GetBytes($latin1.GetString($bytes).Replace("`r`n", "`n"))
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '')
    } finally {
        $sha.Dispose()
    }
}

# The files of a skill: name inside the skill folder -> full path. A role file is a skill with only a SKILL.md
function Get-SkillFiles {
    param([string]$Source)
    if (Test-Path -LiteralPath $Source -PathType Leaf) { return @{ 'SKILL.md' = $Source } }
    $found = @{}
    Get-ChildItem -LiteralPath $Source -Recurse -File -Force | ForEach-Object { $found[$_.FullName.Substring($Source.Length + 1)] = $_.FullName }
    return $found
}

# Differences between a skill and its copy, over all files (references, scripts, ...), not only SKILL.md
function Get-SkillDrift {
    param([string]$Source, [string]$Copy)
    $from = Get-SkillFiles $Source
    $to = Get-SkillFiles $Copy
    foreach ($name in @($from.Keys | Sort-Object)) {
        if (-not $to.ContainsKey($name)) { "'$name' is missing" }
        elseif ((Get-NormalizedContentHash -FilePath $from[$name]) -ne (Get-NormalizedContentHash -FilePath $to[$name])) { "'$name' differs" }
    }
    foreach ($name in @($to.Keys | Sort-Object)) {
        if (-not $from.ContainsKey($name)) { "'$name' is not in the source (a sync deletes it)" }
    }
}

# Returns what is wrong with the front matter of a role file or SKILL.md, or nothing
function Test-SkillFile {
    param([string]$SkillFile)
    if (-not (Test-Path -LiteralPath $SkillFile)) {
        return "Missing SKILL.md in '$(Split-Path -Parent $SkillFile)'"
    }
    $raw = Get-Content -LiteralPath $SkillFile -Raw -Encoding UTF8
    if ($raw -notmatch '(?s)\A---\r?\n(.*?)\r?\n---') {
        return "Missing YAML frontmatter in '$SkillFile'"
    }
    $yaml = $Matches[1]
    if ($yaml -notmatch '(?m)^name\s*:\s*\S+') {
        return "Missing 'name' in frontmatter of '$SkillFile'"
    }
    if ($yaml -notmatch '(?m)^description\s*:\s*\S+') {
        return "Missing 'description' in frontmatter of '$SkillFile'"
    }
    return $null
}

# The name of the skill made from a role file. It becomes a folder that a later sync may delete: a plain name only
function Get-RoleSkillName {
    param([string]$RoleFile)
    $front = [regex]::Match([System.IO.File]::ReadAllText($RoleFile), '(?s)\A\uFEFF?---\r?\n(.*?)\r?\n---').Groups[1].Value
    $name = [regex]::Match($front, '(?m)^name\s*:\s*["'']?([^"''\r\n#]*)').Groups[1].Value.Trim()
    if ($name -match '^[A-Za-z0-9][A-Za-z0-9_-]*$') { return $name }
    return ''
}

# Build authoritative maps, skill name -> role file or skill folder:
# - $coreSkillMap: the roles in .harness/roles/ (used for ALL targets, and EXCLUSIVELY for 'github')
# - $localSkillMap: core + external skills (used ONLY for local gitignored mirrors: agents, claude, cursor)
$coreSkillMap = [ordered]@{}
$localSkillMap = [ordered]@{}
$validationErrors = New-Object System.Collections.Generic.List[string]

Get-ChildItem -Path $rolesRoot -Filter '*.md' -File | Sort-Object Name | ForEach-Object {
    $err = Test-SkillFile -SkillFile $_.FullName
    $name = Get-RoleSkillName $_.FullName
    if ($err) {
        $validationErrors.Add($err)
    } elseif (-not $name) {
        $validationErrors.Add("'name' in the frontmatter of '$($_.FullName)' must be a plain name: letters, digits, '-' and '_'")
    } elseif ($coreSkillMap.Contains($name)) {
        $validationErrors.Add("'$($_.FullName)' has the same name '$name' as '$($coreSkillMap[$name])'")
    } else {
        $coreSkillMap[$name] = $_.FullName
        $localSkillMap[$name] = $_.FullName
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
        Write-Host "[WARN] Failed to parse $($HarnessPaths.LocalConfig): $_" -ForegroundColor Yellow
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
            $err = Test-SkillFile -SkillFile (Join-Path $_.FullName 'SKILL.md')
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

# Names of the skills this script created in each target, one '/<name>/' line each, below a header line.
# - Local mirrors: kept in a nested .gitignore, so generated skills stay out of Git but project skills do not.
# - .github/skills is committed, so its list is a plain committed file.
# The header names no path, so it stays the same when the script moves. Lists made by 2.x still have the older one.
$managedHeader = '# Skills generated by the AI agent harness (do not edit below this line)'
$managedHeaders = @($managedHeader, '# Skills generated by scripts/sync-adapters.ps1 (do not edit below this line)')

function Get-ManagedListPath {
    param([string]$Target)
    $file = if ($Target -eq 'github') { '.harness-synced' } else { '.gitignore' }
    return (Join-Path $targetMap[$Target] $file)
}

# Returns the text before the header (the project's own rules) and the lines after it
function Read-ManagedList {
    param([string]$Target)
    $listPath = Get-ManagedListPath -Target $Target
    $text = if (Test-Path -LiteralPath $listPath) { [System.IO.File]::ReadAllText($listPath) -replace "`r`n", "`n" } else { '' }
    $at = @($managedHeaders | ForEach-Object { $text.IndexOf($_, [System.StringComparison]::Ordinal) } | Where-Object { $_ -ge 0 } | Sort-Object)[0]
    if ($null -eq $at) { return @{ Text = $text; Own = $text; Lines = @() } }
    return @{ Text = $text; Own = $text.Substring(0, $at); Lines = @($text.Substring($at) -split "`n") }
}

function Read-ManagedSkills {
    param([string]$Target)
    foreach ($line in (Read-ManagedList -Target $Target).Lines) {
        # A single folder name only: these folders get deleted when stale
        if ($line -match '^/([^/\\*?:]+)/\s*$' -and $Matches[1] -notmatch '^\.+$') { $Matches[1] }
    }
}

function Write-ManagedSkills {
    param([string]$Target, [string[]]$Names)
    $current = Read-ManagedList -Target $Target
    $own = $current.Own
    if ($own -ne '' -and -not $own.EndsWith("`n")) { $own += "`n" }
    $lines = @($managedHeader)
    # Hide the generated .gitignore itself, unless it also holds the project's own rules
    if ($Target -ne 'github' -and $own.Trim() -eq '') { $lines += '/.gitignore' }
    $lines += @($Names | Sort-Object | ForEach-Object { "/$_/" })
    $text = $own + ($lines -join "`n") + "`n"
    if ($text -cne $current.Text) { [System.IO.File]::WriteAllText((Get-ManagedListPath -Target $Target), $text) }
}

# True when an existing skill folder may be replaced from source without losing the project's work
function Test-ReplaceableSkill {
    param([string]$Target, [string]$Name, [string]$Source, [string[]]$Managed)
    if ($Managed -contains $Name) { return $true }
    $dir = Join-Path $targetMap[$Target] $Name
    $files = @(Get-ChildItem -LiteralPath $dir -Recurse -File -Force)
    $isCore = $coreSkillMap.Contains($Name)
    if ($isCore -and $Target -eq 'github') {
        # Core names in .github/skills belong to the harness, unless the installer left a merge to finish
        return (@($files | Where-Object { $_.Name -like '*.harness-new' }).Count -eq 0)
    }
    if ($isCore) {
        # Mirrors made before this list existed were never committed; a committed folder is the project's own
        $tracked = @(Invoke-GitQuiet -C $repoRoot ls-files '--' $dir)
        if ($tracked.Count -eq 0) { return $true }
    }
    # Nothing gets lost when each of its files is also in the source
    return (@(Get-SkillDrift -Source $Source -Copy $dir | Where-Object { $_ -notmatch "' is missing$" }).Count -eq 0)
}

if ($Check) {
    Write-Host "=== Check Skills Sync & Schema (Core: $coreCount | External: $extCount | Targets: $($Targets -join ', ')) ===" -ForegroundColor Cyan
    $driftCount = 0
    foreach ($t in $Targets) {
        $dest = $targetMap[$t]
        $expectedMap = if ($t -eq 'github') { $coreSkillMap } else { $localSkillMap }
        $targetDrift = 0
        if (-not (Test-Path $dest)) {
            Write-Host "[DRIFT] Target folder missing: $dest (run .harness/scripts/sync-adapters.ps1 -Sync)" -ForegroundColor Red
            $driftCount++
            continue
        }
        $managedNames = @(Read-ManagedSkills -Target $t)
        $ownSkills = @()
        $destDirs = @(Get-ChildItem -Path $dest -Directory | Select-Object -ExpandProperty Name)
        foreach ($dName in $destDirs) {
            if ($expectedMap.Contains($dName)) { continue }
            if ($managedNames -contains $dName) {
                Write-Host "[DRIFT] Stale skill '$dName' in $dest is no longer in source." -ForegroundColor Red
                $driftCount++
                $targetDrift++
            } else {
                $ownSkills += $dName
            }
        }
        if ($ownSkills.Count -gt 0) {
            Write-Host "[INFO] Project's own skills in $dest, left alone: $($ownSkills -join ', ')" -ForegroundColor DarkGray
        }
        foreach ($sName in $expectedMap.Keys) {
            $dstFile = Join-Path (Join-Path $dest $sName) 'SKILL.md'
            if (-not (Test-Path $dstFile)) {
                Write-Host "[DRIFT] Missing '$sName/SKILL.md' in $dest." -ForegroundColor Red
                $driftCount++
                $targetDrift++
            } else {
                $differences = @(Get-SkillDrift -Source $expectedMap[$sName] -Copy (Join-Path $dest $sName))
                if ($differences.Count -gt 0 -and -not (Test-ReplaceableSkill -Target $t -Name $sName -Source $expectedMap[$sName] -Managed $managedNames)) {
                    Write-Host "[WARN] '$sName' in $dest is the project's own skill with the same name as a harness skill; rename one of them." -ForegroundColor Yellow
                } elseif ($differences.Count -gt 0) {
                    Write-Host "[DRIFT] Content mismatch for '$sName' in ${dest}: $($differences -join ', ')." -ForegroundColor Red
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
        Write-Host "`nSkill sync check FAILED ($driftCount drift issue(s)). Run .harness/scripts/sync-adapters.ps1 -Sync." -ForegroundColor Red
        exit 1
    }
    Write-Host "`nAll requested skill adapters are valid and in sync." -ForegroundColor Green
    exit 0
}

Write-Host "=== Sync Skills Adapter (Core: $($HarnessPaths.Roles)/ + Local External Dirs) ===" -ForegroundColor Cyan

foreach ($t in $Targets) {
    $dest = $targetMap[$t]
    $mapToCopy = if ($t -eq 'github') { $coreSkillMap } else { $localSkillMap }
    New-Item -ItemType Directory -Path $dest -Force | Out-Null

    # Only touch skills this script created: everything else in the folder belongs to the project
    $managedNames = @(Read-ManagedSkills -Target $t)
    foreach ($old in $managedNames) {
        $oldDir = Join-Path $dest $old
        if (-not $mapToCopy.Contains($old) -and (Test-Path -LiteralPath $oldDir)) {
            Remove-Item -LiteralPath $oldDir -Recurse -Force
            Write-Host "[REMOVE] '$old' is no longer in source: removed from $dest" -ForegroundColor Yellow
        }
    }

    $copied = @()
    foreach ($sName in $mapToCopy.Keys) {
        $skillDir = Join-Path $dest $sName
        if (Test-Path -LiteralPath $skillDir) {
            if (-not (Test-ReplaceableSkill -Target $t -Name $sName -Source $mapToCopy[$sName] -Managed $managedNames)) {
                Write-Host "[WARN] Kept '$sName' in ${dest}: the project has its own skill with this name; rename one of them." -ForegroundColor Yellow
                continue
            }
            Remove-Item -LiteralPath $skillDir -Recurse -Force
        }
        if (Test-Path -LiteralPath $mapToCopy[$sName] -PathType Leaf) {
            $null = New-Item -ItemType Directory -Path $skillDir -Force
            Copy-Item -LiteralPath $mapToCopy[$sName] -Destination (Join-Path $skillDir 'SKILL.md') -Force
        } else {
            Copy-Item -LiteralPath $mapToCopy[$sName] -Destination $skillDir -Recurse -Force
        }
        $copied += $sName
    }
    Write-ManagedSkills -Target $t -Names $copied

    $kind = if ($t -eq 'github') { 'core only; external skills excluded' } else { "$coreCount core + $extCount external in source" }
    Write-Host "[SYNC] -> $dest ($($copied.Count) skill(s); $kind)" -ForegroundColor Green
}

Write-Host "Done. Edit the roles in $($HarnessPaths.Roles)/ or configure external paths in $($HarnessPaths.LocalConfig)." -ForegroundColor Cyan
exit 0
