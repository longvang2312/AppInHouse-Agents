# The 3-round limit and what comes after it.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- 3-round circuit breaker ---
# INSTALL.md: a project with another main branch changes base_ref in both templates. The tests must not depend on it. The name is one no project uses, or there is nothing to commit
foreach ($template in @('_TEMPLATE-STANDARD.md', '_TEMPLATE-FAST.md')) { Edit-RepoFile ".harness/state/tasks/$template" '(?m)^base_ref: .*$' 'base_ref: no-such-main' }
$null = Save-Commit 'another main branch in the templates'
Start-Case
$rounds = "review_history:`n" + ((1..3 | ForEach-Object { "  - round: $_`n    reviewer: `"@qa`"`n    commit: abcdef1`n    result: CHANGES_REQUESTED`n    blockers: 1`n    majors: 0" }) -join "`n")
Write-Handoff -Status CHANGES_REQUESTED
$text = [System.IO.File]::ReadAllText((Join-Path $work $handoff)).Replace('review_history: []', $rounds).Replace('review_round: 0', 'review_round: 3').Replace('review_verdict: PENDING', 'review_verdict: CHANGES_REQUESTED')
Write-RepoFile $handoff $text
Assert-Run 'third failed round with CHANGES_REQUESTED fails' 1 'must be BLOCKED_RESCOPE' $validator
$lastResult = $rounds.LastIndexOf('CHANGES_REQUESTED')
$rescoped = $rounds.Remove($lastResult, 'CHANGES_REQUESTED'.Length).Insert($lastResult, 'BLOCKED_RESCOPE')
$text = $text.Replace($rounds, $rescoped).Replace("`nstatus: CHANGES_REQUESTED", "`nstatus: BLOCKED_RESCOPE")
Write-RepoFile $handoff $text.Replace('review_verdict: CHANGES_REQUESTED', 'review_verdict: BLOCKED_RESCOPE')
Assert-Run 'third failed round with BLOCKED_RESCOPE passes' 0 '' $validator

# --- After 3 failed rounds: close the task and continue in a new handoff ---
$next = '.harness/state/tasks/T-002-demo.md'
Edit-RepoFile $handoff '(?m)^status: .*$' 'status: FAILED'
Assert-Run 'FAILED needs a reason and a new task' 1 'requires .closed_reason[\s\S]*requires .superseded_by' $validator $localArgs
Edit-RepoFile $handoff '(?m)^closed_reason: null' 'closed_reason: "wrong approach"'
Edit-RepoFile $handoff '(?m)^superseded_by: null' 'superseded_by: T-002'
Assert-Run 'FAILED needs the new handoff to exist' 1 "no other handoff has this task_id" $validator $localArgs
Write-Handoff -Id T-002 -Status PENDING -Confirmed ''
Assert-Run 'the new handoff must point back' 1 "together with 'supersedes: T-001'" $validator $localArgs
Edit-RepoFile $next '(?m)^supersedes: null' 'supersedes: T-001'
Assert-Run 'links are found with -Path as well' 0 '' $validator (@('-Path', $handoff) + $localArgs)
$null = Save-Commit 'close and replace'
Assert-Run 'PR with the FAILED task and its PENDING successor merges' 0 '' $validator $ciArgs
Assert-Run 'status lists closed tasks separately' 0 'FAILED/CANCELLED: 1' 'status.ps1'
Edit-RepoFile $next '(?m)^status: .*$' 'status: IN_PROGRESS'
Assert-Run 'the successor needs its own confirmation' 1 'requires .requirements_confirmed' $validator $localArgs
Edit-RepoFile $next '(?m)^requirements_confirmed: null' 'requirements_confirmed: 2026-01-02'
Write-RepoFile 'src/core/a.txt' 'a'
Assert-Run 'the successor starts with zero rounds' 0 '' $validator $localArgs
Edit-RepoFile $handoff '(?m)^status: .*$' 'status: BLOCKED_RESCOPE'
Assert-Run 'the successor cannot start before the old task is closed' 1 'close that task as FAILED or CANCELLED' $validator $localArgs
Edit-RepoFile $handoff '(?m)^status: .*$' 'status: FAILED'
$closed = [System.IO.File]::ReadAllText((Join-Path $work $handoff))
Write-Handoff -Status IN_PROGRESS
Assert-Run 'a closed task cannot be reopened' 1 'already closed' $validator $localArgs
Write-RepoFile $handoff $closed
Remove-Item (Join-Path $work $next)
Assert-Run 'a FAILED handoff does not authorize code' 1 "Scope violation: changed file 'src/core/a.txt'" $validator $localArgs
Edit-RepoFile $handoff '(?m)^    majors: 0$(?![\s\S]*^    majors: 0$)' "    majors: 0`n  - round: 4`n    reviewer: `"@qa`"`n    commit: abcdef1`n    result: CHANGES_REQUESTED`n    blockers: 1`n    majors: 0"
Edit-RepoFile $handoff '(?m)^review_round: 3' 'review_round: 4'
Assert-Run 'a fourth review round is rejected' 1 'at most 3 review rounds' $validator $localArgs
Start-Case
Write-Handoff -Status BLOCKED_RESCOPE
Write-RepoFile $handoff $text.Replace('review_verdict: CHANGES_REQUESTED', 'review_verdict: BLOCKED_RESCOPE')
$sha = Save-Commit 'blocked after 3 rounds'
Write-Handoff -Status APPROVED -Commit $sha; $null = Save-Commit 'rounds reset'
Assert-Run 'rounds cannot be reset on the task branch' 1 'already failed 3 review rounds' $validator $ciArgs
$null = Invoke-GitQuiet branch -f with-blocked $sha
Assert-Run 'rounds cannot be reset after merging the blocked task' 1 'already failed 3 review rounds' $validator @('-BaseRef', 'with-blocked', '-CheckGitDiff', '-CheckCommit', '-RequireApproved')
Start-Case
$null = Invoke-GitQuiet branch -q -D with-blocked
Write-Handoff -Status CANCELLED -Confirmed ''
Assert-Run 'CANCELLED needs a reason' 1 'requires .closed_reason' $validator $localArgs
Edit-RepoFile $handoff '(?m)^closed_reason: null' 'closed_reason: "no longer needed"'
Assert-Run 'CANCELLED needs no successor' 0 '' $validator $localArgs
Edit-RepoFile $handoff '(?m)^status: .*$' 'status: FAILED'
Assert-Run 'FAILED needs 3 failed rounds' 1 'did not pass 3 review rounds' $validator $localArgs
