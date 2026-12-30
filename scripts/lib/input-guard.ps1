<#
.SYNOPSIS
    Decides whether an agent's tool call would write to 01_Input/ (dot-source this file; do not run it directly).
    01_Input/ belongs to the user: agents may read it and copy from it, never write to it.
    Best effort, by design: it recognizes the command forms listed in scripts/tests/input-guard-tests.ps1. Inside a
    loop over the documents it blocks only commands that change the document itself, because reading each document
    and writing results elsewhere is normal work. Other forms and scripts that build the path are known limits.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>

if (-not $HarnessPaths) { . (Join-Path $PSScriptRoot 'harness-common.ps1') }

# The patterns in this file call the folder '01_Input'. Its real path comes from $HarnessPaths: a command that names
# the folder by that path is rewritten first, so only this function has to know where the folder is.
function ConvertTo-GuardText {
    param([string]$Text)
    $folder = $HarnessPathRegex.Input.Replace('/', '[\\/]+')
    return [regex]::Replace($Text, "(?i)$folder", { param($m) if ($m.Value -ieq '01_Input') { $m.Value } else { '01_Input' } })
}

function Test-InputPath {
    param([string]$TargetPath)
    return ((ConvertTo-GuardText $TargetPath).Replace('\', '/') -imatch '(^|/)01_Input(/|$)')
}

# Puts the commands inside bash -c "...", powershell -Command "..." and cmd /c "..." next to the others
function Expand-ShellCommand {
    param([string]$Command)
    return [regex]::Replace($Command, '(?i)\b(?:(?:bash|sh|zsh|pwsh|powershell)(?:\.exe)?["'']?\s(?:[^;|&\r\n"'']*\s)?-(?:\w*c|Command)|cmd(?:\.exe)?\s+/c)\s+(["''])((?:\\\1|(?!\1)[\s\S])*)\1', {
        param($m)
        $inner = $m.Groups[2].Value.Replace('\' + $m.Groups[1].Value, $m.Groups[1].Value).Replace('\$', '$')
        if ($inner -match '^\s*(cd|pushd|sl|Set-Location|Push-Location)\s') { $inner = "($inner)" } # the folder changes only inside
        " ; $inner ; "
    })
}

function Test-CommandWritesInput {
    param([string]$Command)
    $Command = ConvertTo-GuardText $Command
    if ($Command -inotmatch '01_Input') { return $false }

    # One path argument that contains 01_Input, quoted or not
    $path = '(?:"[^"]*01_Input[^"]*"|''[^'']*01_Input[^'']*''|[^\s"''|;&<>()]*01_Input[^\s"''|;&<>()]*)'
    # Commands that change every path they are given
    $mutate = 'rm|rmdir|rd|del|erase|ri|unlink|shred|truncate|touch|mkdir|md|chmod|chown|mv|move|mi|ren|rename|rni|Remove-Item|Move-Item|Rename-Item|New-Item|ni|Clear-Content|clc|Set-ItemProperty'
    # Commands that write to the path they are given, and read from the pipeline
    $write = 'tee|Tee-Object|Set-Content|sc|Add-Content|ac|Out-File|Export-Csv|Export-Clixml'
    # Commands whose last argument (or explicit destination) is written
    $copy = 'cp|copy|cpi|xcopy|robocopy|rsync|scp|ln|install|Copy-Item'
    # Commands that write to an output option. The letters are case-sensitive and differ per tool:
    # 'unzip -p' prints a file, 'wget -P' names a target folder.
    $output = @(
        'curl\s(?:.*\s)?(?-i:-\w*o|--output|--output-dir)', 'wget\s(?:.*\s)?(?-i:-\w*O|-P|--output-document|--directory-prefix)', 'unzip\s(?:.*\s)?-\w*d', '7z\s(?:.*\s)?-o', 'sort\s(?:.*\s)?(?-i:-\w*o|--output)'
        '(?:iwr|irm|Invoke-WebRequest|Invoke-RestMethod)\s(?:.*\s)?-o(?:u\w*)?', 'Expand-Archive\s(?:.*\s)?-DestinationPath'
    ) -join '|'
    $extract = 'tar\s+(?-i:\w*x\w*\s|(?:.*\s)?(?:-\w*x\w*\s|--extract\b|--get\b))' # in any order with -C
    $prefix = '^\s*(?:(?:sudo|command|env|exec|time|then|do|else|&|cmd(?:\.exe)?\s+/c)\s+|\w+=\S*\s+)*'

    $Command = $Command -replace '\b(curl|wget|tar|unzip|7z)\.exe\b', '$1'
    $Command = $Command.Replace('{}', '_') # placeholder of find -exec and xargs
    $move = 'Remove-Item|rm|del|ri|erase|Move-Item|mv|Rename-Item|ren|Clear-Content'
    # The lines of a document are not the documents themselves: 'cat 01_Input/names.txt | xargs mkdir'
    $Command = $Command -replace '(?<![\w-])(?:cat|Get-Content|gc|type|head|tail)\s[^;|&<>()\r\n]{0,300}01_Input[^;|&<>()\r\n]{0,300}(?=(?:2>(?:/dev/null|\$null)\s*)?[|)])', 'CONTENT '
    # A filter between listing and deleting does not matter, unless it is what selects the folder
    $Command = [regex]::Replace($Command, '(?i)\|\s*(?:Where-Object|where|\?)\s*(?:\{[^{}]*\}|[^{}|;\r\n]+(?=\|))', {
        param($m) if ($m.Value -match '01_Input' -and $m.Value -notmatch '\s-(not|ne\b|cn|in)|!') { '| 01_Input ' } else { '' }
    })

    # Loops over the files: ForEach-Object { }, foreach (...) { }, for f in ...; do ...; done
    # Only a command whose first path is the current document counts, also through a variable set from it
    $body = '\{(?<body>(?:[^{}]|\{(?:[^{}]|\{[^{}]*\})*\})*)'
    $gap = '[^\S\r\n]+' # between the parts of one command: not a new line
    $loops = Expand-ShellCommand $Command
    foreach ($loop in [regex]::Matches($loops, "(?i)01_Input[^;\r\n]*\|\s*(?:ForEach-Object|foreach|%)\s*$body|\bforeach\s*\(\s*\`$(?<var>\w+)\s[^{]{0,300}?01_Input[^{]{0,300}$body")) {
        $block = $loop.Groups['body'].Value
        $names = @('_', 'PSItem') + @($loop.Groups['var'].Value | Where-Object { $_ })
        $names += @([regex]::Matches($block, "(?i)\`$(\w+)\s*=\s*\`$(?:$($names -join '|'))(?:\.FullName)?\s*(?:[;\r\n]|$)") | ForEach-Object { $_.Groups[1].Value })
        $document = "[`"'(\`$]*\`$(?:$($names -join '|'))(?:\.(?:FullName|PSPath))?[`"')]*(?=[\s;|}]|$)"
        if ($block -imatch "(?:^|[{;|)\r\n])\s*(?:$move)$gap(?:-\w+$gap(?:[^\s\-`$`"'(][^\s;|}]*$gap)?)*$document" -or
            $block -imatch "(?:^|[{;|)\r\n])\s*(?:Set-Content|Add-Content|Out-File)$gap(?:-(?:(?:Literal|File)?Path|Force|NoNewline|Encoding$gap\w+)$gap)*$document" -or
            $block -imatch "$document\s*\|\s*(?:$move)\b") { return $true }
    }
    foreach ($loop in [regex]::Matches($loops, '(?i)\bfor\s+(?<var>\w+)\s+in\s[^;\r\n]*01_Input[^;\r\n]*[;\r\n]\s*do\b(?<body>[\s\S]*?)\bdone\b')) {
        if ($loop.Groups['body'].Value -imatch "(?:^|[;&|\r\n])\s*(?:$mutate)\s+(?:-\S+\s+|\d+\w?\s+|[ugoa]*\+[rwxX]+\s+)*[`"']?\`$\{?$($loop.Groups['var'].Value)\}?[`"']?(?=[\s;]|$)") { return $true }
    }

    # Inline code (python -c, node -e, .NET calls): look for a write call together with the path
    if ($Command -imatch 'open\([^)]*01_Input[^)]*,\s*(mode\s*=\s*)?["''][rbt]*[wax+]' -or
        $Command -imatch '01_Input[^;\r\n]*\.(write_text|write_bytes|unlink|touch|mkdir)\(' -or
        $Command -imatch '01_Input[^;\r\n]*\.rename\((?!\s*(?:columns|index|axis|mapper|\{))' -or
        $Command -imatch 'Path\([^)]*01_Input[^)]*\)\s*\.replace\(' -or
        $Command -imatch '\b(writeFile|appendFile|unlink|rmSync|rmtree|makedirs|WriteAll\w+|AppendAll\w+|os\.remove|os\.rename|os\.replace|File\]::(Delete|Create|Move|Replace)|Directory\]::(Delete|Move|CreateDirectory))\w*\([^)]*01_Input' -or
        $Command -imatch '(copy\w*|copyFile\w*|move|File\]::Copy)\([^)]*,[^)]*01_Input' -or
        $Command -imatch '01_Input[^;\r\n]*\.(Delete|MoveTo)\(' -or
        $Command -imatch '01_Input[^;\r\n]*\|\s*(ForEach-Object|foreach|%)\s+(-MemberName\s+)?(Delete|MoveTo)\b' -or
        $Command -imatch "\bfind\s[^;|\r\n]*01_Input[^;|\r\n]*\s-(?:exec|execdir)\s+(?:\S*/)?(?:ba)?sh\s+-c\s+[`"'][^`"']*\b(?:$mutate)\s") { return $true }

    # 'git clean -e 01_Input' and 'find -not -path 01_Input' leave the folder alone
    $Command = $Command -replace '(?:-not|!)\s+-i?(?:path|wholename)\s+\S*01_Input\S*|-i?(?:path|wholename|name)\s+\S*01_Input\S*\s+-prune\b', ''
    $Command = $Command -replace '(\bgit(?:\.exe)?\s[^;&|\r\n]*\bclean\b[^;&|\r\n]*?)\s(?:-e|--exclude)[\s=]+["'']?/?01_Input/?["'']?(?=\s|$)', '$1'

    $Command = Expand-ShellCommand $Command
    # '(cd 01_Input && ls)' changes the folder only inside the parentheses
    $subshell = '\$?\(\s*((?:cd|pushd|sl|Set-Location|Push-Location)\s[^()]*)\)'
    foreach ($inner in [regex]::Matches($Command, $subshell)) {
        if (Test-CommandWritesInput $inner.Groups[1].Value) { return $true }
    }
    $Command = $Command -replace $subshell, ''

    $insideInput = '' # or 'root', 'below'
    $folders = New-Object System.Collections.Stack # for pushd and popd
    $pipelines = $Command -split '\r?\n|;|&&|\|\||(?<![>&\d])&(?![>&\d])|[{}]|\$\(|(?<!\w)\(|\s-(?:c|Command)\s+["'']'
    foreach ($pipeline in $pipelines) {
        $mentions = $pipeline -imatch '01_Input'
        if ($pipeline -imatch "$prefix(?:pushd|Push-Location)\s") { $folders.Push($insideInput) }
        if ($pipeline -imatch "$prefix(?:popd|Pop-Location)\b" -and $folders.Count -gt 0) { $insideInput = $folders.Pop(); continue }
        if (-not $mentions -and -not $insideInput) { continue }

        if ($pipeline -imatch "\d?>{1,2}\|?\s*$path") { return $true }
        if ($insideInput -and $pipeline -match '(?<![\d&=-])>{1,2}\s*["'']?(?![&/~$]|[A-Za-z]:|\.\.|["'']?/dev/)[\w.]') { return $true }

        foreach ($stage in ($pipeline -split '\|')) {
            $hit = $insideInput -or $stage -imatch '01_Input'
            # 'cd 01_Input && mkdir ../out' works next to the folder: only plain ../name paths, no wildcards or variables
            if ($insideInput -eq 'root' -and $stage -inotmatch '01_Input' -and
                $stage -match '^\s*(?:mkdir|md|touch|rm)(?:\s+-\w+)*(?:\s+["'']?\.\./\w[\w-]*(?:[./][\w-]+)*/?["'']?)+\s*$') { continue }
            # Deleting or moving what an earlier stage listed: 'ls 01_Input | xargs rm'
            if ($stage -imatch "$prefix(?:xargs\s+(?:-\S+\s+(?:(?:_|\d+|'[^']*'|`"[^`"]*`")\s+)?)*(?:\S*/)?)?(?:$mutate)(?:\s|$)" -and ($hit -or $mentions)) { return $true }
            if ($mentions -and $stage -imatch "${prefix}xargs\s.*\b(?:sed|perl)\s(?:.*\s)?-\w*i") { return $true }
            if (-not $hit) { continue }
            if ($stage -imatch "$prefix(?:$write)\s") { return $true }
            if ($stage -imatch "${prefix}find\s.*\s-(?:delete\b|(?:exec|execdir|ok|okdir)\s+(?:\S*/)?(?:(?:$mutate)\s|(?:sed|perl)\s(?:.*\s)?-\w*i))") { return $true }
            if ($stage -imatch "${prefix}find\s.*\s-(?:exec|execdir|ok|okdir)\s+(?:\S*/)?(?:$copy)\s(?:.*\s)?(?:-t[\s=]*$path|$path\s*\\?\s*$)") { return $true }
            if ($stage -imatch "$prefix(?:sed|perl)\s(?:.*\s)?-\w*i") { return $true }
            if ($stage -imatch "$prefix(?:dd)\s.*\bof=$path") { return $true }
            if ($stage -imatch "${prefix}git\s+(?:-C\s+\S+\s+)?(?:checkout|restore|rm|mv|clean|apply)\s") { return $true }
            if ($stage -imatch "$prefix(?:$copy)\s") {
                $arguments = $stage -replace '\s+\d?>.*$', ''
                if ($arguments -imatch "(?:-Destination|-t|--target-directory)[\s=]+$path") { return $true }
                if ($arguments -inotmatch '-Destination\s' -and $arguments -imatch "\s$path(?:\s+-(?:Recurse|Force|r|f|a|v))*\s*[""']?\s*$") { return $true }
                if ($insideInput -and $arguments -match '\s\.{1}/?\s*$') { return $true }
            }
            if ($stage -imatch "$prefix(?:$output)[\s=]*$path") { return $true }
            if ($stage -imatch "$prefix$extract" -and $stage -imatch "\s(?-i:-C|--directory)[\s=]*$path") { return $true }
        }
        if ($pipeline -imatch "$prefix(?:cd|pushd|chdir|sl|Set-Location|Push-Location)\s") {
            $insideInput = if ($pipeline -imatch '01_Input[\\/]?["'']?\s*$') { 'root' } elseif ($mentions) { 'below' } else { '' }
        }
    }
    return $false
}

# Git commands that throw away uncommitted work in the whole repository, so also documents the user has just added.
# Returns '' or what is lost: 'tracked' (changes to tracked files), 'untracked' (new files as well),
# or 'ignored' (files in .gitignore as well). The caller checks whether 01_Input/ has any of these.
function Get-CommandDiscards {
    param([string]$Command)
    # Look inside bash -c "...", then keep other quoted texts such as commit messages out of the way
    $Command = Expand-ShellCommand (ConvertTo-GuardText $Command)
    $Command = $Command -replace '(["''])([^\s"'']*)\1', '$2' -replace '"[^"\r\n]*"|''[^''\r\n]*''', 'QUOTED'
    $lost = ''
    foreach ($part in ($Command -split '\r?\n|;|&&|\|\||\||(?<![>&\d])&(?![>&\d])|[(){}]')) {
        if ($part -cnotmatch '^\s*(?:(?:sudo|command|env|exec|time|then|do|else|if|!)\s+|\w+=\S*\s+)*git(?:\.exe)?(?:\s+-[Cc]\s+\S+|\s+--[\w-]+(?:=\S+)?)*\s+(?<verb>clean|stash|reset|checkout|switch|restore)(?<rest>\s.*)?$') { continue }
        $verb = $Matches['verb']
        $rest = "$($Matches['rest'])" -replace '\d?>.*$', ''
        $paths = @(($rest -creplace '\s(-e|--exclude|-\w*m|--message)[\s=]+\S+', ' ') -split '\s+' | Where-Object { $_ -and $_ -notmatch '^-' })
        $wholeTree = @($paths | Where-Object { $_ -match '^(\.|\./|:/|(\./|:/)?\*)$' }).Count -gt 0
        $kind = ''
        if ($verb -eq 'clean') {
            if ($rest -cnotmatch '\s(-\w*f\w*|--force)\b' -or $rest -cmatch '\s(-\w*n\w*|--dry-run)\b' -or $rest -match '\s(-e|--exclude)[\s=]*/?01_Input') { continue }
            if ($paths.Count -eq 0 -or $wholeTree) { $kind = if ($rest -cmatch '\s-\w*[xX]') { 'ignored' } else { 'untracked' } }
        }
        elseif ($verb -eq 'stash') {
            if ($paths.Count -gt 0 -and $paths[0] -notin @('push', 'save')) { continue }
            if ($paths.Count -gt 1 -and $paths[0] -eq 'push' -and -not $wholeTree) { continue }
            $kind = if ($rest -cmatch '\s(-\w*a\w*|--all)\b') { 'ignored' } elseif ($rest -cmatch '\s(-\w*u\w*|--include-untracked)\b') { 'untracked' } else { 'tracked' }
        }
        elseif ($verb -eq 'reset') { if ($rest -match '\s--hard\b') { $kind = 'tracked' } }
        elseif ($verb -eq 'switch') { if ($rest -cmatch '\s(-f|--force|--discard-changes)\b') { $kind = 'tracked' } }
        elseif ($verb -eq 'checkout') { if ($wholeTree -or $rest -cmatch '\s(-f|--force)\b') { $kind = 'tracked' } }
        elseif ($wholeTree -and ($rest -cnotmatch '\s(--staged|-S)\b' -or $rest -cmatch '\s(--worktree|-W)\b')) { $kind = 'tracked' }
        $order = @('', 'tracked', 'untracked', 'ignored')
        if ($order.IndexOf($kind) -gt $order.IndexOf($lost)) { $lost = $kind }
    }
    # 'git add -A && git stash': the new files are tracked by the time they are lost
    if ($lost -eq 'tracked' -and $Command -cmatch '(?:^|[;&|({\r\n])\s*git(?:\s+-C\s+\S+)?\s+(?:add|stage)\s(?:[^;&|\r\n]*\s)?(?:-A|--all|\.|\./|:/|\*|[^\s;&|]*01_Input[^\s;&|]*)(?=[\s;&|]|$)(?:(?!\bgit\s+commit\b)[\s\S])*\bgit\s[^;&|\r\n]*\b(?:stash|reset|checkout|switch|restore)\b') { $lost = 'untracked' }
    return $lost
}
