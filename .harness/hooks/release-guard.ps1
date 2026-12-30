<#
.SYNOPSIS
    PreToolUse Hook: makes Claude Code show a confirmation for push and merge commands, following "releaseMode"
    in .harness/config.json.
    - ask  : every push and merge.
    - auto : everything except a plain push of a task branch and a normal pull request merge. A push it cannot read
             for certain (variables, wildcards, unknown options or folders) also asks.
    Installing a tool or adding a dependency always needs a confirmation (.harness/rules/core.md);
    restoring what the project already declares does not.
    Changing releaseMode itself, or the Claude Code settings that start these hooks, needs a confirmation as well.
    Best effort, by design: it recognizes the command forms
    listed in .harness/scripts/tests/cases/release-guard.ps1 and cannot see inside scripts or Git aliases. Any internal error asks.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

function Request-Confirmation {
    param([string]$Reason)
    $decision = @{ hookEventName = 'PreToolUse'; permissionDecision = 'ask'; permissionDecisionReason = "[harness] $Reason" }
    $json = @{ hookSpecificOutput = $decision } | ConvertTo-Json -Compress
    # Plain ASCII: a Windows code page turns some Unicode quotes into '"', which would break the JSON and lose the question
    [Console]::Out.WriteLine([regex]::Replace($json, '[^\x00-\x7F]', { param($m) '\u{0:x4}' -f [int][char]$m.Value }))
    exit 0
}

# Folder after 'cd $Path' or for 'git -C $Path'; '' when it cannot be known
function Resolve-Folder {
    param([string]$Base, [string]$Path)
    $Path = $Path.Trim('"', "'")
    if (-not $Base -or -not $Path -or $Path -match '[$`*?~%]' -or $Path -eq '-') { return '' }
    if ($env:OS -eq 'Windows_NT') { $Path = $Path -replace '^/([a-zA-Z])(?=/|$)', '$1:/' }
    if (-not [System.IO.Path]::IsPathRooted($Path)) { $Path = Join-Path $Base $Path }
    if (Test-Path -LiteralPath $Path -PathType Container) { return (Resolve-Path -LiteralPath $Path).ProviderPath }
    return ''
}

# 'a/./b' and 'a/x/../b' are 'a/b'
function Convert-DotPath {
    param([string]$Text)
    $Text = $Text -replace '(?<=[\\/])(?:\.[\\/]+)+', ''
    for ($i = 0; $i -lt 20 -and $Text -match '[\\/]\.\.[\\/]'; $i++) {
        $shorter = $Text -replace '(?<![^\s\\/"''=>])(?!\.\.[\\/])[^\s\\/"''=>]+[\\/]+\.\.[\\/]+', ''
        if ($shorter -eq $Text) { break }
        $Text = $shorter
    }
    return $Text
}

# True when a command replaces, moves or deletes the folder .harness as a whole, or files in it by a wildcard
function Test-WritesHarnessFolder {
    param([string]$Command)
    if ($Command -notmatch '\.harness') { return $false }
    # The folder of another project below /tmp is none of our business
    $here = $repoRoot.Replace('\', '/')
    if ($Command -match '^\s*(?:cd|pushd)\s+["'']?(?<at>/tmp/[^\s"'';&|]+)["'']?\s*(?:&&|;)(?<rest>[\s\S]*)$' -and -not "$here/".StartsWith($Matches['at'].TrimEnd('/') + '/') -and
        $Matches['rest'] -notmatch '\b(?:cd|pushd|popd)\b|\.\.[\\/]' -and $Matches['rest'] -notmatch '[\s"''](?!/tmp/)(?:/|[A-Za-z]:[\\/])\S*\.harness') { return $false }
    if (-not $here.StartsWith('/tmp/')) { $Command = [regex]::Replace($Command, '(?<=\b(?:rm|rmdir|mkdir|ls)\s(?:[^;&|\r\n]*\s)?["'']?)/tmp/[^\s"'';&|]*\.harness(?=[\\/\s"'';&|)]|$)', '/tmp/other') }
    $folder = '(?:(?<=[\s"''\\/=])|^)\.harness(?:[\\/]+[^\s\\/"'']*[*?][^\s\\/"'']*|[\\/]*)["'']?(?=[\s)]|$)'
    $change = 'rm|rmdir|rd|del|erase|ri|mv|move|mi|ren|rni|Remove-Item|Move-Item|Rename-Item|tee|truncate|Set-Content|Add-Content|Clear-Content|Out-File'
    $copy = 'cp|copy|cpi|Copy-Item|ln|install|rsync|robocopy|xcopy'
    if ($Command -match "(?:rmtree|copytree|rmSync|cpSync|renameSync|shutil\.move|os\.(?:rename|replace)|Directory\]::(?:Delete|Move))\w*\([^)]*[`"'][^`"']*(?<![\w-])\.harness[\\/]?[`"']") { return $true }
    $text = [regex]::Replace($Command, '"[^"]*"|''[^'']*''', { param($m) $m.Value -replace '[;&|{}\r\n]', '_' })
    # Files listed from the folder and changed behind the pipe
    if ($text -match "$folder[^;&\r\n]*\|\s*xargs\s(?:[^;&|\r\n]*[\s/])?(?:rm|mv|truncate|(?:sed|perl)\s(?:[^;&|\r\n]*\s)?-\w*i)") { return $true }
    $inside = $false # behind 'cd .harness'
    foreach ($segment in ($text -split '\r?\n|[;&|{}]')) {
        if ($segment -match '^\s*\(?\s*(?:cd|pushd|sl|chdir|Set-Location|Push-Location)\s') { $inside = $segment -match "$folder[\s)]*$"; continue }
        if ($inside -and ($segment -match "^\s*(?:sudo\s+)?(?:$change)\s(?:.*\s)?(?:\./)?(?:\*|\.)[\s)]*$" -or $segment -match "^\s*(?:sudo\s+)?(?:$copy)\s.*\s\./?[\s)]*$" -or
                $segment -match '^\s*git\s.*\b(?:checkout|restore)\s.*\s\.[\s)]*$' -or $segment -match '^\s*(?:tar\s+(?:-\w*|--)?\w*x|unzip\s)')) { return $true }
        if ($segment -notmatch '\.harness') { continue }
        $words = $segment -replace '^\s*(?:(?:sudo|command|env|exec|time|then|do|else)\s+|\w+=\S*\s+)*', ''
        if ($words -match "^\(?\s*(?:$change)\s.{0,500}?$folder" -or
            $words -match "^\(?\s*(?:sed|perl)\s(?:.{0,500}?\s)?(?:-\w*i|--in-place).{0,500}?$folder" -or
            $words -match "^\(?\s*git\s.{0,500}?\b(?:checkout|restore|rm|mv)\s.{0,500}?$folder" -or
            $words -match "^\(?\s*(?:$copy)\s.{0,500}?\S\s+[`"']?[^\s`"']*$folder(?:\s+(?:-[\w-]+|/\w+))*[\s)]*$" -or
            $words -match "^\(?\s*(?:$copy)\s.{0,500}?-(?:Destination|t)\s+[`"']?[^\s`"']{0,300}?$folder" -or
            $words -match "^\(?\s*(?:$copy)\s.{0,500}?$folder\s+\.[\\/]?[\s)]*$" -or
            $words -match "^\(?\s*(?:tar\s.{0,500}?(?:-C|--directory)[\s=]*|unzip\s.{0,500}?-d\s*|7z\s.{0,500}?-o|Expand-Archive\s.{0,500}?-DestinationPath\s+)[`"']?[^\s`"']{0,300}?$folder" -and $words -notmatch '^\(?\s*tar\s+-?-?(?:\w*c|create)' -or
            $words -match "^\(?\s*find\s.{0,500}?$folder.*\s-(?:delete\b|(?:exec|execdir|ok)\s+(?:\S*/)?(?:rm|mv|sed|perl|truncate)\b)" -or
            $segment -match ">\s*[`"']?[^\s]{0,300}$folder") { return $true }
    }
    return $false
}

# True when a command writes to or deletes .claude/settings.json, settings.local.json or the folder .claude
function Test-WritesClaudeSettings {
    param([string]$Command)
    if ($Command -notmatch '\.claude') { return $false }
    # Bounded lengths: a very long line must not make the hook slow
    $start = '(?:"[^"]{0,300}|''[^'']{0,300}|[^\s;&|<>"'']{0,300})'
    $any = '.{0,500}?'
    $file = '\.claude[\\/]+(?:\.[\\/]+)*settings(?:\.local)?\.json'
    if ($Command -match '\b(?:cd|pushd|sl|Set-Location|Push-Location)\s+["'']?[^;&|"'']{0,300}\.claude[\\/]*["'']?\s*(?:[;&|)\r\n]|$)') { $file = '\bsettings(?:\.local)?\.json' }
    $remove = 'rm|rmdir|rd|del|erase|ri|mv|move|mi|ren|rni|Remove-Item|Move-Item|Rename-Item'
    $write = 'tee|Tee-Object|truncate|touch|sc|ac|clc|ni|Set-Content|Add-Content|Out-File|Clear-Content|New-Item|perl|python\d?|py|node'
    # Separators inside quotes do not end a command
    $text = [regex]::Replace($Command, '"[^"]*"|''[^'']*''', { param($m) $m.Value -replace '[;&|{}\r\n]', '_' })
    $segments = @($text -split '\r?\n|[;&|{}]')
    if ($text -match '<<') { $segments += $text -replace '[\r\n]', ' ' } # the program is in the lines below
    foreach ($segment in $segments) {
        if ($segment -notmatch '\.claude|settings') { continue }
        if ($segment -match ">\s*$start$file" -or
            $segment -match "(?<![\w./-])(?:$remove|$write)\s$any$file" -or
            $segment -match "(?:\bsed\s(?:$any\s)?(?:-\w*i|--in-place)|WriteAll|\bgit\s$any\b(?:checkout|restore)\b)$any$file" -or
            $segment -match "(?<![\w./-])(?:$remove)\s$any\.claude[\\/]*\*?[`"']?(?=[\s)]|$)" -or
            $segment -match "(?<![\w./-])(?:cp|copy|cpi|Copy-Item|ln|install|rsync)\s$any(?:$file|\s$start\.claude[\\/]*)[`"']?[\s)]*$" -or
            $segment -match "-Destination\s+$start(?:$file|\.claude[\\/]*)[`"']?(?=[\s)]|$)") { return $true }
    }
    return $false
}

# The part of a command that installs a tool or adds a dependency; '' when there is none
function Get-InstallCommand {
    param([string]$Command)
    $web = 'curl|wget|irm|iwr|Invoke-RestMethod|Invoke-WebRequest'
    if ($Command -match '\b(ba|z|da)?sh\s+(-c\s+["'']?\$|<)\(\s*(curl|wget)\b') { return $Matches[0] }
    # A document written with cat is text
    $Command = $Command -replace '(?m)^([^\r\n]*\bcat\b[^\r\n]{0,300}?)<<-?\s*["'']?(\w+)["'']?([^\r\n]*)\r?\n(?s:.*?)\n\s*\2\b', '$1 $3'

    # Quoted text is an argument, not a command
    $text = [regex]::Replace((Expand-ShellCommand $Command), '"[^"]*"|''[^'']*''', { param($m) $m.Value -replace '[\s;&|(){}<>]', '_' })
    $text = $text -replace '(?m)(^|\s)#\s[^\r\n]*', ' ' -replace '\d?>>?\s*[^\s;&|()]+', ' '
    if ($text -match "\b($web)\s[^;\r\n]{0,500}?\|\s*(sudo\s+)?(\S{0,100}/)?((ba|z|da)?sh|iex|Invoke-Expression)\b" -or
        $text -match "\b(iex|Invoke-Expression)\s[^;|\r\n]{0,200}?(\b($web)\b|DownloadString)") { return $Matches[0] }
    $prefix = '^\s*(?:(?:sudo(?:\s+-\S+)*|command|env|exec|time|then|do|else|xargs|cmd\s+/c|timeout\s+\S+)\s+|\w+=\S*\s+)*(?:\S*[\\/])?'
    # Options before the subcommand, e.g. 'pnpm --filter web add', 'yarn workspace web add'
    $before = '(?:(?:--filter|--prefix|--dir|--cwd|--workspace|-C|-F|-w|workspace)\s+\S+\s+|-\S+\s+)*'
    # These always fetch something new
    $always = @(
        '(?:pipx|uv\s+tool|snap|flatpak|conda|mamba|brew|choco|scoop|winget|apt|apt-get|dnf|yum|zypper|gem|cargo)\s+(?:-\S+\s+)*(?:install|upgrade)\s'
        '(?:npx\s+)?playwright\s+install\b', '(?:uv|poetry|cargo|apk)\s+(?:-\S+\s+)*add\s', "(?:pnpm|yarn|bun)\s+$before(?:global\s+)?add\s", '(?:npm|pnpm|yarn|bun)\s+create\s', 'npm\s+init\s+[^-\s]', '(?:docker|podman)\s+(?:image\s+)?pull\s', '(?:pnpm|yarn)\s+dlx\s', '(?:uvx|bunx|pipx\s+run)\s', 'npx\s+(?:-\S+\s+)*(?:-y|--yes|-p|--package)\b'
        'composer\s+(?:global\s+)?require\s', 'pacman\s+-S', 'code\s+--install-extension\s', 'msiexec\b', 'claude\s+(?:mcp\s+add|plugin\s+install)\b'
        'dotnet\s+(?:add\s+(?:\S+\s+)?package|package\s+add|(?:tool|workload|new)\s+install)\s'
        '(?:Install-(?:Module|Package|PackageProvider|Script|PSResource|WindowsFeature)|Add-WindowsCapability|Enable-WindowsOptionalFeature)\b'
    ) -join '|'
    # These restore the declared dependencies unless a package is named
    $named = "(?:npm|pnpm|bun)\s+$before(?:install|add|i)|(?:(?:py|python[\d.]*)\s+(?:-\S+\s+)*?-m\s+|uv\s+)?pip[\d.]*\s+(?:-\S+\s+)*install|go\s+(?:get|install)"
    $valueFlags = '^(-r|-c|-e|-i|-t|-w|-C|--requirement|--constraint|--editable|--index-url|--extra-index-url|--target|--prefix|--registry|--workspace|--filter|--cache|--dir|--loglevel|--omit|--include|--timeout|--retries|--proxy|--python|--platform|--log)$'
    foreach ($segment in ($text -split '\r?\n|;|&|\||[(){}]')) {
        $part = $segment -replace '\.(exe|cmd|ps1)(?=\s)', ''
        if ($part -match "$prefix(?:$always)") { return $segment.Trim() }
        if ($part -notmatch "$prefix(?:$named)(?<rest>(\s.*)?)$") { continue }
        $skip = $false
        foreach ($token in @($Matches['rest'] -split '\s+' | ForEach-Object { $_.Trim('"', "'") } | Where-Object { $_ })) {
            if ($skip) { $skip = $false; continue }
            if ($token -cmatch $valueFlags) { $skip = $true; continue }
            if ($token -notmatch '^(-|\.|/|[A-Za-z]:[\\/])') { return $segment.Trim() } # not an option or a local path
        }
    }
    return ''
}

try {
    . (Join-Path $repoRoot '.harness/scripts/lib/harness-paths.ps1')
    . (Join-Path $repoRoot '.harness/scripts/lib/harness-common.ps1')
    . (Join-Path $repoRoot '.harness/scripts/lib/input-guard.ps1') # Expand-ShellCommand, Remove-PathQuotes
    $payload = Read-HookPayload
    if ($null -eq $payload -or $null -eq $payload.tool_input) { exit 0 }

    if ($payload.tool_name -in @('Edit', 'Write', 'MultiEdit')) {
        $file = [string]$payload.tool_input.file_path
        $path = Convert-DotPath $file
        if ($path -match '(^|[\\/])\.claude[\\/]+(\.[\\/]+)*settings(\.local)?\.json$') {
            Request-Confirmation 'This edit changes the Claude Code settings, which can switch off the harness hooks.'
        }
        if ($path -match "(^|[\\/])$($HarnessPathRegex.Config.Replace('/', '[\\/]+'))$") {
            $text = $payload.tool_input | ConvertTo-Json -Depth 5
            # Write replaces the whole file, so it can also drop the setting
            if ($payload.tool_name -eq 'Write' -and (Test-Path -LiteralPath $file)) { $text += [System.IO.File]::ReadAllText($file) }
            if ($text -match 'releaseMode|\b(ask|auto)\b') {
                Request-Confirmation 'This edit touches releaseMode, which decides whether agents may push and merge without asking.'
            }
        }
        exit 0
    }

    $command = [string]$payload.tool_input.command
    $command = $command -replace '[\\`]\r?\n', ' ' # continued lines
    # Commit messages and PR texts may mention these commands
    $quoted = '(\s+|=)@?("(\\.|[^"\\])*"|''[^'']*'')'
    $command = $command -replace ('(?s)(?<=\s)(-[a-zA-Z]*m|--message|--title|--body)' + $quoted), ''
    $command = $command -replace ('(?s)(?<=\bgh\s+(pr|issue|release)\s[^;&|\r\n]*\s)-[bt]' + $quoted), ''
    $command = $command -replace '\d?>\s*(/dev/null|\$null\b|&\d)', ' '

    $install = Get-InstallCommand $command
    if ($install) { Request-Confirmation "This installs a tool or adds a dependency, which needs the user's consent: $install" }
    $command = Convert-DotPath (Remove-PathQuotes (Join-CodePaths $command))
    # Inside .harness/ the config and the installer go by short names: 'cd .harness && sed -i ... config.json',
    # 'cp /tmp/config.json .harness/', or a shell that already is in that folder
    $inHarness = "$($payload.cwd)" -match '[\\/]\.harness([\\/]|$)' -or $command -match '\.harness([\\/]+scripts)?[\\/]*["'']?(?=[\s;&|)]|$)' -or
        $command -match '\b(?:cd|pushd|chdir|sl|Set-Location|Push-Location)\s[^;&|\r\n]{0,300}\.harness[\\/]'
    if (-not $inHarness -and $command -notmatch 'git|gh|/merge|harness|\.claude') { exit 0 }

    $writes = '>|\bsed\s+(-\S+\s+)*(-\S*i|--in-place)|\b(perl|python\d?|py|node|jq|tee|cp|mv|rm|sc|Copy-Item|Move-Item|Remove-Item|Set-Content|Add-Content|Out-File)\b|WriteAll|\bgit\b.*\b(checkout|restore)\b|\bcurl\s(.*\s)?(-\w*o|--output)\b|\bdd\s.*\bof=|\binstall\s+-m|\bpatch\s|\byq\s.*-i|\b(ln|rsync|truncate)\s'
    $config = $HarnessPathRegex.Config.Replace('/', '[\\/]+(?:\.[\\/]+)*')
    $installer = '\.harness[\\/]+scripts[\\/]+install\.ps1\b'
    if ($inHarness) { $config += '|(?<![\w-])config\.json\b'; $installer += '|(?<![\w-])install\.ps1\b' }
    if (($command -match $config -and $command -match $writes) -or $command -match "(?:$installer)[^;|\r\n]*\s-M" -or (Test-WritesHarnessFolder (Expand-ShellCommand $command))) {
        Request-Confirmation "This command seems to write to $($HarnessPaths.Config), where releaseMode decides whether agents may push and merge without asking."
    }

    if (Test-WritesClaudeSettings $command) {
        Request-Confirmation 'This command seems to write to the Claude Code settings, which can switch off the harness hooks.'
    }

    $command = $command -replace '\d?>>?\s*("[^"]*"|''[^'']*''|[^\s;&|()$"'']+)', ' ' # other redirections
    $options = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase'
    $word = '(?:"[^"]*"|''[^'']*''|[^\s;&|"''])+'
    $flag = '--?[\w-]+(?:=(?:' + $word + ')?)?'
    $ghMerge = [regex]::Match($command, "\bgh(?:\.exe)?(?:\s+$flag(?:\s+(?!pr\s)$word)?)*\s+pr(?:\s+$flag(?:\s+(?!merge\b)$word)?)*\s+merge\b(?<args>[^;&|\r\n]*)", $options)
    $apiPullMerge = $command -match '/pulls/[^/\s"'']+/merge\b|\bmergePullRequest\b|\benablePullRequestAutoMerge\b'
    $apiRefWrite = $command -match '/merges\b|\bmergeBranch\b|\bcreateCommitOnBranch\b|\b(create|update|delete)Refs?\b' -or
        ($command -match '/git/refs\b' -and $command -match '\s(-X|--method|--request|-[fFd]|--field|--raw-field|--data\S*|--input|-Method|-Body)\b')
    # Direct calls to the GitHub API and gh, one command at a time. Values that contain separators must not cut a
    # command in two: ${VAR}, {owner}, @{...}, quoted text, and $(...), whose content is checked on its own.
    $apiFileWrite = $false
    $startsRun = $false
    # Comments may contain apostrophes; a # inside quotes is text
    $text = [regex]::Replace(($command -replace '(?m)^\s*#[^\r\n]*', ''), '"[^"]*"|''[^'']*''|\s#\s[^\r\n]*', { param($m) if ($m.Value -match '^["'']') { $m.Value } else { '' } })
    $text = (Expand-ShellCommand $text) -replace '\$?\{\w+\}', 'X' -replace '@\{[^{}]*\}', 'X'
    for ($depth = 0; $depth -lt 5 -and $text -match '\$\([^()]*\)'; $depth++) {
        $inner = @([regex]::Matches($text, '\$\(([^()]*)\)') | ForEach-Object { $_.Groups[1].Value })
        $text = (@($text -replace '\$\([^()]*\)', 'X') + $inner) -join "`n"
    }
    # Quoted text with spaces is a message or a search term, not a command
    $text = [regex]::Replace($text, '"[^"]*"|''[^'']*''', { param($m) $m.Value -replace '[;&|(){}\r\n]', '_' -replace '\b(gh|curl|wget|irm|iwr|Invoke-RestMethod|Invoke-WebRequest)\s', '$1_' })
    $tools = '(?<![\w.-])(?<tool>gh|curl|wget|irm|iwr|Invoke-RestMethod|Invoke-WebRequest)(?:\.exe)?["'']?\s'
    foreach ($segment in ($text -split '\r?\n|;|&&|\|\||\||\s&(?=\s|$)|[(){}]')) {
        $call = [regex]::Match($segment, $tools, $options)
        if (-not $call.Success) { continue }
        $tool = $call.Groups['tool'].Value
        $rest = ' ' + $segment.Substring($call.Index + $call.Length)
        if ($tool -ne 'gh' -and $rest -match '//(localhost|127\.0\.0\.1)\b' -and $rest -notmatch 'github') { continue }
        $sends = if ($tool -eq 'gh') { '\s(-X|--method\b|-[fF]|--field\b|--raw-field\b|--input\b)' }
            elseif ($tool -eq 'curl') { '\s(-\w*[XdFT]|--(request|data|json|form|upload-file)[\w-]*)' }
            elseif ($tool -eq 'wget') { '\s--(method|post|body)[\w-]*' }
            else { '\s-([Mm]ethod|[Bb]ody|[Ii]n[Ff]ile)\b' }
        $reads = $rest -match '\s(-\w*X|--method|--request|-Method)[\s=]*["'']?GET\b'
        if ($rest -match '/contents/|/dispatches\b|/git/refs\b|/releases\b|/rerun' -and $rest -cmatch $sends -and -not $reads) { $apiFileWrite = $true }
        if ($tool -eq 'gh') {
            $words = @(($rest -replace '\s(-R|--repo|--hostname)[\s=]+\S+', ' ') -split '\s+' | ForEach-Object { $_.Trim('"', "'") } | Where-Object { $_ -and $_ -notmatch '^-' })
            if ($words.Count -gt 1 -and "$($words[0]) $($words[1])" -match '^(workflow (run|enable|disable)|run rerun|release (create|new|delete|delete-asset|edit|upload))$') { $startsRun = $true }
        }
    }
    $gitEvents = [regex]::Matches($command, @"
(?x) (?<paren>\(\s*)? (?<![\w./-]) (?:cd|pushd|Set-Location|sl)\s+(?:(?:-Path|-LiteralPath|/d|--)\s+)? (?<cd>$word)
| (?<popd>\b(?:popd|Pop-Location)\b)
| \bgit(?:\.exe)?["']? (?<global>(?:\s+-[Cc]\s+$word | \s+$flag)*) \s+["']?(?<verb>push|merge|switch|checkout)["']?(?![\w-]) (?<args>[^;&|\r\n)]*)
"@, $options)
    $releases = @($gitEvents | Where-Object { $_.Groups['verb'].Value -in @('push', 'merge') })
    if (-not $ghMerge.Success -and -not $apiPullMerge -and -not $apiRefWrite -and -not $apiFileWrite -and -not $startsRun -and $releases.Count -eq 0) { exit 0 }
    if ($apiFileWrite) { Request-Confirmation 'This call changes files or starts a workflow on the remote directly.' }
    if ($startsRun) { Request-Confirmation 'This starts a workflow or changes a release on the remote, which may deploy.' }

    $config = Get-HarnessConfig -Root $repoRoot
    $ask = $config.releaseMode -ne 'auto'
    $main = $config.mainBranch

    if ($apiRefWrite) { Request-Confirmation 'This call changes branches on the remote directly.' }
    if ($ask -and ($ghMerge.Success -or $apiPullMerge)) { Request-Confirmation "releaseMode is 'ask': merging needs the user's confirmation." }
    if ($ghMerge.Success) {
        if ($ghMerge.Value -match '\s--admin\b') { Request-Confirmation 'An admin merge skips the checks on the pull request.' }
        if ($ghMerge.Value -cmatch '\s(--delete-branch\b|-[a-zA-Z]*d[a-zA-Z]*(\s|$))') { Request-Confirmation 'This merge also deletes the branch on the remote.' }
    }

    # Follow the command from left to right: the folder it is in, and the branch each folder is on
    $folder = if ($payload.cwd -and (Test-Path -LiteralPath ([string]$payload.cwd))) { [string]$payload.cwd } else { $repoRoot }
    $switched = @{}
    foreach ($match in $gitEvents) {
        if ($match.Groups['popd'].Success) { $folder = ''; continue }
        if ($match.Groups['cd'].Success) {
            # After a subshell the folder is the old one again, so do not guess
            $folder = if ($match.Groups['paren'].Success) { '' } else { Resolve-Folder $folder $match.Groups['cd'].Value.TrimEnd(')') }
            continue
        }
        $verb = $match.Groups['verb'].Value.ToLowerInvariant()
        $arguments = $match.Groups['args'].Value
        $tokens = @($arguments -split '\s+' | ForEach-Object { $_.Trim('"', "'") } | Where-Object { $_ })
        if ($verb -eq 'merge' -and $arguments -match '\s--(abort|continue|quit)\b') { continue }
        if ($ask) {
            if ($verb -in @('push', 'merge')) { Request-Confirmation "releaseMode is 'ask': git $verb needs the user's confirmation." }
            continue
        }

        $gitFolder = $folder
        $global = $match.Groups['global'].Value
        foreach ($option in [regex]::Matches($global, "\s-C\s+($word)")) { $gitFolder = Resolve-Folder $gitFolder $option.Groups[1].Value }
        if ($global -match '--(git-dir|work-tree)' -or $command -match '\bGIT_(DIR|WORK_TREE)\b') { $gitFolder = '' }
        $branch = ''
        if ($gitFolder) {
            $branch = if ($switched.ContainsKey($gitFolder)) { $switched[$gitFolder] } else { "$(Invoke-GitQuiet -C $gitFolder symbolic-ref --short HEAD)".Trim() }
        }

        if ($verb -in @('switch', 'checkout')) {
            $target = $tokens | Where-Object { $_ -eq '-' -or $_ -notmatch '^-' } | Select-Object -First 1
            if (-not $gitFolder -or -not $target -or $tokens -contains '--') { continue }
            if ($target -match '^-$|[$`@]') { $switched[$gitFolder] = '' }
            elseif ($verb -eq 'switch' -or $arguments -cmatch '\s(-[bB]|--orphan)\s') { $switched[$gitFolder] = $target }
            elseif (Invoke-GitQuiet -C $gitFolder for-each-ref "refs/heads/$target" "refs/remotes/*/$target") { $switched[$gitFolder] = $target }
            continue # anything else is a file or a commit
        }
        if ($verb -eq 'merge') {
            if (-not $branch) { Request-Confirmation 'The branch this merges into is not known.' }
            if ($branch -eq $main) { Request-Confirmation "This merges straight into '$branch' without a pull request." }
            continue
        }

        $positional = @()
        foreach ($token in $tokens) {
            if ($token -notmatch '^-') { $positional += $token }
            elseif ($token -cnotmatch '^(-[uqvn]+|--(set-upstream|quiet|verbose|progress|no-progress|porcelain|dry-run|follow-tags|verify|atomic))$') {
                Request-Confirmation "git push $token can overwrite or delete branches on the remote, skip checks, or push more than the task branch."
            }
        }
        $refs = @($positional | Select-Object -Skip 1)
        if ($refs.Count -eq 0) { $refs = @('HEAD') }
        foreach ($ref in $refs) {
            if ($ref -notmatch '^(?:[\w./@-]+:)?(?:(?:refs/)?heads/)?(?<to>[\w./@#-]+)$') { Request-Confirmation "git push '$ref' can overwrite or delete branches on the remote, or its target is not known." }
            $destination = $Matches['to']
            if ($destination -in @('HEAD', '@')) { $destination = $branch }
            if (-not $destination) { Request-Confirmation 'The branch this pushes to is not known.' }
            if ($destination -eq $main) { Request-Confirmation "This pushes straight to '$destination' without a pull request." }
        }
    }
} catch {
    Request-Confirmation "The release guard could not check this command: $($_.Exception.Message)"
}
exit 0
