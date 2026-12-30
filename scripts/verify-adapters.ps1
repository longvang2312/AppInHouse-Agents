<#
.SYNOPSIS
    Smoke-tests IDE adapters after sync: verifies instruction entrypoints reference AGENTS.md,
    validates .claude/settings.json hook targets exist, checks Cursor rules/commands,
    GitHub Copilot instructions/prompts/skills, and Windsurf rules.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\verify-adapters.ps1
    powershell -ExecutionPolicy Bypass -File scripts\verify-adapters.ps1 -CiOnly
#>
[CmdletBinding()]
param(
    [switch]$CiOnly,
    [string[]]$ExtraSkillDirs = @()
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\harness-paths.ps1')
. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')
$repoRoot = $HarnessRoot
$errors = New-Object System.Collections.Generic.List[string]

function Assert-FileContains {
    param([string]$RelPath, [string]$Pattern, [string]$Label)
    $full = Join-Path $repoRoot $RelPath
    if (-not (Test-Path $full)) {
        $errors.Add("[$Label] Missing required file: $RelPath")
        return
    }
    $content = Get-Content -Path $full -Raw -Encoding UTF8
    if ($content -notmatch $Pattern) {
        $errors.Add("[$Label] File '$RelPath' does not reference expected contract pattern '$Pattern'.")
    }
}

Write-Host "=== Verify IDE Adapters (Smoke Test) ===" -ForegroundColor Cyan

# 1. Core Contract
Assert-FileContains -RelPath 'AGENTS.md' -Pattern "$($HarnessPathRegex.Input)/" -Label 'Core'
Assert-FileContains -RelPath $HarnessPaths.AdapterMatrix -Pattern 'IDE Adapter Compatibility Matrix' -Label 'Core'

# 2. Antigravity / Gemini Adapter
Assert-FileContains -RelPath 'GEMINI.md' -Pattern 'AGENTS\.md' -Label 'Gemini'

# 3. Claude Code Adapter (CLAUDE.md + agents + hooks JSON)
Assert-FileContains -RelPath 'CLAUDE.md' -Pattern 'AGENTS\.md' -Label 'Claude'
$claudeSettingsPath = Join-Path $repoRoot '.claude\settings.json'
if (-not (Test-Path $claudeSettingsPath)) {
    $errors.Add("[Claude] Missing .claude/settings.json")
} else {
    try {
        $cfg = Get-Content -Path $claudeSettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $hookCommands = @()
        if ($cfg.hooks.PreToolUse) {
            foreach ($h in $cfg.hooks.PreToolUse) {
                foreach ($sub in $h.hooks) { if ($sub.command) { $hookCommands += $sub.command } }
            }
        }
        if ($cfg.hooks.UserPromptSubmit) {
            foreach ($h in $cfg.hooks.UserPromptSubmit) {
                foreach ($sub in $h.hooks) { if ($sub.command) { $hookCommands += $sub.command } }
            }
        }
        if ($cfg.hooks.Stop) {
            foreach ($h in $cfg.hooks.Stop) {
                foreach ($sub in $h.hooks) { if ($sub.command) { $hookCommands += $sub.command } }
            }
        }
        if ($hookCommands.Count -eq 0) {
            $errors.Add("[Claude] No hook commands found in .claude/settings.json")
        }
        foreach ($cmd in $hookCommands) {
            if ($cmd -match "($($HarnessPathRegex.Scripts.Replace('/', '[\\/]'))[\\/][^\s`"]+\.ps1)") {
                $scriptRel = $Matches[1]
                if (-not (Test-Path (Join-Path $repoRoot $scriptRel))) {
                    $errors.Add("[Claude] Hook script referenced in settings.json not found: $scriptRel")
                }
            }
        }
    } catch {
        $errors.Add("[Claude] Invalid JSON in .claude/settings.json: $_")
    }
}

$claudeAgents = @(Get-ChildItem -Path (Join-Path $repoRoot '.claude\agents') -Filter '*.md' -ErrorAction SilentlyContinue)
if ($claudeAgents.Count -lt 8) {
    $errors.Add("[Claude] Expected at least 8 subagent files in .claude/agents/, found $($claudeAgents.Count).")
}

# 4. Cursor Adapter
$cursorRules = @(Get-ChildItem -Path (Join-Path $repoRoot '.cursor\rules') -Filter '*.mdc' -ErrorAction SilentlyContinue)
$cursorCmds  = @(Get-ChildItem -Path (Join-Path $repoRoot '.cursor\commands') -Filter '*.md' -ErrorAction SilentlyContinue)
if ($cursorRules.Count -lt 1) { $errors.Add("[Cursor] No .mdc rules found in .cursor/rules/.") }
if ($cursorCmds.Count -lt 1)  { $errors.Add("[Cursor] No command files found in .cursor/commands/.") }

# 5. GitHub Copilot Adapter (committed skills + instructions + prompts)
Assert-FileContains -RelPath '.github\copilot-instructions.md' -Pattern 'AGENTS\.md' -Label 'Copilot'
$ghPrompts = @(Get-ChildItem -Path (Join-Path $repoRoot '.github\prompts') -Filter '*.prompt.md' -ErrorAction SilentlyContinue)
if ($ghPrompts.Count -lt 1) { $errors.Add("[Copilot] No prompt files found in .github/prompts/.") }

# 6. Windsurf Adapter
Assert-FileContains -RelPath '.windsurfrules' -Pattern 'AGENTS\.md' -Label 'Windsurf'

# Every adapter should carry the "ask before editing" rule; agents often skip rules that are only linked.
# A warning, not an error: a project may keep its own version of these files
foreach ($rel in @('AGENTS.md', 'CLAUDE.md', 'GEMINI.md', '.windsurfrules', '.github\copilot-instructions.md', '.cursor\rules\00-core-agents.mdc', $HarnessPaths.IntakeReminder)) {
    $full = Join-Path $repoRoot $rel
    if (-not (Test-Path $full) -or (Get-Content -Path $full -Raw -Encoding UTF8) -notmatch '00-request-intake\.md') {
        Write-Host "[WARN] '$rel' does not tell agents to ask before editing. Copy the 'STOP Before You Edit' section from the template." -ForegroundColor Yellow
    }
}

# 7. Reading lists: AGENTS.md lists the files for every role, the 'Read First' section of a SKILL.md what this role reads
# on top of them. Adapters only point there.
# Only the files shipped by the harness are checked; agents, commands and skills the project adds are its own.
$rules = $HarnessPaths.Rules
$sharedReading = @($HarnessPaths.Progress, $HarnessPaths.Overview, $HarnessPaths.TechStack, "$rules/00-cowork-and-handoff-rules.md", "$rules/01-architecture-and-code-rules.md", "$rules/03-qa-and-security-rules.md", $HarnessPaths.Lessons, "$rules/07-agent-state-rules.md")
$roleSkills = @('01-orchestrator-architect', '02-implementation-backend', '03-data-engineer', '04-qa-engineer', '05-security-reviewer', '06-documentation-engineer', '07-frontend-ui-ux', '08-devops-deployment')

# What a role reads on top of that
$roleReading = @{
    '01-orchestrator-architect' = @("$rules/05-documentation-code-truth-rules.md", $HarnessPaths.Intake); '03-data-engineer' = @("$rules/02-database-rules.md")
    '04-qa-engineer' = @($HarnessPaths.ReviewerGuide); '05-security-reviewer' = @($HarnessPaths.ReviewerGuide)
    '06-documentation-engineer' = @("$rules/05-documentation-code-truth-rules.md"); '07-frontend-ui-ux' = @("$rules/04-frontend-ui-ux-rules.md")
}

function Get-MissingLinks {
    param([string]$RelPath, [string]$Text)
    foreach ($m in [regex]::Matches($Text, "(?<![\w/.])($($HarnessPathRegex.Agent)|docs)/[\w./-]+\.md\b")) {
        if (-not (Test-Path (Join-Path $repoRoot $m.Value))) { "[Read First] '$RelPath' names a file that does not exist: $($m.Value)" }
    }
}

function Get-ReadFirst {
    param([string]$Text)
    return [regex]::Match($Text, '(?ms)^## (?:\d+\. )?Read First\b[^\n]*$(.*?)(?=^## |\z)').Groups[1].Value
}

$contractPath = Join-Path $repoRoot 'AGENTS.md'
if (Test-Path $contractPath) { # reported as missing above
    $section = Get-ReadFirst (Get-Content -Path $contractPath -Raw -Encoding UTF8)
    foreach ($file in $sharedReading) {
        if (-not $section.Contains("``$file``")) { $errors.Add("[Read First] 'AGENTS.md' does not list $file in its Read First section.") }
        elseif (-not (Test-Path (Join-Path $repoRoot $file))) { $errors.Add("[Read First] 'AGENTS.md' names a file that does not exist: $file") }
    }
}

foreach ($skill in $roleSkills) {
    $rel = "$($HarnessPaths.Skills)/$skill/SKILL.md"
    if (-not (Test-Path (Join-Path $repoRoot $rel))) { $errors.Add("[Read First] Missing role skill: $rel"); continue }
    $text = Get-Content -Path (Join-Path $repoRoot $rel) -Raw -Encoding UTF8
    $section = Get-ReadFirst $text
    foreach ($file in @('AGENTS.md') + @($roleReading[$skill] | Where-Object { $_ })) {
        if (-not $section.Contains("``$file``")) { $errors.Add("[Read First] '$rel' does not list $file in its Read First section.") }
    }
    foreach ($file in $sharedReading) {
        if ($section.Contains("``$file``")) { $errors.Add("[Read First] '$rel' repeats $file, which AGENTS.md already lists for every role. Remove it from the skill.") }
    }
    foreach ($message in @(Get-MissingLinks $rel $text)) { $errors.Add($message) }
}

$pointers = [ordered]@{
    '.claude/agents/orchestrator-architect.md' = '01-orchestrator-architect'; '.claude/agents/implementation-agent.md' = '02-implementation-backend'
    '.claude/agents/data-agent.md' = '03-data-engineer'; '.claude/agents/qa-agent.md' = '04-qa-engineer'
    '.claude/agents/security-reviewer.md' = '05-security-reviewer'; '.claude/agents/documentation-agent.md' = '06-documentation-engineer'
    '.claude/agents/frontend-ui-ux-agent.md' = '07-frontend-ui-ux'; '.claude/agents/devops-agent.md' = '08-devops-deployment'
}
# Entry files often belong to the project: a warning there. AGENTS.md, which they must name, leads to the same lists.
$entryFiles = @('CLAUDE.md', 'GEMINI.md', '.windsurfrules', '.github/copilot-instructions.md', '.cursor/rules/00-core-agents.mdc')
foreach ($rel in $entryFiles) { $pointers[$rel] = '<role>' }
$commandSkills = [ordered]@{
    'plan-wave' = @('01-orchestrator-architect'); 'implement-task' = @('02-implementation-backend', '03-data-engineer', '07-frontend-ui-ux')
    'review-task' = @('04-qa-engineer', '05-security-reviewer'); 'release-task' = @('06-documentation-engineer', '01-orchestrator-architect', '08-devops-deployment')
}
foreach ($name in $commandSkills.Keys) {
    $pointers[".cursor/commands/$name.md"] = $commandSkills[$name]
    $pointers[".github/prompts/$name.prompt.md"] = $commandSkills[$name]
}
foreach ($rel in $pointers.Keys) {
    if (-not (Test-Path (Join-Path $repoRoot $rel))) { continue } # the project may not use this tool
    $text = Get-Content -Path (Join-Path $repoRoot $rel) -Raw -Encoding UTF8
    $skillPaths = @($pointers[$rel] | ForEach-Object { "$($HarnessPaths.Skills)/$_/SKILL.md" })
    $found = @(foreach ($needed in @('AGENTS.md') + $skillPaths + 'Read First') {
        if (-not $text.Contains($needed)) { "[Read First] '$rel' does not point to '$needed'." }
    })
    if ($text -match "$($HarnessPathRegex.Agent)[\\/](rules|knowledge)\b[\w.\\/-]*") { $found += "[Read First] '$rel' keeps its own reading list ($($Matches[0])). Put it in the Read First section of the role's SKILL.md." }
    foreach ($message in $found + @(Get-MissingLinks $rel $text)) {
        if ($entryFiles -contains $rel) { Write-Host "[WARN] $message" -ForegroundColor Yellow } else { $errors.Add($message) }
    }
}

# 8. Length: every agent loads these files in every session, so details belong in the rules they point to.
# Counted as in Git (LF), without the front matter. Entry files often belong to the project: a warning there.
$limits = [ordered]@{ 'AGENTS.md' = @(80, 8192) }
foreach ($rel in $entryFiles) { $limits[$rel] = @(10, 2048) }
foreach ($rel in $limits.Keys) {
    if (-not (Test-Path (Join-Path $repoRoot $rel))) { continue }
    $text = (Get-Content -Path (Join-Path $repoRoot $rel) -Raw -Encoding UTF8) -replace "`r`n", "`n" -replace '\A---\n[\s\S]*?\n---\n', ''
    $lines = $text.TrimEnd().Split("`n").Count
    $bytes = [System.Text.Encoding]::UTF8.GetByteCount($text)
    if ($lines -le $limits[$rel][0] -and $bytes -le $limits[$rel][1]) { continue }
    $message = "[Length] '$rel' has $lines lines and $bytes bytes (limit: $($limits[$rel][0]) lines, $($limits[$rel][1]) bytes). Every agent loads it in every session. Move details to $($HarnessPaths.Rules)/ and point to them."
    if ($entryFiles -contains $rel) { Write-Host "[WARN] $message" -ForegroundColor Yellow } else { $errors.Add($message) }
}

# 9. Skill Sync Check (CI checks committed 'github' mirror; local checks all 4 mirrors)
$syncScript = Join-Path $PSScriptRoot 'sync-adapters.ps1'
if ($CiOnly) {
    & $syncScript -Check -Targets github
} elseif ($ExtraSkillDirs.Count -gt 0) {
    & $syncScript -Check -ExtraSkillDirs $ExtraSkillDirs
} else {
    & $syncScript -Check
}
if ($LASTEXITCODE -ne 0) {
    $errors.Add("[Skills] sync-adapters.ps1 -Check failed.")
}

if ($errors.Count -gt 0) {
    Write-Host "`nAdapter verification FAILED ($($errors.Count) issue(s)):" -ForegroundColor Red
    foreach ($e in $errors) {
        Write-Host "  - $e" -ForegroundColor Red
    }
    exit 1
}

Write-Host "`nAll IDE adapters PASSED structural & sync verification." -ForegroundColor Green
exit 0
