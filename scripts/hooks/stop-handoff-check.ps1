<#
.SYNOPSIS
    Stop Hook: when the agent changed code during this turn, it may not finish until the task flow holds up:
    a task branch, a valid handoff covering the changes, and an independent review.
    Looks only at files changed since the user's last message, so questions and the user's own unfinished
    edits are not affected. Gives up after 3 blocks per turn and tells the user what is missing.
    Does nothing in Template Mode. Any internal error lets the agent stop.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>
$ErrorActionPreference = 'Stop'
$maxBlocks = 3
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

try {
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
    . (Join-Path $repoRoot 'scripts/lib/harness-paths.ps1')
    . (Join-Path $repoRoot 'scripts/lib/harness-common.ps1')
    $payload = Read-HookPayload
    . (Join-Path $repoRoot 'scripts/lib/turn-state.ps1')
    $config = Get-HarnessConfig -Root $repoRoot
    if (Test-TemplateMode -Root $repoRoot -BaseRefs @("origin/$($config.mainBranch)", $config.mainBranch)) { exit 0 }

    $statePath = Get-TurnStatePath -Root $repoRoot -SessionId ([string]$payload.session_id)
    if (-not $statePath -or -not (Test-Path $statePath)) { exit 0 }
    $state = [System.IO.File]::ReadAllText($statePath) | ConvertFrom-Json
    $tree = Get-WorkTreeId -Root $repoRoot
    if (-not $tree -or $tree -eq $state.tree) { exit 0 }

    # Written during this turn = differs from the start of the turn AND is uncommitted or in a commit made since.
    # Files that only changed because of a branch switch, pull or merge do not count.
    $uncommitted = @(Invoke-GitQuiet -C $repoRoot -c core.quotepath=off diff-tree -r --name-only --no-renames 'HEAD^{tree}' $tree)
    $committed = @(Invoke-GitQuiet -C $repoRoot -c core.quotepath=off log --no-merges --no-renames --name-only --format= "--since=$($state.started)" HEAD)
    $isCode = { $_ -and $_ -notmatch $HarnessPlanningRegex -and $_ -notmatch "^$($HarnessPathRegex.Input)/" }
    $code = @(Invoke-GitQuiet -C $repoRoot -c core.quotepath=off diff-tree -r --name-only --no-renames $state.tree $tree |
        Where-Object $isCode | Where-Object { $uncommitted -contains $_ -or $committed -contains $_ })
    if ($code.Count -eq 0) { exit 0 }

    $problems = New-Object System.Collections.Generic.List[string]
    $branch = "$(Invoke-GitQuiet -C $repoRoot rev-parse --abbrev-ref HEAD)".Trim()
    if ($branch -eq $config.mainBranch -and @($code | Where-Object { $uncommitted -contains $_ }).Count -gt 0) {
        $problems.Add("You are editing on '$branch'. Create a task branch (git switch -c <type>/<name>); uncommitted changes move with you.")
    }

    $psExe = (Get-Process -Id $PID).Path
    $ErrorActionPreference = 'Continue'
    $output = @(& $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot "$($HarnessPaths.Scripts)/validate-handoff.ps1") -CheckGitDiff -CheckCommit 2>&1 | ForEach-Object { "$_" })
    $validatorCode = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($validatorCode -ne 0) {
        foreach ($line in $output) { if ($line -match '^\s*(\[FAIL\]|- )') { $problems.Add($line.Trim()) } }
        if ($problems.Count -eq 0) { $problems.Add("$($HarnessPaths.Scripts)/validate-handoff.ps1 -CheckGitDiff -CheckCommit failed.") }
    }

    # Handoffs touched during this turn
    $statuses = @{}
    foreach ($rel in @(Invoke-GitQuiet -C $repoRoot -c core.quotepath=off diff-tree -r --name-only --no-renames $state.tree $tree)) {
        if ($rel -notmatch "^$($HarnessPathRegex.Handoffs)/.*\.md$" -or $rel -match 'TEMPLATE\.md$') { continue }
        $full = Join-Path $repoRoot $rel
        $status = if (Test-Path $full) { Get-HandoffStatus ([System.IO.File]::ReadAllText($full)) } else { '' }
        if ($status) { $statuses[$rel] = $status }
    }

    # The session that wrote the code may not also be its reviewer
    $transcript = [string]$payload.transcript_path
    if ($transcript -and (Test-Path $transcript) -and @($statuses.Values | Where-Object { $_ -in @('REVIEW_PASSED', 'APPROVED', 'CHANGES_REQUESTED') }).Count -gt 0) {
        if (-not (Select-String -Path $transcript -Pattern '"name"\s*:\s*"(Task|Agent)"' -Quiet)) {
            $problems.Add('A review result is recorded, but no subagent was started in this session: you reviewed your own code. Remove that review_history entry, set status: READY_FOR_REVIEW, and start the qa-agent subagent to review.')
        }
    }

    $unfinished = @($statuses.GetEnumerator() | Where-Object { $_.Value -in @('PENDING', 'IN_PROGRESS', 'READY_FOR_REVIEW', 'CHANGES_REQUESTED') } | ForEach-Object { "$($_.Key) is still $($_.Value)" })
    # After 3 failed rounds the agent must stop and talk to the user, not continue. A new task that has only been
    # prepared next to the closed one waits for the user as well.
    if ($statuses.Values -contains 'BLOCKED_RESCOPE') { $unfinished = @() }
    elseif (@($statuses.Values | Where-Object { $_ -in $HarnessClosedStatuses }).Count -gt 0) { $unfinished = @($unfinished | Where-Object { $_ -notmatch ' is still PENDING$' }) }
    $nudge = ($problems.Count -eq 0 -and $unfinished.Count -gt 0 -and -not $state.nudged)
    if ($problems.Count -eq 0 -and -not $nudge) { exit 0 }

    if ([int]$state.blocks -ge $maxBlocks) {
        # Shown to the user, not to the agent
        [Console]::Out.WriteLine((@{ systemMessage = "[harness] The agent stopped, but this task is not finished properly:`n- " + ($problems -join "`n- ") } | ConvertTo-Json -Compress))
        exit 0
    }

    $state.blocks = [int]$state.blocks + 1
    if ($nudge) { $state.nudged = $true }
    [System.IO.File]::WriteAllText($statePath, ($state | ConvertTo-Json))

    if ($nudge) {
        [Console]::Error.WriteLine("[harness] The task is not finished: $($unfinished -join '; '). Continue the flow (preflight, commit, verification fields, independent review by the qa-agent subagent) up to REVIEW_PASSED. If you need a decision from the user or a step cannot run, tell the user exactly that and stop.")
    } else {
        $shown = @($code | Select-Object -First 10) -join ', '
        [Console]::Error.WriteLine("[harness] You changed code in this turn ($shown) but the task flow is incomplete:`n- $($problems -join "`n- ")`nFix this now without asking the user again. Order: task branch -> handoff from $($HarnessPaths.MiniTemplate) or TASK-TEMPLATE.md with requirements_confirmed -> $($HarnessPaths.Scripts)/preflight.ps1 -Test -> commit the code -> record verification.commit and preflight: PASSED -> READY_FOR_REVIEW -> qa-agent subagent reviews. Record only what really happened. If the user never agreed to this change, tell them now what you changed and ask whether to keep it; do not invent requirements_confirmed. If a step cannot run, tell the user which one and why.")
    }
    exit 2
} catch {
    exit 0
}
