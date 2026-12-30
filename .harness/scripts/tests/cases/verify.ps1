# verify.ps1: all checks with one command, and the quick mode of the Stop hook.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

$all = 'verify.ps1'
Start-Case
$null = Invoke-GitQuiet add -A
& (Join-Path $work '.harness/scripts/sync-adapters.ps1') -Sync *> $null
Write-RepoFile 'src/core/a.txt' 'a'; $sha = Save-Commit 'code'
Write-Handoff -Status READY_FOR_REVIEW -Commit $sha; $null = Save-Commit 'ready'
Assert-Run 'a clean task passes all 5 checks, in order' 0 'All IDE adapters PASSED[\s\S]*Preflight PASSED\.[\s\S]*Verification PASSED \(5 of 5 checks\)' $all
Assert-Run 'RequireApproved fails on READY_FOR_REVIEW and drifted progress.md' 1 'Verification FAILED: status\.ps1, validate-handoff\.ps1\.' $all @('-RequireApproved')
Assert-Run 'quick runs the handoff check only' 0 '\A(?![\s\S]*Preflight)[\s\S]*Verification PASSED \(1 of 1 checks\)' $all @('-Quick')
Assert-Run 'quick with E2E is refused' 1 'cannot be used together' $all @('-Quick', '-E2E')
Assert-Run 'E2E reaches preflight' 1 'e2eCommand is not configured[\s\S]*Verification FAILED: preflight\.ps1\.' $all @('-E2E')
Assert-Run 'an unknown base fails in every script that uses it' 1 'Verification FAILED: validate-handoff\.ps1, preflight\.ps1\.' $all @('-BaseRef', 'nope')

Write-RepoFile 'src/other/b.txt' 'outside the owned_paths'
Assert-Run 'quick finds a file outside the owned_paths' 1 'src/other/b\.txt[\s\S]*Verification FAILED: validate-handoff\.ps1\.' $all @('-Quick')
Write-RepoFile '.harness/state/feature_list.json' '{ not json'
Edit-RepoFile '.harness/config.json' '"testCommand": "git --version"' '"testCommand": "exit 3"'
Remove-Item (Join-Path $work 'GEMINI.md')
Assert-Run 'a failed check does not hide the later ones' 1 'Verification FAILED: check-adapters\.ps1, verify-features\.ps1, validate-handoff\.ps1, preflight\.ps1\.' $all
Remove-Item (Join-Path $work '.harness/scripts/validate-handoff.ps1')
Assert-Run 'a check that cannot run counts as failed' 1 'validate-handoff\.ps1 stopped with an error[\s\S]*Verification FAILED' $all @('-Quick')
