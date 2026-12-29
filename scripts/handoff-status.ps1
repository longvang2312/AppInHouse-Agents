<#
.SYNOPSIS
    Scans docs/handoffs/**/*.md (YAML frontmatter Single Source of Truth) and prints
    task status, lane, AC progress, verification commit freshness, and circuit-breaker alerts.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\handoff-status.ps1
    powershell -ExecutionPolicy Bypass -File scripts\handoff-status.ps1 -Module core
    powershell -ExecutionPolicy Bypass -File scripts\handoff-status.ps1 -Json
#>
[CmdletBinding()]
param(
    [string]$Module = 'all',
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$handoffsRoot = Join-Path $repoRoot 'docs\handoffs'
. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')

if (-not (Test-Path $handoffsRoot)) {
    throw "Directory not found: $handoffsRoot"
}

$searchRoot = if ($Module -eq 'all') { $handoffsRoot } else { Join-Path $handoffsRoot $Module }
if (-not (Test-Path $searchRoot)) {
    Write-Host "No handoffs directory for module '$Module'." -ForegroundColor Yellow
    exit 0
}

$headSha = ''
if (Test-Path (Join-Path $repoRoot '.git')) {
    $headSha = (Invoke-GitQuiet -C $repoRoot rev-parse HEAD)
    if ($LASTEXITCODE -ne 0) { $headSha = '' }
}

$files = @(Get-ChildItem -Path $searchRoot -Recurse -Filter '*.md' |
    Where-Object { $_.Name -notmatch 'TEMPLATE\.md$' } |
    Sort-Object FullName)

$rows = New-Object System.Collections.Generic.List[object]
$compareRef = ''
$unverified = @()
if ($headSha) {
    $compareRef = Resolve-BranchCompareRef -Root $repoRoot -Branch (Get-HarnessConfig -Root $repoRoot).mainBranch
    $unverified = @(Get-ChildItem -Path $handoffsRoot -Recurse -Filter '*.md' | Where-Object {
        $_.Name -notmatch 'TEMPLATE\.md$' -and [System.IO.File]::ReadAllText($_.FullName) -match '(?m)^status:\s*["'']?([A-Z_]+)' -and $Matches[1] -in $HarnessUnverifiedStatuses
    } | ForEach-Object { $_.FullName.Substring($repoRoot.Length + 1).Replace('\', '/') })
}

foreach ($f in $files) {
    $raw = Get-Content -Path $f.FullName -Raw -Encoding UTF8
    $relPath = $f.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
    $parts = $relPath -split '/'

    $taskId    = $f.BaseName
    $mod       = if ($parts.Length -ge 4) { $parts[2] } else { 'root' }
    $lane      = 'STANDARD'
    $status    = 'UNKNOWN'
    $preflight = 'NOT_RUN'
    $verCommit = ''
    $maxReview = 0

    if ($raw -match '(?s)\A---\r?\n(.*?)\r?\n---') {
        $yaml = $Matches[1]
        if ($yaml -match '(?m)^task_id\s*:\s*(.+)$')      { $taskId    = $Matches[1].Trim().Trim('"').Trim("'") }
        if ($yaml -match '(?m)^module\s*:\s*(.+)$')       { $mod       = $Matches[1].Trim().Trim('"').Trim("'") }
        if ($yaml -match '(?m)^lane\s*:\s*(.+)$')         { $lane      = $Matches[1].Trim().Trim('"').Trim("'") }
        if ($yaml -match '(?m)^status\s*:\s*(.+)$')       { $status    = $Matches[1].Trim().Trim('"').Trim("'") }
        if ($yaml -match '(?m)^review_round\s*:\s*(\d+)') { $maxReview = [int]$Matches[1] }

        # v2.2 nested verification block (with legacy fallback)
        if ($yaml -match '(?m)^\s+preflight\s*:\s*(.+)$') {
            $preflight = $Matches[1].Trim().Trim('"').Trim("'")
        } elseif ($yaml -match '(?m)^preflight\s*:\s*(.+)$') {
            $preflight = $Matches[1].Trim().Trim('"').Trim("'")
        }
        if ($yaml -match '(?m)^\s+commit\s*:\s*(.+)$') {
            $c = $Matches[1].Trim().Trim('"').Trim("'")
            if ($c -ine 'null' -and $c -ne '~') { $verCommit = $c }
        }
    } else {
        $status = 'NO_YAML'
    }

    $acDone  = ([regex]::Matches($raw, '(?m)^-\s*\[x\]\s*\*\*AC')).Count
    $acOpen  = ([regex]::Matches($raw, '(?m)^-\s*\[ \]\s*\*\*AC')).Count
    $acTotal = $acDone + $acOpen

    $alerts = New-Object System.Collections.Generic.List[string]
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
        Module    = $mod
        TaskId    = $taskId
        Lane      = $lane
        Status    = $status
        Preflight = $preflight
        Commit    = if ($verCommit) { $verCommit.Substring(0, [Math]::Min(7, $verCommit.Length)) } else { '-' }
        AC        = if ($acTotal -gt 0) { "$acDone/$acTotal" } else { '-' }
        Reviews   = "$maxReview/3"
        Alert     = ($alerts -join ',')
        File      = $relPath
    })
}

if ($Json) {
    $rows | ConvertTo-Json -Depth 3
    exit 0
}

Write-Host "=== Handoff Status (Single Source: docs/handoffs/ YAML Frontmatter) ===" -ForegroundColor Cyan
if ($rows.Count -eq 0) {
    Write-Host "No active handoffs yet (only templates found). Create your first task with @arch." -ForegroundColor Yellow
    exit 0
}

$noYaml = @($rows | Where-Object { $_.Status -eq 'NO_YAML' }).Count
if ($noYaml -gt 0) {
    Write-Host "$noYaml handoff(s) without YAML frontmatter not shown (use -Json to list them)." -ForegroundColor DarkGray
    $rows = @($rows | Where-Object { $_.Status -ne 'NO_YAML' })
    if ($rows.Count -eq 0) { exit 0 }
}

$approved = @($rows | Where-Object { $_.Status -eq 'APPROVED' }).Count
$blocked  = @($rows | Where-Object { $_.Status -eq 'BLOCKED_RESCOPE' -or $_.Alert -ne '' }).Count
$closed   = @($rows | Where-Object { $_.Status -in $HarnessClosedStatuses }).Count
$open     = $rows.Count - $approved - $closed

Write-Host "Total: $($rows.Count) | APPROVED: $approved | Open: $open | FAILED/CANCELLED: $closed | Alerts: $blocked`n"
$rows | Format-Table -AutoSize Module, TaskId, Lane, Status, Preflight, Commit, AC, Reviews, Alert, File
