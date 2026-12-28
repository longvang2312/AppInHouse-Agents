<#
.SYNOPSIS
    PreToolUse Hook: makes Claude Code show a confirmation for push and merge commands, following "releaseMode"
    in harness.config.json.
    - ask  : every push and merge.
    - auto : only force pushes, remote deletions, admin merges, and pushing or merging straight into the main branch.
    Changing releaseMode itself always needs a confirmation. Best effort: it reads the command text and cannot see
    inside scripts. Any internal error asks.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

function Request-Confirmation {
    param([string]$Reason)
    $decision = @{ hookEventName = 'PreToolUse'; permissionDecision = 'ask'; permissionDecisionReason = "[harness] $Reason" }
    [Console]::Out.WriteLine((@{ hookSpecificOutput = $decision } | ConvertTo-Json -Compress))
    exit 0
}

try {
    $payload = [Console]::In.ReadToEnd() | ConvertFrom-Json
    if ($null -eq $payload -or $null -eq $payload.tool_input) { exit 0 }

    if ($payload.tool_name -in @('Edit', 'Write', 'MultiEdit')) {
        if ([string]$payload.tool_input.file_path -match '(^|[\\/])harness\.config\.json$' -and ($payload.tool_input | ConvertTo-Json -Depth 5) -match 'releaseMode') {
            Request-Confirmation 'This edit touches releaseMode, which decides whether agents may push and merge without asking.'
        }
        exit 0
    }

    $command = [string]$payload.tool_input.command
    if ($command -notmatch 'git|gh|/merge|releaseMode') { exit 0 }
    # Commit messages and PR texts may mention these commands
    $command = $command -replace '(?s)(?<=\s)(-[a-zA-Z]*m|--message|--title|--body)(\s+|=)@?("(\\.|[^"\\])*"|''[^'']*'')', ''

    . (Join-Path $repoRoot 'scripts/lib/harness-common.ps1')
    $config = Get-HarnessConfig -Root $repoRoot
    $ask = $config.releaseMode -ne 'auto'

    if ($command -match 'releaseMode' -and $command -match 'harness\.config\.json' -and $command -match '>|sed\s+-\S*i|Set-Content|Out-File|WriteAll|\btee\b') {
        Request-Confirmation 'This command seems to change releaseMode, which decides whether agents may push and merge without asking.'
    }
    if ($command -match '\bgh(\.exe)?\s+pr\s+merge\b([^;&|\r\n]*)') {
        if ($ask) { Request-Confirmation "releaseMode is 'ask': merging needs the user's confirmation." }
        if ($Matches[2] -match '--admin\b') { Request-Confirmation 'An admin merge skips the checks on the pull request.' }
    }
    if ($ask -and $command -match '/pulls/[^/\s"'']+/merge\b') { Request-Confirmation "releaseMode is 'ask': merging needs the user's confirmation." }

    $gitRegex = '\bgit(\.exe)?["'']?(?:\s+-[Cc]\s+(?:"[^"]*"|''[^'']*''|\S+)|\s+--?[\w-]+(?:=\S+)?)*\s+(?<verb>push|merge)(?![\w-])(?<args>[^;&|\r\n]*)'
    foreach ($match in [regex]::Matches($command, $gitRegex)) {
        $verb = $match.Groups['verb'].Value
        $arguments = $match.Groups['args'].Value
        if ($verb -eq 'merge' -and $arguments -match '\s--(abort|continue|quit)\b') { continue }
        if ($ask) { Request-Confirmation "releaseMode is 'ask': git $verb needs the user's confirmation." }

        # Branch the command runs on: an earlier switch in the same command wins over the current branch
        $folder = if ($payload.cwd -and (Test-Path ([string]$payload.cwd))) { [string]$payload.cwd } else { $repoRoot }
        $branch = "$(Invoke-GitQuiet -C $folder symbolic-ref --short HEAD)".Trim()
        $switches = [regex]::Matches($command.Substring(0, $match.Index), '\bgit\b[^;&|\r\n]*?\s(?:switch|checkout)\s+(?:-\S+\s+)*["'']?([^\s;&|"'']+)')
        if ($switches.Count -gt 0) { $branch = $switches[$switches.Count - 1].Groups[1].Value }

        if ($verb -eq 'merge') {
            if ($branch -eq $config.mainBranch) { Request-Confirmation "This merges straight into '$branch' without a pull request." }
            continue
        }
        $tokens = @($arguments -split '\s+' | ForEach-Object { $_.Trim('"', "'") } | Where-Object { $_ })
        foreach ($token in $tokens) {
            if ($token -cmatch '^(--force.*|--delete|--mirror|--all|--prune|-[a-zA-Z]*[fd][a-zA-Z]*|\+.+|:.+)$') { Request-Confirmation "git push $token can overwrite or delete branches on the remote." }
        }
        $refs = @($tokens | Where-Object { $_ -notmatch '^-' -and $_ -notmatch '^\d?>' } | Select-Object -Skip 1)
        if ($refs.Count -eq 0) { $refs = @('HEAD') }
        foreach ($ref in $refs) {
            $destination = ($ref -split ':')[-1] -replace '^refs/heads/', ''
            if ($destination -in @('HEAD', '@')) { $destination = $branch }
            if ($destination -eq $config.mainBranch) { Request-Confirmation "This pushes straight to '$destination' without a pull request." }
        }
    }
} catch {
    Request-Confirmation "The release guard could not check this command: $($_.Exception.Message)"
}
exit 0
