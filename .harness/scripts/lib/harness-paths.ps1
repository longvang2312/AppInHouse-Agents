<#
.SYNOPSIS
    The paths of the harness, named once (dot-source this file; do not run it directly).
    A file of its own, and loaded by every script and hook that uses it: an update keeps a harness-common.ps1 that the
    project has edited, and the scripts of the new version must still find their paths next to that older library.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>

# The repository this library belongs to. Only this line knows how deep the library lies in it.
$HarnessRoot = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))

# Where the harness and the project files it works with live, relative to the repository root and with '/'.
# Scripts and hooks take these paths from here, also in messages. Not listed: folders whose place an AI tool or GitHub
# decides (.claude/, .cursor/, .github/, AGENTS.md, ...), and the path of this library in the scripts that load it.
$HarnessPaths = @{
    Config          = '.harness/config.json'
    Lock            = '.harness-lock'
    Version         = '.harness/VERSION'
    Guide           = '.harness/guide'
    State           = '.harness/state'
    Progress        = '.harness/state/progress.md'
    Input           = 'docs/inputs'
    Plans           = '.harness/state/plans'
    Features        = '.harness/state/feature_list.json'
    FeaturesExample = '.harness/state/feature_list.example.json'
    Output          = 'docs/outputs'
    Handoffs        = '.harness/state/tasks'
    TaskTemplate    = '.harness/state/tasks/_TEMPLATE-STANDARD.md'
    MiniTemplate    = '.harness/state/tasks/_TEMPLATE-FAST.md'
    Decisions       = 'docs/decisions'
    Runbooks        = 'docs/runbooks'
    ReviewerGuide   = 'docs/roles/CODE_REVIEWER.md'
    AdapterMatrix   = '.harness/guide/IDE-ADAPTER-MATRIX.md'
    Agent           = '.agent'
    LocalConfig     = '.harness/local.config.json'
    LocalMcp        = '.harness/mcp.local.json'
    Roles           = '.harness/roles'
    Rules           = '.agent/rules'
    Lessons         = '.agent/rules/06-lessons-learned.md'
    Workflows       = '.agent/workflows'
    Intake          = '.agent/workflows/00-request-intake.md'
    IntakeReminder  = '.agent/workflows/intake-reminder.txt'
    Knowledge       = '.agent/knowledge'
    Overview        = '.agent/knowledge/01-project-overview.md'
    TechStack       = '.agent/knowledge/02-tech-stack.md'
    Scripts         = '.harness/scripts'
    Hooks           = '.harness/hooks'
}
# The same paths, escaped for use inside a regular expression
$HarnessPathRegex = @{}
$HarnessPaths.GetEnumerator() | ForEach-Object { $HarnessPathRegex[$_.Key] = [regex]::Escape($_.Value) }

# The task templates lie next to the real tasks. They belong to the harness: never read as a task, never a planning file.
# Matches a file name as well as a path with either slash.
$HarnessTemplateRegex = '(^|[\\/])_TEMPLATE-[^\\/]*\.md$'

# Everything in .harness/ is the harness itself, except the state a project writes during normal work. A wide pattern in
# a whitelist ('.harness/**', '.harness/state/**', '.harness/state/tasks/*') also covers the templates, so it counts too.
$HarnessOwnRegex = '^\.harness(/(?!state/(' +
    '(tasks|plans)/([^/*?]+/)*(?![_*?])[^/]+$' +
    '|progress\.md$|feature_list\.json$))|$)'

# Files whose change always needs the Standard Lane and '@sec': data, access, CI, and the harness itself
$HarnessHighRiskRegex = '(migration|schema|auth|security|secret|\.github/workflows' +
    "|$HarnessOwnRegex|^$($HarnessPathRegex.Agent)/" +
    '|^\.claude/|^\.cursor/|^\.github/(skills|instructions|prompts)/|^\.github/copilot-instructions\.md$|^(AGENTS|CLAUDE|GEMINI)\.md$|^\.windsurfrules$' +
    "|^$($HarnessPathRegex.Lock)`$)"
