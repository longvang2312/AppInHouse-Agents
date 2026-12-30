# Two tasks may not change the same file.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Two tasks in progress may not change the same file ---
Start-Case
$env:GIT_AUTHOR_DATE = '2026-01-01T10:00:00Z'
Write-Handoff; $null = Save-Commit 'first task starts'
Remove-Item Env:GIT_AUTHOR_DATE
$null = Invoke-GitQuiet branch -f feat/first
Start-Case
Write-Handoff -Id T-002 -ExtraOwnedPath 'src/other/**'; Write-RepoFile 'src/other/b.txt' 'b'; $null = Save-Commit 'second task starts'
Assert-Run 'tasks on two branches may change different files' 0 '' $validator $localArgs
Write-RepoFile 'src/core/a.txt' 'a'
Assert-Run 'a file held by a task on another branch is blocked' 1 "File conflict: src/core/a\.txt belongs to T-001 \(IN_PROGRESS, branch 'feat/first'\)" $validator $localArgs
$null = Save-Commit 'second task edits'; $null = Invoke-GitQuiet branch -f feat/second
$sha = Invoke-GitQuiet rev-parse HEAD
Write-Handoff -Id T-002 -ExtraOwnedPath 'src/other/**' -Status APPROVED -Commit $sha; $null = Save-Commit 'approved anyway'
Assert-Run 'signing APPROVED does not get around the conflict' 1 'File conflict: src/core/a\.txt' $validator $localArgs
Assert-Run 'nor does the merge gate' 1 'File conflict: src/core/a\.txt' $validator $ciArgs
$null = Invoke-GitQuiet reset -q --hard feat/second
$null = Invoke-GitQuiet checkout -q feat/first
Write-RepoFile 'src/core/a.txt' 'first'
Assert-Run 'the task that started first keeps the file' 0 '' $validator $localArgs
$sha = Save-Commit 'first task edits'
$null = Invoke-GitQuiet branch -f feat/copy
Write-Handoff -Status APPROVED -Commit $sha; $null = Save-Commit 'first task done'
$null = Invoke-GitQuiet checkout -q feat/second
Assert-Run 'an approved task releases its files, also with an older copy around' 0 '' $validator $localArgs
$null = Invoke-GitQuiet branch -q -D feat/first
Assert-Run 'without the approval the file is held again' 1 'File conflict' $validator $localArgs
$null = Invoke-GitQuiet update-ref refs/remotes/origin/feat/first feat/copy
$null = Invoke-GitQuiet branch -q -D feat/copy
Assert-Run 'a fetched branch counts as well' 1 "branch 'origin/feat/first'" $validator $localArgs
$null = Invoke-GitQuiet update-ref -d refs/remotes/origin/feat/first
Write-Handoff
Assert-Run 'two tasks on one branch: a file only the first one changed is no conflict' 0 '' $validator $localArgs
Write-RepoFile 'src/core/a.txt' 'edited by the later task'
Assert-Run 'two open tasks on one branch: the later one is blocked' 1 'File conflict: src/core/a\.txt belongs to T-002 \(IN_PROGRESS, this branch\)' $validator $localArgs
Write-Handoff -Status PENDING
Assert-Run 'a task that has not started holds nothing' 0 '' $validator $localArgs
# Start times: a rename keeps it, giving the files back or reopening an approved task starts anew
function Save-At { param([string]$Date, [string]$Message) $env:GIT_AUTHOR_DATE = "${Date}T10:00:00Z"; try { Save-Commit $Message } finally { Remove-Item Env:GIT_AUTHOR_DATE } }
foreach ($case in @('renamed', 'released', 'reopened')) {
    Start-Case
    Write-Handoff; $null = Save-At '2026-01-01' 'first starts'
    if ($case -eq 'renamed') { $null = Invoke-GitQuiet mv $handoff .harness/state/tasks/T-001-new-name.md; $null = Save-At '2026-03-01' 'rename' }
    else {
        if ($case -eq 'released') { Write-Handoff -Status PENDING } else { Write-Handoff -Status APPROVED -Commit (Invoke-GitQuiet rev-parse HEAD) }
        $null = Save-At '2026-01-02' $case
        $null = Invoke-GitQuiet branch -f feat/before
        Write-Handoff; $null = Save-At '2026-03-01' 'first resumes'
    }
    $null = Invoke-GitQuiet branch -f feat/first
    Start-Case
    Write-Handoff -Id T-002; Write-RepoFile 'src/core/a.txt' 'b'; $null = Save-At '2026-02-01' 'second starts'
    $null = Invoke-GitQuiet branch -f feat/second
    $blocked = $case -eq 'renamed'
    Assert-Run "first task $($case): the second is $(if ($blocked) { 'blocked' } else { 'free' })" $(if ($blocked) { 1 } else { 0 }) $(if ($blocked) { 'File conflict' } else { '' }) $validator $localArgs
    $null = Invoke-GitQuiet checkout -q feat/first
    Write-RepoFile 'src/core/a.txt' 'a'
    Assert-Run "first task $($case): the first is $(if ($blocked) { 'free' } else { 'blocked' })" $(if ($blocked) { 0 } else { 1 }) $(if ($blocked) { '' } else { 'File conflict' }) $validator $localArgs
}
Start-Case
Write-Handoff -Id T-003; Write-RepoFile 'src/core/a.txt' 'c'
Assert-Run 'a reopened task holds its files although another branch shows it as APPROVED' 1 'belongs to T-001' $validator $localArgs
Start-Case
foreach ($name in @('first', 'second', 'before')) { $null = Invoke-GitQuiet branch -q -D "feat/$name" }
Write-Handoff -Status REVIEW_PASSED -Commit (Invoke-GitQuiet rev-parse HEAD); $null = Save-Commit 'merged without the signature'
$null = Invoke-GitQuiet branch -f with-unsigned
Write-Handoff -Id T-002; Write-RepoFile 'src/core/a.txt' 'b'
Assert-Run 'an old task merged as REVIEW_PASSED holds nothing' 0 '' $validator @('-BaseRef', 'with-unsigned', '-CheckGitDiff', '-CheckCommit')

# --- Duplicate task_id and filename check (Point P, Trap 25) ---
Start-Case
Write-Handoff -Id T-010
Move-Item (Join-Path $work '.harness/state/tasks/T-010-demo.md') (Join-Path $work '.harness/state/tasks/wrong-name.md')
Assert-Run 'task filename not starting with task_id fails' 1 "Task file name 'wrong-name\.md' must start with task_id 'T-010'" $validator $localArgs
Move-Item (Join-Path $work '.harness/state/tasks/wrong-name.md') (Join-Path $work '.harness/state/tasks/T-010-demo.md')
$null = Save-Commit 't-010 on first branch'
$null = Invoke-GitQuiet branch -f feat/t010-first
Start-Case
Write-Handoff -Id T-010
Move-Item (Join-Path $work '.harness/state/tasks/T-010-demo.md') (Join-Path $work '.harness/state/tasks/T-010-other.md')
Assert-Run 'duplicate task_id in another file on another branch fails' 1 "Duplicate task_id 'T-010': also used by '\.harness/state/tasks/T-010-demo\.md' on branch 'feat/t010-first'" $validator $localArgs
Remove-Item (Join-Path $work '.harness/state/tasks/T-010-other.md')
$null = Invoke-GitQuiet checkout -q feat/t010-first
Edit-RepoFile '.harness/state/tasks/T-010-demo.md' '(?m)^task_id: ' '"task_id": '
$null = Save-Commit 'quoted key'
$null = Invoke-GitQuiet checkout -q feat/case
Write-Handoff -Id T-010
Move-Item (Join-Path $work '.harness/state/tasks/T-010-demo.md') (Join-Path $work '.harness/state/tasks/T-010-other.md')
Assert-Run 'a quoted task_id key on another branch counts too' 1 "Duplicate task_id 'T-010'.*on branch 'feat/t010-first'" $validator $localArgs
$null = Invoke-GitQuiet branch -f feat/t010-first feat/t010-first~1
Remove-Item (Join-Path $work '.harness/state/tasks/T-010-other.md')
$null = Invoke-GitQuiet checkout -q feat/t010-first
$null = Invoke-GitQuiet mv '.harness/state/tasks/T-010-demo.md' '.harness/state/tasks/T-010-renamed.md'
$null = Save-Commit 'renamed t-010'
Assert-Run 'renamed task file is not flagged as duplicate of its old name' 0 '' $validator $localArgs
$null = Invoke-GitQuiet checkout -q main
$null = Invoke-GitQuiet branch -q -D feat/t010-first
$null = Invoke-GitQuiet branch -q -D with-unsigned

# --- spawn-worktree.ps1 (Point N, Trap 23) ---
Start-Case
Write-Handoff -Id T-020 -Status PENDING -Confirmed '' -ExtraOwnedPath 'src/orders/**'
Assert-Run 'spawn-worktree refuses an uncommitted task file' 1 'is not committed yet' 'spawn-worktree.ps1' @('-Task', 'T-020')
$null = Save-Commit 'commit T-020'
Write-Handoff -Id T-021 -Status IN_PROGRESS -ExtraOwnedPath 'src/orders/api/**'
$null = Save-Commit 'commit T-021 overlapping'
Assert-Run 'spawn-worktree refuses overlapping owned_paths with an open task' 1 'overlap with open task' 'spawn-worktree.ps1' @('-Task', 'T-020')
# Patterns are compared, not files. A base ref that does not exist stops the script right after this check, without a worktree
foreach ($case in @(
        @('src/core/a*', 'src/core/abc.cs', $true), @('src/core/abc.cs', 'src/core/a*', $true), @('src/core/a*.cs', 'src/core/ab*.cs', $true), @('src/a*/x.cs', 'src/api/**', $true),
        @('src/', 'src/billing/**', $true), @('src/billing/api', 'src/billing/**', $true), @('src/a.', 'src/a', $true), @('src\billing\**', './SRC//billing/x', $true),
        @('src/a', 'src/ab', $false), @('src/bill/**', 'src/billing/**', $false), @('src/core/a*', 'src/core/b.cs', $false),
        @('.harness/state/progress.md', '.harness/state/progress.md', $false))) {
    foreach ($side in @(@('T-020', 'PENDING', $case[0]), @('T-021', 'IN_PROGRESS', $case[1]))) {
        $own = "owned_paths:`n  - `"$($side[2])`"`n  - `".harness/state/tasks/$($side[0])-demo.md`"`n---"
        $task = [System.IO.File]::ReadAllText((Join-Path $work ".harness/state/tasks/$($side[0])-demo.md")) -replace "`r`n", "`n"
        $front = $task.IndexOf("`nowned_paths:") + 1
        Write-RepoFile ".harness/state/tasks/$($side[0])-demo.md" ($task.Substring(0, $front) + $own + $task.Substring($task.IndexOf("`n---", $front) + 4))
    }
    if (@(Invoke-GitQuiet status --porcelain).Count -gt 0) { $null = Save-Commit 'other owned_paths' }
    Assert-Run "spawn-worktree: '$($case[0])' and '$($case[1])' $(if ($case[2]) { 'overlap' } else { 'do not overlap' })" 1 $(if ($case[2]) { 'overlap with open task' } else { "Base ref 'no-such-ref' does not exist" }) 'spawn-worktree.ps1' @('-Task', 'T-020', '-BaseRef', 'no-such-ref')
}
# Tasks are planned as PENDING and committed together: they count as open too
$other = '.harness/state/tasks/T-021-demo.md'
Write-Handoff -Id T-020 -Status PENDING -Confirmed '' -ExtraOwnedPath 'src/orders/**'
Write-Handoff -Id T-021 -Status PENDING -Confirmed '' -ExtraOwnedPath 'src/orders/api/**'
$null = Save-Commit 'plan both'
Assert-Run 'spawn-worktree: a PENDING task is open too' 1 'overlap with open task\(s\): T-021 \(PENDING' 'spawn-worktree.ps1' @('-Task', 'T-020')
foreach ($status in @('APPROVED', 'CANCELLED')) {
    Edit-RepoFile $other '(?m)^status: .*$' "status: $status"; $null = Save-Commit $status
    Assert-Run "spawn-worktree: a task that is $status is not open" 1 "Base ref 'no-such-ref' does not exist" 'spawn-worktree.ps1' @('-Task', 'T-020', '-BaseRef', 'no-such-ref')
}
# A PENDING copy of this branch's finished task on an older branch is outdated; a new task there is not
$null = Invoke-GitQuiet branch -f feat/old HEAD~2
$null = Invoke-GitQuiet checkout -q feat/old
Write-RepoFile 'src/core/x.txt' 'x'; $null = Save-Commit 'other work'
$null = Invoke-GitQuiet checkout -q feat/case
Assert-Run 'spawn-worktree: an outdated PENDING copy on another branch is ignored' 1 "Base ref 'no-such-ref' does not exist" 'spawn-worktree.ps1' @('-Task', 'T-020', '-BaseRef', 'no-such-ref')
$null = Invoke-GitQuiet checkout -q feat/old
Write-Handoff -Id T-022 -Status PENDING -Confirmed '' -ExtraOwnedPath 'src/orders/b.txt'; $null = Save-Commit 'planned there'
$null = Invoke-GitQuiet checkout -q feat/case
Assert-Run 'spawn-worktree: a PENDING task on another branch is open too' 1 "T-022 \(PENDING, branch 'feat/old'\)" 'spawn-worktree.ps1' @('-Task', 'T-020')
$null = Invoke-GitQuiet branch -q -D feat/old

# Closed on this branch: the older copy on a branch that is not merged holds nothing. Reopened there, it does
$closed = '.harness/state/tasks/T-023-demo.md'
Write-Handoff -Id T-023 -ExtraOwnedPath 'src/orders/c.txt'; $null = Save-Commit 'T-023 works'
$null = Invoke-GitQuiet checkout -q -b feat/copy
Write-RepoFile 'src/core/y.txt' 'y'; $null = Save-Commit 'other work'
$null = Invoke-GitQuiet checkout -q feat/case
Edit-RepoFile $closed '(?m)^status: .*$' 'status: CANCELLED'; $null = Save-Commit 'T-023 closed'
Assert-Run 'spawn-worktree: an outdated IN_PROGRESS copy of a closed task is ignored' 1 "Base ref 'no-such-ref' does not exist" 'spawn-worktree.ps1' @('-Task', 'T-020', '-BaseRef', 'no-such-ref')
$null = Invoke-GitQuiet checkout -q feat/copy
Edit-RepoFile $closed '(?m)^status: .*$' 'status: APPROVED'; $null = Save-Commit 'finished there'
Edit-RepoFile $closed '(?m)^status: .*$' 'status: IN_PROGRESS'; $null = Save-Commit 'reopened there'
$null = Invoke-GitQuiet checkout -q feat/case
Assert-Run 'spawn-worktree: a task reopened on another branch is open' 1 "T-023 \(IN_PROGRESS, branch 'feat/copy'\)" 'spawn-worktree.ps1' @('-Task', 'T-020')
$null = Invoke-GitQuiet branch -q -D feat/copy
Remove-Item (Join-Path $work $closed); $null = Save-Commit 'without T-023'

# A task whose status cannot be read may be open
$good = [System.IO.File]::ReadAllText((Join-Path $work $other))
foreach ($bad in @(@('(?m)^status: .*$', '"status": "IN_PROGRESS"'), @('(?m)^status: .*$', 'status: WORKING'), @('(?s)\A---\r?\n', ''))) {
    Edit-RepoFile $other $bad[0] $bad[1]; $null = Save-Commit 'unreadable'
    Assert-Run "spawn-worktree stops when a status cannot be read: '$($bad[1])'" 1 'Cannot read the status of .harness/state/tasks/T-021-demo\.md' 'spawn-worktree.ps1' @('-Task', 'T-020')
    Write-RepoFile $other $good
}
$null = Save-Commit 'readable'

# owned_paths that cannot be read must not look like 'no overlap'
Write-Handoff -Id T-020 -Status PENDING -Confirmed '' -ExtraOwnedPath 'src/orders/**'
Write-Handoff -Id T-021 -ExtraOwnedPath 'src/orders/api/**'; $null = Save-Commit 'both open'
foreach ($id in @('T-020', 'T-021')) {
    $file = ".harness/state/tasks/$id-demo.md"
    $good = [System.IO.File]::ReadAllText((Join-Path $work $file))
    foreach ($bad in @('whitelist:', '"whitelist":', 'owned_paths: ["src/orders/**"]', 'owned_paths: []')) {
        Edit-RepoFile $file $(if ($bad -match '\[') { '(?ms)^owned_paths:.*?^---$' } else { '(?m)^owned_paths:$' }) $(if ($bad -match '\[') { "$bad`n---" } else { $bad })
        $null = Save-Commit 'bad owned_paths'
        Assert-Run "spawn-worktree stops when $id has '$bad'" 1 "Cannot compare owned_paths: $id" 'spawn-worktree.ps1' @('-Task', 'T-020')
        Write-RepoFile $file $good
    }
}
$null = Save-Commit 'good owned_paths'

# The new worktree must contain this version of the task file
Edit-RepoFile $other '(?m)^status: .*$' 'status: CANCELLED'; $null = Save-Commit 'drop T-021'
Assert-Run 'spawn-worktree: a base without the task file is refused' 1 "'main' does not have the current version of '\.harness/state/tasks/T-020-demo\.md'" 'spawn-worktree.ps1' @('-Task', 'T-020', '-BaseRef', 'main')
$null = Invoke-GitQuiet branch -f with-older-task
Edit-RepoFile '.harness/state/tasks/T-020-demo.md' '(?m)^created: .*$' 'created: 2026-01-01'; $null = Save-Commit 'newer task'
Assert-Run 'spawn-worktree: a base with an older version of the task file is refused' 1 "'with-older-task' does not have the current version" 'spawn-worktree.ps1' @('-Task', 'T-020', '-BaseRef', 'with-older-task')
Assert-That 'a refused spawn-worktree leaves no branch behind' (@(Invoke-GitQuiet branch --list 'feat/T-02*').Count -eq 0)
$null = Invoke-GitQuiet branch -q -D with-older-task
Write-RepoFile 'docs/inputs/uncommitted.md' 'draft'
$prevEap = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
$spawnOut = (& $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $work '.harness/scripts/spawn-worktree.ps1') -Task 'T-020' 2>&1 | Out-String)
$spawnCode = $LASTEXITCODE
$ErrorActionPreference = $prevEap
$wtDir = Join-Path (Split-Path -Parent $work) ("$(Split-Path -Leaf $work)-T-020")
Assert-That 'spawn-worktree creates worktree, syncs adapters, and warns on uncommitted docs/inputs/' ($spawnCode -eq 0 -and $spawnOut -match '\[WARN\].*docs/inputs/' -and (Test-Path (Join-Path $wtDir '.harness/state/tasks/T-020-demo.md')) -and (Test-Path (Join-Path $wtDir '.claude/skills/01-orchestrator-architect/SKILL.md')))
if (Test-Path $wtDir) { $null = Invoke-GitQuiet -C $work worktree remove --force $wtDir }
