<#
.SYNOPSIS
    Scans docs/handoffs/**/*.md (Single Source of Truth) and prints task status,
    AC progress, and review round count (alerts on 3-round circuit breaker or BLOCKED_RESCOPE).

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

$files = Get-ChildItem -Path $searchRoot -Recurse -Filter '*.md' |
    Where-Object { $_.Name -notmatch 'TEMPLATE\.md$' } |
    Sort-Object FullName

$rows = New-Object System.Collections.Generic.List[object]

foreach ($f in $files) {
    $raw = Get-Content -Path $f.FullName -Raw -Encoding UTF8
    $relPath = $f.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
    $parts = $relPath -split '/'
    $mod = if ($parts.Length -ge 4) { $parts[2] } else { 'root' }

    $status = 'UNKNOWN'
    if ($raw -match '(?m)^-\s*\*\*Status\*\*:\s*`([^`]+)`') {
        $status = $Matches[1].Trim()
    } elseif ($raw -match '(?m)^-\s*\*\*Status\*\*:\s*([A-Z_]+)') {
        $status = $Matches[1].Trim()
    }

    $acDone = ([regex]::Matches($raw, '(?m)^-\s*\[x\]\s*\*\*AC')).Count
    $acOpen = ([regex]::Matches($raw, '(?m)^-\s*\[ \]\s*\*\*AC')).Count
    $acTotal = $acDone + $acOpen

    $reviewMatches = [regex]::Matches($raw, '\*\*Review Round\*\*:\s*`?(\d+)`?')
    $maxReview = 0
    foreach ($m in $reviewMatches) {
        $n = [int]$m.Groups[1].Value
        if ($n -gt $maxReview) { $maxReview = $n }
    }

    $alert = ''
    if ($status -eq 'BLOCKED_RESCOPE') {
        $alert = 'RESCOPE_REQUIRED'
    } elseif ($maxReview -ge 3 -and $status -notin @('REVIEW_PASSED', 'APPROVED')) {
        $alert = 'MAX_3_REVIEWS_REACHED'
    }

    $taskId = $f.BaseName
    if ($f.BaseName -match '^([A-Z]+-?TASK-[0-9]+[a-z]?)') {
        $taskId = $Matches[1]
    }

    $rows.Add([pscustomobject]@{
        Module  = $mod
        TaskId  = $taskId
        Status  = $status
        AC      = if ($acTotal -gt 0) { "$acDone/$acTotal" } else { '-' }
        Reviews = "$maxReview/3"
        Alert   = $alert
        File    = $relPath
    })
}

if ($Json) {
    $rows | ConvertTo-Json -Depth 3
    exit 0
}

Write-Host "=== Handoff Status (Single Source: docs/handoffs/) ===" -ForegroundColor Cyan
if ($rows.Count -eq 0) {
    Write-Host "No active handoffs yet (only templates found). Create your first task with @arch." -ForegroundColor Yellow
    exit 0
}

$approved = ($rows | Where-Object { $_.Status -eq 'APPROVED' }).Count
$blocked  = ($rows | Where-Object { $_.Status -eq 'BLOCKED_RESCOPE' -or $_.Alert -ne '' }).Count
$open     = $rows.Count - $approved

Write-Host "Total: $($rows.Count) | APPROVED: $approved | Open: $open | Alerts: $blocked`n"
$rows | Format-Table -AutoSize Module, TaskId, Status, AC, Reviews, Alert, File
