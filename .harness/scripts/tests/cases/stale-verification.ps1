# Template Mode, synced base branches, fixed commits, docs/inputs/, old handoffs.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Template Mode is decided by the base branch ---
Start-Case
Write-RepoFile $overview '# <Project Name>'; Write-RepoFile 'src/core/a.txt' 'a'; $null = Save-Commit 'placeholder back'
Assert-Run 'putting the placeholder back does not switch the gates off' 1 'without any added or modified handoff' $validator $ciArgs
Assert-Run 'nor does it locally' 1 'without any added or modified handoff' $validator $localArgs
Assert-That 'nor does an unknown main branch' (-not (Test-TemplateMode -Root $work -BaseRefs @('nope')))
$null = Invoke-GitQuiet checkout -q -B template-base main
Write-RepoFile $overview '# <Project Name>'; $null = Save-Commit 'template'
$null = Invoke-GitQuiet checkout -q -B feat/case
Write-RepoFile 'src/core/a.txt' 'a'; $null = Save-Commit 'code'
Assert-Run 'a base still in Template Mode only warns' 0 'Template Mode' $validator @('-BaseRef', 'template-base', '-CheckGitDiff', '-CheckCommit', '-RequireApproved')
$null = Invoke-GitQuiet checkout -q -B no-harness main
$null = Invoke-GitQuiet rm -q $overview; $null = Save-Commit 'project before the harness'
$null = Invoke-GitQuiet checkout -q -B feat/case
Write-RepoFile $overview '# <Project Name>'; $null = Save-Commit 'install'
Assert-Run 'the first installation PR only warns' 0 'Template Mode' $validator @('-BaseRef', 'no-harness', '-CheckGitDiff', '-CheckCommit', '-RequireApproved')

# --- Verification stays valid after syncing the base branch, not after new edits ---
Start-Case
Write-RepoFile 'src/core/a.txt' 'a'; $sha = Save-Commit 'code'
Write-Handoff -Status APPROVED -Commit $sha; $null = Save-Commit 'approve'
$null = Invoke-GitQuiet checkout -q -B newer-main main
Write-RepoFile 'src/core/other.txt' 'from another task'; Write-RepoFile 'README.md' 'newer'; $null = Save-Commit 'other work'
$null = Invoke-GitQuiet checkout -q feat/case
$null = Invoke-GitQuiet merge -q --no-edit newer-main
$newer = @('-BaseRef', 'newer-main', '-CheckGitDiff', '-CheckCommit', '-RequireApproved')
Assert-Run 'merging the base branch keeps the approval valid' 0 '' $validator $newer
Write-RepoFile 'src/core/other.txt' 'changed after review'
Assert-Run 'editing a merged file is stale' 1 'Stale verification[\s\S]*src/core/other\.txt' $validator $newer
Write-RepoFile 'src/core/other.txt' 'from another task'
Remove-Item (Join-Path $work 'src/core/a.txt')
Assert-Run 'undoing a reviewed file is stale' 1 'Stale verification[\s\S]*src/core/a\.txt' $validator $newer

$null = Invoke-GitQuiet reset -q --hard
$before = Invoke-GitQuiet rev-parse HEAD
Edit-RepoFile 'README.md' '(?s)^.*$' ([System.IO.File]::ReadAllText((Join-Path $work 'README.md')) + 'x'); $null = Invoke-GitQuiet checkout -q $sha '--' README.md; $null = Save-Commit 'undo base work'
Assert-Run 'putting a merged file back to its old version is stale' 1 'Stale verification[\s\S]*README\.md' $validator $newer
$null = Invoke-GitQuiet reset -q --hard "$before~1"
$null = Invoke-GitQuiet merge -q --no-edit -s ours newer-main
Assert-Run 'a merge that drops the base work is stale' 1 'Stale verification[\s\S]*src/core/other\.txt' $validator $newer

# --- The recorded commit must be a fixed one ---
Start-Case
Write-RepoFile 'src/core/a.txt' 'a'; $sha = Save-Commit 'code'
foreach ($ref in @('HEAD~00', 'feat/case')) {
    Write-Handoff -Status APPROVED -Commit $ref
    Assert-Run "verification.commit '$ref' is rejected" 1 'not a valid Git commit ID' $validator $localArgs
}
Write-Handoff -Status APPROVED -Commit $sha
Edit-RepoFile $handoff '(?m)^base_ref: .*$' 'base_ref: feat/case'; $null = Save-Commit 'approve'
Write-RepoFile 'src/core/a.txt' 'late edit'; $null = Save-Commit 'late edit'
Assert-Run 'base_ref cannot hide a late edit' 1 'Stale verification' $validator (@('-Path', $handoff) + $localArgs)

# --- docs/inputs/ belongs to the user: any change is fine, also after review ---
Start-Case
Write-RepoFile 'docs/inputs/spec-a.md' 'a'; Write-RepoFile 'docs/inputs/spec-b.md' 'b'; Write-RepoFile 'src/core/a.txt' 'some code'; $sha = Save-Commit 'code + specs'
Write-Handoff -Status APPROVED -Commit $sha; $null = Save-Commit 'approve'
$null = Invoke-GitQuiet branch -f with-specs
Write-RepoFile 'docs/inputs/spec-a.md' 'edited'; Write-RepoFile 'docs/inputs/sub/new.md' 'n'
Remove-Item (Join-Path $work 'docs/inputs/spec-b.md'), (Join-Path $work 'docs/inputs/README.md')
Assert-Run 'uncommitted docs/inputs/ changes pass preflight' 0 'Preflight PASSED\.' 'preflight.ps1'
$null = Save-Commit 'user changes specs'
Assert-Run 'docs/inputs/ changes on a task branch warn locally without inputs_confirmed' 0 '\[WARN\].*docs/inputs/ changed next to task files' $validator $localArgs
Assert-Run 'docs/inputs/ changes on a task branch fail in CI without inputs_confirmed' 1 'docs/inputs/ changed next to task files' $validator $ciArgs
Edit-RepoFile $handoff '(?m)^inputs_confirmed: null' 'inputs_confirmed: 9999-99-99'
Assert-Run 'an impossible date does not confirm docs/inputs/ changes' 1 'docs/inputs/ changed next to task files' $validator $ciArgs
Edit-RepoFile $handoff '(?m)^inputs_confirmed: 9999-99-99' 'inputs_confirmed: 2026-01-02'
$null = Save-Commit 'user confirms inputs'
Assert-Run 'docs/inputs/ changes after review pass in CI with inputs_confirmed' 0 '' $validator $ciArgs
$null = Invoke-GitQuiet checkout -q -B feat/input-only with-specs
Write-RepoFile 'docs/inputs/spec-a.md' 'edited'; Remove-Item (Join-Path $work 'docs/inputs/spec-b.md'); $null = Save-Commit 'specs only'
Assert-Run 'PR with only docs/inputs/ changes needs no handoff' 0 '' $validator @('-BaseRef', 'with-specs', '-CheckGitDiff', '-CheckCommit', '-RequireApproved')
Write-RepoFile '.harness/state/plans/PLAN-wave1.md' "- T-001: thing`n"; $null = Save-Commit 'specs and plan'
Assert-Run 'PR with docs/inputs/ and plan files needs no inputs_confirmed' 0 '' $validator @('-BaseRef', 'with-specs', '-CheckGitDiff', '-CheckCommit', '-RequireApproved')
$null = Invoke-GitQuiet checkout -q -B feat/input-template with-specs
Write-RepoFile $overview "# <Project Name>`n"; $null = Save-Commit 'template base'
$null = Invoke-GitQuiet branch -f template-base
Write-RepoFile 'docs/inputs/spec-a.md' 'edited'; Write-RepoFile 'src/core/a.txt' 'changed'; $null = Save-Commit 'template inputs and code'
Assert-Run 'Template Mode with docs/inputs/ and code only warns in CI' 0 '\[WARN\].*docs/inputs/ changed next to task files' $validator @('-BaseRef', 'template-base', '-CheckGitDiff', '-CheckCommit', '-RequireApproved')
$null = Invoke-GitQuiet checkout -q -B feat/input-move with-specs
$null = Invoke-GitQuiet mv src/core/a.txt docs/inputs/a.txt; $null = Save-Commit 'move code'
Assert-Run 'moving code into docs/inputs/ still needs a handoff' 1 'without any added or modified handoff' $validator @('-BaseRef', 'with-specs', '-CheckGitDiff', '-CheckCommit', '-RequireApproved')

# --- Files without YAML in tasks/ are always an error (Point L) ---
$noYamlFile = '.harness/state/tasks/T-999-no-yaml.md'
Start-Case
Write-RepoFile $noYamlFile "# Old handoff`n`nStatus: APPROVED`n"; Write-Handoff; $null = Save-Commit 'project history'
$null = Invoke-GitQuiet branch -f with-old
$null = Invoke-GitQuiet checkout -q -B feat/old with-old
$oldBase = @('-BaseRef', 'with-old', '-CheckGitDiff', '-CheckCommit')
Assert-Run 'a file without YAML in tasks/ fails even if already in base' 1 'Missing YAML' $validator @('-BaseRef', 'with-old')
Assert-Run 'a file without YAML named with -Path fails' 1 'Missing YAML' $validator @('-Path', $noYamlFile)
Assert-Run 'status flags files without YAML as INVALID' 0 'have no YAML frontmatter' 'status.ps1'
Write-RepoFile '.harness/state/tasks/T-998-new.md' '# No YAML'
Assert-Run 'a new file without YAML fails' 1 'Missing YAML' $validator $oldBase
$null = Invoke-GitQuiet reset -q --hard with-old; $null = Invoke-GitQuiet clean -fdq
Write-RepoFile $handoff '# YAML removed'
Assert-Run 'removing the YAML of a handoff fails' 1 'Missing YAML' $validator $oldBase
