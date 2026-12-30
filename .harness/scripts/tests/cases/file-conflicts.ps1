# Two tasks may not change the same file.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Two tasks in progress may not change the same file ---
Start-Case
$env:GIT_AUTHOR_DATE = '2026-01-01T10:00:00Z'
Write-Handoff; $null = Save-Commit 'first task starts'
Remove-Item Env:GIT_AUTHOR_DATE
$null = Invoke-GitQuiet branch -f feat/first
Start-Case
Write-Handoff -Id TASK-002 -ExtraWhitelist 'src/other/**'; Write-RepoFile 'src/other/b.txt' 'b'; $null = Save-Commit 'second task starts'
Assert-Run 'tasks on two branches may change different files' 0 '' $validator $localArgs
Write-RepoFile 'src/core/a.txt' 'a'
Assert-Run 'a file held by a task on another branch is blocked' 1 "File conflict: src/core/a\.txt belongs to TASK-001 \(IN_PROGRESS, branch 'feat/first'\)" $validator $localArgs
$null = Save-Commit 'second task edits'; $null = Invoke-GitQuiet branch -f feat/second
$sha = Invoke-GitQuiet rev-parse HEAD
Write-Handoff -Id TASK-002 -ExtraWhitelist 'src/other/**' -Status APPROVED -Commit $sha; $null = Save-Commit 'approved anyway'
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
Assert-Run 'two open tasks on one branch: the later one is blocked' 1 'File conflict: src/core/a\.txt belongs to TASK-002 \(IN_PROGRESS, this branch\)' $validator $localArgs
Write-Handoff -Status PENDING
Assert-Run 'a task that has not started holds nothing' 0 '' $validator $localArgs
# Start times: a rename keeps it, giving the files back or reopening an approved task starts anew
function Save-At { param([string]$Date, [string]$Message) $env:GIT_AUTHOR_DATE = "${Date}T10:00:00Z"; try { Save-Commit $Message } finally { Remove-Item Env:GIT_AUTHOR_DATE } }
foreach ($case in @('renamed', 'released', 'reopened')) {
    Start-Case
    Write-Handoff; $null = Save-At '2026-01-01' 'first starts'
    if ($case -eq 'renamed') { $null = Invoke-GitQuiet mv $handoff .harness/state/tasks/core/TASK-001-new-name.md; $null = Save-At '2026-03-01' 'rename' }
    else {
        if ($case -eq 'released') { Write-Handoff -Status PENDING } else { Write-Handoff -Status APPROVED -Commit (Invoke-GitQuiet rev-parse HEAD) }
        $null = Save-At '2026-01-02' $case
        $null = Invoke-GitQuiet branch -f feat/before
        Write-Handoff; $null = Save-At '2026-03-01' 'first resumes'
    }
    $null = Invoke-GitQuiet branch -f feat/first
    Start-Case
    Write-Handoff -Id TASK-002; Write-RepoFile 'src/core/a.txt' 'b'; $null = Save-At '2026-02-01' 'second starts'
    $null = Invoke-GitQuiet branch -f feat/second
    $blocked = $case -eq 'renamed'
    Assert-Run "first task $($case): the second is $(if ($blocked) { 'blocked' } else { 'free' })" $(if ($blocked) { 1 } else { 0 }) $(if ($blocked) { 'File conflict' } else { '' }) $validator $localArgs
    $null = Invoke-GitQuiet checkout -q feat/first
    Write-RepoFile 'src/core/a.txt' 'a'
    Assert-Run "first task $($case): the first is $(if ($blocked) { 'free' } else { 'blocked' })" $(if ($blocked) { 0 } else { 1 }) $(if ($blocked) { '' } else { 'File conflict' }) $validator $localArgs
}
Start-Case
Write-Handoff -Id TASK-003; Write-RepoFile 'src/core/a.txt' 'c'
Assert-Run 'a reopened task holds its files although another branch shows it as APPROVED' 1 'belongs to TASK-001' $validator $localArgs
Start-Case
foreach ($name in @('first', 'second', 'before')) { $null = Invoke-GitQuiet branch -q -D "feat/$name" }
Write-Handoff -Status REVIEW_PASSED -Commit (Invoke-GitQuiet rev-parse HEAD); $null = Save-Commit 'merged without the signature'
$null = Invoke-GitQuiet branch -f with-unsigned
Write-Handoff -Id TASK-002; Write-RepoFile 'src/core/a.txt' 'b'
Assert-Run 'an old task merged as REVIEW_PASSED holds nothing' 0 '' $validator @('-BaseRef', 'with-unsigned', '-CheckGitDiff', '-CheckCommit')
