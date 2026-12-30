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

# --- Auto-generated progress.md ---
Start-Case
$progressFile = Join-Path $work '.harness/state/progress.md'
Assert-Run 'progress.md matches an empty task folder strictly' 0 'is up to date' 'status.ps1' @('-CheckProgress', '-Strict')
Write-Handoff -Id T-002 -Status PENDING -Confirmed ''
Write-Handoff -Id T-001 -Feature 'F01'
Assert-Run 'drifted progress.md warns locally' 0 '\[WARN\].*out of sync.*status\.ps1 -UpdateProgress' 'status.ps1' @('-CheckProgress')
Assert-Run 'drifted progress.md fails with -Strict' 1 '\[FAIL\].*out of sync.*status\.ps1 -UpdateProgress' 'status.ps1' @('-CheckProgress', '-Strict')
Assert-Run 'status.ps1 -UpdateProgress regenerates progress.md' 0 '\[UPDATE\] Wrote \.harness/state/progress\.md \(2 task\(s\)\)' 'status.ps1' @('-UpdateProgress')
$firstBytes = [System.IO.File]::ReadAllBytes($progressFile)
Assert-Run 'status.ps1 -CheckProgress -Strict passes after update' 0 'is up to date' 'status.ps1' @('-CheckProgress', '-Strict')
Assert-Run 'second -UpdateProgress run is idempotent' 0 '\[UPDATE\]' 'status.ps1' @('-UpdateProgress')
$secondBytes = [System.IO.File]::ReadAllBytes($progressFile)
Assert-That 'two -UpdateProgress runs produce byte-for-byte identical output' (($firstBytes.Length -eq $secondBytes.Length) -and (-not (Compare-Object $firstBytes $secondBytes)))
$progText = [System.IO.File]::ReadAllText($progressFile)
foreach ($template in @('_TEMPLATE-STANDARD.md', '_TEMPLATE-FAST.md')) {
    Write-Handoff -Id T-003 -Template $template
    Edit-RepoFile '.harness/state/tasks/T-003-demo.md' '(?m)^# T-003: .*$' '# T-003: Export orders'
    Assert-Run "the title comes from the heading, not from a comment in the YAML ($template)" 0 'Wrote' 'status.ps1' @('-UpdateProgress')
    Assert-That "the title of a task from $template is in progress.md" ([System.IO.File]::ReadAllText($progressFile) -match '\| T-003 \| Export orders \|' -and [System.IO.File]::ReadAllText($progressFile) -notmatch 'Append an entry')
}
Assert-That 'progress.md lists tasks sorted by ID without timestamps' ($progText.IndexOf('| T-001 |') -gt 0 -and $progText.IndexOf('| T-001 |') -lt $progText.IndexOf('| T-002 |') -and $progText -match '\| T-001 \|.*\| F01 \| @be \| IN_PROGRESS \|')
