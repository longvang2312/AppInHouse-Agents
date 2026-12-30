<#
.SYNOPSIS
    Tests for .harness/scripts/install.ps1: installs a temporary copy of this template into temporary
    repositories and updates it there. Only meaningful in the template repository.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\tests\install-tests.ps1
#>
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
. (Join-Path $repoRoot '.harness\scripts\lib\harness-common.ps1')
if (-not (Test-TemplateMode -Root $repoRoot)) {
    Write-Host 'Skipped: this is a project, not the harness template.'
    exit 0
}

$psExe = (Get-Process -Id $PID).Path
$work = Join-Path ([System.IO.Path]::GetTempPath()) ("harness-install-" + [guid]::NewGuid().ToString('N'))
$template = Join-Path $work 'template'
$app = Join-Path $work 'app'
$script:passed = 0
$script:failures = 0

function Write-Text { param([string]$Root, [string]$Rel, [string]$Text)
    $full = Join-Path $Root $Rel
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $full)
    [System.IO.File]::WriteAllText($full, $Text)
}
function Read-Text { param([string]$Root, [string]$Rel) return [System.IO.File]::ReadAllText((Join-Path $Root $Rel)) }
function Test-File { param([string]$Root, [string]$Rel) return (Test-Path (Join-Path $Root $Rel)) }

function New-Repo { param([string]$Root)
    $null = New-Item -ItemType Directory -Force -Path $Root
    $null = Invoke-GitQuiet -C $Root init -q
    if (-not (Test-Path (Join-Path $Root '.git'))) { throw 'Test setup: git init failed.' }
    foreach ($kv in @(@('user.name', 'harness-test'), @('user.email', 'test@example.invalid'), @('core.autocrlf', 'false'), @('commit.gpgsign', 'false'))) {
        $null = Invoke-GitQuiet -C $Root config $kv[0] $kv[1]
    }
}
function Save-Commit { param([string]$Root)
    $null = Invoke-GitQuiet -C $Root add -A
    $null = Invoke-GitQuiet -C $Root commit -q --allow-empty -m 'test'
    if ($LASTEXITCODE -ne 0) { throw "Test setup: commit failed in $Root" }
}
function Invoke-Script { param([string]$Root, [string]$Script, [string[]]$Arguments)
    $ErrorActionPreference = 'Continue'
    $script:output = (& $psExe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $Root ".harness/scripts/$Script") @Arguments 2>&1 | Out-String)
    $script:code = $LASTEXITCODE
}
function Assert { param([string]$Name, [bool]$Condition)
    if ($Condition) { $script:passed++; Write-Host "[PASS] $Name" -ForegroundColor Green }
    else { $script:failures++; Write-Host "[FAIL] $Name (exit=$($script:code))`n$($script:output)" -ForegroundColor Red }
}

try {
    New-Repo $template
    foreach ($rel in @(& git -C $repoRoot -c core.quotepath=off ls-files -co --exclude-standard)) {
        $src = Join-Path $repoRoot $rel
        if (-not (Test-Path $src)) { continue }
        # LF, as Git stores it: file ids are compared with the template's history
        Write-Text $template $rel ([System.IO.File]::ReadAllText($src) -replace "`r`n", "`n")
    }
    Write-Text $template '.harness/VERSION' "3.0.0`n"
    Write-Text $template 'docs/obsolete.md' "old`n"
    Write-Text $template 'docs/obsolete-edited.md' "old`n"
    Save-Commit $template

    # --- Install into an existing project ---
    New-Repo $app
    Write-Text $app 'README.md' 'my app'
    Write-Text $app 'CLAUDE.md' 'my own rules'
    Write-Text $app '.harness/state/progress.md' 'my progress'
    Write-Text $app 'docs/inputs/spec.md' 'my spec'
    Write-Text $app '.claude/skills/brand/SKILL.md' 'my skill'
    Write-Text $app '.gitignore' "node_modules/`r`n.harness/local.config.json"
    Save-Commit $app

    Invoke-Script $template 'install.ps1' @('-Target', $app, '-DryRun')
    Assert 'dry run writes nothing' ($script:code -eq 0 -and @(Invoke-GitQuiet -C $app status --porcelain).Count -eq 0)

    Invoke-Script $template 'install.ps1' @('-Target', $app)
    Assert 'install succeeds and records the version' ($script:code -eq 0 -and (Read-Text $app '.harness-lock').StartsWith("version 3.0.0`n"))
    Assert 'without -Mode and without a console, releaseMode is ask' ($script:output -match 'Release mode: ask' -and (Read-Text $app '.harness/config.json') -match '"releaseMode": "ask"')
    Assert 'existing project files are untouched' ((Read-Text $app 'README.md') -eq 'my app' -and (Read-Text $app 'CLAUDE.md') -eq 'my own rules' -and (Read-Text $app '.harness/state/progress.md') -eq 'my progress')
    Assert 'an existing docs/inputs/ is left alone' (@(Get-ChildItem (Join-Path $app 'docs/inputs') -Force).Count -eq 1 -and (Test-File $template 'docs/inputs/README.md'))
    Assert 'a file both sides have is offered as .harness-new' ((Read-Text $app 'CLAUDE.md.harness-new') -eq (Read-Text $template 'CLAUDE.md'))
    Assert 'template-only files are not copied' (-not (Test-File $app '.harness/scripts/install.ps1') -and -not (Test-File $app '.harness/scripts/tests/install-tests.ps1') -and -not (Test-File $app 'INSTALL.md'))
    $ignore = Read-Text $app '.gitignore'
    Assert '.gitignore keeps its content and gains only missing entries' ($ignore.StartsWith("node_modules/`r`n.harness/local.config.json`r`n") -and $ignore.Contains('.harness/mcp.local.json') -and [regex]::Matches($ignore, 'local\.config\.json').Count -eq 1 -and -not $ignore.Contains('skills/'))
    Assert 'the quality template is installed and recorded, without creating a quality document' ((Test-File $app '.harness/guide/QUALITY-TEMPLATE.md') -and (Read-Text $app '.harness/guide/QUALITY-TEMPLATE.md') -eq (Read-Text $template '.harness/guide/QUALITY-TEMPLATE.md') -and (Read-Text $app '.harness-lock') -match '(?m)^[0-9a-f]{40} \.harness/guide/QUALITY-TEMPLATE\.md$' -and -not (Test-File $app 'docs/QUALITY.md'))
    Assert 'the feature list example is a project file, its script a harness file, and no feature list is created' ((Read-Text $app '.harness/state/feature_list.example.json') -eq (Read-Text $template '.harness/state/feature_list.example.json') -and (Read-Text $app '.harness/scripts/verify-features.ps1') -eq (Read-Text $template '.harness/scripts/verify-features.ps1') -and (Read-Text $app '.harness-lock') -match '(?m)^seed \.harness/state/feature_list\.example\.json$' -and (Read-Text $app '.harness-lock') -match '(?m)^[0-9a-f]{40} .harness/scripts/verify-features\.ps1$' -and -not (Test-File $app '.harness/state/feature_list.json'))
    # The manual merge
    Write-Text $app 'CLAUDE.md' 'my own rules + see AGENTS.md'
    Remove-Item (Join-Path $app 'CLAUDE.md.harness-new')
    Invoke-Script $app 'init.ps1' @()
    Assert 'the installed harness initializes in the project' ($script:code -eq 0)
    Assert 'existing project skills survive next to the generated ones' ((Read-Text $app '.claude/skills/brand/SKILL.md') -eq 'my skill' -and (Test-File $app '.claude/skills/01-orchestrator-architect/SKILL.md'))
    $status = @(Invoke-GitQuiet -C $app status --porcelain -uall)
    Assert 'generated skill mirrors stay out of Git' (@($status | Where-Object { $_ -match '\.(claude|agents|cursor)/skills/' }).Count -eq 0)

    Invoke-Script $template 'install.ps1' @('-Target', $app)
    Assert 'refuses a target with uncommitted changes' ($script:code -eq 1 -and $script:output -match 'uncommitted changes')
    Save-Commit $app
    Invoke-Script $template 'install.ps1' @('-Target', $app)
    Assert 'reinstalling the same version changes nothing' ($script:code -eq 0 -and @(Invoke-GitQuiet -C $app status --porcelain).Count -eq 0)

    # --- Project customizes, template moves on ---
    Write-Text $app '.harness/config.json' '{ "buildCommand": "make" }'
    Write-Text $app '.windsurfrules' 'customized, unchanged upstream'
    Write-Text $app 'GEMINI.md' 'customized, changed upstream'
    Write-Text $app 'docs/obsolete-edited.md' 'customized'
    Write-Text $app 'docs/QUALITY.md' 'my scores'
    Write-Text $app 'AGENTS.md' ((Read-Text $app 'AGENTS.md') -replace "`n", "`r`n")
    Remove-Item (Join-Path $app '.cursor') -Recurse -Force
    Save-Commit $app

    Write-Text $template '.harness/VERSION' "3.1.0`n"
    foreach ($rel in @('AGENTS.md', 'GEMINI.md', '.harness/config.json', '.cursor/commands/plan-wave.md', '.harness/guide/QUALITY-TEMPLATE.md')) { Write-Text $template $rel ((Read-Text $template $rel) + "new in 3.1`n") }
    Write-Text $template 'docs/added.md' "new`n"
    Remove-Item (Join-Path $template 'docs/obsolete.md'), (Join-Path $template 'docs/obsolete-edited.md')
    Save-Commit $template

    Invoke-Script $template 'install.ps1' @('-Target', $app)
    Assert 'update succeeds and records the new version' ($script:code -eq 0 -and (Read-Text $app '.harness-lock').StartsWith("version 3.1.0`n"))
    Assert 'unedited files are updated, even with CRLF line endings' ((Read-Text $app 'AGENTS.md') -eq (Read-Text $template 'AGENTS.md') -and (Test-File $app 'docs/added.md'))
    Assert 'an update renews the quality template and leaves the scores of the project alone' ((Test-File $app '.harness/guide/QUALITY-TEMPLATE.md') -and (Read-Text $app '.harness/guide/QUALITY-TEMPLATE.md').EndsWith("new in 3.1`n") -and (Read-Text $app 'docs/QUALITY.md') -eq 'my scores')
    Assert 'edited files are kept' ((Read-Text $app '.windsurfrules') -like 'customized*' -and (Read-Text $app 'GEMINI.md') -like 'customized*' -and (Read-Text $app 'CLAUDE.md') -eq 'my own rules + see AGENTS.md')
    Assert '.harness-new appears only where both sides changed' ((Test-File $app 'GEMINI.md.harness-new') -and -not (Test-File $app '.windsurfrules.harness-new') -and -not (Test-File $app 'CLAUDE.md.harness-new'))
    Assert 'project settings are never updated' ((Read-Text $app '.harness/config.json') -eq '{ "buildCommand": "make" }')
    Assert 'files deleted by the project stay deleted' (-not (Test-File $app '.cursor'))
    Assert 'dropped files are removed only if unedited' (-not (Test-File $app 'docs/obsolete.md') -and (Test-File $app 'docs/obsolete-edited.md'))
    Save-Commit $app

    # --- Release mode ---
    # The update test above left text after the JSON
    Write-Text $template '.harness/config.json' (Read-Text $repoRoot '.harness/config.json'); Save-Commit $template
    $auto = Join-Path $work 'auto'
    New-Repo $auto; Save-Commit $auto
    Invoke-Script $template 'install.ps1' @('-Target', $auto, '-Mode', 'auto', '-DryRun')
    Assert 'a dry run with -Mode writes nothing' ($script:code -eq 0 -and @(Invoke-GitQuiet -C $auto status --porcelain).Count -eq 0)
    Invoke-Script $template 'install.ps1' @('-Target', $auto, '-Mode', 'auto')
    Assert '-Mode auto is written to a new config' ($script:code -eq 0 -and (Read-Text $auto '.harness/config.json') -match '"releaseMode": "auto"' -and (Get-HarnessConfig -Root $auto).mainBranch -eq 'main')
    Save-Commit $auto
    Invoke-Script $template 'install.ps1' @('-Target', $auto)
    Assert 'an update without -Mode keeps auto' ($script:code -eq 0 -and $script:output -match 'Release mode: auto' -and @(Invoke-GitQuiet -C $auto status --porcelain).Count -eq 0)
    Invoke-Script $template 'install.ps1' @('-Target', $app, '-Mode', 'auto')
    $config = Get-HarnessConfig -Root $app
    Assert '-Mode is added to an existing config and keeps the rest' ($script:code -eq 0 -and $config.releaseMode -eq 'auto' -and $config.buildCommand -eq 'make')
    Save-Commit $app
    Invoke-Script $template 'install.ps1' @('-Target', $app, '-Mode', 'ask')
    Assert '-Mode ask changes it back' ((Get-HarnessConfig -Root $app).releaseMode -eq 'ask' -and @(Invoke-GitQuiet -C $app status --porcelain).Count -eq 1)
    Save-Commit $app
    Invoke-Script $template 'install.ps1' @('-Target', $app, '-Mode', 'always')
    Assert 'an unknown mode is refused' ($script:code -ne 0 -and @(Invoke-GitQuiet -C $app status --porcelain).Count -eq 0)

    foreach ($case in @(@('empty', ''), @('null', '{ "releaseMode": null, "buildCommand": "make" }'), @('other casing', '{ "ReleaseMode": "ask" }'))) {
        Write-Text $app '.harness/config.json' $case[1]; Save-Commit $app
        Invoke-Script $template 'install.ps1' @('-Target', $app, '-Mode', 'AUTO')
        Assert "-Mode works on a config with releaseMode: $($case[0])" ($script:code -eq 0 -and (Get-HarnessConfig -Root $app).releaseMode -eq 'auto' -and (Read-Text $app '.harness/config.json') -cmatch '"auto"')
        Save-Commit $app
    }
    foreach ($case in @(@('broken JSON', '{ "mainBranch": ', 'not a valid JSON'), @('an unknown mode', '{ "releaseMode": "always" }', 'unknown releaseMode'))) {
        Write-Text $app '.harness/config.json' $case[1]; Save-Commit $app
        Invoke-Script $template 'install.ps1' @('-Target', $app)
        Assert "a config with $($case[0]) stops the installer" ($script:code -eq 1 -and $script:output -match $case[2] -and @(Invoke-GitQuiet -C $app status --porcelain).Count -eq 0)
    }

    Write-Text $app '.harness/config.json' '{ "releaseMode": "ask" }'; Save-Commit $app

    # --- Repository created from an older template, before .harness-lock existed ---
    $legacy = Join-Path $work 'legacy'
    New-Repo $legacy
    Write-Text $legacy 'AGENTS.md' ((Read-Text $template 'AGENTS.md') -replace "new in 3\.1`n$", '')
    Write-Text $legacy 'GEMINI.md' 'customized'
    Save-Commit $legacy
    Invoke-Script $template 'install.ps1' @('-Target', $legacy)
    Assert 'without a lock, an old template version is updated and an edited file is kept' ((Read-Text $legacy 'AGENTS.md') -eq (Read-Text $template 'AGENTS.md') -and (Read-Text $legacy 'GEMINI.md') -eq 'customized' -and (Test-File $legacy 'GEMINI.md.harness-new'))

    # --- A tampered lock must not reach files outside the target ---
    $tampered = Join-Path $work 'nested/tampered'
    New-Repo $tampered
    $victims = @((Join-Path $work 'nested/outside.txt'), (Join-Path $work 'nested/absolute.txt'))
    foreach ($victim in $victims) { [System.IO.File]::WriteAllText($victim, 'x') }
    $id = Invoke-GitQuiet hash-object $victims[0]
    Write-Text $tampered '.harness-lock' "version 3.0.0`n$id ..\outside.txt`n$id ../outside.txt`n$id $($victims[1])`n$id C:\temp\x`n"
    Save-Commit $tampered
    Invoke-Script $template 'install.ps1' @('-Target', $tampered)
    Assert 'unsafe paths in .harness-lock are ignored' ($script:code -eq 0 -and [regex]::Matches($script:output, 'Ignored unsafe path').Count -eq 4 -and (Test-Path $victims[0]) -and (Test-Path $victims[1]))
    Assert 'a new .gitignore is reported as added' ($script:output -match '(?s)Added \(\d+\):.*\.gitignore.*?\d+ added, 0 updated')

    # --- Existing docs/ files are preserved, and existing project-overview.md triggers a warning ---
    $withDocs = Join-Path $work 'with-docs'
    New-Repo $withDocs
    Write-Text $withDocs 'docs/project-overview.md' "# My Real App`n"
    Write-Text $withDocs 'docs/decisions/README.md' "# My Decisions`n"
    Write-Text $withDocs 'docs/notes.md' "keep me`n"
    Save-Commit $withDocs
    Invoke-Script $template 'install.ps1' @('-Target', $withDocs, '-Mode', 'ask')
    Assert 'existing docs/ files are untouched and project-overview warning is printed' ($script:code -eq 0 -and $script:output -match 'Template Mode will be OFF immediately' -and (Read-Text $withDocs 'docs/project-overview.md') -eq "# My Real App`n" -and (Read-Text $withDocs 'docs/decisions/README.md') -eq "# My Decisions`n" -and (Read-Text $withDocs 'docs/notes.md') -eq "keep me`n")

    # --- Fresh install into an empty repo initializes cleanly ---
    $fresh = Join-Path $work 'fresh'
    New-Repo $fresh; Save-Commit $fresh
    Invoke-Script $template 'install.ps1' @('-Target', $fresh, '-Mode', 'ask')
    Assert 'fresh install into empty repo succeeds' ($script:code -eq 0)
    Invoke-Script $fresh 'init.ps1' @()
    Assert 'init.ps1 succeeds in freshly installed repo' ($script:code -eq 0)

    # --- The shipped tests pass in a project with its own task, feature list and settings (CI runs them there) ---
    Write-Text $fresh 'docs/project-overview.md' "# Shop`n"
    Write-Text $fresh 'docs/inputs/spec.md' 'my spec'
    Write-Text $fresh '.harness/config.json' '{ "mainBranch": "develop", "releaseMode": "auto", "buildCommand": "make", "enabledRoles": ["@arch", "@qa", "@doc"], "highRiskPaths": ["^src/core/"] }'
    Write-Text $fresh '.harness/state/feature_list.json' '[{ "id": "F01", "behavior": "x", "verification": "git --version" }]'
    Write-Text $fresh '.harness/state/tasks/T-001-login.md' ((Read-Text $fresh '.harness/state/tasks/_TEMPLATE-STANDARD.md') -replace 'T-XXX', 'T-001')
    Invoke-Script $fresh 'status.ps1' @('-UpdateProgress')
    Save-Commit $fresh
    Invoke-Script $fresh 'tests/run-tests.ps1' @()
    if ($script:code -ne 0) { $script:output = (@($script:output -split '\r?\n' | Select-String -Pattern '^\[FAIL\]|failed\.|^  - ' | ForEach-Object { $_.Line }) -join "`n") }
    Assert 'the regression tests pass in an installed project' ($script:code -eq 0 -and $script:output -match 'passed in \d+ groups')

    # --- Refusals: 2.x targets, downgrade, non-Git ---
    $v2Lock = Join-Path $work 'v2-lock'
    New-Repo $v2Lock
    Write-Text $v2Lock '.harness-lock' "version 2.21.0`n"
    Save-Commit $v2Lock
    Invoke-Script $template 'install.ps1' @('-Target', $v2Lock)
    Assert 'refuses a target with a 2.x .harness-lock without changing files' ($script:code -eq 1 -and $script:output -match 'Upgrading from 2\.x to 3\.x is not supported' -and @(Invoke-GitQuiet -C $v2Lock status --porcelain).Count -eq 0)

    $v2NoLock = Join-Path $work 'v2-nolock'
    New-Repo $v2NoLock
    Write-Text $v2NoLock 'scripts/validate-handoff.ps1' "# v2`n"
    Save-Commit $v2NoLock
    Invoke-Script $template 'install.ps1' @('-Target', $v2NoLock)
    Assert 'refuses a 2.x target without a lock (scripts/validate-handoff.ps1) without changing files' ($script:code -eq 1 -and $script:output -match 'Upgrading from 2\.x to 3\.x is not supported' -and @(Invoke-GitQuiet -C $v2NoLock status --porcelain).Count -eq 0)

    foreach ($case in @(@('.harness-lock', "version 2.21.0-dev`n"), @('.harness-lock', "version 2`n"), @('.harness-lock', "version v2.21`n"), @('harness.config.json', '{ "mainBranch": "main" }'))) {
        $v2 = Join-Path $work ("v2-" + [guid]::NewGuid().ToString('N'))
        New-Repo $v2
        Write-Text $v2 $case[0] $case[1]
        Save-Commit $v2
        Invoke-Script $template 'install.ps1' @('-Target', $v2)
        Assert "refuses a 2.x target with $($case[0]): $($case[1].Trim())" ($script:code -eq 1 -and $script:output -match 'Upgrading from 2\.x to 3\.x is not supported' -and @(Invoke-GitQuiet -C $v2 status --porcelain).Count -eq 0)
    }

    Write-Text $template '.harness/VERSION' "3.0.9`n"; Save-Commit $template
    Invoke-Script $template 'install.ps1' @('-Target', $app)
    Assert 'refuses to downgrade' ($script:code -eq 1 -and $script:output -match 'newer than this checkout')
    Invoke-Script $template 'install.ps1' @('-Target', $work)
    Assert 'refuses a folder that is not a Git repository' ($script:code -eq 1 -and $script:output -match 'not the root of a Git repository')
}
finally {
    if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
}

Write-Host "`n$($script:passed) passed, $($script:failures) failed."
if ($script:failures -gt 0) { exit 1 }
exit 0
