# The optional feature list (stateless, Point G) and plan checkbox checks.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

$featureScript = 'verify-features.ps1'
$featureList = '.harness/state/feature_list.json'
function New-Feature {
    param([string]$Id, $Owned = $null, [string]$Verification = 'git --version')
    $f = [ordered]@{ id = $Id; behavior = "It's <$Id> & more"; verification = $Verification }
    if ($null -ne $Owned) { $f['owned_paths'] = @($Owned) }
    return $f
}
function Write-Features { param([object[]]$Items) Write-RepoFile $featureList (ConvertTo-Json -InputObject @($Items) -Depth 5) }

Start-Case
Assert-Run 'a missing feature list is fine' 0 'No feature list' $featureScript
Assert-Run '-FeatureId needs a feature list' 1 'does not exist' $featureScript @('-FeatureId', 'F01')
Assert-Run 'the shipped example is valid' 0 'Feature list PASSED' $featureScript @('-Path', '.harness/state/feature_list.example.json')
foreach ($case in @(@('{ broken', 'must contain a JSON array'), @('[ { "id": ', 'not valid JSON'), @('{ "id": "F01" }', 'must contain a JSON array'), @('[ "F01" ]', 'not a JSON object'), @('[ null ]', 'not a JSON object'))) {
    Write-RepoFile $featureList $case[0]
    Assert-Run "feature list '$($case[0])' fails" 1 $case[1] $featureScript
}
Write-RepoFile $featureList '[]'
Assert-Run 'an empty feature list passes' 0 'Total: 0' $featureScript
foreach ($field in @('id', 'behavior', 'verification')) {
    $f = New-Feature 'F01'; $f.Remove($field); Write-Features @($f)
    Assert-Run "a feature without '$field' fails" 1 "has no '$field'" $featureScript
}
foreach ($forbidden in @('state', 'handoff', 'evidence')) {
    $f = New-Feature 'F01'; $f[$forbidden] = 'x'; Write-Features @($f)
    Assert-Run "a feature with forbidden '$forbidden' fails" 1 "forbidden field '$forbidden'" $featureScript
}
$f = New-Feature 'F01'; $f['verification'] = ' '; Write-Features @($f)
Assert-Run 'a feature with an empty verification fails' 1 "empty 'verification'" $featureScript
$f = New-Feature 'F01'; $f['id'] = 1; Write-Features @($f)
Assert-Run 'an id that is not text fails' 1 "'id' that is not text" $featureScript
Write-Features @((New-Feature 'F01'), (New-Feature 'f01'))
Assert-Run 'a duplicate id fails' 1 'duplicate id' $featureScript

# Overlapping owned_paths across features are allowed (task-level validator checks conflicts)
Write-Features @((New-Feature 'F01' -Owned 'src/billing/'), (New-Feature 'F02' -Owned 'src/billing/'))
Assert-Run 'overlapping owned_paths between features pass' 0 'Feature list PASSED' $featureScript
foreach ($bad in @('src/**', '../other', 'C:/src', '/src', ' ')) {
    Write-Features @((New-Feature 'F01' -Owned $bad))
    Assert-Run "the owned path '$bad' is invalid" 1 'invalid owned path' $featureScript
}
$f = New-Feature 'F01'; $f['owned_paths'] = 'src/a/'; Write-Features @($f)
Assert-Run 'owned_paths must be an array' 1 'not an array' $featureScript

# -FeatureId runs the command and prints evidence without modifying the file
foreach ($command in @('git --version', 'exit 0', 'cd docs; git --version', "Write-Output 'it''s shown'")) {
    Start-Case
    Write-Features @((New-Feature 'F01' -Owned @('src/a/') -Verification $command))
    $sha = Save-Commit 'features'
    $before = [System.IO.File]::ReadAllText((Join-Path $work $featureList))
    Assert-Run "'$command' passes feature verification" 0 "\[PASS\] F01 verification passed.*commit $sha" $featureScript @('-FeatureId', 'F01')
    Assert-That "after '$command' the feature list file is untouched" ([System.IO.File]::ReadAllText((Join-Path $work $featureList)) -ceq $before)
}
Write-RepoFile 'src/core/a.txt' 'a'
Assert-Run 'evidence from uncommitted code says so' 0 'uncommitted changes' $featureScript @('-FeatureId', 'F01')
foreach ($command in @('git no-such-command', 'exit 1', "throw 'stop'", 'no-such-tool-xyz')) {
    Start-Case
    Write-Features @((New-Feature 'F01' -Verification $command))
    $before = [System.IO.File]::ReadAllText((Join-Path $work $featureList))
    Assert-Run "'$command' fails the verification" 1 '\[FAIL\] F01: the verification failed' $featureScript @('-FeatureId', 'F01')
    Assert-That "after '$command' the list is unchanged" ([System.IO.File]::ReadAllText((Join-Path $work $featureList)) -ceq $before)
}
Assert-Run 'an unknown -FeatureId fails' 1 "no feature 'F99'. Known ids: F01" $featureScript @('-FeatureId', 'F99')
Assert-Run 'a blank -FeatureId fails' 1 "no feature ' '" $featureScript @('-FeatureId', ' ')
Assert-Run 'a folder is not a feature list' 1 'missing or is not a file' $featureScript @('-Path', '.harness/state')
[System.IO.File]::WriteAllBytes((Join-Path $work $featureList), [System.Text.Encoding]::GetEncoding(28591).GetBytes("[ `"Caf$([char]0xE9)`" ]"))
Assert-Run 'a list that is not UTF-8 fails' 1 'cannot be read as UTF-8' $featureScript

# --- Plan checkbox checks (only plans in the diff, including planning-only PRs) ---
Start-Case
Write-RepoFile '.harness/state/plans/PLAN-old.md' "# Old Plan`n- [ ] old item`n"
$null = Save-Commit 'old plan in base'
$null = Invoke-GitQuiet branch -f with-old-plan
Write-RepoFile '.harness/state/plans/PLAN-wave1.md' "# Wave 1`n- T-001: do thing`n"
Assert-Run 'plan with plain bullets passes even with an untouched checkbox plan in base' 0 '' $validator @('-BaseRef', 'with-old-plan', '-CheckGitDiff', '-RequireApproved')
Write-RepoFile '.harness/state/plans/PLAN-wave1.md' "# Wave 1`n- T-001: do thing`n- [ ] unfinished box`n"
Assert-Run 'planning-only PR with a checkbox in a changed plan fails' 1 "Plan checkbox violation: '\.harness/state/plans/PLAN-wave1\.md' line 3" $validator @('-BaseRef', 'with-old-plan', '-CheckGitDiff', '-RequireApproved')
