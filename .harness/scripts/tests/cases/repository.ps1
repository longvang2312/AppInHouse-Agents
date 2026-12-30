# Paths of the harness and the CI workflow.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Paths: named once, in harness-paths.ps1 ---
# Template repository only: a project may delete folders it does not use, and add scripts of its own
if (Test-Path (Join-Path $work '.harness/scripts/install.ps1')) {
    foreach ($key in $HarnessPaths.Keys) {
        if ($key -in @('Lock', 'Features', 'LocalConfig', 'LocalMcp')) { continue } # do not exist in a fresh checkout
        Assert-That "the path '$key' of the harness exists: $($HarnessPaths[$key])" (Test-Path -LiteralPath (Join-Path $work $HarnessPaths[$key]))
    }
    $movable = '(?i)01_Input|\.harness[\\/]+(state|guide|config|VERSION|rules|workflows|observability)|progress\\?\.md|\.harness-lock|\.agent[\\/]|docs[\\/]+(inputs|outputs|decisions|runbooks|project-overview|tech-stack)'
    $known = @('input-guard.ps1: 01_Input', 'protect-input.ps1: docs/inputs', 'request-intake.ps1: .harness/workflows/intake-reminder.txt') # the name used inside the guard; both hooks must also answer without the library
    $literals = @(foreach ($file in @(Get-ChildItem -Path (Join-Path $work $HarnessPaths.Scripts) -Filter '*.ps1') + @(Get-ChildItem -Path (Join-Path $work '.harness/scripts/lib'), (Join-Path $work '.harness/hooks') -Filter '*.ps1')) {
        if ($file.Name -eq 'harness-paths.ps1') { continue }
        $parseErrors = $null
        foreach ($token in [System.Management.Automation.PSParser]::Tokenize([System.IO.File]::ReadAllText($file.FullName), [ref]$parseErrors)) {
            if ($token.Type -notin @('String', 'CommandArgument') -or $token.Content -notmatch $movable) { continue }
            $entry = "$($file.Name): $(if ($file.Name -eq 'input-guard.ps1') { $Matches[0] } else { $token.Content })"
            if ($known -notcontains $entry) { "$entry (line $($token.StartLine))" }
        }
    })
    $literals | ForEach-Object { Write-Host "  $_" }
    Assert-That 'scripts and hooks take movable paths from $HarnessPaths' ($literals.Count -eq 0)
}

# --- CI workflow: a later script in the same step would overwrite the exit code of an earlier one ---
$ci = [System.IO.File]::ReadAllText((Join-Path $work '.github/workflows/ci-pr.yml'))
$shared = @(($ci -split '(?m)^\s+- name:') | Where-Object { [regex]::Matches($_, '(?m)^\s*(run:\s*)?\./\.harness/scripts/\S+\.ps1').Count -gt 1 })
if ($shared.Count -eq 0 -and $ci -match 'validate-handoff\.ps1 .*-RequireApproved') {
    $script:passed++; Write-Host '[PASS] CI runs one harness script per step, with -RequireApproved' -ForegroundColor Green
} else {
    $script:failures.Add('CI steps'); Write-Host '[FAIL] CI must run one harness script per step, with -RequireApproved' -ForegroundColor Red
}
