# The optional feature list.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Optional feature list: validation, active limit, owned paths, and verification of one feature ---
$featureScript = 'verify-features.ps1'
$featureList = '.harness/state/feature_list.json'
function New-Feature {
    param([string]$Id, [string]$State = 'active', $Owned = $null, [string]$Verification = 'git --version', [string]$Evidence = '')
    $f = [ordered]@{ id = $Id; behavior = "It's <$Id> & more"; verification = $Verification; state = $State; handoff = '.harness/state/tasks/core/TASK-001-demo.md' }
    if ($null -ne $Owned) { $f['owned_paths'] = @($Owned) }
    $f['evidence'] = $Evidence
    return $f
}
function Write-Features { param([object[]]$Items) Write-RepoFile $featureList (ConvertTo-Json -InputObject @($Items) -Depth 5) }
function Read-Feature {
    param([string]$Id)
    return [System.IO.File]::ReadAllText((Join-Path $work $featureList)) | ConvertFrom-Json | ForEach-Object { $_ } | Where-Object { $_.id -eq $Id }
}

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
foreach ($field in @('id', 'behavior', 'verification', 'state', 'handoff', 'evidence')) {
    $f = New-Feature 'F01'; $f.Remove($field); Write-Features @($f)
    Assert-Run "a feature without '$field' fails" 1 "has no '$field'" $featureScript
}
$f = New-Feature 'F01'; $f['verification'] = ' '; Write-Features @($f)
Assert-Run 'a feature with an empty verification fails' 1 "empty 'verification'" $featureScript
$f = New-Feature 'F01'; $f['id'] = 1; Write-Features @($f)
Assert-Run 'an id that is not text fails' 1 "'id' that is not text" $featureScript
Write-Features @((New-Feature 'F01' 'not_started'), (New-Feature 'f01' 'not_started'))
Assert-Run 'a duplicate id fails' 1 'duplicate id' $featureScript
foreach ($state in @('done', 'Active')) {
    Write-Features @((New-Feature 'F01' $state))
    Assert-Run "the state '$state' is invalid" 1 "invalid state '$state'" $featureScript
}
$f = New-Feature 'F01'; $f['handoff'] = ''; Write-Features @($f)
Assert-Run 'an active feature needs a handoff' 1 'without a handoff' $featureScript
$f['state'] = 'not_started'; Write-Features @($f)
Assert-Run 'a feature that is not started needs no handoff' 0 'not_started: 1' $featureScript
Write-Features @((New-Feature 'F01' 'passing'))
Assert-Run 'passing needs evidence' 1 "'passing' without evidence" $featureScript

Write-Features @((New-Feature 'F01' -Owned 'src/a/'), (New-Feature 'F02' -Owned 'src/b/'))
Assert-Run 'two active features fail by default' 1 '2 features are active \(F01, F02\), but only 1 may be' $featureScript
Assert-Run 'two active features with separate paths pass with -MaxActive 2' 0 'active: 2' $featureScript @('-MaxActive', '2')
Write-Features @((New-Feature 'F01' -Owned 'src/a/'), (New-Feature 'F02'), (New-Feature 'F03' -Owned @()))
Assert-Run 'parallel features need owned_paths' 1 "without 'owned_paths': F02, F03" $featureScript @('-MaxActive', '3')
foreach ($case in @(@('src/billing/', 'src/billing/'), @('src/', 'src/billing/'), @('src/billing/api', 'src/billing'), @('src\billing\', './SRC//billing/x'), @('.', 'src/a/'), @('src/a.', 'src/a'))) {
    Write-Features @((New-Feature 'F01' -Owned @('docs/a/', $case[0])), (New-Feature 'F02' -Owned @('docs/b/', $case[1])))
    Assert-Run "owned paths '$($case[0])' and '$($case[1])' overlap" 1 'F01 and F02 overlap' $featureScript @('-MaxActive', '2')
}
Write-Features @((New-Feature 'F01' -Owned 'src/bill'), (New-Feature 'F02' -Owned 'src/billing/'))
Assert-Run 'folders that only start with the same letters do not overlap' 0 'PASSED' $featureScript @('-MaxActive', '2')
Write-Features @((New-Feature 'F01' -Owned 'src/a/'), (New-Feature 'F02' 'not_started' -Owned 'src/a/'))
Assert-Run 'only active features are compared' 0 'PASSED' $featureScript
foreach ($bad in @('src/**', '../other', 'C:/src', '/src', ' ')) {
    Write-Features @((New-Feature 'F01' -Owned $bad))
    Assert-Run "the owned path '$bad' is invalid" 1 'invalid owned path' $featureScript
}
$f = New-Feature 'F01'; $f['owned_paths'] = 'src/a/'; Write-Features @($f)
Assert-Run 'owned_paths must be an array' 1 'not an array' $featureScript

# Verify one feature. The list is committed, so only the update itself can make the working tree dirty.
$accented = "Caf$([char]0xE9) `"quoted`" C:\temp"
foreach ($command in @('git --version', 'exit 0', 'git --version; exit $LASTEXITCODE', 'cd docs; git --version', "Write-Output 'it''s shown'")) {
    Start-Case
    $f = New-Feature 'F01' -Owned @('src/a/', 'src/b/') -Verification $command; $f['behavior'] = $accented; $f['note'] = 5; $f['owner'] = $null
    Write-Features @($f, (New-Feature 'F02' 'blocked'))
    $sha = Save-Commit 'features'
    Assert-Run "'$command' makes the feature passing" 0 '\[PASS\] F01 is passing' $featureScript @('-FeatureId', 'F01')
    $f01 = Read-Feature 'F01'; $f02 = Read-Feature 'F02'
    Assert-That "after '$command' the state and the evidence are recorded" ($f01.state -ceq 'passing' -and $f01.evidence -match "^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ commit $sha$")
    Assert-That "after '$command' everything else is unchanged" ($f01.behavior -ceq $accented -and $f01.verification -ceq $command -and $f01.note -eq 5 -and $f01.PSObject.Properties['owner'] -and $null -eq $f01.owner -and (@($f01.owned_paths) -join '|') -ceq 'src/a/|src/b/' -and $f02.state -ceq 'blocked' -and $f02.behavior -ceq "It's <F02> & more" -and $f02.evidence -eq '')
}
Assert-Run 'the updated list is valid' 0 'passing: 1' $featureScript
Assert-Run 'a second feature is not marked because of the updated list' 0 "commit $sha\s*$" $featureScript @('-FeatureId', 'F02')
Write-RepoFile 'src/core/a.txt' 'a'
Assert-Run 'evidence from uncommitted code says so' 0 'uncommitted changes' $featureScript @('-FeatureId', 'F01')
foreach ($command in @('git no-such-command', 'exit 1', "throw 'stop'", 'no-such-tool-xyz')) {
    Start-Case
    Write-Features @((New-Feature 'F01' -Verification $command))
    $before = [System.IO.File]::ReadAllText((Join-Path $work $featureList))
    Assert-Run "'$command' fails the verification" 1 "\[FAIL\] F01.*stays 'active'" $featureScript @('-FeatureId', 'F01')
    Assert-That "after '$command' the list is unchanged" ([System.IO.File]::ReadAllText((Join-Path $work $featureList)) -ceq $before)
}
Assert-Run 'an unknown -FeatureId fails' 1 "no feature 'F99'. Known ids: F01" $featureScript @('-FeatureId', 'F99')
Assert-Run 'a blank -FeatureId is not the check of the whole list' 1 "no feature ' '" $featureScript @('-FeatureId', ' ')
$f = New-Feature 'F01' 'not_started'; $f['handoff'] = ''; Write-Features @($f)
Assert-Run 'a feature without a handoff cannot become passing' 1 "'F01' has no handoff" $featureScript @('-FeatureId', 'F01')
Assert-Run 'the list is still valid after that' 0 'not_started: 1' $featureScript
Write-Features @((New-Feature 'F01' -Verification 'Remove-Item .harness/state/feature_list.json'))
Assert-Run 'a command that deletes the list gives a clear message' 1 'missing or is not a file' $featureScript @('-FeatureId', 'F01')
Assert-Run 'a folder is not a feature list' 1 'missing or is not a file' $featureScript @('-Path', '.harness/state')
[System.IO.File]::WriteAllBytes((Join-Path $work $featureList), [System.Text.Encoding]::GetEncoding(28591).GetBytes("[ `"Caf$([char]0xE9)`" ]"))
Assert-Run 'a list that is not UTF-8 fails' 1 'cannot be read as UTF-8' $featureScript
# An update of the shipped layout changes only the two fields
Start-Case
$example = [System.IO.File]::ReadAllText((Join-Path $work '.harness/state/feature_list.example.json')).Replace('npm test -- orders-export', 'exit 0')
Write-RepoFile $featureList $example
Assert-Run 'a feature in the shipped layout is verified' 0 'F01 is passing' $featureScript @('-FeatureId', 'F01')
$updated = [System.IO.File]::ReadAllText((Join-Path $work $featureList))
Assert-That 'the update keeps the layout of the file' (($updated -replace '"passing"', '"active"' -replace '"evidence": "2[^"]*"', '"evidence": ""') -ceq $example)
