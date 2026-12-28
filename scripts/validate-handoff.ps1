<#
.SYNOPSIS
    Validates Handoff YAML frontmatter schema (v2.2), Risk-Based Fast Lane eligibility,
    State Machine transition guards, review_history & 3-round Circuit Breaker,
    commit-bound verification integrity, and full Git Diff Whitelist compliance
    (staged, unstaged, untracked -uall, renames, and base_ref...HEAD commits).
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\validate-handoff.ps1
    powershell -ExecutionPolicy Bypass -File scripts\validate-handoff.ps1 -Path docs\handoffs\core\TASK-001.md -CheckGitDiff -CheckCommit
#>
[CmdletBinding()]
param(
    [string]$Path = '',
    [string]$BaseRef = '',
    [switch]$CheckGitDiff,
    [switch]$CheckCommit
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$handoffsRoot = Join-Path $repoRoot 'docs\handoffs'

function Clean-YamlScalar {
    param([string]$Val)
    if ($null -eq $Val) { return '' }
    $v = $Val.Trim()
    # Strip inline comments only when not quoted
    if (-not ($v.StartsWith('"') -or $v.StartsWith("'"))) {
        $hashIdx = $v.IndexOf(' #')
        if ($hashIdx -ge 0) { $v = $v.Substring(0, $hashIdx).Trim() }
    }
    $v = $v.Trim('"').Trim("'")
    if ($v -ieq 'null' -or $v -eq '~') { return '' }
    return $v
}

function Parse-HandoffFrontmatter {
    param([string]$Content)
    if ($Content -notmatch '(?s)\A---\r?\n(.*?)\r?\n---') {
        return $null
    }

    $meta = @{
        verification   = @{ commit = ''; preflight = '' }
        review_history = (New-Object System.Collections.Generic.List[hashtable])
        whitelist      = (New-Object System.Collections.Generic.List[string])
    }

    $yamlBlock = $Matches[1]
    $lines = $yamlBlock -split '\r?\n'
    $section = ''
    $currentReview = $null

    foreach ($line in $lines) {
        if ([string]::IsNullOrWhiteSpace($line) -or $line.TrimStart().StartsWith('#')) {
            continue
        }

        # Top-level key (no leading whitespace)
        if ($line -match '^([a-zA-Z0-9_]+)\s*:\s*(.*)$') {
            $key = $Matches[1].Trim()
            $rawVal = $Matches[2].Trim()
            $currentReview = $null

            if ($key -eq 'whitelist') {
                $section = 'whitelist'
            } elseif ($key -eq 'verification') {
                $section = 'verification'
            } elseif ($key -eq 'review_history') {
                $section = 'review_history'
            } else {
                $section = ''
                $meta[$key] = Clean-YamlScalar -Val $rawVal
            }
            continue
        }

        # Nested content
        if ($section -eq 'whitelist' -and $line -match '^\s*-\s*(.+)$') {
            $item = Clean-YamlScalar -Val $Matches[1]
            if (-not [string]::IsNullOrWhiteSpace($item)) {
                $meta['whitelist'].Add($item.Replace('\', '/'))
            }
            continue
        }

        if ($section -eq 'verification' -and $line -match '^\s+([a-zA-Z0-9_]+)\s*:\s*(.*)$') {
            $subKey = $Matches[1].Trim()
            $meta['verification'][$subKey] = Clean-YamlScalar -Val $Matches[2]
            continue
        }

        if ($section -eq 'review_history') {
            if ($line -match '^\s*-\s*([a-zA-Z0-9_]+)\s*:\s*(.*)$') {
                $currentReview = @{}
                $currentReview[$Matches[1].Trim()] = Clean-YamlScalar -Val $Matches[2]
                $meta['review_history'].Add($currentReview)
                continue
            }
            if ($null -ne $currentReview -and $line -match '^\s+([a-zA-Z0-9_]+)\s*:\s*(.*)$') {
                $currentReview[$Matches[1].Trim()] = Clean-YamlScalar -Val $Matches[2]
                continue
            }
        }
    }

    # Backwards compatibility: fall back to legacy top-level 'preflight' if nested verification.preflight is empty
    if ([string]::IsNullOrWhiteSpace($meta['verification']['preflight']) -and $meta.ContainsKey('preflight')) {
        $meta['verification']['preflight'] = $meta['preflight']
    }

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

function Test-CommitMatch {
    param([string]$RecordedSha, [string]$HeadSha)
    if ([string]::IsNullOrWhiteSpace($RecordedSha) -or [string]::IsNullOrWhiteSpace($HeadSha)) {
        return $false
    }
    $rec = $RecordedSha.Trim().ToLowerInvariant()
    $head = $HeadSha.Trim().ToLowerInvariant()
    if ($rec.Length -lt 7) { return $false }
    return $head.StartsWith($rec)
}

function Get-AllChangedPaths {
    param([string]$RepoRoot, [string]$ResolvedBaseRef)
    $paths = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)

    # 1. Working tree: staged, unstaged, deleted, renamed, and ALL untracked files (-uall)
    $porcelain = @(& git -C $RepoRoot status --porcelain -uall 2>$null)
    foreach ($entry in $porcelain) {
        if ($entry.Length -le 3) { continue }
        $payload = $entry.Substring(3).Trim()
        if ($payload -match '^(.+?)\s+->\s+(.+)$') {
            $oldP = $Matches[1].Trim().Trim('"').Replace('\', '/')
            $newP = $Matches[2].Trim().Trim('"').Replace('\', '/')
            if ($oldP) { [void]$paths.Add($oldP) }
            if ($newP) { [void]$paths.Add($newP) }
        } else {
            $p = $payload.Trim('"').Replace('\', '/')
            if ($p) { [void]$paths.Add($p) }
        }
    }

    # 2. Committed branch diff vs baseline (base_ref...HEAD), including both sides of renames/copies
    if (-not [string]::IsNullOrWhiteSpace($ResolvedBaseRef)) {
        $null = & git -C $RepoRoot rev-parse --verify $ResolvedBaseRef 2>$null
        if ($LASTEXITCODE -eq 0) {
            $diffLines = @(& git -C $RepoRoot diff --name-status -M "$ResolvedBaseRef...HEAD" 2>$null)
            foreach ($dl in $diffLines) {
                if ([string]::IsNullOrWhiteSpace($dl)) { continue }
                $cols = $dl -split "`t"
                if ($cols.Count -ge 3 -and ($cols[0] -match '^[RC]')) {
                    [void]$paths.Add($cols[1].Trim().Replace('\', '/'))
                    [void]$paths.Add($cols[2].Trim().Replace('\', '/'))
                } elseif ($cols.Count -ge 2) {
                    [void]$paths.Add($cols[1].Trim().Replace('\', '/'))
                }
            }
        }
    }

    return @($paths)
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

Write-Host "=== Validate Handoffs (Enforced Harness v2.2) ===" -ForegroundColor Cyan

if ($files.Count -eq 0) {
    Write-Host "No active handoffs to validate (only templates present)." -ForegroundColor Yellow
    exit 0
}

$hasGit  = Test-Path (Join-Path $repoRoot '.git')
$headSha = ''
if ($hasGit) {
    $headSha = (& git -C $repoRoot rev-parse HEAD 2>$null)
    if ($LASTEXITCODE -ne 0) { $headSha = '' }
}

$validStatuses  = @('PENDING', 'IN_PROGRESS', 'READY_FOR_REVIEW', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE', 'REVIEW_PASSED', 'APPROVED')
$validLanes     = @('STANDARD', 'FAST')
$validRisks     = @('LOW', 'MEDIUM', 'HIGH', 'CRITICAL')
$validVerdicts  = @('PENDING', 'REVIEW_PASSED', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE')
$validResults   = @('REVIEW_PASSED', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE')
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
        foreach ($req in @('task_id', 'module', 'lane', 'risk_level', 'status', 'review_round', 'review_verdict')) {
            if (-not $meta.ContainsKey($req) -or [string]::IsNullOrWhiteSpace($meta[$req])) {
                $errors.Add("Missing required frontmatter field: '$req'.")
            }
        }

        $status    = $meta['status']
        $lane      = $meta['lane']
        $risk      = $meta['risk_level']
        $verdict   = $meta['review_verdict']
        $preflight = $meta['verification']['preflight']
        $verCommit = $meta['verification']['commit']
        $history   = $meta['review_history']
        $taskBase  = if (-not [string]::IsNullOrWhiteSpace($BaseRef)) { $BaseRef } elseif ($meta.ContainsKey('base_ref')) { $meta['base_ref'] } else { '' }

        if ([string]::IsNullOrWhiteSpace($preflight)) {
            $errors.Add("Missing required field: 'verification.preflight'.")
        }

        $round = 0
        if ($meta.ContainsKey('review_round') -and ($meta['review_round'] -match '^\d+$')) {
            $round = [int]$meta['review_round']
        } else {
            $errors.Add("Field 'review_round' must be a non-negative integer.")
        }

        if ($status -and ($validStatuses -notcontains $status)) { $errors.Add("Invalid status '$status'.") }
        if ($lane -and ($validLanes -notcontains $lane)) { $errors.Add("Invalid lane '$lane'.") }
        if ($risk -and ($validRisks -notcontains $risk)) { $errors.Add("Invalid risk_level '$risk'.") }
        if ($verdict -and ($validVerdicts -notcontains $verdict)) { $errors.Add("Invalid review_verdict '$verdict'.") }
        if ($preflight -and ($validPreflight -notcontains $preflight)) { $errors.Add("Invalid verification.preflight '$preflight'.") }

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
                if ($p -imatch '(migration|schema|auth|security|secret|\.github/workflows)') {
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

        # 4. Review History Integrity Checks
        if ($round -ne $history.Count) {
            $errors.Add("review_round ($round) must match review_history entry count ($($history.Count)).")
        }

        $expectedRound = 1
        foreach ($entry in $history) {
            $eRound = if ($entry.ContainsKey('round') -and $entry['round'] -match '^\d+$') { [int]$entry['round'] } else { -1 }
            if ($eRound -ne $expectedRound) {
                $errors.Add("review_history entry #$expectedRound has invalid or non-sequential round '$($entry['round'])'.")
            }
            if (-not $entry.ContainsKey('reviewer') -or [string]::IsNullOrWhiteSpace($entry['reviewer'])) {
                $errors.Add("review_history round $expectedRound is missing 'reviewer'.")
            }
            if (-not $entry.ContainsKey('commit') -or [string]::IsNullOrWhiteSpace($entry['commit'])) {
                $errors.Add("review_history round $expectedRound is missing 'commit'.")
            }
            $eRes = if ($entry.ContainsKey('result')) { $entry['result'] } else { '' }
            if ($validResults -notcontains $eRes) {
                $errors.Add("review_history round $expectedRound has invalid result '$eRes'.")
            }
            $eBlockers = if ($entry.ContainsKey('blockers') -and $entry['blockers'] -match '^\d+$') { [int]$entry['blockers'] } else { -1 }
            $eMajors   = if ($entry.ContainsKey('majors') -and $entry['majors'] -match '^\d+$') { [int]$entry['majors'] } else { -1 }
            if ($eBlockers -lt 0 -or $eMajors -lt 0) {
                $errors.Add("review_history round $expectedRound requires non-negative integer 'blockers' and 'majors'.")
            } elseif ($eRes -eq 'REVIEW_PASSED' -and ($eBlockers -gt 0 -or $eMajors -gt 0)) {
                $errors.Add("review_history round $expectedRound cannot be REVIEW_PASSED with blockers=$eBlockers, majors=$eMajors.")
            }
            $expectedRound++
        }

        $lastReview = if ($history.Count -gt 0) { $history[$history.Count - 1] } else { $null }
        if ($null -ne $lastReview -and $lastReview['result'] -ne $verdict) {
            $errors.Add("review_verdict ('$verdict') must match latest review_history result ('$($lastReview['result'])').")
        }

        # 5. Enforced State Machine Transition & Commit-Binding Guards
        if ($status -in @('READY_FOR_REVIEW', 'REVIEW_PASSED', 'APPROVED')) {
            if ($preflight -ne 'PASSED') {
                $errors.Add("Status '$status' requires verification.preflight: PASSED (current: '$preflight').")
            }
            if ([string]::IsNullOrWhiteSpace($verCommit)) {
                $errors.Add("Status '$status' requires non-null verification.commit.")
            } elseif (($CheckCommit -or $CheckGitDiff) -and $hasGit -and (-not [string]::IsNullOrWhiteSpace($headSha))) {
                if (-not (Test-CommitMatch -RecordedSha $verCommit -HeadSha $headSha)) {
                    $errors.Add("Stale verification: verification.commit ('$verCommit') does not match current HEAD ('$($headSha.Substring(0,7))'). Re-run preflight.")
                }
            }
        }

        if ($status -in @('REVIEW_PASSED', 'APPROVED')) {
            if ($verdict -ne 'REVIEW_PASSED') {
                $errors.Add("Status '$status' requires review_verdict: REVIEW_PASSED (current: '$verdict').")
            }
            if ($round -lt 1 -or $null -eq $lastReview) {
                $errors.Add("Status '$status' requires at least 1 independent review entry in review_history.")
            } elseif (-not [string]::IsNullOrWhiteSpace($verCommit)) {
                $revCommit = $lastReview['commit']
                if (-not ($verCommit.StartsWith($revCommit, [System.StringComparison]::OrdinalIgnoreCase) -or $revCommit.StartsWith($verCommit, [System.StringComparison]::OrdinalIgnoreCase))) {
                    $errors.Add("Commit mismatch: latest review_history commit ('$revCommit') does not match verification.commit ('$verCommit').")
                }
            }
            if ($acOpen -gt 0) {
                $errors.Add("Status '$status' cannot have $acOpen unchecked Acceptance Criteria.")
            }
        }

        # 6. 3-Round Circuit Breaker Guard
        if ($round -ge 3 -and $status -notin @('REVIEW_PASSED', 'APPROVED', 'BLOCKED_RESCOPE')) {
            $errors.Add("Circuit Breaker violation: review_round=$round (>= 3) with status '$status'. Must transition to BLOCKED_RESCOPE.")
        }
        if ($round -ge 3 -and $null -ne $lastReview -and $lastReview['result'] -ne 'REVIEW_PASSED' -and $status -ne 'BLOCKED_RESCOPE') {
            $errors.Add("Circuit Breaker violation: round $round did not pass review; status must be BLOCKED_RESCOPE.")
        }

        # 7. Full Git Diff vs Whitelist Check (working tree + untracked -uall + renames + base_ref...HEAD)
        if ($CheckGitDiff -and $hasGit) {
            $changedFiles = Get-AllChangedPaths -RepoRoot $repoRoot -ResolvedBaseRef $taskBase
            foreach ($normCf in $changedFiles) {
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
                    $errors.Add("Whitelist violation: changed/untracked/renamed file '$normCf' is outside task whitelist.")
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
        Write-Host "[PASS] $relPath ($($meta['task_id']) | $($meta['lane']) | $($meta['status']) | round=$($meta['review_round'])/3 | commit=$($meta['verification']['commit']))" -ForegroundColor Green
    }
}

if ($totalErrors -gt 0) {
    Write-Host "`nValidation FAILED with $totalErrors error(s)." -ForegroundColor Red
    exit 1
}

Write-Host "`nAll $($files.Count) handoff(s) PASSED validation." -ForegroundColor Green
exit 0
