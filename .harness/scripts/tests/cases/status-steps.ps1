# One committed status change at a time.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- One committed status change at a time ---
Start-Case
Write-RepoFile 'src/core/a.txt' 'a'; $sha = Save-Commit 'code'
Write-Handoff -Status APPROVED -Commit $sha -Jump
Assert-Run 'a new handoff cannot start as APPROVED' 1 "cannot start as 'APPROVED'" $validator $localArgs
$null = Save-Commit 'as in a squashed pull request'
Assert-Run 'a squashed approval still merges' 0 '' $validator $ciArgs
Start-Case
Write-Handoff -Status PENDING -Confirmed ''; $null = Save-Commit 'plan'
Write-RepoFile 'src/core/a.txt' 'a'; $sha = Save-Commit 'code'
Write-Handoff -Status APPROVED -Commit $sha -Jump; $null = Save-Commit 'jump'
Assert-Run 'PENDING cannot jump to APPROVED' 1 "Status jump: 'PENDING' -> 'APPROVED'" $validator $ciArgs
Write-Handoff -Status PENDING -Confirmed ''; $null = Save-Commit 'back'
Write-Handoff -Status APPROVED -Commit $sha; $null = Save-Commit 'step by step'
Assert-Run 'a jump is repaired by going back and taking every step' 0 '' $validator $ciArgs
Write-Handoff -Status READY_FOR_REVIEW -Commit $sha
Assert-Run 'a stale approval may go back to READY_FOR_REVIEW' 0 '' $validator $localArgs
Write-Handoff -Status CHANGES_REQUESTED -Commit $sha
Assert-Run 'APPROVED cannot become CHANGES_REQUESTED, and that needs its review entry' 1 "Status jump: 'APPROVED'[\s\S]*requires review_verdict: CHANGES_REQUESTED" $validator $localArgs
Start-Case
Write-RepoFile $handoff "# Old handoff`n"; $null = Save-Commit 'before the harness'
$null = Invoke-GitQuiet branch -f with-old-task
Write-RepoFile 'src/core/a.txt' 'a'; $sha = Save-Commit 'code'
Write-Handoff -Status REVIEW_PASSED -Commit $sha -Jump
Assert-Run 'an old handoff keeps its status when it gets YAML' 0 '' $validator @('-BaseRef', 'with-old-task', '-CheckGitDiff', '-CheckCommit')
