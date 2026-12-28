<#
.SYNOPSIS
    Scans docs/handoffs/**/*.md (YAML frontmatter Single Source of Truth) and prints
    task status, lane, AC progress, and review round circuit-breaker alerts.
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

if (-not (Test-Path $handoffsRoot)) {
    throw "Directory not found: $handoffsRoot"
}

$searchRoot = if ($Module -eq 'all') { $handoffsRoot } else { Join-Path $handoffsRoot $Module }
if (-not (Test-Path $searchRoot)) {
    Write-Host "No handoffs directory for module '$Module'." -ForegroundColor Yellow
    exit 0
}

$files = @(Get-ChildItem -Path $searchRoot -Recurse -Filter '*.md' |
    Where-Object { $_.Name -notmatch 'TEMPLATE\.md$' } |
    Sort-Object FullName)

$rows = New-Object System.Collections.Generic.List[object]

foreach ($f in $files) {
    $raw = Get-Content -Path $f.FullName -Raw -Encoding UTF8
    $relPath = $f.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
    $parts = $relPath -split '/'

    $taskId    = $f.BaseName
    $mod       = if ($parts.Length -ge 4) { $parts[2] } else { 'root' }
    $lane      = 'STANDARD'
    $status    = 'UNKNOWN'
    $preflight = 'NOT_RUN'
    $maxReview = 0

    if ($raw -match '(?s)\A---\r?\n(.*?)\r?\n---') {
        $yaml = $Matches[1]
        if ($yaml -match '(?m)^task_id\s*:\s*(.+)$')      { $taskId    = $Matches[1].Trim().Trim('"') }
        if ($yaml -match '(?m)^module\s*:\s*(.+)$')       { $mod       = $Matches[1].Trim().Trim('"') }
        if ($yaml -match '(?m)^lane\s*:\s*(.+)$')         { $lane      = $Matches[1].Trim().Trim('"') }
        if ($yaml -match '(?m)^status\s*:\s*(.+)$')       { $status    = $Matches[1].Trim().Trim('"') }
        if ($yaml -match '(?m)^preflight\s*:\s*(.+)$')    { $preflight = $Matches[1].Trim().Trim('"') }
        if ($yaml -match '(?m)^review_round\s*:\s*(\d+)') { $maxReview = [int]$Matches[1] }
    }

    $acDone  = ([regex]::Matches($raw, '(?m)^-\s*\[x\]\s*\*\*AC')).Count
    $acOpen  = ([regex]::Matches($raw, '(?m)^-\s*\[ \]\s*\*\*AC')).Count
    $acTotal = $acDone + $acOpen

    $alert = ''
    if ($status -eq 'BLOCKED_RESCOPE') {
        $alert = 'RESCOPE_REQUIRED'
    } elseif ($maxReview -ge 3 -and $status -notin @('REVIEW_PASSED', 'APPROVED')) {
        $alert = 'MAX_3_REVIEWS_REACHED'
    }

    $rows.Add([pscustomobject]@{
        Module    = $mod
        TaskId    = $taskId
        Lane      = $lane
        Status    = $status
        Preflight = $preflight
        AC        = if ($acTotal -gt 0) { "$acDone/$acTotal" } else { '-' }
        Reviews   = "$maxReview/3"
        Alert     = $alert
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

$approved = @($rows | Where-Object { $_.Status -eq 'APPROVED' }).Count
$blocked  = @($rows | Where-Object { $_.Status -eq 'BLOCKED_RESCOPE' -or $_.Alert -ne '' }).Count
$open     = $rows.Count - $approved

Write-Host "Total: $($rows.Count) | APPROVED: $approved | Open: $open | Alerts: $blocked`n"
$rows | Format-Table -AutoSize Module, TaskId, Lane, Status, Preflight, AC, Reviews, Alert, File
