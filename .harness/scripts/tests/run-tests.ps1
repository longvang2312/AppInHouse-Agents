<#
.SYNOPSIS
    Regression tests for the harness gates. Copies this repository into a temporary Git repo and runs the
    real scripts against real branches and commits. No external dependencies (no Pester required).

    The tests are split into groups, one file each in .harness/scripts/tests/cases/. Every group runs in its own process and its
    own temporary repository, so groups never depend on each other and several run at the same time.
    -Only  runs the named groups while you work on one area. Run everything once before a review.
    -Jobs  how many groups run at the same time; 1 = one after the other. Default: two thirds of the processors, at most 8.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\tests\run-tests.ps1
    powershell -ExecutionPolicy Bypass -File .harness\scripts\tests\run-tests.ps1 -Only release-guard,stop-hook
    powershell -ExecutionPolicy Bypass -File .harness\scripts\tests\run-tests.ps1 -List
#>
[CmdletBinding()]
param(
    [string[]]$Only = @(),

    [ValidateRange(0, 64)]
    [int]$Jobs = 0,

    # Print the names of the groups
    [switch]$List
)

$ErrorActionPreference = 'Stop'
$psExe = (Get-Process -Id $PID).Path
$cases = Join-Path $PSScriptRoot 'cases'
# The largest file first: it tends to run longest, and nothing should wait for it at the end
$groups = @(Get-ChildItem -Path $cases -Filter '*.ps1' | Sort-Object Length -Descending | ForEach-Object { $_.BaseName })
if ($List) { $groups | Sort-Object; exit 0 }

# 'powershell -File' passes 'a,b' as one text
$wanted = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique)
$unknown = @($wanted | Where-Object { $groups -notcontains $_ })
if ($unknown.Count -gt 0 -or ($PSBoundParameters.ContainsKey('Only') -and $wanted.Count -eq 0)) {
    Write-Host "[FAIL] Unknown test group: '$($unknown -join "', '")'. Use one of: $(($groups | Sort-Object) -join ', ')." -ForegroundColor Red
    exit 1
}
if ($wanted.Count -gt 0) { $groups = @($groups | Where-Object { $wanted -contains $_ }) }
if ($groups.Count -eq 0) { Write-Host "[FAIL] No test groups found in $cases." -ForegroundColor Red; exit 1 }

# --- Several groups: one process each ---
if ($groups.Count -gt 1) {
    if ($Jobs -eq 0) { $Jobs = [Math]::Min(8, [Math]::Max(1, [int][Math]::Floor([Environment]::ProcessorCount * 2 / 3))) }
    $logs = Join-Path ([System.IO.Path]::GetTempPath()) ("harness-logs-" + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $logs
    $waiting = New-Object System.Collections.Generic.Queue[string]
    $groups | ForEach-Object { $waiting.Enqueue($_) }
    $running = @()
    $total = 0
    $broken = New-Object System.Collections.Generic.List[string]
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    Write-Host "Running $($groups.Count) test groups, up to $Jobs at the same time." -ForegroundColor Cyan
    try {
        while ($waiting.Count -gt 0 -or $running.Count -gt 0) {
            while ($waiting.Count -gt 0 -and $running.Count -lt $Jobs) {
                $group = $waiting.Dequeue()
                $log = Join-Path $logs $group
                $process = Start-Process -FilePath $psExe -PassThru -NoNewWindow -RedirectStandardOutput "$log.out" -RedirectStandardError "$log.err" `
                    -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Only $group"
                $null = $process.Handle # without this, Windows PowerShell does not keep the exit code
                $running += [pscustomobject]@{ Group = $group; Process = $process; Log = $log; Start = $clock.Elapsed.TotalSeconds }
            }
            Start-Sleep -Milliseconds 200
            foreach ($run in @($running | Where-Object { $_.Process.HasExited })) {
                $running = @($running | Where-Object { $_ -ne $run })
                $run.Process.WaitForExit()
                $text = "$(Get-Content -Path "$($run.Log).out" -Raw)$(Get-Content -Path "$($run.Log).err" -Raw)".TrimEnd()
                Write-Host "`n=== $($run.Group) ($([int]($clock.Elapsed.TotalSeconds - $run.Start)) s) ===`n$text"
                # A group that stopped halfway has no closing line, so its missing tests cannot go unnoticed
                $closing = [regex]::Match($text, '(?m)^(\d+) passed, (\d+) failed\.\s*$')
                if ($closing.Success) { $total += [int]$closing.Groups[1].Value }
                if ($run.Process.ExitCode -ne 0 -or -not $closing.Success -or $closing.Groups[1].Value -eq '0' -or $closing.Groups[2].Value -ne '0') {
                    $broken.Add("$($run.Group): $(if (-not $closing.Success) { 'stopped before its end' } elseif ($closing.Groups[1].Value -eq '0' -and $closing.Groups[2].Value -eq '0') { 'ran no test' } else { "$($closing.Groups[2].Value) failed" })")
                }
            }
        }
    } finally {
        # After Ctrl+C or an error: stop only the groups started here
        foreach ($run in $running) { if (-not $run.Process.HasExited) { try { $run.Process.Kill() } catch { } } }
        Remove-Item -Path $logs -Recurse -Force -ErrorAction SilentlyContinue
    }
    Write-Host "`n$total passed in $($groups.Count) groups, $([int]$clock.Elapsed.TotalSeconds) s."
    if ($broken.Count -gt 0) {
        Write-Host "[FAIL] Groups with a problem ($($broken.Count)):" -ForegroundColor Red
        $broken | ForEach-Object { Write-Host "  - $_. Run it alone: .harness/scripts/tests/run-tests.ps1 -Only $(($_ -split ':')[0])" -ForegroundColor Red }
        exit 1
    }
    exit 0
}

# --- One group: in this process ---
$repoRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
. (Join-Path $repoRoot '.harness\scripts\lib\harness-common.ps1')

$work = Join-Path ([System.IO.Path]::GetTempPath()) ("harness-tests-" + [guid]::NewGuid().ToString('N'))
$handoff = '.harness/state/tasks/T-001-demo.md'
$overview = 'docs/project-overview.md'
$script:passed = 0
$script:failures = New-Object System.Collections.Generic.List[string]

function Write-RepoFile {
    param([string]$RelPath, [string]$Text)
    $full = Join-Path $work $RelPath
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $full)
    [System.IO.File]::WriteAllText($full, $Text)
}

function Save-Commit {
    param([string]$Message)
    $null = Invoke-GitQuiet add -A
    $null = Invoke-GitQuiet commit -q -m $Message
    if ($LASTEXITCODE -ne 0) { throw "Test setup: commit '$Message' failed." }
    return (Invoke-GitQuiet rev-parse HEAD)
}

function Start-Case {
    $null = Invoke-GitQuiet reset -q --hard
    $null = Invoke-GitQuiet clean -fdxq
    $null = Invoke-GitQuiet checkout -q -B feat/case main
    if ($LASTEXITCODE -ne 0) { throw 'Test setup: checkout failed.' }
}

# Fills in the shipped template, so the tests also cover the template's own format and comments
function Write-Handoff {
    param([string]$Status = 'IN_PROGRESS', [string]$Commit = '', [string]$Reviewer = '@qa', [string]$ExtraOwnedPath = '', [string]$Template = '_TEMPLATE-STANDARD.md', [string]$Confirmed = '2026-01-01', [string]$Id = 'T-001', [string]$Feature = '', [string]$InputsConfirmed = '', [switch]$Jump)
    # The gates want every status committed on its own: do that here, unless the test is about skipping
    if (-not $Jump -and $Status -in @('REVIEW_PASSED', 'APPROVED')) {
        foreach ($step in @('IN_PROGRESS', 'READY_FOR_REVIEW') + @(if ($Status -eq 'APPROVED') { 'REVIEW_PASSED' })) {
            $same = @{} + $PSBoundParameters; $same['Status'] = $step
            Write-Handoff @same -Jump
            $null = Invoke-GitQuiet add ".harness/state/tasks/$Id-demo.md"
            $null = Invoke-GitQuiet commit -q -m "$Id $step" '--' ".harness/state/tasks/$Id-demo.md"
        }
    }
    $text = [System.IO.File]::ReadAllText((Join-Path $work ".harness/state/tasks/$Template")) -replace "`r`n", "`n"
    $text = $text.Replace('MINI-TASK-XXX', $Id).Replace('TASK-XXX', $Id).Replace('T-XXX', $Id).Replace('<module>', 'core')
    $text = $text -replace '(?m)^status: .*$', "status: $Status"
    $text = $text -replace '(?m)^base_ref: .*$', 'base_ref: main' # a project may have set another main branch in its templates
    if ($Confirmed) { $text = $text -replace '(?m)^requirements_confirmed: null', "requirements_confirmed: $Confirmed" }
    if ($Feature) { $text = $text -replace '(?m)^feature: null', "feature: $Feature" }
    if ($InputsConfirmed) { $text = $text -replace '(?m)^inputs_confirmed: null', "inputs_confirmed: $InputsConfirmed" }
    if ($ExtraOwnedPath) { $text = $text -replace '(?m)^owned_paths:$', "owned_paths:`n  - `"$ExtraOwnedPath`"" }
    if ($Commit) {
        $text = $text -replace '(?m)^  commit: null$', "  commit: $Commit" -replace '(?m)^  preflight: NOT_RUN$', '  preflight: PASSED'
    }
    if ($Commit -and $Status -in @('REVIEW_PASSED', 'APPROVED')) {
        $entry = "review_history:`n  - round: 1`n    reviewer: `"$Reviewer`"`n    commit: $Commit`n    result: REVIEW_PASSED`n    blockers: 0`n    majors: 0"
        $text = $text -replace '(?m)^review_history: \[\]$', $entry
        $text = $text -replace '(?m)^review_round: 0$', 'review_round: 1' -replace '(?m)^review_verdict: PENDING$', 'review_verdict: REVIEW_PASSED'
        $text = $text -replace '(?m)^- \[ \] \*\*AC', '- [x] **AC'
    }
    Write-RepoFile ".harness/state/tasks/$Id-demo.md" $text
}

function Edit-RepoFile {
    param([string]$RelPath, [string]$Pattern, [string]$Replacement)
    $text = [System.IO.File]::ReadAllText((Join-Path $work $RelPath))
    if ($text -notmatch $Pattern) { throw "Test setup: '$Pattern' not found in $RelPath." }
    Write-RepoFile $RelPath ($text -replace $Pattern, $Replacement)
}

function Assert-Run {
    param([string]$Name, [int]$Exit, [string]$Match, [string]$Script, [string[]]$Arguments = @())
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $output = (& $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $work ".harness/scripts/$Script") @Arguments 2>&1 | Out-String)
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prev
    if ($code -eq $Exit -and ((-not $Match) -or $output -match $Match)) {
        $script:passed++
        Write-Host "[PASS] $Name" -ForegroundColor Green
    } else {
        $script:failures.Add($Name)
        Write-Host "[FAIL] $Name (exit=$code, expected=$Exit, pattern='$Match')`n$output" -ForegroundColor Red
    }
}

function Assert-That {
    param([string]$Name, [bool]$Condition)
    if ($Condition) {
        $script:passed++
        Write-Host "[PASS] $Name" -ForegroundColor Green
    } else {
        $script:failures.Add($Name)
        Write-Host "[FAIL] $Name" -ForegroundColor Red
    }
}

# For the groups about hooks
$sid = 'test-session'
$transcript = Join-Path $work '.git/transcript.jsonl'
function Invoke-Hook {
    param([string]$Name)
    $json = @{ session_id = $sid; transcript_path = $transcript } | ConvertTo-Json -Compress
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $script:hookOutput = ($json | & $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $work ".harness/hooks/$Name") 2>&1 | Out-String)
    $script:hookCode = $LASTEXITCODE
    $ErrorActionPreference = $prev
}
function Assert-Guard {
    param([string]$Name, [string]$Command, [bool]$Asks, [hashtable]$Payload)
    if (-not $Payload) { $Payload = @{ tool_name = 'Bash'; tool_input = @{ command = $Command } } }
    $output = (($Payload | ConvertTo-Json -Compress -Depth 5) | & $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $work '.harness/hooks/release-guard.ps1') | Out-String)
    $asked = $output -match '"permissionDecision":"ask"'
    Assert-That "release guard ($Name): $(if ($Asks) { 'asks' } else { 'lets through' }): $Command" ($LASTEXITCODE -eq 0 -and $asked -eq $Asks)
    if ($asked -ne $Asks) { Write-Host $output }
}

$validator = 'validate-handoff.ps1'
$localArgs = @('-CheckGitDiff', '-CheckCommit')
$ciArgs = @('-BaseRef', 'main', '-CheckGitDiff', '-CheckCommit', '-RequireApproved')

try {
    # --- Setup: a configured (non-Template Mode) project on 'main' ---
    $null = New-Item -ItemType Directory -Path $work
    foreach ($rel in @(& git -C $repoRoot -c core.quotepath=off ls-files -co --exclude-standard)) {
        $src = Join-Path $repoRoot $rel
        if (-not (Test-Path $src)) { continue }
        $dst = Join-Path $work $rel
        $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst)
        Copy-Item -Path $src -Destination $dst
    }
    Push-Location $work
    $null = Invoke-GitQuiet init -q
    # Later cases run 'git reset --hard' and 'git clean': make sure that can only hit the temporary repo
    if (-not (Test-Path (Join-Path $work '.git'))) { throw 'Test setup: git init failed.' }
    foreach ($kv in @(@('user.name', 'harness-test'), @('user.email', 'test@example.invalid'), @('core.autocrlf', 'false'), @('commit.gpgsign', 'false'))) {
        $null = Invoke-GitQuiet config $kv[0] $kv[1]
    }
    # Drop real handoffs and the feature list so the cases do not depend on project state
    Get-ChildItem -Path '.harness/state/tasks' -Recurse -File | Where-Object { $_.Name -notmatch $HarnessTemplateRegex } | Remove-Item -Force
    if (Test-Path $HarnessPaths.Features) { Remove-Item $HarnessPaths.Features -Force }
    # The template ships a progress.md without tasks, which the cases check as it is. A project has its own.
    if (-not (Test-Path '.harness/scripts/install.ps1')) { & (Join-Path $work '.harness/scripts/status.ps1') -UpdateProgress *> $null }
    Write-RepoFile $overview "# Demo`n"
    Write-RepoFile '.harness/config.json' '{ "mainBranch": "main", "buildCommand": "git --version", "testCommand": "git --version", "highRiskPaths": ["^src/billing/"] }'
    $null = Save-Commit 'base'
    $null = Invoke-GitQuiet branch -M main

    . (Join-Path $cases "$($groups[0]).ps1")
}
finally {
    if ((Get-Location).Path -ne $repoRoot) { Set-Location $repoRoot }
    if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
}

Write-Host "`n$($script:passed) passed, $($script:failures.Count) failed."
if ($script:failures.Count -gt 0) { exit 1 }
if ($script:passed -eq 0) { Write-Host "[FAIL] Group '$($groups[0])' ran no test." -ForegroundColor Red; exit 1 }
exit 0
