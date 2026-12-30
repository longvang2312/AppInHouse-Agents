# A turn that changed code cannot end without the task flow.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Stop hook: a turn that changed code cannot end without the task flow ---
function Assert-Stop {
    param([string]$Name, [int]$Exit, [string]$Match = '')
    Invoke-Hook 'stop-check.ps1'
    $ok = ($script:hookCode -eq $Exit -and ((-not $Match) -or ($script:hookOutput -replace '\s+', ' ') -match $Match))
    Assert-That $Name $ok
    if (-not $ok) { Write-Host "exit=$($script:hookCode)`n$($script:hookOutput)" }
}
[System.IO.File]::WriteAllText($transcript, "{}`n")

Start-Case
Write-RepoFile 'src/core/user.txt' 'edited by the user before the message'
Invoke-Hook 'request-intake.ps1'
Assert-That 'the intake hook prints the reminder' ($script:hookCode -eq 0 -and $script:hookOutput -match 'STOP before you edit')
Assert-Stop 'stop: a question with unfinished user edits is not blocked' 0
Write-RepoFile '.harness/state/plans/PLAN-x.md' 'plan'
Assert-Stop 'stop: planning files need no handoff' 0
$staged = (Invoke-GitQuiet diff --cached --name-only)
Assert-That 'stop: the user''s index is not touched' (-not $staged)
Write-RepoFile 'src/core/a.txt' 'a'
Assert-Stop 'stop: code without a handoff is blocked' 2 'without any added or modified handoff'
Assert-Stop 'stop: blocked again' 2
Assert-Stop 'stop: blocked a third time' 2
Assert-Stop 'stop: then lets go and tells the user' 0 'systemMessage'

Start-Case
$null = Invoke-GitQuiet checkout -q main
Invoke-Hook 'request-intake.ps1'
Write-Handoff; Write-RepoFile 'src/core/a.txt' 'a'
Assert-Stop 'stop: editing on the main branch is blocked' 2 'Create a task branch'

Start-Case
Invoke-Hook 'request-intake.ps1'
Write-Handoff; Write-RepoFile 'src/core/a.txt' 'a'
Assert-Stop 'stop: an unfinished task is sent back once' 2 'still IN_PROGRESS'
Assert-Stop 'stop: then the agent may stop to ask the user' 0
$sha = Save-Commit 'code'
Write-Handoff -Status REVIEW_PASSED -Commit $sha; $null = Save-Commit 'review'
Assert-Stop 'stop: a self-written review is blocked, also when committed' 2 'reviewed your own code'
Edit-RepoFile $handoff '(?m)^status: REVIEW_PASSED' 'status: "REVIEW_PASSED"'
Assert-Stop 'stop: a self-written review with a quoted status is blocked too' 2 'reviewed your own code'
$null = Invoke-GitQuiet checkout -q '--' $handoff
[System.IO.File]::WriteAllText($transcript, '{"type":"tool_use","name":"Agent","input":{}}' + "`n")
Assert-Stop 'stop: a finished task with a subagent review passes' 0

Invoke-Hook 'request-intake.ps1'
$null = Invoke-GitQuiet checkout -q main
Assert-Stop 'stop: switching branches is not an edit' 0
Start-Case
Write-Handoff -Status BLOCKED_RESCOPE; $null = Save-Commit 'blocked'
Invoke-Hook 'request-intake.ps1'
Edit-RepoFile $handoff '(?m)^created: .*$' 'created: 2026-01-01'; Write-Handoff -Id T-002 -Status PENDING -Confirmed ''; Write-RepoFile 'src/core/a.txt' 'a'
Assert-Stop 'stop: a blocked task is not pushed to continue' 0
Edit-RepoFile $handoff '(?m)^status: .*$' 'status: CANCELLED'; Edit-RepoFile $handoff '(?m)^closed_reason: null' 'closed_reason: "x"'
Write-Handoff -Id T-002
Assert-Stop 'stop: the started successor is pushed to continue' 2 'T-002-demo.md is still IN_PROGRESS'
Start-Case
Write-RepoFile $overview '<Project Name>'; $null = Save-Commit 'placeholder back'
Invoke-Hook 'request-intake.ps1'; Write-RepoFile 'src/core/a.txt' 'a'
Assert-Stop 'stop: putting the placeholder back does not switch it off' 2 'without any added or modified handoff'
$null = Invoke-GitQuiet branch -f configured-main main
$null = Invoke-GitQuiet checkout -q -f main
Invoke-Hook 'request-intake.ps1'
Assert-That 'the intake hook does not mention the template repository in a project' ($script:hookOutput -notmatch 'TEMPLATE repository')
# Only the template repository has the installer
Write-RepoFile '.harness/scripts/install.ps1' '# installer'
Write-RepoFile $overview '<Project Name>'; $null = Save-Commit 'template mode'
Invoke-Hook 'request-intake.ps1'
Assert-That 'the intake hook asks to keep the template repository clean' ($script:hookOutput -match 'TEMPLATE repository')
Write-RepoFile 'src/core/a.txt' 'a'
Assert-Stop 'stop: Template Mode is not blocked' 0
$null = Invoke-GitQuiet checkout -q -f configured-main
$null = Invoke-GitQuiet branch -f main configured-main
