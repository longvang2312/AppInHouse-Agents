<#
.SYNOPSIS
    Validates Handoff YAML frontmatter schema, Risk-Based Fast Lane eligibility,
    State Machine transition guards, Maker-Checker self-declared implementer vs reviewer,
    review_history & 3-round Circuit Breaker, ancestor-aware commit-bound verification,
    and PR-scoped Git Diff owned_paths compliance.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\validate-handoff.ps1
    powershell -ExecutionPolicy Bypass -File .harness\scripts\validate-handoff.ps1 -BaseRef origin/main -CheckGitDiff -CheckCommit -RequireApproved
    powershell -ExecutionPolicy Bypass -File .harness\scripts\validate-handoff.ps1 -CheckGitDiff -CheckCommit   # base = mainBranch in .harness/config.json
    powershell -ExecutionPolicy Bypass -File .harness\scripts\validate-handoff.ps1 -Path .harness\state\tasks\T-001-demo.md -CheckGitDiff -CheckCommit
#>
[CmdletBinding()]
param(
    [string]$Path = '',
    [string]$BaseRef = '',
    [switch]$CheckGitDiff,
    [switch]$CheckCommit,

    # CI merge gate: only APPROVED handoffs authorize changes
    [switch]$RequireApproved
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\harness-paths.ps1')
. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')
$repoRoot = $HarnessRoot
$handoffsRoot = Join-Path $repoRoot $HarnessPaths.Handoffs
$config = Get-HarnessConfig -Root $repoRoot

# Maps the aliases used before one-alias-per-role to the standard one, so old handoffs stay valid and '@coder' cannot review '@be'.
# Accepts several identities in one value (e.g. "@be / @db"); unknown names are kept as written.
function Get-RoleIdentities {
    param([string]$Val)
    $aliases = @{
        '@pm' = '@arch'; '@backend' = '@be'; '@coder' = '@be'; '@data' = '@db'
        '@reviewer' = '@qa'; '@ui' = '@fe'; '@devops' = '@ops'; '@deploy' = '@ops'
    }
    $names = New-Object System.Collections.Generic.List[string]
    foreach ($part in ($Val -split '\s*[,/+&]\s*|\s+(?=@)')) {
        $name = $part.Trim().ToLowerInvariant()
        if ($name -eq '') { continue }
        if ($aliases.ContainsKey($name)) { $name = $aliases[$name] }
        $names.Add($name)
    }
    return $names
}

function Parse-HandoffFrontmatter {
    param([string]$Content)
    if ($Content -notmatch '(?s)\A---\r?\n(.*?)\r?\n---') {
        return $null
    }

    $meta = @{
        verification   = @{ commit = ''; preflight = '' }
        review_history = (New-Object System.Collections.Generic.List[hashtable])
        owned_paths    = (New-Object System.Collections.Generic.List[string])
    }

    $yamlBlock = $Matches[1]
    $lines = $yamlBlock -split '\r?\n'
    $section = ''
    $currentReview = $null

    foreach ($line in $lines) {
        if ([string]::IsNullOrWhiteSpace($line) -or $line.TrimStart().StartsWith('#')) {
            continue
        }

        if ($line -match '^([a-zA-Z0-9_]+)\s*:\s*(.*)$') {
            $key = $Matches[1].Trim()
            $rawVal = $Matches[2].Trim()
            $currentReview = $null

            if ($key -eq 'owned_paths') {
                $section = 'owned_paths'
            } elseif ($key -eq 'whitelist') {
                # Renamed in 3.0.0 and not read: the validator reports it, and its patterns authorize nothing
                $section = 'whitelist_removed'
                $meta['whitelist_removed'] = $true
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

        if ($section -eq 'owned_paths' -and $line -match '^\s*-\s*(.+)$') {
            $item = Clean-YamlScalar -Val $Matches[1]
            if (-not [string]::IsNullOrWhiteSpace($item)) {
                $meta['owned_paths'].Add($item.Replace('\', '/'))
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

function Get-ChangedEntries {
    param([string]$Root, [string]$CompareRef)
    $entries = New-Object System.Collections.Generic.List[object]
    $seen = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)

    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        if (-not [string]::IsNullOrWhiteSpace($CompareRef)) {
            # Compare merge-base directly against working tree (covers committed + staged + unstaged)
            $diffLines = @(Invoke-GitQuiet -C $Root diff --name-status -M $CompareRef)
            foreach ($dl in $diffLines) {
                if ([string]::IsNullOrWhiteSpace($dl)) { continue }
                $cols = $dl -split "`t"
                $st = $cols[0].Trim()
                if ($cols.Count -ge 3 -and ($st -match '^[RC]')) {
                    $oldP = $cols[1].Trim().Trim('"').Replace('\', '/')
                    $newP = $cols[2].Trim().Trim('"').Replace('\', '/')
                    $entries.Add([pscustomobject]@{ Status = $st.Substring(0, 1); Path = $newP; OldPath = $oldP })
                    [void]$seen.Add($newP)
                    [void]$seen.Add($oldP)
                } elseif ($cols.Count -ge 2) {
                    $p = $cols[1].Trim().Trim('"').Replace('\', '/')
                    $entries.Add([pscustomobject]@{ Status = $st.Substring(0, 1); Path = $p; OldPath = '' })
                    [void]$seen.Add($p)
                }
            }

            # Add untracked files (Status = 'A')
            $untracked = @(Invoke-GitQuiet -C $Root ls-files --others --exclude-standard)
            foreach ($u in $untracked) {
                if ([string]::IsNullOrWhiteSpace($u)) { continue }
                $p = $u.Trim().Trim('"').Replace('\', '/')
                if (-not $seen.Contains($p)) {
                    $entries.Add([pscustomobject]@{ Status = 'A'; Path = $p; OldPath = '' })
                    [void]$seen.Add($p)
                }
            }
        } else {
            # No base ref: inspect working tree against HEAD
            $porcelain = @(Invoke-GitQuiet -C $Root status --porcelain -uall)
            foreach ($line in $porcelain) {
                if ($line.Length -le 3) { continue }
                $xy = $line.Substring(0, 2)
                $payload = $line.Substring(3).Trim()
                if ($payload -match '^(.+?)\s+->\s+(.+)$') {
                    $oldP = $Matches[1].Trim().Trim('"').Replace('\', '/')
                    $newP = $Matches[2].Trim().Trim('"').Replace('\', '/')
                    $entries.Add([pscustomobject]@{ Status = 'R'; Path = $newP; OldPath = $oldP })
                } else {
                    $p = $payload.Trim('"').Replace('\', '/')
                    $st = 'M'
                    if ($xy -eq '??' -or $xy.StartsWith('A')) { $st = 'A' }
                    elseif ($xy.Contains('D')) { $st = 'D' }
                    elseif ($xy.Contains('R')) { $st = 'R' }
                    $entries.Add([pscustomobject]@{ Status = $st; Path = $p; OldPath = '' })
                }
            }
        }
    } finally {
        $ErrorActionPreference = $prevEap
    }

    return $entries
}

function Test-CommitBinding {
    param(
        [string]$Root,
        [string]$RecordedSha,
        [string]$HandoffRelPath,
        [string]$CompareRef = '',
        [string[]]$OtherHandoffs = @()
    )
    if (-not (Test-CommitId -Root $Root -Sha $RecordedSha)) {
        return "verification.commit '$RecordedSha' is not a valid Git commit ID (7 to 40 hex characters; no branch names or expressions such as HEAD~1)."
    }

    $null = Invoke-GitQuiet -C $Root merge-base --is-ancestor $RecordedSha HEAD
    if ($LASTEXITCODE -ne 0) {
        return "Stale verification: verification.commit '$RecordedSha' is not HEAD or an ancestor of HEAD."
    }

    $disallowed = @(Get-StalePaths -Root $Root -Commit $RecordedSha -CompareRef $CompareRef -Allowed (@($HandoffRelPath) + $OtherHandoffs))
    if ($disallowed.Count -gt 0) {
        return "Stale verification: file(s) modified after verification.commit '$RecordedSha': $($disallowed -join ', '). Only '$HandoffRelPath', '$($HarnessPaths.Progress)', unverified handoffs of other tasks, and files merged unchanged from the base branch may change after preflight. For a task based on another branch than the main branch, pass -BaseRef."
    }

    return $null
}

$templateRefs = if ([string]::IsNullOrWhiteSpace($BaseRef)) { @("origin/$($config.mainBranch)", $config.mainBranch) } else { @($BaseRef) }
$isTemplateMode = Test-TemplateMode -Root $repoRoot -BaseRefs $templateRefs
$hasGit = Test-Path (Join-Path $repoRoot '.git')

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
        Where-Object { $_.Name -notmatch $HarnessTemplateRegex } |
        Sort-Object FullName)
}

Write-Host "=== Validate Handoffs (Enforced Harness) ===" -ForegroundColor Cyan

$totalErrors = 0
$globalErrors = New-Object System.Collections.Generic.List[string]
$globalWarnings = New-Object System.Collections.Generic.List[string]

# Resolve BaseRef strictly when provided (fail if non-existent; never silently skip)
$compareRef = ''
if ($hasGit -and -not [string]::IsNullOrWhiteSpace($BaseRef)) {
    $compareRef = Resolve-CompareRef -Root $repoRoot -RefName $BaseRef
    if ($null -eq $compareRef) {
        $globalErrors.Add("BaseRef '$BaseRef' does not exist in Git. Cannot perform diff verification.")
        $compareRef = ''
    }
}

$validStatuses  = @('PENDING', 'IN_PROGRESS', 'READY_FOR_REVIEW', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE', 'REVIEW_PASSED', 'APPROVED') + $HarnessClosedStatuses
$validLanes     = @('STANDARD', 'FAST')
$validRisks     = @('LOW', 'MEDIUM', 'HIGH', 'CRITICAL')
$validVerdicts  = @('PENDING', 'REVIEW_PASSED', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE')
$validResults   = @('REVIEW_PASSED', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE')
$validPreflight = @('NOT_RUN', 'PASSED', 'FAILED')
# Built-in patterns also cover the harness itself; .harness/config.json can only add patterns, never remove these
$highRiskRegex  = $HarnessHighRiskRegex
foreach ($pattern in $config.highRiskPaths) { $highRiskRegex += "|($pattern)" }
$planningRegex  = $HarnessPlanningRegex

# Parse all handoffs first
$parsedHandoffs = New-Object System.Collections.Generic.List[object]
foreach ($f in $files) {
    $relPath = $f.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
    $raw = Get-Content -Path $f.FullName -Raw -Encoding UTF8
    $meta = Parse-HandoffFrontmatter -Content $raw
    $parsedHandoffs.Add([pscustomobject]@{
        File    = $f
        RelPath = $relPath
        Raw     = $raw
        Meta    = $meta
        Errors  = (New-Object System.Collections.Generic.List[string])
    })
}

# All handoffs, also with -Path: links between tasks and unverified handoffs need the whole folder
$allHandoffs = $parsedHandoffs
if (-not [string]::IsNullOrWhiteSpace($Path) -and (Test-Path $handoffsRoot)) {
    $allHandoffs = @(Get-ChildItem -Path $handoffsRoot -Recurse -Filter '*.md' | Where-Object { $_.Name -notmatch $HarnessTemplateRegex } | ForEach-Object {
        [pscustomobject]@{
            RelPath = $_.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
            Meta    = Parse-HandoffFrontmatter -Content (Get-Content -Path $_.FullName -Raw -Encoding UTF8)
        }
    })
}

# Without -BaseRef, diff against the handoff's base_ref (-Path) or the configured main branch.
# Comparing with HEAD instead would silently ignore everything already committed on the task branch.
if ($hasGit -and ($CheckGitDiff -or $CheckCommit) -and [string]::IsNullOrWhiteSpace($BaseRef)) {
    $baseBranch = $config.mainBranch
    if ((-not [string]::IsNullOrWhiteSpace($Path)) -and $parsedHandoffs.Count -eq 1) {
        $pMeta = $parsedHandoffs[0].Meta
        if ($null -ne $pMeta -and -not [string]::IsNullOrWhiteSpace($pMeta['base_ref'])) { $baseBranch = $pMeta['base_ref'] }
    }
    $compareRef = Resolve-BranchCompareRef -Root $repoRoot -Branch $baseBranch
    if ($null -eq $compareRef) {
        $globalErrors.Add("Base branch '$baseBranch' does not exist in Git (tried 'origin/$baseBranch' and '$baseBranch'). Pass -BaseRef or set mainBranch in $($HarnessPaths.Config).")
        $compareRef = ''
    }
}

# Collect changed entries when -CheckGitDiff or -CheckCommit is requested
$changedEntries = New-Object System.Collections.Generic.List[object]
$changedPathSet = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
if ($hasGit -and ($CheckGitDiff -or $CheckCommit) -and $globalErrors.Count -eq 0) {
    $changedEntries = Get-ChangedEntries -Root $repoRoot -CompareRef $compareRef
    foreach ($ce in $changedEntries) {
        [void]$changedPathSet.Add($ce.Path)
        if (-not [string]::IsNullOrWhiteSpace($ce.OldPath)) { [void]$changedPathSet.Add($ce.OldPath) }
    }
}

# Determine active handoffs scoped to diff (or explicit -Path)
$activeHandoffs = New-Object System.Collections.Generic.List[object]
if ($CheckGitDiff -or $CheckCommit) {
    if (-not [string]::IsNullOrWhiteSpace($Path)) {
        foreach ($ph in $parsedHandoffs) { $activeHandoffs.Add($ph) }
    } else {
        foreach ($ph in $parsedHandoffs) {
            if ($changedPathSet.Contains($ph.RelPath)) {
                $activeHandoffs.Add($ph)
            }
        }
    }
}

# Where this handoff was in the base branch before a possible rename
function Get-BaseHandoffPath {
    param([string]$RelPath)
    $entry = @($changedEntries | Where-Object { $_.Path -eq $RelPath }) | Select-Object -First 1
    if ($entry -and $entry.OldPath) { return $entry.OldPath }
    return $RelPath
}

# Committed versions of a handoff, oldest first: the one in the base branch, then those of the task branch
$handoffVersions = @{}
function Get-HandoffVersions {
    param([string]$RelPath)
    if ($handoffVersions.ContainsKey($RelPath)) { return , $handoffVersions[$RelPath] }
    $versions = New-Object System.Collections.Generic.List[object]
    if ($compareRef) {
        $paths = @(@($RelPath, (Get-BaseHandoffPath $RelPath)) | Select-Object -Unique)
        $commits = @(Invoke-GitQuiet -C $repoRoot log --reverse --topo-order --format=%H "$compareRef..HEAD" '--' @paths | Where-Object { $_ })
        foreach ($commit in @($compareRef) + $commits) {
            foreach ($p in $paths) {
                $text = @(Invoke-GitQuiet -C $repoRoot show "${commit}:$p") -join "`n"
                if ($LASTEXITCODE -ne 0) { continue }
                $versions.Add([pscustomobject]@{ InBase = ($commit -eq $compareRef); Meta = (Parse-HandoffFrontmatter -Content $text) })
                break
            }
        }
    }
    $handoffVersions[$RelPath] = $versions
    return , $versions
}

# Closing a task and using up 3 review rounds are final. Returns 'CLOSED', 'BLOCKED' or ''.
function Get-EarlierEnd {
    param([string]$RelPath)
    $result = ''
    foreach ($version in (Get-HandoffVersions $RelPath)) {
        $old = $version.Meta
        if ($null -eq $old) { continue }
        if ($old['status'] -in $HarnessClosedStatuses) { return 'CLOSED' }
        $rounds = $old['review_history']
        if ($rounds.Count -ge 3 -and $rounds[$rounds.Count - 1]['result'] -ne 'REVIEW_PASSED') { $result = 'BLOCKED' }
    }
    return $result
}

# Follows the status from commit to commit up to the file on disk. A skipped step does not count, so it can be
# repaired by going back to the last valid status. Returns an error text or $null.
function Get-StatusJump {
    param([string]$RelPath, [string]$Status)
    $versions = @((Get-HandoffVersions $RelPath) | ForEach-Object { $_ })
    # An old handoff that only got its YAML now had its status before
    $anyStart = @($versions | Where-Object { $_.InBase -and $null -eq $_.Meta }).Count -gt 0
    $last = ''
    foreach ($next in @($versions | Where-Object { $null -ne $_.Meta }) + @([pscustomobject]@{ InBase = $false; Meta = @{ status = $Status } })) {
        $to = $next.Meta['status']
        if ($next.InBase -or $to -eq $last -or $to -eq 'CANCELLED' -or ($last -eq '' -and $anyStart) -or $HarnessTransitions["$last"] -contains $to) { $last = $to }
    }
    if ($last -eq $Status) { return $null }
    if ($last -eq '') {
        # A squashed pull request brings in only the final version; CI cannot tell it from a skipped flow
        if ($RequireApproved) { return $null }
        return "Status jump: a new handoff cannot start as '$Status'. Commit each status change on its own, beginning with PENDING or IN_PROGRESS."
    }
    $possible = (@($HarnessTransitions[$last]) + 'CANCELLED') -join ', '
    return "Status jump: '$last' -> '$Status' is not allowed (possible: $possible). Set the status back to '$last', commit, and continue one committed step at a time."
}

# A handoff may lack 'requirements_confirmed' only if it already did in the base (created by an older version)
function Test-BaseLacksConfirmation {
    param([string]$RelPath)
    $basePath = Get-BaseHandoffPath $RelPath
    $base = if ($compareRef) { $compareRef } else { 'HEAD' }
    $text = @(Invoke-GitQuiet -C $repoRoot show "${base}:$basePath") -join "`n"
    return ($LASTEXITCODE -eq 0 -and $text -notmatch '(?m)^requirements_confirmed\s*:')
}

# Ids of the features in the feature list; $null when there is no list or it cannot be read (the list itself is checked by verify-features.ps1)
function Get-FeatureIds {
    $listPath = Join-Path $repoRoot $HarnessPaths.Features
    if (-not (Test-Path -LiteralPath $listPath)) { return $null }
    try { $items = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($listPath)) -ErrorAction Stop } catch { return $null }
    $ids = @()
    foreach ($item in $items) { if ($item.id) { $ids += "$($item.id)" } }
    return , $ids
}

# Task IDs across other branches on this machine (local + fetched): returns list of @{ Ref; Path; TaskId }
$script:otherBranchTaskIds = $null
function Get-OtherBranchTaskIds {
    if ($null -ne $script:otherBranchTaskIds) { return , $script:otherBranchTaskIds }
    $list = New-Object System.Collections.Generic.List[object]
    if (-not $hasGit) { $script:otherBranchTaskIds = $list; return , $list }
    $refs = @(Invoke-GitQuiet -C $repoRoot for-each-ref '--format=%(refname)' refs/heads refs/remotes | Where-Object { $_ -and $_ -notmatch '/HEAD$' })
    for ($i = 0; $i -lt $refs.Count; $i += 150) {
        $part = @($refs[$i..([Math]::Min($i + 149, $refs.Count - 1))])
        $hits = @(Invoke-GitQuiet -C $repoRoot grep -E '^task_id\s*:' @part '--' $HarnessPaths.Handoffs)
        foreach ($hit in $hits) {
            if ($hit -match '^([^:]+):([^:]+):task_id\s*:\s*(.*)$') {
                $r = $Matches[1]; $p = $Matches[2].Trim('"').Replace('\', '/'); $id = Clean-YamlScalar -Val $Matches[3]
                if ($p -notmatch '\.md$' -or $p -match $HarnessTemplateRegex -or [string]::IsNullOrWhiteSpace($id)) { continue }
                $list.Add([pscustomobject]@{ Ref = $r; Path = $p; TaskId = $id })
            }
        }
    }
    $script:otherBranchTaskIds = $list
    return , $list
}

# True when $OtherPath is an earlier or later rename of $RelPath in Git history (Trap 25)
function Test-SameRenamedTask {
    param([string]$RelPath, [string]$OtherRef, [string]$OtherPath)
    $histHere = @(Invoke-GitQuiet -C $repoRoot log --follow --name-only '--format=' HEAD '--' $RelPath | Where-Object { $_ } | ForEach-Object { $_.Trim('"').Replace('\', '/') })
    if ($histHere -contains $OtherPath) { return $true }
    $histThere = @(Invoke-GitQuiet -C $repoRoot log --follow --name-only '--format=' $OtherRef '--' $OtherPath | Where-Object { $_ } | ForEach-Object { $_.Trim('"').Replace('\', '/') })
    return ($histThere -contains $RelPath)
}

# Rules marked with $isActive apply only to handoffs in the diff, so finished ones from older versions stay valid

# 1. Schema, State Machine, Maker-Checker, Review History, Circuit Breaker on ALL handoffs
foreach ($ph in $parsedHandoffs) {
    $meta   = $ph.Meta
    $raw    = $ph.Raw
    $errors = $ph.Errors

    if ($ph.RelPath -notmatch "^$($HarnessPathRegex.Handoffs)/[^/]+$") {
        $errors.Add("A task file lies directly in $($HarnessPaths.Handoffs)/, not in a subfolder.")
    }
    if ($null -eq $meta) {
        $errors.Add("Missing YAML frontmatter block (--- ... ---) at top of file. Every file in $($HarnessPaths.Handoffs)/ is a task; start it from $($HarnessPaths.TaskTemplate).")
        continue
    }

    foreach ($req in @('task_id', 'module', 'lane', 'risk_level', 'status', 'implementer', 'review_round', 'review_verdict')) {
        if (-not $meta.ContainsKey($req) -or [string]::IsNullOrWhiteSpace($meta[$req])) {
            $errors.Add("Missing required frontmatter field: '$req'.")
        }
    }

    $status      = $meta['status']
    $lane        = $meta['lane']
    $risk        = $meta['risk_level']
    $implementer = if ($meta.ContainsKey('implementer')) { $meta['implementer'] } else { '' }
    $verdict     = $meta['review_verdict']
    $preflight   = $meta['verification']['preflight']
    $verCommit   = $meta['verification']['commit']
    $history     = $meta['review_history']
    $isActive    = $activeHandoffs.Contains($ph)
    $isClosed    = $status -in $HarnessClosedStatuses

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

    # Filename must start with task_id, and task_id must be unique across different files (also on other branches; Trap 25 allows renames)
    if ($isActive -and -not [string]::IsNullOrWhiteSpace($meta['task_id'])) {
        $tid = $meta['task_id']
        $fileName = [System.IO.Path]::GetFileName($ph.RelPath)
        if ($fileName -inotmatch "^$([regex]::Escape($tid))(-|\.)") {
            $errors.Add("Task file name '$fileName' must start with task_id '$tid'.")
        }
        $localDups = @($allHandoffs | Where-Object { $_.RelPath -ine $ph.RelPath -and $null -ne $_.Meta -and $_.Meta['task_id'] -ieq $tid })
        foreach ($dup in $localDups) {
            $errors.Add("Duplicate task_id '$tid': also used by '$($dup.RelPath)' on this branch.")
        }
        $reportedRefs = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($other in (Get-OtherBranchTaskIds)) {
            if ($other.TaskId -ine $tid -or $other.Path -ieq $ph.RelPath) { continue }
            if ($reportedRefs.Contains($other.Path)) { continue }
            if (Test-SameRenamedTask -RelPath $ph.RelPath -OtherRef $other.Ref -OtherPath $other.Path) { continue }
            [void]$reportedRefs.Add($other.Path)
            $branchLabel = $other.Ref -replace '^refs/(heads|remotes)/', ''
            $errors.Add("Duplicate task_id '$tid': also used by '$($other.Path)' on branch '$branchLabel'.")
        }
    }

    # enabledRoles check on active non-closed tasks (@db is always allowed per agreed assumption; @sec auto-activates on high-risk)
    if ($isActive -and -not $isClosed -and -not [string]::IsNullOrWhiteSpace($implementer)) {
        foreach ($roleId in @(Get-RoleIdentities $implementer)) {
            if ($roleId -eq '@db') { continue }
            if ($config.enabledRoles -notcontains $roleId) {
                $errors.Add("Role '$roleId' in implementer '$implementer' is not enabled in $($HarnessPaths.Config). Add '$roleId' to 'enabledRoles' to use it on tasks.")
            }
        }
    }

    # Format of the date the user confirmed changes in docs/inputs/ (the check that needs it comes in a later step)
    if ($meta.ContainsKey('inputs_confirmed') -and -not [string]::IsNullOrWhiteSpace($meta['inputs_confirmed']) -and $meta['inputs_confirmed'] -notmatch '^\d{4}-\d{2}-\d{2}$') {
        $errors.Add("inputs_confirmed '$($meta['inputs_confirmed'])' must be a date as YYYY-MM-DD, or null.")
    }

    # The feature this task belongs to: null when none. Only tasks in the diff are held to it.
    if ($isActive -and -not $isClosed) {
        if (-not $meta.ContainsKey('feature')) {
            $errors.Add("Missing field 'feature': write 'feature: null' when the task belongs to no feature of $($HarnessPaths.Features).")
        } elseif (-not [string]::IsNullOrWhiteSpace($meta['feature'])) {
            $known = Get-FeatureIds
            if ($null -eq $known) {
                $errors.Add("feature '$($meta['feature'])': $($HarnessPaths.Features) does not exist. Create it from $($HarnessPaths.FeaturesExample), or write 'feature: null'.")
            } elseif ($known -notcontains $meta['feature']) {
                $errors.Add("feature '$($meta['feature'])' is not in $($HarnessPaths.Features) (known: $($known -join ', ')).")
            }
        }
    }

    # Handoffs created before this field existed do not have the key and are accepted
    # A task may be dropped before the user ever confirmed it
    if ($meta.ContainsKey('requirements_confirmed') -and $status -notin @('PENDING', 'CANCELLED') -and $meta['requirements_confirmed'] -notmatch '^\d{4}-\d{2}-\d{2}$') {
        $errors.Add("Status '$status' requires 'requirements_confirmed: YYYY-MM-DD' (the date the user confirmed the request summary, see $($HarnessPaths.Intake)).")
    } elseif (-not $meta.ContainsKey('requirements_confirmed') -and $status -ne 'CANCELLED' -and $isActive -and -not (Test-BaseLacksConfirmation $ph.RelPath)) {
        $errors.Add("This handoff requires 'requirements_confirmed: YYYY-MM-DD' (the date the user confirmed the request summary; 'null' while PENDING).")
    }

    if ($meta.ContainsKey('whitelist_removed')) {
        $errors.Add("The key 'whitelist' was renamed to 'owned_paths' in 3.0.0 and is no longer read, so it authorizes nothing. Rename the key; the patterns stay the same.")
    }
    $wl = $meta['owned_paths']
    if ($null -eq $wl -or $wl.Count -eq 0) {
        if (-not $meta.ContainsKey('whitelist_removed')) { $errors.Add("owned_paths cannot be empty.") }
    } elseif ($isActive -and -not $isClosed) {
        foreach ($p in $wl) {
            if ($p -match '^[./]*([^/]*\*\*|[^/]*\*[^/]*/|\*$)') { $errors.Add("owned_paths pattern '$p' is too broad: start it with a folder or file name.") }
        }
    }

    # Risk-Based Fast Lane Gate (static whitelist + risk check)
    if ($lane -eq 'FAST') {
        if ($risk -in @('HIGH', 'CRITICAL')) {
            $errors.Add("Fast Lane is forbidden for risk_level '$risk'. Must use lane: STANDARD.")
        }
        foreach ($p in $wl) {
            # Test-GlobMatch ignores leading '.' and '/', so './.harness/x' and 'harness/x' name the same file
            $bare = $p.Replace('\', '/').TrimStart('./')
            if (@($p, $bare, ".$bare" | Where-Object { $_ -imatch $highRiskRegex }).Count -gt 0 -or @($HarnessHighRiskSamples | Where-Object { Test-GlobMatch -FilePath $_ -Pattern $p }).Count -gt 0) {
                $errors.Add("Fast Lane owned_paths pattern '$p' touches high-risk area (DB/Auth/Security/CI). Must use lane: STANDARD.")
            }
        }
    }

    # AC checkbox counts
    $ac = Get-AcCounts $raw
    $acDone = $ac.Done
    $acOpen = $ac.Open
    if (($acDone + $acOpen) -eq 0) {
        $errors.Add("No Acceptance Criteria (- [ ] **AC1**...) found.")
    }

    # Review History & Maker-Checker Integrity Checks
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
        } elseif (-not [string]::IsNullOrWhiteSpace($implementer) -and @(Get-RoleIdentities $entry['reviewer'] | Where-Object { @(Get-RoleIdentities $implementer) -contains $_ }).Count -gt 0) {
            $errors.Add("Maker-checker violation: review_history round $expectedRound reviewer '$($entry['reviewer'])' cannot match implementer '$implementer'.")
        }
        $notReviewers = @(Get-RoleIdentities $entry['reviewer'] | Where-Object { $_ -notin @('@qa', '@sec') })
        if ($isActive -and $notReviewers.Count -gt 0) {
            $errors.Add("review_history round $expectedRound reviewer must be '@qa' or '@qa + @sec', not '$($entry['reviewer'])'.")
        } elseif ($isActive -and -not [string]::IsNullOrWhiteSpace($entry['reviewer']) -and @(Get-RoleIdentities $entry['reviewer']) -notcontains '@qa') {
            $errors.Add("review_history round $expectedRound was reviewed by '$($entry['reviewer'])' alone. '@qa' is part of every review; '@sec' only adds the security review. Let '@qa' review too and write reviewer: `"@qa + @sec`".")
        }
        if (-not $entry.ContainsKey('commit') -or [string]::IsNullOrWhiteSpace($entry['commit'])) {
            $errors.Add("review_history round $expectedRound is missing 'commit'.")
        } elseif ($isActive -and $entry['commit'] -notmatch '^[0-9a-fA-F]{7,40}$') {
            $errors.Add("review_history round $expectedRound commit '$($entry['commit'])' is not a commit ID (7 to 40 hex characters).")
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

    # State Machine Transition Guards
    if ($status -in @('READY_FOR_REVIEW', 'REVIEW_PASSED', 'APPROVED')) {
        if ($preflight -ne 'PASSED') {
            $errors.Add("Status '$status' requires verification.preflight: PASSED (current: '$preflight').")
        }
        if ([string]::IsNullOrWhiteSpace($verCommit)) {
            $errors.Add("Status '$status' requires non-null verification.commit.")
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
        if ($isActive -and $ac.OtherOpen -gt 0) {
            $errors.Add("Status '$status' cannot have $($ac.OtherOpen) unchecked item(s) in the Acceptance Criteria section that are not written as '- [ ] **AC1**: ...'. Every open box there counts as unfinished work. Verify the item and check it, or write it in that form and review again.")
        }
    }

    # 3-Round Circuit Breaker Guard
    if ($isActive -and $round -gt 3) {
        $errors.Add("Circuit Breaker violation: a task has at most 3 review rounds (found $round). Close it as FAILED and continue in a new handoff.")
    }
    if ($round -ge 3 -and $status -notin (@('REVIEW_PASSED', 'APPROVED', 'BLOCKED_RESCOPE') + $HarnessClosedStatuses)) {
        $errors.Add("Circuit Breaker violation: review_round=$round (>= 3) with status '$status'. Must transition to BLOCKED_RESCOPE.")
    }
    if ($round -ge 3 -and $null -ne $lastReview -and $lastReview['result'] -ne 'REVIEW_PASSED' -and $status -ne 'BLOCKED_RESCOPE' -and -not $isClosed) {
        $errors.Add("Circuit Breaker violation: round $round did not pass review; status must be BLOCKED_RESCOPE. Stop and reconsider the requirement and the approach with the user.")
    }

    if ($isActive) {
        $end = Get-EarlierEnd $ph.RelPath
        if ($end -eq 'CLOSED' -and -not $isClosed) {
            $errors.Add("This task was already closed (FAILED or CANCELLED), which is final. Continue in a new handoff.")
        } elseif ($end -eq 'BLOCKED' -and -not $isClosed -and $status -ne 'BLOCKED_RESCOPE') {
            $errors.Add("Circuit Breaker violation: this task already failed 3 review rounds, and they cannot be reset. Close it as FAILED or CANCELLED and continue in a new handoff.")
        }
    }

    if ($isActive -and -not $isClosed -and $validStatuses -contains $status) {
        $jump = Get-StatusJump -RelPath $ph.RelPath -Status $status
        if ($jump) { $errors.Add($jump) }
        if ($status -eq 'CHANGES_REQUESTED' -and $verdict -ne 'CHANGES_REQUESTED') {
            $errors.Add("Status 'CHANGES_REQUESTED' requires review_verdict: CHANGES_REQUESTED and its review_history entry (change them together).")
        }
    }

    # Closing a task and continuing in a new one
    $others = @($allHandoffs | Where-Object { $_.RelPath -ne $ph.RelPath -and $null -ne $_.Meta })
    if ($isClosed -and [string]::IsNullOrWhiteSpace($meta['closed_reason'])) {
        $errors.Add("Status '$status' requires 'closed_reason'.")
    }
    if ($status -eq 'FAILED') {
        if ($round -lt 3 -or $null -eq $lastReview -or $lastReview['result'] -eq 'REVIEW_PASSED') {
            $errors.Add("Status 'FAILED' is for a task that did not pass 3 review rounds. Use CANCELLED to drop a task for another reason.")
        }
        $nextIds = @("$($meta['superseded_by'])" -split '\s*,\s*' | Where-Object { $_ })
        if ($nextIds.Count -eq 0) { $errors.Add("Status 'FAILED' requires 'superseded_by' (the task that replaces it). Use CANCELLED when nothing replaces it.") }
        foreach ($id in $nextIds) {
            if ($isActive -and @($others | Where-Object { $_.Meta['task_id'] -ieq $id -and $_.Meta['supersedes'] -ieq $meta['task_id'] }).Count -eq 0) {
                $errors.Add("superseded_by '$id': no other handoff has this task_id together with 'supersedes: $($meta['task_id'])'.")
            }
        }
    }
    if ($isActive -and $status -ne 'PENDING' -and -not [string]::IsNullOrWhiteSpace($meta['supersedes'])) {
        if (@($others | Where-Object { $_.Meta['task_id'] -ieq $meta['supersedes'] -and $_.Meta['status'] -in $HarnessClosedStatuses }).Count -eq 0) {
            $errors.Add("supersedes '$($meta['supersedes'])': close that task as FAILED or CANCELLED before this one starts.")
        }
    }
}

# Handoffs on other branches of this machine (also fetched ones) that hold files: path -> ref
function Get-HeldElsewhere {
    $held = @{}
    $refs = @(Invoke-GitQuiet -C $repoRoot for-each-ref '--format=%(refname)' refs/heads refs/remotes | Where-Object { $_ -and $_ -notmatch '/HEAD$' })
    $open = @(Invoke-GitQuiet -C $repoRoot for-each-ref --no-merged HEAD '--format=%(refname)' refs/heads refs/remotes | Where-Object { $refs -contains $_ })
    if ($open.Count -eq 0) { return $held }
    # One call for many branches, in parts because of the length limit of a command line
    $find = {
        param($Statuses, $In)
        for ($i = 0; $i -lt $In.Count; $i += 150) {
            $part = @($In[$i..([Math]::Min($i + 149, $In.Count - 1))])
            Invoke-GitQuiet -C $repoRoot grep -l -E "^status: *.?($($Statuses -join '|'))" @part '--' $HarnessPaths.Handoffs
        }
    }
    $hits = @(& $find $HarnessHoldingStatuses $open | Where-Object { $_ -match '\.md$' -and $_ -notmatch $HarnessTemplateRegex })
    if ($hits.Count -eq 0) { return $held }
    # A task that is finished on any branch is finished; other branches may still have an older copy.
    # Unless this copy had been finished too and was reopened.
    $ended = "^status: *.?($((@('APPROVED') + $HarnessClosedStatuses) -join '|'))"
    $done = @(& $find (@('APPROVED') + $HarnessClosedStatuses) $refs | ForEach-Object { ($_ -split ':', 2)[1] })
    foreach ($hit in $hits) {
        $ref, $path = $hit -split ':', 2
        if ($held.ContainsKey($path)) { continue }
        if ($done -contains $path -and -not (Invoke-GitQuiet -C $repoRoot log -1 --format=%H -G $ended $ref '--' $path)) { continue }
        $held[$path] = $ref
    }
    return $held
}

# When a task started to hold its files: @{ Time; Commit } of the commit that began the current period of work.
# Giving the files back (PENDING) or reopening an approved task starts a new period. Not committed yet = last.
function Get-HoldStart {
    param([string]$Ref, [string]$RelPath, [string]$TaskId)
    $entries = New-Object System.Collections.Generic.List[object]
    $sha = ''; $time = ''
    # Newest first; follows renames
    foreach ($line in @(Invoke-GitQuiet -C $repoRoot log --follow --topo-order --name-only '--format=@%H %at' $Ref '--' $RelPath)) {
        if ($line -match '^@([0-9a-f]+) (\d+)$') { $sha = $Matches[1]; $time = $Matches[2] }
        elseif ($line) { $entries.Insert(0, @{ Commit = $sha; Time = [long]$time; Path = $line.Trim('"') }) }
    }
    $start = $null; $last = ''
    foreach ($entry in $entries) {
        $text = @(Invoke-GitQuiet -C $repoRoot show "$($entry.Commit):$($entry.Path)") -join "`n"
        if ($LASTEXITCODE -ne 0) { continue }
        $old = Parse-HandoffFrontmatter -Content $text
        if ($null -eq $old -or $old['task_id'] -ine $TaskId) { continue } # e.g. the file this one was copied from
        $status = $old['status']
        if ($status -in $HarnessHoldingStatuses) { if ($null -eq $start -or $last -eq 'APPROVED') { $start = $entry } }
        elseif ($status -eq 'APPROVED') { if ($null -eq $start) { $start = $entry } } # squashed
        else { $start = $null }
        $last = $status
    }
    if ($null -eq $start) { return @{ Commit = 'HEAD'; Time = [long]::MaxValue } }
    return $start
}

# 2. Diff-scoped checks: Commit-Binding, Whitelist & Fast Lane diff checks
if ($hasGit -and ($CheckGitDiff -or $CheckCommit) -and $globalErrors.Count -eq 0) {
    # 2a. docs/inputs/ belongs to the user and may change freely: record input paths for Layer 2 (2c), then leave them out of owned_paths checks.
    # For a file moved into or out of it, the path outside docs/inputs/ is still checked.
    $nonInputChanges = New-Object System.Collections.Generic.List[object]
    $inputChanges = New-Object System.Collections.Generic.List[string]
    foreach ($ce in $changedEntries) {
        $newInInput = $ce.Path -imatch "^$($HarnessPathRegex.Input)/"
        $oldInInput = $ce.OldPath -imatch "^$($HarnessPathRegex.Input)/"
        if ($newInInput) { $inputChanges.Add($ce.Path) }
        if ($oldInInput -and $ce.OldPath -ne $ce.Path) { $inputChanges.Add($ce.OldPath) }
        if ($newInInput -and $ce.OldPath -and -not $oldInInput) {
            $nonInputChanges.Add([pscustomobject]@{ Status = 'D'; Path = $ce.OldPath; OldPath = '' })
        } elseif ($oldInInput -and -not $newInInput) {
            $nonInputChanges.Add([pscustomobject]@{ Status = 'A'; Path = $ce.Path; OldPath = '' })
        } elseif (-not $newInInput) {
            $nonInputChanges.Add($ce)
        }
    }

    # 2b. Commit-binding check on active handoffs only
    if ($CheckCommit -or $CheckGitDiff) {
        # Not $compareRef: with -Path it may come from the handoff's own base_ref
        $staleRef = if ([string]::IsNullOrWhiteSpace($BaseRef)) { "$(Resolve-BranchCompareRef -Root $repoRoot -Branch $config.mainBranch)" } else { $compareRef }
        $unverified = @($allHandoffs | Where-Object { $null -ne $_.Meta -and $_.Meta['status'] -in $HarnessUnverifiedStatuses } | ForEach-Object { $_.RelPath })
        foreach ($ah in $activeHandoffs) {
            if ($null -eq $ah.Meta) { continue }
            $st = $ah.Meta['status']
            $vc = $ah.Meta['verification']['commit']
            if ($st -in @('READY_FOR_REVIEW', 'REVIEW_PASSED', 'APPROVED') -and -not [string]::IsNullOrWhiteSpace($vc)) {
                $cbErr = Test-CommitBinding -Root $repoRoot -RecordedSha $vc -HandoffRelPath $ah.RelPath -CompareRef $staleRef -OtherHandoffs $unverified
                if ($cbErr) {
                    $ah.Errors.Add($cbErr)
                }
            }
        }
    }

    # 2c. Plan checkbox check, owned_paths & Fast Lane diff checks
    if ($CheckGitDiff) {
        # Plans in the diff must use plain '-' bullets, never checkboxes (runs even on planning-only PRs)
        foreach ($ce in $nonInputChanges) {
            if ($ce.Status -eq 'D') { continue }
            if ($ce.Path -notmatch "^$($HarnessPathRegex.Plans)/" -or $ce.Path -match $HarnessTemplateRegex) { continue }
            $planFull = Join-Path $repoRoot $ce.Path
            if (-not (Test-Path -LiteralPath $planFull -PathType Leaf)) { continue }
            $planLines = [System.IO.File]::ReadAllLines($planFull)
            for ($li = 0; $li -lt $planLines.Count; $li++) {
                if ($planLines[$li] -match '^\s*(?:[-*+]|\d+[.)])\s*\[[ xX~]\]') {
                    $globalErrors.Add("Plan checkbox violation: '$($ce.Path)' line $($li + 1) has a checkbox. Plans use plain '-' bullets: change '- [ ]' to '-', or move the check into a task's Acceptance Criteria.")
                }
            }
        }

        $planningOnly = @($nonInputChanges | Where-Object {
            $_.Path -inotmatch $planningRegex -or
            ($_.OldPath -and $_.OldPath -inotmatch $planningRegex) -or
            ($_.Status -in @('D', 'R') -and "$($_.Path) $($_.OldPath)" -imatch "$($HarnessPathRegex.Handoffs)/")
        }).Count -eq 0

        # Handoffs that authorize changes: all active open ones locally, only APPROVED ones with -RequireApproved
        $authorizing = @($activeHandoffs | Where-Object {
            $null -ne $_.Meta -and $_.Meta['status'] -notin $HarnessClosedStatuses -and ((-not $RequireApproved) -or $_.Meta['status'] -eq 'APPROVED')
        })
        $handoffKind = if ($RequireApproved) { 'APPROVED handoff' } else { 'active handoff' }
        $activeHandoffPaths = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($ah in $activeHandoffs) { [void]$activeHandoffPaths.Add($ah.RelPath) }

        # Layer 2 for docs/inputs/: warn locally, fail in CI unless an authorizing task has inputs_confirmed (Template Mode: warn only)
        if ($inputChanges.Count -gt 0 -and -not $planningOnly) {
            $inputsConfirmed = @($authorizing | Where-Object { $_.Meta['inputs_confirmed'] -match '^\d{4}-\d{2}-\d{2}$' }).Count -gt 0
            if (-not $inputsConfirmed) {
                $inputList = ($inputChanges | Select-Object -Unique) -join ', '
                $msg = "$($HarnessPaths.Input)/ changed next to task files ($inputList). Agents never write to $($HarnessPaths.Input)/; ask the user to confirm those changes are theirs and record 'inputs_confirmed: YYYY-MM-DD' in the task handoff."
                if ($RequireApproved -and -not $isTemplateMode) {
                    $globalErrors.Add($msg)
                } else {
                    $globalWarnings.Add($msg)
                }
            }
        }

        if ($planningOnly) {
            # Wave plans, ADRs, new handoffs and reports: nothing to authorize
        } elseif ($activeHandoffs.Count -eq 0) {
            if ($isTemplateMode) {
                $globalWarnings.Add("Diff has $($nonInputChanges.Count) changed file(s) without an added/modified handoff (Template Mode: WARN only).")
            } else {
                $globalErrors.Add("Diff has $($nonInputChanges.Count) changed file(s) without any added or modified handoff in $($HarnessPaths.Handoffs)/.")
            }
        } elseif ($activeHandoffs.Count -gt 0) {
            # Every changed non-input file must match the whitelist of at least one authorizing handoff.
            # .harness/state/progress.md and the active handoff files themselves are always allowed.
            foreach ($ce in $nonInputChanges) {
                $pathsToCheck = @($ce.Path)
                if (-not [string]::IsNullOrWhiteSpace($ce.OldPath)) { $pathsToCheck += $ce.OldPath }

                foreach ($p in $pathsToCheck) {
                    if ($p -ieq $HarnessPaths.Progress -or $activeHandoffPaths.Contains($p)) { continue }
                    $matched = $false
                    foreach ($ah in $authorizing) {
                        foreach ($pat in $ah.Meta['owned_paths']) {
                            if (Test-GlobMatch -FilePath $p -Pattern $pat) {
                                $matched = $true
                                break
                            }
                        }
                        if ($matched) { break }
                    }
                    if (-not $matched) {
                        $globalErrors.Add("Scope violation: changed file '$p' is not in owned_paths of any $handoffKind.")
                    }
                }
            }

            # Two tasks in progress may not change the same file. The one that started first keeps it.
            # Approved work in this diff is checked too: otherwise signing it, or CI, would let the conflict through.
            $working = @($activeHandoffs | Where-Object { $null -ne $_.Meta -and $_.Meta['status'] -in ($HarnessHoldingStatuses + 'APPROVED') })
            if ($working.Count -gt 0) {
                # A handoff that is REVIEW_PASSED in the base branch was merged without the final signature
                $holders = @($allHandoffs | Where-Object { $null -ne $_.Meta -and $_.Meta['status'] -in $HarnessHoldingStatuses -and ($_.Meta['status'] -ne 'REVIEW_PASSED' -or $activeHandoffPaths.Contains($_.RelPath)) } |
                    ForEach-Object { [pscustomobject]@{ RelPath = $_.RelPath; Ref = 'HEAD'; Meta = $_.Meta } })
                $here = @($allHandoffs | Where-Object { $null -ne $_.Meta -and $_.Meta['status'] -ne 'PENDING' } | ForEach-Object { $_.RelPath })
                foreach ($item in (Get-HeldElsewhere).GetEnumerator()) {
                    if ($here -contains $item.Key) { continue } # this branch has its own copy
                    $meta = Parse-HandoffFrontmatter -Content (@(Invoke-GitQuiet -C $repoRoot show "$($item.Value):$($item.Key)") -join "`n")
                    if ($null -ne $meta) { $holders += [pscustomobject]@{ RelPath = $item.Key; Ref = $item.Value; Meta = $meta } }
                }
                $paths = @($nonInputChanges | ForEach-Object { $_.Path; $_.OldPath } | Where-Object { $_ -and $_ -ine $HarnessPaths.Progress -and -not $activeHandoffPaths.Contains($_) } | Select-Object -Unique)
                foreach ($ah in $working) {
                    $own = @($paths | Where-Object { $p = $_; @($ah.Meta['owned_paths'] | Where-Object { Test-GlobMatch -FilePath $p -Pattern $_ }).Count -gt 0 })
                    $mine = $null
                    foreach ($holder in $holders) {
                        if ($own.Count -eq 0 -or $holder.RelPath -eq $ah.RelPath -or $holder.Meta['task_id'] -ieq $ah.Meta['task_id'] -or $holder.Meta['task_id'] -ieq $ah.Meta['supersedes']) { continue }
                        $shared = @($own | Where-Object { $p = $_; @($holder.Meta['owned_paths'] | Where-Object { Test-GlobMatch -FilePath $p -Pattern $_ }).Count -gt 0 })
                        if ($shared.Count -eq 0) { continue }
                        if ($null -eq $mine) { $mine = Get-HoldStart -Ref 'HEAD' -RelPath $ah.RelPath -TaskId $ah.Meta['task_id'] }
                        $theirs = Get-HoldStart -Ref $holder.Ref -RelPath $holder.RelPath -TaskId $holder.Meta['task_id']
                        if ($mine.Time -lt $theirs.Time -or ($mine.Time -eq $theirs.Time -and [string]::CompareOrdinal($ah.RelPath, $holder.RelPath) -lt 0)) { continue }
                        if ($holder.Ref -eq 'HEAD') {
                            # Same branch: only what changed since this task started can be its own work
                            $since = @(Invoke-GitQuiet -C $repoRoot diff --name-only --no-renames $mine.Commit) + @(Invoke-GitQuiet -C $repoRoot ls-files --others --exclude-standard)
                            $shared = @($shared | Where-Object { $since -contains $_ })
                            if ($shared.Count -eq 0) { continue }
                        }
                        $where = if ($holder.Ref -eq 'HEAD') { 'this branch' } else { "branch '$($holder.Ref -replace '^refs/(heads|remotes)/', '')'" }
                        $ah.Errors.Add("File conflict: $($shared -join ', ') belongs to $($holder.Meta['task_id']) ($($holder.Meta['status']), $where), which started first. Finish that task (APPROVED, or CANCELLED if it was dropped) or agree with the user on owned_paths that do not overlap.")
                    }
                }
            }

            # High-risk work must have been reviewed by @sec as well
            foreach ($ah in $activeHandoffs) {
                if ($null -eq $ah.Meta -or $ah.Meta['status'] -notin @('REVIEW_PASSED', 'APPROVED') -or $ah.Meta['review_history'].Count -eq 0) { continue }
                $last = $ah.Meta['review_history'][$ah.Meta['review_history'].Count - 1]
                if (@(Get-RoleIdentities $last['reviewer']) -contains '@sec') { continue }
                $why = if ($ah.Meta['risk_level'] -in @('HIGH', 'CRITICAL')) { "risk_level $($ah.Meta['risk_level'])" } else { '' }
                foreach ($p in @($nonInputChanges | ForEach-Object { $_.Path; $_.OldPath } | Where-Object { $_ })) {
                    if ($why) { break }
                    if ($p -inotmatch $highRiskRegex -or $activeHandoffPaths.Contains($p)) { continue }
                    if (@($ah.Meta['owned_paths'] | Where-Object { Test-GlobMatch -FilePath $p -Pattern $_ }).Count -gt 0) { $why = "high-risk file '$p'" }
                }
                if ($why) { $ah.Errors.Add("Security review missing: $why needs '@sec' in the last review_history entry (e.g. reviewer: `"@qa + @sec`").") }
            }

            # Fast Lane diff checks (file count <= 3 excluding handoffs & .harness/state/progress.md; actual changed files not in high-risk areas)
            foreach ($ah in $activeHandoffs) {
                if ($null -eq $ah.Meta -or $ah.Meta['lane'] -ne 'FAST' -or $ah.Meta['status'] -in $HarnessClosedStatuses) { continue }
                # A task that is only prepared next to a started one is not charged with the files of that task
                if ($ah.Meta['status'] -eq 'PENDING' -and @($authorizing | Where-Object { $_.Meta['status'] -ne 'PENDING' }).Count -gt 0) { continue }

                $fastCodeFiles = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
                foreach ($ce in $nonInputChanges) {
                    $p = $ce.Path
                    if ($activeHandoffPaths.Contains($p) -or $p -ieq $HarnessPaths.Progress) { continue }

                    # Check if this changed file belongs to this Fast Lane handoff (or if it's the only active handoff)
                    $belongs = ($activeHandoffs.Count -eq 1)
                    if (-not $belongs) {
                        foreach ($pat in $ah.Meta['owned_paths']) {
                            if (Test-GlobMatch -FilePath $p -Pattern $pat) { $belongs = $true; break }
                        }
                    }
                    if (-not $belongs) { continue }

                    [void]$fastCodeFiles.Add($p)
                    if ($p -imatch $highRiskRegex) {
                        $ah.Errors.Add("Fast Lane violation: changed file '$p' touches high-risk area (DB/Auth/Security/CI). Must use lane: STANDARD.")
                    }
                    if (-not [string]::IsNullOrWhiteSpace($ce.OldPath) -and $ce.OldPath -imatch $highRiskRegex) {
                        $ah.Errors.Add("Fast Lane violation: renamed/moved file '$($ce.OldPath)' touches high-risk area (DB/Auth/Security/CI). Must use lane: STANDARD.")
                    }
                }

                if ($fastCodeFiles.Count -gt 3) {
                    $ah.Errors.Add("Fast Lane violation: diff contains $($fastCodeFiles.Count) changed file(s) (max 3 excluding handoff and $($HarnessPaths.Progress)). Must use lane: STANDARD.")
                }
            }
        }
    }
}

# Report results
if ($parsedHandoffs.Count -eq 0 -and $globalErrors.Count -eq 0 -and $globalWarnings.Count -eq 0) {
    Write-Host "No active handoffs to validate (only templates present)." -ForegroundColor Yellow
    exit 0
}

foreach ($ph in $parsedHandoffs) {
    if ($ph.Errors.Count -gt 0) {
        Write-Host "[FAIL] $($ph.RelPath)" -ForegroundColor Red
        foreach ($e in $ph.Errors) {
            Write-Host "       - $e" -ForegroundColor Red
        }
        $totalErrors += $ph.Errors.Count
    } else {
        Write-Host "[PASS] $($ph.RelPath) ($($ph.Meta['task_id']) | $($ph.Meta['lane']) | $($ph.Meta['status']) | round=$($ph.Meta['review_round'])/3 | commit=$($ph.Meta['verification']['commit']))" -ForegroundColor Green
    }
}

foreach ($w in $globalWarnings) {
    Write-Host "[WARN] $w" -ForegroundColor Yellow
}

foreach ($ge in $globalErrors) {
    Write-Host "[FAIL] $ge" -ForegroundColor Red
    $totalErrors++
}

if ($totalErrors -gt 0) {
    Write-Host "`nValidation FAILED with $totalErrors error(s)." -ForegroundColor Red
    exit 1
}

if ($globalWarnings.Count -gt 0) {
    Write-Host "`nValidation PASSED WITH WARNINGS ($($globalWarnings.Count) warning(s))." -ForegroundColor Yellow
    exit 0
}

Write-Host "`nAll $($parsedHandoffs.Count) handoff(s) PASSED validation." -ForegroundColor Green
exit 0
