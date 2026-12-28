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
$repoRoot = Split-Path -Parent $PSScriptRoot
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
Assert-FileContains -RelPath 'AGENTS.md' -Pattern '01_Input/' -Label 'Core'
Assert-FileContains -RelPath 'docs\compatibility\IDE-ADAPTER-MATRIX.md' -Pattern 'IDE Adapter Compatibility Matrix' -Label 'Core'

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
            if ($cmd -match '(scripts[\\/][^\s"]+\.ps1)') {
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
foreach ($rel in @('AGENTS.md', 'CLAUDE.md', 'GEMINI.md', '.windsurfrules', '.github\copilot-instructions.md', '.cursor\rules\00-core-agents.mdc', '.agent\workflows\intake-reminder.txt')) {
    $full = Join-Path $repoRoot $rel
    if (-not (Test-Path $full) -or (Get-Content -Path $full -Raw -Encoding UTF8) -notmatch '00-request-intake\.md') {
        Write-Host "[WARN] '$rel' does not tell agents to ask before editing. Copy the 'STOP Before You Edit' section from the template." -ForegroundColor Yellow
    }
}

# 7. Skill Sync Check (CI checks committed 'github' mirror; local checks all 4 mirrors)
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
