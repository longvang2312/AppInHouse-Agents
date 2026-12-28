<#
.SYNOPSIS
    Validates Handoff YAML frontmatter schema, Risk-Based Fast Lane eligibility,
    State Machine transition guards, 3-round Circuit Breaker, and optional Git Diff Whitelist compliance.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\validate-handoff.ps1
    powershell -ExecutionPolicy Bypass -File scripts\validate-handoff.ps1 -Path docs\handoffs\core\TASK-001.md -CheckGitDiff
#>
[CmdletBinding()]
param(
    [string]$Path = '',
    [switch]$CheckGitDiff
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$handoffsRoot = Join-Path $repoRoot 'docs\handoffs'

function Parse-HandoffFrontmatter {
    param([string]$Content)
    $meta = @{}
    $whitelist = New-Object System.Collections.Generic.List[string]

    if ($Content -notmatch '(?s)\A---\r?\n(.*?)\r?\n---') {
        return $null
    }

    $yamlBlock = $Matches[1]
    $lines = $yamlBlock -split '\r?\n'
    $inWhitelist = $false

    foreach ($line in $lines) {
        if ([string]::IsNullOrWhiteSpace($line) -or $line.TrimStart().StartsWith('#')) {
            continue
        }
        if ($inWhitelist -and $line -match '^\s*-\s*(.+)$') {
            $item = $Matches[1].Trim().Trim('"').Trim("'")
            if (-not [string]::IsNullOrWhiteSpace($item)) {
                $whitelist.Add($item.Replace('\', '/'))
            }
            continue
        } else {
            $inWhitelist = $false
        }

        if ($line -match '^([a-zA-Z0-9_]+)\s*:\s*(.*)$') {
            $key = $Matches[1].Trim()
            $val = $Matches[2].Trim().Trim('"').Trim("'")
            if ($key -eq 'whitelist') {
                $inWhitelist = $true
            } else {
                $meta[$key] = $val
            }
        }
    }

    $meta['whitelist'] = $whitelist
    return $meta
}

function Test-GlobMatch {
    param([string]$FilePath, [string]$Pattern)
    $normFile = $FilePath.Replace('\', '/').TrimStart('./')
    $normPat  = $Pattern.Replace('\', '/').TrimStart('./')
    $regexPat = [regex]::Escape($normPat)
    $regexPat = $regexPat -replace '\\\*\\\*', '.*'
    $regexPat = $regexPat -replace '\\\*', '[^/]*'
    return ($normFile -imatch "^$regexPat$")
}

$files = @()
if (-not [string]::IsNullOrWhiteSpace($Path)) {
    $resolved = if ([System.IO.Path]::IsPathRooted($Path)) { $Path } else { Join-Path $repoRoot $Path }
    if (-not (Test-Path $resolved)) {
        throw "Handoff file not found: $resolved"
    }
    $files = @(Get-Item -Path $resolved)
} else {
    if (-not (Test-Path $handoffsRoot)) {
        throw "Directory not found: $handoffsRoot"
    }
    $files = @(Get-ChildItem -Path $handoffsRoot -Recurse -Filter '*.md' |
        Where-Object { $_.Name -notmatch 'TEMPLATE\.md$' } |
        Sort-Object FullName)
}

Write-Host "=== Validate Handoffs (Enforced Harness v2.1) ===" -ForegroundColor Cyan

if ($files.Count -eq 0) {
    Write-Host "No active handoffs to validate (only templates present)." -ForegroundColor Yellow
    exit 0
}

$validStatuses = @('PENDING', 'IN_PROGRESS', 'READY_FOR_REVIEW', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE', 'REVIEW_PASSED', 'APPROVED')
$validLanes    = @('STANDARD', 'FAST')
$validRisks    = @('LOW', 'MEDIUM', 'HIGH', 'CRITICAL')
$validVerdicts = @('PENDING', 'REVIEW_PASSED', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE')
$validPreflight = @('NOT_RUN', 'PASSED', 'FAILED')

$totalErrors = 0

foreach ($f in $files) {
    $relPath = $f.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
    $raw = Get-Content -Path $f.FullName -Raw -Encoding UTF8
    $meta = Parse-HandoffFrontmatter -Content $raw
    $errors = New-Object System.Collections.Generic.List[string]

    if ($null -eq $meta) {
        $errors.Add("Missing YAML frontmatter block (--- ... ---) at top of file.")
    } else {
        # 1. Required fields & enum checks
        foreach ($req in @('task_id', 'module', 'lane', 'risk_level', 'status', 'review_round', 'review_verdict', 'preflight')) {
            if (-not $meta.ContainsKey($req) -or [string]::IsNullOrWhiteSpace($meta[$req])) {
                $errors.Add("Missing required frontmatter field: '$req'.")
            }
        }

        $status    = $meta['status']
        $lane      = $meta['lane']
        $risk      = $meta['risk_level']
        $verdict   = $meta['review_verdict']
        $preflight = $meta['preflight']
        $round     = 0
        if ($meta.ContainsKey('review_round') -and ($meta['review_round'] -match '^\d+$')) {
            $round = [int]$meta['review_round']
        } else {
            $errors.Add("Field 'review_round' must be a non-negative integer.")
        }

        if ($status -and ($validStatuses -notcontains $status)) { $errors.Add("Invalid status '$status'.") }
        if ($lane -and ($validLanes -notcontains $lane)) { $errors.Add("Invalid lane '$lane'.") }
        if ($risk -and ($validRisks -notcontains $risk)) { $errors.Add("Invalid risk_level '$risk'.") }
        if ($verdict -and ($validVerdicts -notcontains $verdict)) { $errors.Add("Invalid review_verdict '$verdict'.") }
        if ($preflight -and ($validPreflight -notcontains $preflight)) { $errors.Add("Invalid preflight '$preflight'.") }

        $wl = $meta['whitelist']
        if ($null -eq $wl -or $wl.Count -eq 0) {
            $errors.Add("Whitelist cannot be empty.")
        }

        # 2. Risk-Based Fast Lane Gate
        if ($lane -eq 'FAST') {
            if ($risk -in @('HIGH', 'CRITICAL')) {
                $errors.Add("Fast Lane is forbidden for risk_level '$risk'. Must use lane: STANDARD.")
            }
            foreach ($p in $wl) {
                if ($p -imatch '(migration|auth|security|secret|\.github/workflows)') {
                    $errors.Add("Fast Lane whitelist pattern '$p' touches high-risk area (DB/Auth/Security/CI). Must use lane: STANDARD.")
                }
            }
        }

        # 3. AC checkbox counts
        $acDone = ([regex]::Matches($raw, '(?m)^-\s*\[x\]\s*\*\*AC')).Count
        $acOpen = ([regex]::Matches($raw, '(?m)^-\s*\[ \]\s*\*\*AC')).Count
        if (($acDone + $acOpen) -eq 0) {
            $errors.Add("No Acceptance Criteria (- [ ] **AC1**...) found.")
        }

        # 4. Enforced State Machine Transition Guards
        if ($status -in @('READY_FOR_REVIEW', 'REVIEW_PASSED', 'APPROVED') -and $preflight -ne 'PASSED') {
            $errors.Add("Status '$status' requires preflight: PASSED (current: '$preflight').")
        }
        if ($status -eq 'REVIEW_PASSED') {
            if ($verdict -ne 'REVIEW_PASSED') {
                $errors.Add("Status 'REVIEW_PASSED' requires review_verdict: REVIEW_PASSED (current: '$verdict').")
            }
            if ($round -lt 1) {
                $errors.Add("Status 'REVIEW_PASSED' requires review_round >= 1.")
            }
            if ($acOpen -gt 0) {
                $errors.Add("Status 'REVIEW_PASSED' cannot have $acOpen unchecked Acceptance Criteria.")
            }
        }
        if ($status -eq 'APPROVED') {
            if ($verdict -ne 'REVIEW_PASSED') {
                $errors.Add("Status 'APPROVED' requires review_verdict: REVIEW_PASSED (current: '$verdict').")
            }
            if ($round -lt 1) {
                $errors.Add("Status 'APPROVED' requires independent review (review_round >= 1).")
            }
            if ($acOpen -gt 0) {
                $errors.Add("Status 'APPROVED' cannot have $acOpen unchecked Acceptance Criteria.")
            }
        }

        # 5. 3-Round Circuit Breaker Guard
        if ($round -ge 3 -and $status -notin @('REVIEW_PASSED', 'APPROVED', 'BLOCKED_RESCOPE')) {
            $errors.Add("Circuit Breaker violation: review_round=$round (>= 3) with status '$status'. Must transition to BLOCKED_RESCOPE.")
        }

        # 6. Optional Git Diff vs Whitelist Check
        if ($CheckGitDiff -and (Test-Path (Join-Path $repoRoot '.git'))) {
            $changedFiles = @(& git -C $repoRoot status --porcelain | ForEach-Object {
                if ($_.Length -gt 3) { $_.Substring(3).Trim().Trim('"') }
            } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })

            foreach ($cf in $changedFiles) {
                $normCf = $cf.Replace('\', '/')
                if ($normCf -imatch '^01_Input/') {
                    $errors.Add("READ-ONLY violation: '$normCf' inside 01_Input/ was modified.")
                    continue
                }
                $matched = $false
                foreach ($pat in $wl) {
                    if (Test-GlobMatch -FilePath $normCf -Pattern $pat) {
                        $matched = $true
                        break
                    }
                }
                if (-not $matched) {
                    $errors.Add("Whitelist violation: changed file '$normCf' is outside task whitelist.")
                }
            }
        }
    }

    if ($errors.Count -gt 0) {
        Write-Host "[FAIL] $relPath" -ForegroundColor Red
        foreach ($e in $errors) {
            Write-Host "       - $e" -ForegroundColor Red
        }
        $totalErrors += $errors.Count
    } else {
        Write-Host "[PASS] $relPath ($($meta['task_id']) | $($meta['lane']) | $($meta['status']) | round=$($meta['review_round'])/3)" -ForegroundColor Green
    }
}

if ($totalErrors -gt 0) {
    Write-Host "`nValidation FAILED with $totalErrors error(s)." -ForegroundColor Red
    exit 1
}

Write-Host "`nAll $($files.Count) handoff(s) PASSED validation." -ForegroundColor Green
exit 0
