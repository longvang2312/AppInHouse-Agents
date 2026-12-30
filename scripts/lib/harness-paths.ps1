<#
.SYNOPSIS
    The paths of the harness, named once (dot-source this file; do not run it directly).
    A file of its own, and loaded by every script and hook that uses it: an update keeps a harness-common.ps1 that the
    project has edited, and the scripts of the new version must still find their paths next to that older library.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>

# The repository this library belongs to. Only this line knows how deep the library lies in it.
$HarnessRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

# Where the harness and the project files it works with live, relative to the repository root and with '/'.
# Scripts and hooks take these paths from here, also in messages. Not listed: folders whose place an AI tool or GitHub
# decides (.claude/, .cursor/, .github/, AGENTS.md, ...), and the path of this library in the scripts that load it.
$HarnessPaths = @{
    Config          = 'harness.config.json'
    Lock            = '.harness-lock'
    Progress        = 'PROGRESS.md'
    Input           = '01_Input'
    Process         = '02_Process'
    Features        = '02_Process/features.json'
    FeaturesExample = '02_Process/features.example.json'
    Output          = '03_Output'
    Handoffs        = 'docs/handoffs'
    TaskTemplate    = 'docs/handoffs/TASK-TEMPLATE.md'
    MiniTemplate    = 'docs/handoffs/MINI-TASK-TEMPLATE.md'
    Decisions       = 'docs/architecture'
    Runbooks        = 'docs/runbooks'
    ReviewerGuide   = 'docs/roles/CODE_REVIEWER.md'
    AdapterMatrix   = 'docs/compatibility/IDE-ADAPTER-MATRIX.md'
    Agent           = '.agent'
    LocalConfig     = '.agent/local.config.json'
    LocalMcp        = '.agent/mcp.local.json'
    Skills          = '.agent/skills'
    Rules           = '.agent/rules'
    Lessons         = '.agent/rules/06-lessons-learned.md'
    Workflows       = '.agent/workflows'
    Intake          = '.agent/workflows/00-request-intake.md'
    IntakeReminder  = '.agent/workflows/intake-reminder.txt'
    Knowledge       = '.agent/knowledge'
    Overview        = '.agent/knowledge/01-project-overview.md'
    TechStack       = '.agent/knowledge/02-tech-stack.md'
    Scripts         = 'scripts'
}
# The same paths, escaped for use inside a regular expression
$HarnessPathRegex = @{}
$HarnessPaths.GetEnumerator() | ForEach-Object { $HarnessPathRegex[$_.Key] = [regex]::Escape($_.Value) }

# Files whose change always needs the Standard Lane and '@sec': data, access, CI, and the harness itself
$HarnessHighRiskRegex = '(migration|schema|auth|security|secret|\.github/workflows' +
    "|^$($HarnessPathRegex.Scripts)/|^$($HarnessPathRegex.Agent)/" +
    '|^\.claude/|^\.cursor/|^\.github/(skills|instructions|prompts)/|^\.github/copilot-instructions\.md$|^(AGENTS|CLAUDE|GEMINI)\.md$|^\.windsurfrules$' +
    "|^$($HarnessPathRegex.Config)`$|^$($HarnessPathRegex.Lock)`$|^$($HarnessPathRegex.Handoffs)/.*TEMPLATE\.md`$)"
