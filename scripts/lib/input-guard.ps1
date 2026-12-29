<#
.SYNOPSIS
    Decides whether an agent's tool call would write to 01_Input/ (dot-source this file; do not run it directly).
    01_Input/ belongs to the user: agents may read it and copy from it, never write to it.
    Best effort: a script that builds the path at run time cannot be recognized from the command text.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>

function Test-InputPath {
    param([string]$TargetPath)
    return ($TargetPath.Replace('\', '/') -imatch '(^|/)01_Input(/|$)')
}

function Test-CommandWritesInput {
    param([string]$Command)
    if ($Command -inotmatch '01_Input') { return $false }

    # One path argument that contains 01_Input, quoted or not
    $path = '(?:"[^"]*01_Input[^"]*"|''[^'']*01_Input[^'']*''|[^\s"''|;&<>()]*01_Input[^\s"''|;&<>()]*)'
    # Commands that change every path they are given
    $mutate = 'rm|rmdir|rd|del|erase|ri|unlink|shred|truncate|touch|mkdir|md|chmod|chown|mv|move|mi|ren|rename|rni|Remove-Item|Move-Item|Rename-Item|New-Item|ni|Clear-Content|clc|Set-ItemProperty'
    # Commands that write to the path they are given, and read from the pipeline
    $write = 'tee|Tee-Object|Set-Content|sc|Add-Content|ac|Out-File|Export-Csv|Export-Clixml'
    # Commands whose last argument (or explicit destination) is written
    $copy = 'cp|copy|cpi|xcopy|robocopy|rsync|scp|ln|install|Copy-Item'
    # Commands that write to an output option
    $fetch = 'curl|wget|unzip|tar|7z|iwr|irm|Invoke-WebRequest|Invoke-RestMethod|Expand-Archive|sort'
    $prefix = '^\s*(?:(?:sudo|command|env|exec|time|then|do|else|&)\s+|\w+=\S*\s+)*'

    # Inline code (python -c, node -e, .NET calls): look for a write call together with the path
    if ($Command -imatch 'open\([^)]*01_Input[^)]*,\s*(mode\s*=\s*)?["''][rbt]*[wax+]' -or
        $Command -imatch '01_Input[^;\r\n]*\.(write_text|write_bytes|unlink|touch|mkdir|rename|replace)\(' -or
        $Command -imatch '\b(writeFile|appendFile|unlink|rmSync|rmtree|makedirs|WriteAll\w+|AppendAll\w+|os\.remove|os\.rename|File\]::(Delete|Create|Move))\w*\([^)]*01_Input' -or
        $Command -imatch '(copy\w*|copyFile\w*|move|File\]::Copy)\([^)]*,[^)]*01_Input' -or
        $Command -imatch '01_Input[^;\r\n]*\.(Delete|MoveTo)\(' -or
        $Command -imatch '01_Input[^;\r\n]*\|\s*(ForEach-Object|foreach|%)\s*\{[^}]*\b(Remove-Item|rm|del|ri|erase|Move-Item|mv|Rename-Item|ren|Clear-Content)\s') { return $true }

    # 'git clean -e 01_Input' leaves the folder alone
    $Command = $Command -replace '(\bgit(?:\.exe)?\s[^;&|\r\n]*\bclean\b[^;&|\r\n]*?)\s(?:-e|--exclude)[\s=]+["'']?/?01_Input/?["'']?(?=\s|$)', '$1'

    $insideInput = $false
    $pipelines = $Command -split '\r?\n|;|&&|\|\||(?<![>&\d])&(?![>&\d])|[{}]|\$\(|(?<!\w)\(|\s-(?:c|Command)\s+["'']'
    foreach ($pipeline in $pipelines) {
        $mentions = $pipeline -imatch '01_Input'
        if (-not $mentions -and -not $insideInput) { continue }

        if ($pipeline -imatch "\d?>{1,2}\|?\s*$path") { return $true }
        if ($insideInput -and $pipeline -match '(?<![\d&=-])>{1,2}\s*["'']?(?![&/~$]|[A-Za-z]:|\.\.|["'']?/dev/)[\w.]') { return $true }

        foreach ($stage in ($pipeline -split '\|')) {
            $hit = $insideInput -or $stage -imatch '01_Input'
            # Deleting or moving what an earlier stage listed: 'ls 01_Input | xargs rm'
            if ($stage -imatch "$prefix(?:xargs\s+(?:-\S+\s+)*)?(?:$mutate)(?:\s|$)" -and ($hit -or $mentions)) { return $true }
            if (-not $hit) { continue }
            if ($stage -imatch "$prefix(?:$write)\s") { return $true }
            if ($stage -imatch "${prefix}find\s.*\s-(?:delete\b|(?:exec|execdir|ok|okdir)\s+(?:$mutate)\s)") { return $true }
            if ($stage -imatch "$prefix(?:sed|perl)\s(?:.*\s)?-\w*i") { return $true }
            if ($stage -imatch "$prefix(?:dd)\s.*\bof=$path") { return $true }
            if ($stage -imatch "${prefix}git\s+(?:-C\s+\S+\s+)?(?:checkout|restore|rm|mv|clean|apply)\s") { return $true }
            if ($stage -imatch "$prefix(?:$copy)\s") {
                $arguments = $stage -replace '\s+\d?>.*$', ''
                if ($arguments -imatch "(?:-Destination|-t|--target-directory)[\s=]+$path") { return $true }
                if ($arguments -inotmatch '-Destination\s' -and $arguments -imatch "\s$path(?:\s+-(?:Recurse|Force|r|f|a|v))*\s*[""']?\s*$") { return $true }
                if ($insideInput -and $arguments -match '\s\.{1}/?\s*$') { return $true }
            }
            if ($stage -imatch "$prefix(?:$fetch)\s(?:.*\s)?(?:-o|-O|-d|-C|-P|--output|--directory|-OutFile|-DestinationPath)[\s=]*$path") { return $true }
        }
        if ($pipeline -imatch "$prefix(?:cd|pushd|chdir|sl|Set-Location|Push-Location)\s") {
            $insideInput = $pipeline -imatch "01_Input"
        }
    }
    return $false
}

# Git commands that throw away uncommitted work in the whole repository, so also documents the user has just added.
# The caller checks whether 01_Input/ has any.
function Test-CommandDiscardsChanges {
    param([string]$Command)
    foreach ($part in ($Command -split '\r?\n|;|&&|\|\||\||[()]')) {
        if ($part -cnotmatch '^\s*(?:(?:sudo|command|&)\s+)*git(?:\.exe)?(?:\s+-[Cc]\s+\S+|\s+--?[\w-]+(?:=\S+)?)*\s+(?<verb>clean|stash|reset|checkout|restore)\b(?<rest>.*)$') { continue }
        $verb = $Matches['verb']
        $rest = $Matches['rest']
        $wholeTree = $rest -match '\s\./?(\s|$)'
        if ($verb -eq 'clean') {
            if ($rest -cnotmatch '\s(-\w*f\w*|--force)\b' -or $rest -cmatch '\s(-\w*n\w*|--dry-run)\b' -or $rest -match '(-e|--exclude)[\s=]*["'']?/?01_Input') { continue }
            $paths = @(($rest -replace '\s(-e|--exclude)[\s=]+\S+', ' ') -split '\s+' | Where-Object { $_ -and $_ -notmatch '^-|^\d?>' })
            if ($paths.Count -eq 0 -or $wholeTree) { return $true }
        }
        elseif ($verb -eq 'stash') { if ($rest -notmatch '^\s+(list|show|pop|apply|drop|clear|branch|create|store)\b|\s--\s+\S') { return $true } }
        elseif ($verb -eq 'reset') { if ($rest -match '\s--hard\b') { return $true } }
        elseif ($verb -eq 'checkout') { if ($wholeTree -or $rest -cmatch '\s(-f|--force)\b') { return $true } }
        elseif ($wholeTree -and ($rest -cnotmatch '\s(--staged|-S)\b' -or $rest -cmatch '\s(--worktree|-W)\b')) { return $true }
    }
    return $false
}
