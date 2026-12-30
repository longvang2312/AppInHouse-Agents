<#
.SYNOPSIS
    UserPromptSubmit Hook: reminds the agent to ask before editing, and records the state of the working
    folder so that stop-check.ps1 knows what changed during this turn. Never blocks a message.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>
$ErrorActionPreference = 'SilentlyContinue'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false

$payload = $null
try {
    . (Join-Path $repoRoot '.harness/scripts/lib/harness-paths.ps1')
    . (Join-Path $repoRoot '.harness/scripts/lib/harness-common.ps1')
    $payload = Read-HookPayload
} catch { }
# Not from $HarnessPaths: the reminder must also appear when the library cannot be loaded
[Console]::Out.WriteLine([System.IO.File]::ReadAllText((Join-Path $repoRoot '.harness/workflows/intake-reminder.txt')))

try {
    $releaseMode = 'ask'
    try { $releaseMode = (Get-HarnessConfig -Root $repoRoot).releaseMode } catch { }
    [Console]::Out.WriteLine("Push and merge in this project: releaseMode is '$releaseMode' (see 'Release Mode' in the same file).")
    # The installer never gets copied into projects, so this is the template repository itself
    if ((Test-Path (Join-Path $repoRoot "$($HarnessPaths.Scripts)/install.ps1")) -and (Test-TemplateMode -Root $repoRoot)) {
        [Console]::Out.WriteLine("This is the harness TEMPLATE repository: create no handoff, plan, ADR or report files here. Still summarize, wait for the yes, use a branch, test, and get an independent review; report the results in the chat (see 'The Template Repository Itself' in the same file).")
    }
    . (Join-Path $repoRoot '.harness/scripts/lib/turn-state.ps1')
    $statePath = Get-TurnStatePath -Root $repoRoot -SessionId ([string]$payload.session_id)
    $tree = Get-WorkTreeId -Root $repoRoot
    if ($statePath -and $tree) {
        $dir = Split-Path -Parent $statePath
        $null = New-Item -ItemType Directory -Force -Path $dir
        Get-ChildItem -Path $dir -Filter '*.json' | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-7) } | Remove-Item -Force
        $started = [int64]([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalSeconds
        [System.IO.File]::WriteAllText($statePath, (@{ tree = $tree; started = $started; blocks = 0; nudged = $false } | ConvertTo-Json))
    } elseif ($statePath) {
        Remove-Item -Path $statePath -Force
    }
} catch { }
exit 0
