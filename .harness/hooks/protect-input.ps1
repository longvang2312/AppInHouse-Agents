<#
.SYNOPSIS
    PreToolUse Hook: blocks agent tool calls that write to docs/inputs/ (the user's own folder; agents only read it).
    Parses the JSON hook payload from stdin (Claude Code hook format). Exits with code 2 to block.
    Asks the user when the payload cannot be read, because nothing was checked then.
    First of two layers: users may change docs/inputs/ freely, and Git cannot tell who did. The second one,
    validate-handoff.ps1, wants 'inputs_confirmed' when such a change comes with other work.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>
$ErrorActionPreference = 'SilentlyContinue'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts\lib\harness-paths.ps1')
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts\lib\harness-common.ps1')
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts\lib\input-guard.ps1')

$payload = $null
$unchecked = ''
try { $payload = Read-HookPayload } catch { $unchecked = 'could not read this tool call' }
# Without its paths the guard would recognize nothing and let everything through
if (-not $HarnessPathRegex.Input) { $unchecked = 'could not load .harness/scripts/lib/harness-paths.ps1' }
if (-not (Get-Command Test-CommandWritesInput -ErrorAction SilentlyContinue)) { $unchecked = 'could not load .harness/scripts/lib/input-guard.ps1' }
if ($unchecked) {
    $folder = if ($HarnessPaths.Input) { $HarnessPaths.Input } else { 'docs/inputs' }
    $decision = @{ hookEventName = 'PreToolUse'; permissionDecision = 'ask'; permissionDecisionReason = "[harness] The guard of $folder/ $unchecked, so it was not checked." }
    [Console]::Out.WriteLine((@{ hookSpecificOutput = $decision } | ConvertTo-Json -Compress))
    exit 0
}
if ($null -eq $payload -or $null -eq $payload.tool_input) { exit 0 }

$blocked = $false
if ($payload.tool_name -in @('Edit', 'Write', 'NotebookEdit')) {
    # Inspect only the target path, never the file content
    foreach ($field in @('file_path', 'notebook_path', 'path')) {
        if ($payload.tool_input.$field -and (Test-InputPath ([string]$payload.tool_input.$field))) { $blocked = $true }
    }
} elseif ($payload.tool_name -in @('Bash', 'PowerShell')) {
    $command = [string]$payload.tool_input.command
    $root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $cwd = "$($payload.cwd)".Replace('\', '/').TrimEnd('/')
    # The shell may already be in a parent of the folder, where 'rm -rf inputs' reaches it
    $from = if ($cwd -and $HarnessPaths.Input.Contains('/') -and $cwd -ine $root.Replace('\', '/')) { "cd `"$cwd`"; " } else { '' }
    $blocked = Test-CommandWritesInput ($from + $command)
    $here = -not $cwd -or "$cwd/".StartsWith($root.Replace('\', '/') + '/', [System.StringComparison]::OrdinalIgnoreCase)
    $lost = if ($blocked -or -not $here) { '' } else { Get-CommandDiscards $command }
    if ($lost) {
        $show = @(switch ($lost) { 'tracked' { '-uno' } 'untracked' { '-uall' } default { '-uall'; '--ignored' } })
        if (@(Invoke-GitQuiet -C $root status --porcelain @show '--' $HarnessPaths.Input).Count -gt 0) {
            [Console]::Error.WriteLine("[BLOCKED] $($HarnessPaths.Input)/ holds documents the user has not committed yet, and this command would remove or hide them. Limit it to other paths (e.g. git clean -fd -e $($HarnessPaths.Input)), or ask the user to commit them first.")
            exit 2
        }
    }
}

if ($blocked) {
    [Console]::Error.WriteLine("[BLOCKED] $($HarnessPaths.Input)/ belongs to the user and is READ-ONLY for agents (AGENTS.md). Reading it and copying files out of it is fine; writing, moving or deleting in it is not.")
    exit 2
}
exit 0
