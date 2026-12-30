# Preflight, its configuration, Fast Lane risk paths and init.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Repository without any commit ---
Start-Case
$null = Invoke-GitQuiet checkout -q --orphan unborn
Assert-Run 'preflight works before the first commit' 0 'Preflight PASSED\.' 'preflight.ps1'
Write-Handoff
Assert-Run 'handoff status works before the first commit' 0 'TASK-001' 'status.ps1'

# --- Fast Lane risk paths ---
foreach ($riskPath in @('.harness/scripts/preflight.ps1', '.harness/state/tasks/_TEMPLATE-STANDARD.md', 'GEMINI.md', '.windsurfrules', '.cursor/rules/x.mdc', '.github/prompts/x.prompt.md', '.harness-lock', 'src/billing/invoice.txt', '.harness/hooks/stop-check.ps1', '.harness/config.json', '.harness/**', './.harness/**', 'harness/scripts/**', '.harness/state/**', '.harness/state/tasks/**', '.harness/state/tasks/_TEMPLATE-FAST.md', '.harness/rules/core.md', '.harness/workflows/intake.md', '.harness/observability/failure-log.md', 'docs/project-overview.md', 'docs/tech-stack.md', 'docs/**', 'docs/*.md')) {
    Start-Case
    Write-Handoff -Template '_TEMPLATE-FAST.md' -ExtraWhitelist $riskPath
    Assert-Run "Fast Lane rejects $riskPath" 1 'touches high-risk area' $validator
}

Start-Case
Write-Handoff -Template '_TEMPLATE-FAST.md' -ExtraWhitelist '.harness/state/progress.md'
Assert-Run 'Fast Lane accepts the state files of the project in .harness/' 0 '' $validator
foreach ($plainPath in @('docs/api-contract.md', 'docs/outputs/**')) {
    Start-Case
    Write-Handoff -Template '_TEMPLATE-FAST.md' -ExtraWhitelist $plainPath
    Assert-Run "Fast Lane accepts $plainPath" 0 '' $validator
}

# --- Base branch and preflight configuration ---
Start-Case
Write-RepoFile '.harness/config.json' '{ "mainBranch": "trunk" }'
Assert-Run 'missing base branch fails instead of skipping' 1 "Base branch 'trunk' does not exist" $validator $localArgs
Assert-Run 'preflight fails when buildCommand is not configured' 1 'buildCommand is not configured' 'preflight.ps1'
Write-RepoFile '.harness/config.json' '{ "buildCommand": "git --version", "testCommand": "git no-such-command" }'
Assert-Run 'preflight fails when testCommand fails' 1 'Tests failed' 'preflight.ps1' @('-Test')
Write-RepoFile '.harness/config.json' '{ broken'
Assert-Run 'preflight fails on invalid config JSON' 1 'not valid JSON' 'preflight.ps1'
Start-Case
Assert-Run 'preflight passes with configured commands' 0 'Preflight PASSED\.' 'preflight.ps1' @('-Test', '-RequireCleanWorkingTree', '-BaseRef', 'main')

# --- Preflight layers: lint -> build & test -> end-to-end ---
$layers = '{{ "lintCommand": "{0}", "buildCommand": "{1}", "testCommand": "git --version", "e2eCommand": "{2}" }}'
$ok = 'git --version'; $bad = 'git no-such-command'
Assert-Run 'a config without lintCommand runs no lint' 0 '(?s)^(?!.*\[LINT\]).*Preflight PASSED\.' 'preflight.ps1' @('-Test')
Assert-Run 'preflight -E2E fails when the config has no e2eCommand' 1 'e2eCommand is not configured' 'preflight.ps1' @('-E2E')
Write-RepoFile '.harness/config.json' ($layers -f $ok, $ok, $ok)
Assert-Run 'preflight runs lint, build, test and e2e in this order' 0 '(?s)\[LINT\].*Lint clean.*\[BUILD\].*\[TEST\].*\[E2E\].*End-to-end tests passed.*Preflight PASSED\.' 'preflight.ps1' @('-Test', '-E2E')
Assert-Run 'e2eCommand does not run without -E2E' 0 '(?s)^(?!.*\[E2E\]).*Preflight PASSED\.' 'preflight.ps1' @('-Test')
Write-RepoFile '.harness/config.json' ($layers -f '', $ok, '')
Assert-Run 'an empty lintCommand is skipped' 0 '(?s)^(?!.*\[LINT\]).*Preflight PASSED\.' 'preflight.ps1' @('-Test')
Assert-Run 'preflight -E2E fails when e2eCommand is empty' 1 'e2eCommand is not configured' 'preflight.ps1' @('-E2E')
Write-RepoFile '.harness/config.json' ($layers -f $bad, $ok, $ok)
Assert-Run 'a failing lint fails preflight, build and test still run, e2e is skipped' 1 '(?s)^(?!.*\[E2E\]).*Lint failed.*Build clean.*All tests passed.*End-to-end tests were not run.*Preflight FAILED' 'preflight.ps1' @('-Test', '-E2E')
Write-RepoFile '.harness/config.json' ($layers -f 'no-such-linter-xyz', $ok, $ok)
Assert-Run 'a missing lint tool fails preflight and the build still runs' 1 '(?s)no-such-linter-xyz.*Lint failed.*Build clean.*Preflight FAILED' 'preflight.ps1'
foreach ($case in @(@('exit 0', 'Lint clean'), @('git --version; exit $LASTEXITCODE', 'Lint clean'), @('exit 5', 'Lint failed \(exit code 5\)'), @('break', 'Lint clean'), @("throw ''", 'Lint failed'), @('git no-such-command; break', 'Lint failed'), @('git no-such-command; break outer', 'Lint failed'), @('$host.SetShouldExit(2)', 'Lint failed \(exit code 2\)'))) {
    Write-RepoFile '.harness/config.json' ($layers -f $case[0], $bad, $ok)
    Assert-Run "build and test still run after lintCommand '$($case[0])'" 1 "(?s)$($case[1]).*Build failed.*All tests passed.*Preflight FAILED" 'preflight.ps1' @('-Test')
}
foreach ($case in @(@('git no-such-command', 'Lint failed'), @("throw 'stop'", 'Lint failed'), @('git --version', 'Lint clean'))) {
    Write-RepoFile '.harness/config.json' ($layers -f "[pscustomobject]@{ File = 'found-here' }; $($case[0])", $ok, $ok)
    Assert-Run "objects from lintCommand are printed before '$($case[0])', without CLIXML" $(if ($case[1] -eq 'Lint clean') { 0 } else { 1 }) "(?s)^(?!.*CLIXML)(?=.*\n\[(PASS|FAIL)\] Lint).*\nfound-here.*$($case[1])" 'preflight.ps1'
}
foreach ($case in @(@("Write-Warning 'careful'", 'Lint clean'), @("throw 'stop'", 'Lint failed'), @('no-such-linter-xyz', 'Lint failed'), @("Write-Progress 'busy'", 'Lint clean'), @('git no-such-command', 'Lint failed'))) {
    Write-RepoFile '.harness/config.json' ($layers -f $case[0], $ok, $ok)
    Assert-Run "no CLIXML in the output of lintCommand '$($case[0])'" $(if ($case[1] -eq 'Lint clean') { 0 } else { 1 }) "(?s)^(?!.*(CLIXML|</Objs>)).*\n\[(PASS|FAIL)\] $($case[1])" 'preflight.ps1'
}
Write-RepoFile 'lint-256.ps1' 'exit 256'
Write-RepoFile '.harness/config.json' ($layers -f './lint-256.ps1', $ok, $ok)
Assert-Run 'a lint script that exits with 256 fails preflight (Linux would cut it to 0)' 1 '(?s)Lint failed.*Preflight FAILED' 'preflight.ps1'
# preflight called inside a session: stderr redirected by the caller, and the caller's variable is kept
Write-RepoFile '.harness/scripts/in-session.ps1' '$env:HARNESS_COMMAND = ''mine''; & (Join-Path $PSScriptRoot ''preflight.ps1'') 2>&1 | Out-Host; $code = $LASTEXITCODE; Write-Host "kept=$env:HARNESS_COMMAND"; exit $code'
Write-RepoFile '.harness/config.json' ($layers -f '$env:GIT_TRACE = 1; git --version; Write-Output lint-end', $ok, $ok)
Assert-Run 'stderr output of a passing lint is no failure when the caller redirects stderr' 0 '(?s)trace:.*\nlint-end.*Lint clean.*Preflight PASSED\..*kept=mine' 'in-session.ps1'
Write-RepoFile '.harness/config.json' ($layers -f ('git --version #' + ('x' * 140000)), $ok, $ok)
Assert-Run 'a lintCommand that is too long fails and the build still runs' 1 '(?s)Lint failed.*Build clean.*Preflight FAILED' 'preflight.ps1'
Write-RepoFile '.harness/config.json' ($layers -f $ok, $ok, '$host.SetShouldExit(2)')
Assert-Run 'a failure reported with SetShouldExit in e2eCommand fails preflight' 1 '(?s)End-to-end tests failed \(exit code 2\).*Preflight FAILED' 'preflight.ps1' @('-E2E')
Write-RepoFile '.harness/config.json' ($layers -f "Write-Output 'it''s shown'", $ok, 'exit 3')
Assert-Run 'quotes and output of lintCommand are kept, and an exit in e2eCommand fails preflight' 1 "(?s)\[LINT\][^\n]*\n\s*it's shown.*End-to-end tests failed \(exit code 3\).*Preflight FAILED" 'preflight.ps1' @('-E2E')
Write-RepoFile '.harness/config.json' ($layers -f 'cd docs; git --version', 'git ls-files --error-unmatch AGENTS.md', $ok)
Assert-Run 'a cd in lintCommand does not move the build' 0 'Preflight PASSED\.' 'preflight.ps1'
Write-RepoFile '.harness/config.json' ($layers -f $ok, $bad, $ok)
Assert-Run 'e2e is skipped when the build failed' 1 '(?s)^(?!.*\[E2E\]).*Build failed.*End-to-end tests were not run' 'preflight.ps1' @('-E2E')
Write-RepoFile '.harness/config.json' ($layers -f $ok, $ok, $bad)
Assert-Run 'preflight fails when e2eCommand fails' 1 '(?s)End-to-end tests failed.*Preflight FAILED' 'preflight.ps1' @('-Test', '-E2E')
foreach ($case in @(@('exit 0', 'git no-such-command', '(?s)Build clean.*Tests failed.*Preflight FAILED'), @('exit 4', 'git --version', '(?s)Build failed \(exit code 4\).*All tests passed.*Preflight FAILED'), @("throw 'stop'", 'exit 3', '(?s)Build failed.*Tests failed \(exit code 3\).*Preflight FAILED'))) {
    Write-RepoFile '.harness/config.json' (@{ buildCommand = $case[0]; testCommand = $case[1] } | ConvertTo-Json)
    Assert-Run "an exit or throw does not hide other checks: build '$($case[0])', test '$($case[1])'" 1 $case[2] 'preflight.ps1' @('-Test')
}
Write-RepoFile '.harness/config.json' '{ "buildCommand": "cd docs; git --version", "testCommand": "git ls-files --error-unmatch AGENTS.md" }'
Assert-Run 'a cd in buildCommand does not move the tests' 0 'Preflight PASSED\.' 'preflight.ps1' @('-Test')
# The base ref decides about Template Mode, so the placeholder must be in the commit it points to
Write-RepoFile $overview "# <Project Name>`n"
Write-RepoFile '.harness/config.json' '{ "buildCommand": "" }'
$null = Save-Commit 'template mode'
Assert-Run 'an empty e2eCommand only warns in Template Mode' 0 '(?s)\[WARN\] e2eCommand is not configured.*PASSED WITH WARNINGS \(skipped: Build, E2E\)' 'preflight.ps1' @('-E2E', '-BaseRef', 'HEAD')

# --- init: reminders about missing commands are information only ---
$null = Invoke-GitQuiet branch -f main HEAD
foreach ($case in @(@('', '', 'buildCommand, testCommand'), @('git --version', '', 'testCommand'), @('', 'git --version', 'buildCommand'))) {
    Write-RepoFile '.harness/config.json' (@{ buildCommand = $case[0]; testCommand = $case[1] } | ConvertTo-Json)
    Assert-Run "init in Template Mode names what is not set: $($case[2])" 0 "(?s)\[TODO\] Fill in .*\[TODO\] Not set in \.harness/config\.json: $($case[2])\..*initialization complete" 'init.ps1'
}
Write-RepoFile '.harness/config.json' '{ "buildCommand": "git --version", "testCommand": "git --version" }'
Assert-Run 'init does not mention commands that are set' 0 '(?s)^(?!.*Not set in harness)(?!.*\[TODO\] Fill in [^\r\n]*(build|test)Command).*\[TODO\] Fill in .*initialization complete' 'init.ps1'
Write-RepoFile $overview "# Demo`n"
$null = Save-Commit 'configured project'
$null = Invoke-GitQuiet branch -f main HEAD
Assert-Run 'init has no reminders in a configured project' 0 '(?s)^(?!.*\[TODO\]).*initialization complete' 'init.ps1'
Write-RepoFile '.harness/config.json' '{ "buildCommand": "git --version" }'
Assert-Run 'init outside Template Mode still passes and names a missing testCommand' 0 '(?s)Not set in \.harness/config\.json: testCommand\..*initialization complete' 'init.ps1'
Write-RepoFile '.harness/config.json' '{ "testCommand": "git --version" }'
Assert-Run 'init outside Template Mode still fails without buildCommand' 1 '(?s)^(?!.*initialization complete).*buildCommand is not configured' 'init.ps1'
