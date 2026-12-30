# Whitelist, user confirmation and file names.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Whitelist on committed changes ---
Start-Case
Write-Handoff; Write-RepoFile 'src/core/a.txt' 'a'; $null = Save-Commit 'in scope'
Assert-Run 'in-scope committed change passes without -BaseRef' 0 '' $validator $localArgs
Write-RepoFile 'other/b.txt' 'b'; $null = Save-Commit 'out of scope'
Assert-Run 'out-of-scope committed change fails without -BaseRef' 1 "Scope violation: changed file 'other/b.txt'" $validator $localArgs
Assert-Run 'nonexistent -BaseRef fails with a clear message' 1 "BaseRef 'nope' does not exist" $validator @('-BaseRef', 'nope', '-CheckGitDiff')

# --- User confirmation before work starts ---
foreach ($template in @('_TEMPLATE-STANDARD.md', '_TEMPLATE-FAST.md')) {
    Start-Case
    Write-Handoff -Template $template -Confirmed ''
    Assert-Run "$template cannot start without the user's confirmation" 1 'requires .requirements_confirmed' $validator
    Write-Handoff -Template $template -Confirmed 'yes'
    Assert-Run "$template confirmation must be a date" 1 'requires .requirements_confirmed' $validator
    Write-Handoff -Template $template -Status PENDING -Confirmed ''
    Assert-Run "$template may be PENDING without confirmation" 0 '' $validator
}
$older = [System.IO.File]::ReadAllText((Join-Path $work $handoff)) -replace '(?m)^requirements_confirmed: .*\n', '' -replace '(?m)^status: .*$', 'status: IN_PROGRESS'
Write-RepoFile $handoff $older
Assert-Run 'handoff from an older version without the field passes' 0 '' $validator

# --- Whitelist patterns and file names ---
Start-Case
foreach ($pattern in @('**', '*', '**/*', './**', '**/*.cs', '**.cs', '*/**', 's**', '*c*/**', 's*/**')) {
    Write-Handoff -ExtraWhitelist $pattern
    Assert-Run "whitelist '$pattern' is too broad" 1 'is too broad' $validator $localArgs
}
foreach ($pattern in @('src/**', '*.sln', '.github/**')) {
    Write-Handoff -ExtraWhitelist $pattern
    Assert-Run "whitelist '$pattern' is accepted" 0 '' $validator $localArgs
}
$vietnamese = "src/hoa/h$([char]0xF3)a-$([char]0x111)$([char]0x1A1)n.txt"
Write-Handoff -ExtraWhitelist $vietnamese; Write-RepoFile $vietnamese 'a'
Assert-Run 'an untracked file with a Vietnamese name matches the whitelist' 0 '' $validator $localArgs
$null = Save-Commit 'vietnamese'
Assert-Run 'a committed file with a Vietnamese name matches the whitelist' 0 '' $validator $localArgs

# --- The confirmation line cannot simply be left out ---
Start-Case
Write-Handoff
Edit-RepoFile $handoff '(?m)^requirements_confirmed: .*\n' ''
Assert-Run 'a new handoff without the confirmation line fails' 1 'This handoff requires .requirements_confirmed' $validator $localArgs
Edit-RepoFile $handoff '(?m)^status: .*$' 'status: PENDING'
Assert-Run 'also while it is PENDING' 1 'This handoff requires .requirements_confirmed' $validator $localArgs
Start-Case
Write-Handoff -Status PENDING -Confirmed ''; $null = Save-Commit 'plan'
$null = Invoke-GitQuiet branch -f with-plan
Edit-RepoFile $handoff '(?m)^requirements_confirmed: .*\n' ''
Edit-RepoFile $handoff '(?m)^status: .*$' 'status: IN_PROGRESS'
Assert-Run 'removing the line from a merged handoff fails' 1 'This handoff requires .requirements_confirmed' $validator @('-BaseRef', 'with-plan', '-CheckGitDiff')
$null = Save-Commit 'as if from an older version'
$null = Invoke-GitQuiet branch -f with-older
Edit-RepoFile $handoff '(?m)^created: .*$' 'created: 2026-01-01'
Assert-Run 'a handoff that never had the line passes' 0 '' $validator @('-BaseRef', 'with-older', '-CheckGitDiff')

# --- Renamed key 'whitelist' is rejected and authorizes nothing ---
Start-Case
Write-Handoff; Write-RepoFile 'src/core/a.txt' 'a'
Edit-RepoFile $handoff '(?m)^owned_paths:$' 'whitelist:'
Assert-Run 'old whitelist key fails and does not authorize files' 1 "renamed to 'owned_paths'[\s\S]*Scope violation: changed file 'src/core/a\.txt'" $validator $localArgs

# --- Feature field ---
Start-Case
Write-Handoff
Edit-RepoFile $handoff '(?m)^feature: .*\n' ''
Assert-Run 'missing feature field fails on active task' 1 "Missing field 'feature'" $validator $localArgs
Write-Handoff -Feature 'F01'
Assert-Run 'feature without feature_list.json fails' 1 "feature 'F01': \.harness/state/feature_list\.json does not exist" $validator $localArgs
Write-RepoFile '.harness/state/feature_list.json' '[{"id":"F01","behavior":"x","verification":"git --version","owned_paths":["src/core/"]}]'
Assert-Run 'known feature passes' 0 '' $validator $localArgs
Write-Handoff -Feature 'F99'
Assert-Run 'unknown feature fails' 1 "feature 'F99' is not in \.harness/state/feature_list\.json" $validator $localArgs

# --- inputs_confirmed format ---
Start-Case
Write-Handoff -InputsConfirmed '2026-01-01'
Assert-Run 'valid inputs_confirmed date passes' 0 '' $validator $localArgs
Write-Handoff -InputsConfirmed 'yes'
Assert-Run 'invalid inputs_confirmed date fails' 1 "inputs_confirmed 'yes' must be a date" $validator $localArgs

# --- Flat task layout and module filter from YAML ---
Start-Case
Write-Handoff
Assert-Run 'status -Module filters by YAML module' 0 'T-001' 'status.ps1' @('-Module', 'core')
Assert-Run 'status -Module reports none for another module' 0 "No task with 'module: billing'" 'status.ps1' @('-Module', 'billing')
$sub = '.harness/state/tasks/core/T-002-sub.md'
Write-RepoFile $sub ([System.IO.File]::ReadAllText((Join-Path $work $handoff)))
Assert-Run 'task inside a subfolder fails' 1 'lies directly in \.harness/state/tasks/' $validator $localArgs
