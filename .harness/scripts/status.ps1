<#
.SYNOPSIS
    Scans .harness/state/tasks/*.md (YAML frontmatter Single Source of Truth) and prints
    task status, lane, AC progress, verification commit freshness, and circuit-breaker alerts.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\status.ps1
    powershell -ExecutionPolicy Bypass -File .harness\scripts\status.ps1 -Module core
    powershell -ExecutionPolicy Bypass -File .harness\scripts\status.ps1 -Json
    powershell -ExecutionPolicy Bypass -File .harness\scripts\status.ps1 -UpdateProgress
    powershell -ExecutionPolicy Bypass -File .harness\scripts\status.ps1 -CheckProgress -Strict
#>
[CmdletBinding()]
param(
    # Only the tasks whose YAML says 'module: <name>'
    [string]$Module = 'all',
    [switch]$Json,
    # Regenerate .harness/state/progress.md from .harness/state/tasks/
    [switch]$UpdateProgress,
    # Verify .harness/state/progress.md matches .harness/state/tasks/ (WARN by default, FAIL with -Strict)
    [switch]$CheckProgress,
    [switch]$Strict
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\harness-paths.ps1')
. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')
$repoRoot = $HarnessRoot
$handoffsRoot = Join-Path $repoRoot $HarnessPaths.Handoffs

if (-not (Test-Path $handoffsRoot)) {
    throw "Directory not found: $handoffsRoot"
}

$headSha = ''
if (Test-Path (Join-Path $repoRoot '.git')) {
    $headSha = (Invoke-GitQuiet -C $repoRoot rev-parse HEAD)
    if ($LASTEXITCODE -ne 0) { $headSha = '' }
}

$files = @(Get-ChildItem -Path $handoffsRoot -Recurse -Filter '*.md' |
    Where-Object { $_.Name -notmatch $HarnessTemplateRegex } |
    Sort-Object FullName)

$rows = New-Object System.Collections.Generic.List[object]
$compareRef = ''
$unverified = @()
if ($headSha) {
    $compareRef = Resolve-BranchCompareRef -Root $repoRoot -Branch (Get-HarnessConfig -Root $repoRoot).mainBranch
    $unverified = @(Get-ChildItem -Path $handoffsRoot -Recurse -Filter '*.md' | Where-Object {
        $_.Name -notmatch $HarnessTemplateRegex -and (Get-HandoffStatus ([System.IO.File]::ReadAllText($_.FullName))) -in $HarnessUnverifiedStatuses
    } | ForEach-Object { $_.FullName.Substring($repoRoot.Length + 1).Replace('\', '/') })
}

foreach ($f in $files) {
    $raw = Get-Content -Path $f.FullName -Raw -Encoding UTF8
    $relPath = $f.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')

    $taskId      = $f.BaseName
    $mod         = '-' # only from the YAML
    $feature     = '-'
    $implementer = '-'
    $title       = $f.BaseName
    $lane        = 'STANDARD'
    $status      = 'UNKNOWN'
    $preflight   = 'NOT_RUN'
    $verCommit   = ''
    $maxReview   = 0

    if ($raw -match '(?s)\A---\r?\n(.*?)\r?\n---') {
        $yaml = $Matches[1]
        if ($yaml -match '(?m)^task_id\s*:\s*(.+)$')      { $taskId      = Clean-YamlScalar -Val $Matches[1] }
        if ($yaml -match '(?m)^module\s*:\s*(.+)$')       { $mod         = Clean-YamlScalar -Val $Matches[1] }
        if ($yaml -match '(?m)^feature\s*:\s*(.+)$') {
            $fv = Clean-YamlScalar -Val $Matches[1]
            if (-not [string]::IsNullOrWhiteSpace($fv)) { $feature = $fv }
        }
        if ($yaml -match '(?m)^implementer\s*:\s*(.+)$')  { $implementer = Clean-YamlScalar -Val $Matches[1] }
        if ($yaml -match '(?m)^lane\s*:\s*(.+)$')         { $lane        = Clean-YamlScalar -Val $Matches[1] }
        if ($yaml -match '(?m)^status\s*:\s*(.+)$')       { $status      = Clean-YamlScalar -Val $Matches[1] }
        if ($yaml -match '(?m)^review_round\s*:\s*(\d+)') { $maxReview   = [int]$Matches[1] }

        # v2.2 nested verification block (with legacy fallback)
        if ($yaml -match '(?m)^\s+preflight\s*:\s*(.+)$') {
            $preflight = Clean-YamlScalar -Val $Matches[1]
        } elseif ($yaml -match '(?m)^preflight\s*:\s*(.+)$') {
            $preflight = Clean-YamlScalar -Val $Matches[1]
        }
        if ($yaml -match '(?m)^\s+commit\s*:\s*(.+)$') {
            $verCommit = Clean-YamlScalar -Val $Matches[1]
        }
    } else {
        $status = 'INVALID'
    }

    # The heading, not a comment in the YAML
    if (($raw -replace '(?s)\A---\r?\n.*?\r?\n---', '') -match '(?m)^#\s+(.+)$') {
        $heading = $Matches[1].Trim()
        if ($heading -match "^$([regex]::Escape($taskId))\s*:\s*(.+)$") { $heading = $Matches[1].Trim() }
        if (-not [string]::IsNullOrWhiteSpace($heading)) { $title = $heading }
    }

    $ac      = Get-AcCounts $raw
    $acDone  = $ac.Done
    $acTotal = $acDone + $ac.Open + $ac.OtherOpen

    $alerts = New-Object System.Collections.Generic.List[string]
    if ($status -eq 'INVALID') { $alerts.Add('MISSING_YAML') }
    if ($status -eq 'BLOCKED_RESCOPE') {
        $alerts.Add('RESCOPE_REQUIRED')
    } elseif ($maxReview -ge 3 -and $status -notin (@('REVIEW_PASSED', 'APPROVED') + $HarnessClosedStatuses)) {
        $alerts.Add('MAX_3_REVIEWS_REACHED')
    }
    if ($status -in @('READY_FOR_REVIEW', 'REVIEW_PASSED') -and (-not [string]::IsNullOrWhiteSpace($headSha))) {
        $isStale = $false
        if (-not (Test-CommitId -Root $repoRoot -Sha $verCommit)) {
            $isStale = $true
        } else {
            $null = Invoke-GitQuiet -C $repoRoot merge-base --is-ancestor $verCommit HEAD
            if ($LASTEXITCODE -ne 0) {
                $isStale = $true
            } else {
                $isStale = @(Get-StalePaths -Root $repoRoot -Commit $verCommit -CompareRef $compareRef -Allowed (@($relPath) + $unverified)).Count -gt 0
            }
        }
        if ($isStale) {
            $alerts.Add('STALE_VERIFY')
        }
    }

    $rows.Add([pscustomobject]@{
        Module      = $mod
        TaskId      = $taskId
        Title       = $title
        Feature     = $feature
        Implementer = $implementer
        Lane        = $lane
        Status      = $status
        Preflight   = $preflight
        Commit      = if ($verCommit) { $verCommit.Substring(0, [Math]::Min(7, $verCommit.Length)) } else { '-' }
        AC          = if ($acTotal -gt 0) { "$acDone/$acTotal" } else { '-' }
        Reviews     = "$maxReview/3"
        Alert       = ($alerts -join ',')
        File        = $relPath
    })
}

# Build deterministic progress.md from ALL tasks (no timestamp, commit, or totals to avoid merge conflicts)
function Format-ProgressMarkdown {
    param([object[]]$AllRows)
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('# Task Progress')
    $lines.Add('')
    $lines.Add("> Auto-generated by ``$($HarnessPaths.Scripts)/status.ps1 -UpdateProgress``. Do not edit by hand.")
    $lines.Add("> On merge conflict, run ``$($HarnessPaths.Scripts)/status.ps1 -UpdateProgress`` instead of merging by hand.")
    $lines.Add('')
    $lines.Add('| ID | Title | Feature | Implementer | Status |')
    $lines.Add('| :--- | :--- | :--- | :--- | :--- |')
    $sorted = @($AllRows | Sort-Object @{ Expression = { $_.TaskId } }, @{ Expression = { $_.File } } -CaseSensitive)
    # Ordinal sort for identical output across Windows PowerShell 5.1 and PowerShell 7 on Linux
    [array]::Sort($sorted, [System.Comparison[object]]{
        param($a, $b)
        $c = [string]::CompareOrdinal($a.TaskId, $b.TaskId)
        if ($c -ne 0) { return $c }
        return [string]::CompareOrdinal($a.File, $b.File)
    })
    if ($sorted.Count -eq 0) {
        $lines.Add('| - | *(No tasks yet)* | - | - | - |')
    } else {
        foreach ($r in $sorted) {
            $safeTitle = (($r.Title -replace '\s+', ' ').Trim()).Replace('|', '\|')
            $safeImpl  = (($r.Implementer -replace '\s+', ' ').Trim()).Replace('|', '\|')
            $lines.Add("| $($r.TaskId) | $safeTitle | $($r.Feature) | $safeImpl | $($r.Status) |")
        }
    }
    return (($lines -join "`n") + "`n")
}

$progressFull = Join-Path $repoRoot $HarnessPaths.Progress
if ($UpdateProgress) {
    $md = Format-ProgressMarkdown -AllRows $rows.ToArray()
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $progressFull)
    [System.IO.File]::WriteAllText($progressFull, $md, (New-Object System.Text.UTF8Encoding $false))
    Write-Host "[UPDATE] Wrote $($HarnessPaths.Progress) ($($rows.Count) task(s))." -ForegroundColor Green
    exit 0
}

if ($CheckProgress) {
    $expected = Format-ProgressMarkdown -AllRows $rows.ToArray()
    $actual = ''
    $exists = Test-Path -LiteralPath $progressFull -PathType Leaf
    if ($exists) {
        $actual = ([System.IO.File]::ReadAllText($progressFull, [System.Text.Encoding]::UTF8)) -replace "`r`n", "`n"
    }
    if ($exists -and [string]::Equals($actual, $expected, [System.StringComparison]::Ordinal)) {
        Write-Host "[PASS] $($HarnessPaths.Progress) is up to date." -ForegroundColor Green
        exit 0
    }
    $reason = if (-not $exists) { "$($HarnessPaths.Progress) is missing." } else { "$($HarnessPaths.Progress) is out of sync with $($HarnessPaths.Handoffs)/." }
    $fix = "Run '$($HarnessPaths.Scripts)/status.ps1 -UpdateProgress' and commit it."
    if ($Strict) {
        Write-Host "[FAIL] $reason $fix" -ForegroundColor Red
        exit 1
    }
    Write-Host "[WARN] $reason $fix" -ForegroundColor Yellow
    exit 0
}

if ($Module -ne 'all') { $rows = @($rows | Where-Object { $_.Module -ieq $Module }) }

if ($Json) {
    $rows | ConvertTo-Json -Depth 3
    exit 0
}

$config = Get-HarnessConfig -Root $repoRoot
Write-Host "=== Handoff Status (Single Source: $($HarnessPaths.Handoffs)/ YAML Frontmatter) ===" -ForegroundColor Cyan
Write-Host "Enabled roles: $($config.enabledRoles -join ', ') (auto: @db, @sec on high-risk)" -ForegroundColor DarkCyan
if ($rows.Count -eq 0) {
    $none = if ($Module -eq 'all') { 'No active handoffs yet (only templates found). Create your first task with @arch.' } else { "No task with 'module: $Module'." }
    Write-Host $none -ForegroundColor Yellow
    exit 0
}

$invalid = @($rows | Where-Object { $_.Status -eq 'INVALID' })
if ($invalid.Count -gt 0) {
    Write-Host "$($invalid.Count) file(s) in $($HarnessPaths.Handoffs)/ have no YAML frontmatter, so they are not tasks. Fix them from $($HarnessPaths.TaskTemplate) or move them out: $(($invalid | ForEach-Object { $_.File }) -join ', ')" -ForegroundColor Red
}

$approved = @($rows | Where-Object { $_.Status -eq 'APPROVED' }).Count
$blocked  = @($rows | Where-Object { $_.Status -eq 'BLOCKED_RESCOPE' -or $_.Alert -ne '' }).Count
$closed   = @($rows | Where-Object { $_.Status -in $HarnessClosedStatuses }).Count
$open     = $rows.Count - $approved - $closed

Write-Host "Total: $($rows.Count) | APPROVED: $approved | Open: $open | FAILED/CANCELLED: $closed | Alerts: $blocked`n"
$rows | Format-Table -AutoSize Module, TaskId, Lane, Status, Preflight, Commit, AC, Reviews, Alert, File
