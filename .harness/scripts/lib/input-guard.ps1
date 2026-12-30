<#
.SYNOPSIS
    Decides whether an agent's tool call would write to 01_Input/ (dot-source this file; do not run it directly).
    01_Input/ belongs to the user: agents may read it and copy from it, never write to it.
    Best effort, by design: it recognizes the command forms listed in .harness/scripts/tests/input-guard-tests.ps1. Inside a
    loop over the documents it blocks only commands that change the document itself, because reading each document
    and writing results elsewhere is normal work. Other forms and scripts that build the path are known limits.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>

if (-not $HarnessPaths) { . (Join-Path $PSScriptRoot 'harness-paths.ps1') }

# The patterns in this file call the folder '01_Input'. Its real path comes from $HarnessPaths: a command that names
# the folder by that path is rewritten first, so only the functions up to Test-CommandCoversInput know where it is.
# The path must stand alone: 'mydocs/inputs' and 'docs/inputs-old' are other folders than 'docs/inputs'. Directly
# behind a short option it counts as well ('7z -odocs/inputs').
function ConvertTo-GuardText {
    param([string]$Text)
    if (-not $HarnessPaths.Input.Contains('/')) {
        return [regex]::Replace($Text, "(?i)$($HarnessPathRegex.Input)", { param($m) if ($m.Value -ieq '01_Input') { $m.Value } else { '01_Input' } })
    }
    $folder = $HarnessPathRegex.Input.Replace('/', '[\\/]+(?:\.[\\/]+)*')
    return [regex]::Replace((Convert-RelativeInput $Text), "(?i)(?:(?<![\w.-])|(?<=[\s`"']-\w*))$folder(?![\w-]|\.\w)", '01_Input')
}

# '$( ... )' with other parentheses inside; bounded, so that a long command stays fast
$guardParentheses = '\$?\((?<in>(?>(?:[^()]+|(?<open_>\()|(?<-open_>\))){0,200})(?(open_)(?!)))\)'

# Quotes around a part of a path are not part of it: 'docs/"inputs"/a.md', '"docs"/inputs', '"docs/"inputs'
function Remove-PathQuotes {
    param([string]$Text)
    $Text = [regex]::Replace($Text, '(?<=[\w.][\\/])(["''])([\w.*-]+)\1(?=[\\/\s;&|)]|$)', '$2')
    $Text = [regex]::Replace($Text, '(?<=^|\s)(["''])((?:\.{0,2}[\\/])?[\w.-]+(?:[\\/][\w.-]+)*[\\/])\1(?=[\w.*])', '$2')
    return [regex]::Replace($Text, '(?<=^|\s)(["''])((?:\.{1,2}[\\/])?[\w.-]+)\1(?=[\\/][\w."''])', '$2')
}

# Paths joined in code become one text: os.path.join('docs', 'inputs'), Path('docs') / 'inputs', Join-Path docs inputs
function Join-CodePaths {
    param([string]$Text)
    $join = { param($m) "$($m.Groups['before'].Value)'" + ((@([regex]::Matches($m.Groups['parts'].Value, '"([^"]*)"|''([^'']*)''') | ForEach-Object { "$($_.Groups[1].Value)$($_.Groups[2].Value)" })) -join '/') + "'$($m.Groups['after'].Value)" }
    $strings = '(?:"[^"\r\n]*"|''[^''\r\n]*'')'
    $Text = [regex]::Replace($Text, "(?i)(?:\b(?:\w+\.)*\w+\.(?:join|resolve)|\[(?:System\.)?IO\.Path\]::Combine)\(\s*(?<parts>$strings(?:\s*,\s*$strings)+)\s*\)", $join)
    $Text = [regex]::Replace($Text, "(?<before>\bPath\(\s*)(?<parts>$strings(?:\s*,\s*$strings)+)(?<after>\s*\))", $join)
    $Text = [regex]::Replace($Text, "(?<before>\bPath\(\s*)(?<parts>$strings\s*\)(?:\s*/\s*$strings)+)", { param($m) (& $join $m) + ')' })
    $word = '(?:"[^"\r\n]*"|''[^''\r\n]*''|[^\s;&|()"''-][^\s;&|()"'']*)'
    for ($i = 0; $i -lt 3 -and $Text -match '\bJoin-Path\s'; $i++) {
        $call = "\bJoin-Path\s+(?:-Path\s+)?(?<a>$word)\s+(?:-ChildPath\s+)?(?<b>$word)"
        $Text = [regex]::Replace($Text, "(?i)(?<![\w`$@])\(\s*$call\s*\)|$call", { param($m) "'" + $m.Groups['a'].Value.Trim('"', "'").TrimEnd('\', '/') + '/' + $m.Groups['b'].Value.Trim('"', "'") + "'" })
    }
    return $Text
}

# Rewrites forms that hide a path from the patterns below. Paths put together in other ways are a known limit.
function Convert-GuardSyntax {
    param([string]$Text)
    $nested = $HarnessPaths.Input.Contains('/')
    # The two folders a shell is asked for most, and '${ROOT:-.}'
    $Text = $Text -replace '\$\(\s*pwd\s*\)|`pwd`', '$PWD' -replace '(?:\$\(|`)\s*git\s+rev-parse\s+--show-toplevel\s*[)`]', '$CLAUDE_PROJECT_DIR' -replace '\$\{(\w+):?[-=][^{}]*\}', '$$$1'
    # 'cd "$(dirname "$0")/.."': a folder that only the shell knows. Resolve-GuardPath takes it, and its parents, as the root
    $Text = [regex]::Replace($Text, "(?i)(?<cd>(?<![\w./\\-])(?:cd|pushd|chdir|sl|Set-Location|Push-Location)\s+(?:(?:-(?:Literal)?Path|/d|--)\s+)?[`"']?)(?:$guardParentheses|``(?<in>[^``\r\n]*)``)", {
        param($m) $m.Groups['cd'].Value + $(if ($m.Groups['in'].Value -match '^\s*mktemp\b') { '/tmp/new' } else { '$GUARD_ROOT' })
    })
    # `grep -rl a docs` is the older form of $(grep -rl a docs)
    $lists = '(?:find|ls|git\s+(?:ls-files|grep)|grep|rg|dir|gci|Get-ChildItem)\s'
    $Text = [regex]::Replace($Text, "``(\s*$lists[^``\r\n]*)``", '$$($1)')
    $Text = [regex]::Replace($Text, '\benv\s+(?:-C\s*|--chdir[=\s])([^\s;&|]+)\s+([^;&|\r\n]*)', '(cd $1 && $2)')
    $Text = Join-CodePaths $Text

    # Variables set in this command: 'D=docs; rm $D/inputs/a.md', 'T=$(mktemp -d); rm -rf $T/docs'. A parent of the folder wins
    if ($Text -match '\w["'']?\s*=') {
        $parent = [regex]::Escape(($HarnessPaths.Input -split '/')[0])
        $sets = @()
        if ($nested) { $sets += @([regex]::Matches($Text, "(?i)(?:^|[\s;&|({])\`$?(?<name>\w+)\s*=\s*(?<q>[`"']?)(?<value>(?:\./|\`$\{?(?:env:)?\w+\}?[\\/])?$parent(?:[\\/][\w.-]+)*)[\\/]?\k<q>(?=[\s;&|)}]|$)")) }
        $sets += @([regex]::Matches($Text, '(?:^|[\s;&|({])(?<name>\w+)=(?<q>["'']?)(?:(?<temp>(?:\$\(|`)\s*mktemp\b[^)`]*[)`])|(?<value>(?:/|\.{1,2}/|[A-Za-z]:[\\/])?[\w.-]+(?:[\\/][\w.-]+)*[\\/]?))\k<q>(?=[\s;&|)}]|$)'))
        $known = @{}
        foreach ($set in $sets) {
            $name = $set.Groups['name'].Value
            if ($known.ContainsKey($name) -or $known.Count -ge 50) { continue }
            $known[$name] = $(if ($set.Groups['temp'].Success) { '/tmp/new' } else { $set.Groups['value'].Value })
        }
        if ($known.Count -gt 0) {
            $Text = [regex]::Replace($Text, '\$(?:\{(?<name>\w+)\}|(?<name>\w+))(?=[\\/\s;&|)"'']|$)', { param($m) if ($known.ContainsKey($m.Groups['name'].Value)) { $known[$m.Groups['name'].Value] } else { $m.Value } })
        }
    }

    # Lists that become loops or arguments. A list that changes files itself stays as it is
    $changes = '\s-(?:delete|exec|execdir|ok|okdir)\b|\bxargs\b'
    $Text = [regex]::Replace($Text, "(?i)(?<=\bin\s+)[`$@]?\((?<list>\s*$lists[^()]*)\)", { param($m) if ($m.Groups['list'].Value -match $changes) { $m.Value } else { $m.Groups['list'].Value + ' ' } })
    $Text = [regex]::Replace($Text, "(?i)(?<list>\b$lists[^;&\r\n]{0,2000}?)\|\s*while\s+(?:IFS=\S*\s+)?read\s+(?:-\w+\s+)*(?<name>\w+)\s*[;\r\n]\s*do\b", { param($m) if ($m.Groups['list'].Value -match $changes) { $m.Value } else { "for $($m.Groups['name'].Value) in $($m.Groups['list'].Value); do" } })
    # 'find docs -exec bash -c 'rm "$1"' _ {} \;' runs that code for each file
    $Text = [regex]::Replace($Text, '(?<=\bfind\s[^;|\r\n]{0,1000}\s-exec(?:dir)?\s+)(?:\S*/)?(?:ba|z)?sh\s+-c\s+(["''])(?<code>(?:(?!\1).)*)\1', {
        param($m) if ($m.Groups['code'].Value -match '\b(?:rm|rmdir|mv|shred|truncate|unlink)\s|\b(?:sed|perl)\s(?:.*\s)?-\w*i|(?<![\d&-])>\s*["'']?\$') { 'rm' } else { $m.Value }
    })
    return Remove-PathQuotes $Text
}

# A path as seen from the repository root, with '/' and without '.' and '..': 'docs/a.md'; '' = the root itself.
# A path outside the repository starts with '/'; in another checkout of a project with this harness (a worktree), it is
# seen from the root of that one. A leading variable is taken as the root ("$CLAUDE_PROJECT_DIR/docs"), also with '..'
# behind it ("$SCRIPT_DIR/.."), unless its name says that it is a folder for temporary or generated files.
$script:guardCheckouts = @{}
function Resolve-GuardPath {
    param([string]$Folder, [string]$Path)
    # Test-CommandCoversInput replaces separators inside quotes, so both sides are compared in that form
    $root = $HarnessRoot.Replace('\', '/').TrimEnd('/') -replace '["'']', '' -replace '[;&|(){}\r\n]', '_'
    $p = $Path.Replace('\$', '$') -replace '["'']', '' -replace '[;&|(){}\r\n]', '_' -replace '\\', '/'
    if ($p.StartsWith("$root/", [System.StringComparison]::OrdinalIgnoreCase)) { $p = './' + $p.Substring($root.Length + 1); $Folder = '' }
    elseif ($p -match '^\$_?(?:env:)?(?<name>\w+)_?(?=/|$)') {
        if ($Matches['name'] -match '^(?:TMP|TEMP|TMPDIR|TEMPDIR|\w+_TE?MP|OUT|OUTDIR|OUT_DIR|OUTPUT_DIR|BUILD_DIR|DIST|HOME|USERPROFILE)$') { return '/~' }
        if ($Matches['name'] -ieq 'PWD') { $p = '.' + $p.Substring($Matches[0].Length) }
        elseif ($Matches['name'] -ieq 'CLAUDE_PROJECT_DIR') { $p = $root + $p.Substring($Matches[0].Length) }
        else { $p = $root + ($p.Substring($Matches[0].Length) -replace '^(?:/+\.{1,2}(?=/|$))+', '') }
    }
    if ($p -match '^~') { return '/~' }
    if ($root -match '^[A-Za-z]:') { $p = $p -replace '^/(?:mnt/|cygdrive/)?([A-Za-z])(?=/|$)', '$1:' }
    if ($p -notmatch '^(?:/|[A-Za-z]:)') { $p = $(if ($Folder.StartsWith('/')) { $Folder.Substring(1) } else { "$root/$Folder" }) + "/$p" }
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($part in ($p -split '/')) {
        if ($part -eq '' -or $part -eq '.') { continue }
        if ($part -ne '..') { $parts.Add($part) } elseif ($parts.Count -gt 0) { $parts.RemoveAt($parts.Count - 1) }
    }
    if ($parts.Count -gt 100) { return '' } # no real folder; following it further would take quadratic time
    $full = $parts -join '/'
    $base = $root.TrimStart('/')
    if ($full -ieq $base) { return '' }
    if ($full.StartsWith("$base/", [System.StringComparison]::OrdinalIgnoreCase)) { return $full.Substring($base.Length + 1) }
    for ($i = $parts.Count; $i -gt 1; $i--) {
        $other = $(if ($root.StartsWith('/')) { '/' }) + (@($parts)[0..($i - 1)] -join '/')
        if (-not $script:guardCheckouts.ContainsKey($other)) { $script:guardCheckouts[$other] = $other -notmatch '[*?<>|]' -and [System.IO.File]::Exists("$other/.harness/hooks/protect-input.ps1") }
        if ($script:guardCheckouts[$other]) { return (@($parts | Select-Object -Skip $i) -join '/') }
    }
    return "/$(if ($root.StartsWith('/')) { '/' })$full"
}

# Rewrites paths that reach the folder only from the current folder or through '..':
# 'cd docs && rm inputs/a.md', 'rm docs/outputs/../inputs/a.md'
function Convert-RelativeInput {
    param([string]$Text)
    $name = [regex]::Escape(($HarnessPaths.Input -split '/')[-1])
    if ($Text -inotmatch $name) { return $Text }
    $state = @{ Folder = ''; Stack = (New-Object System.Collections.Stack) }
    $pattern = '(?i)(?<cd>(?<![\w./\\-])(?<verb>cd|pushd|chdir|sl|Set-Location|Push-Location)\s+(?:(?:-(?:Literal)?Path|/d|--)\s+)?)(?<to>"[^"]*"|''[^'']*''|[^\s;&|()<>"'']+)' +
        '|(?<pop>\b(?:popd|Pop-Location)\b)|(?<open>\()|(?<close>\))' +
        "|(?<gitc>\bgit(?:\.exe)?\s+-C\s+)(?<gitto>`"[^`"]*`"|'[^']*'|[^\s;&|()]+)(?<gitrest>[^;&|()\r\n]*)" +
        "|(?<![\w.\\/`$:*-])(?<path>(?:[A-Za-z]:)?(?:[\w.-]*[\\/])*$name)(?![\w-]|\.\w)"
    return [regex]::Replace($Text, $pattern, {
        param($m)
        if ($m.Groups['cd'].Success) {
            if ($m.Groups['verb'].Value -in @('pushd', 'Push-Location')) { $state.Stack.Push($state.Folder) }
            $state.Folder = Resolve-GuardPath $state.Folder $m.Groups['to'].Value
            if ("$($state.Folder)/".StartsWith("$($HarnessPaths.Input)/", [System.StringComparison]::OrdinalIgnoreCase)) {
                $quote = if ($m.Groups['to'].Value -match '^["'']') { $m.Groups['to'].Value.Substring(0, 1) } else { '' } # no new quotes: this may be inside others
                return $m.Groups['cd'].Value + $quote + $state.Folder + $quote
            }
            return $m.Value
        }
        if ($m.Groups['open'].Success) { $state.Stack.Push($state.Folder); return $m.Value }
        if ($m.Groups['pop'].Success -or $m.Groups['close'].Success) { if ($state.Stack.Count -gt 0) { $state.Folder = $state.Stack.Pop() }; return $m.Value }
        if ($m.Groups['gitc'].Success) {
            $in = Resolve-GuardPath $state.Folder $m.Groups['gitto'].Value
            $rest = [regex]::Replace($m.Groups['gitrest'].Value, "(?i)(?<=\s[`"']?)[^\s`"']*$name(?![\w-]|\.\w)", { param($r) if ((Resolve-GuardPath $in $r.Value) -ieq $HarnessPaths.Input) { $HarnessPaths.Input } else { $r.Value } })
            return $m.Groups['gitc'].Value + $m.Groups['gitto'].Value + $rest
        }
        if ((Resolve-GuardPath $state.Folder $m.Groups['path'].Value) -ieq $HarnessPaths.Input) { return $HarnessPaths.Input }
        return $m.Value
    })
}

# True when a path or wildcard names a parent of the folder, or reaches into the folder with a wildcard: 'docs',
# 'docs/*', 'docs/in*'. The repository root does not count: '*' and '.' are used for too much other work.
function Test-CoversInput {
    param([string]$Folder, [string]$Path)
    $resolved = Resolve-GuardPath $Folder $Path
    if ($resolved -eq '' -or $resolved.StartsWith('/')) { return $false }
    $own = $HarnessPaths.Input -split '/'
    $parts = $resolved -split '/'
    for ($i = 0; $i -lt [Math]::Min($own.Count, $parts.Count); $i++) {
        try { if ($own[$i] -notlike $parts[$i]) { return $false } } catch { return $false }
    }
    return $true
}

# Commands that delete, move or replace a parent of the folder, so the documents with it: 'rm -rf docs', 'git mv docs old'.
# Commands that only add to the parent ('cp a.md docs/') or change other parts of it ('rm docs/*.md') are fine.
function Test-CommandCoversInput {
    param([string]$Command)
    if (-not $HarnessPaths.Input.Contains('/')) { return $false }
    $remove = '^(rm|rmdir|rd|del|erase|ri|shred|Remove-Item)$'
    $move = '^(mv|move|mi|ren|rename|rni|Move-Item|Rename-Item)$'
    $edit = '^(sed|perl)$'
    $write = '^(tee|Tee-Object|truncate|touch|shred|Set-Content|sc|Add-Content|ac|Clear-Content|clc|Out-File)$'
    $copy = '^(cp|copy|cpi|xcopy|rsync|install|ln|Copy-Item)$'

    $text = (Expand-ShellCommand $Command).Replace('{}', '_')
    foreach ($call in [regex]::Matches($text, '(?i)(?:rmtree|rmSync|rmdirSync|removedirs|os\.rename|os\.replace|shutil\.move|renameSync|Directory\]::(?:Delete|Move))\w*\(\s*["'']([^"'']+)["'']')) {
        if (Test-CoversInput '' $call.Groups[1].Value) { return $true }
    }
    foreach ($target in [regex]::Matches($text, '(?<![\d&=-])>>?\s*["'']?([^\s;&|()"'']*[*?][^\s;&|()"'']*)')) { if (Test-CoversInput '' $target.Groups[1].Value) { return $true } }
    # Separators inside quotes do not end a command; '{a,b}' is a choice of names, '${x}' a variable
    $text = [regex]::Replace($text, '"[^"]*"|''[^'']*''', { param($m) $m.Value -replace '[;&|(){}\r\n]', '_' })
    $text = $text -replace '\$\{(\w+)\}', '$$$1' -replace '\{[^\s{}]*,[^\s{}]*\}', '*' -replace '\\[();]', ' ' -replace '\d?>>?\s*["'']?(\$\w+)["'']?(?=[\s;|)}]|$)', ' | tee $1 ' -replace '\d?>>?\s*(?:&\d|[^\s;&|()]+)', ' '

    $folder = ''
    $stack = New-Object System.Collections.Stack
    $listed = $false # an earlier stage of this pipeline listed the parent
    $blocks = New-Object System.Collections.Stack # for each open '{': whether it runs once for each file of the parent
    $loopNames = @('_', 'PSItem')
    $outer = New-Object System.Collections.Stack # for each open '{': whether the pipeline around it listed the parent
    $changer = $false # 'rm $(...)', 'Remove-Item (...)': the parentheses name the files to change
    $changing = $false
    foreach ($piece in [regex]::Split($text, '(\r?\n|;|&&|\|\||\||&|[(){}])')) {
        if ($piece -eq '{') { $blocks.Push($listed -or ($blocks.Count -gt 0 -and $blocks.Peek())); $outer.Push($listed); $listed = $false; continue }
        if ($piece -eq '}') { if ($blocks.Count -gt 0) { $null = $blocks.Pop(); $listed = $outer.Pop() } else { $listed = $false }; continue }
        if ($piece -match '^(\r?\n|;|&&|\|\||&)$') { $listed = $false; $changer = $false; continue }
        $current = $listed -or ($blocks.Count -gt 0 -and $blocks.Peek()) # '$_' is a file of the parent
        if ($piece -eq '(') { $stack.Push($folder); $changing = $changer; continue }
        if ($piece -eq ')') { if ($changing -and $listed) { return $true }; $changing = $false; if ($stack.Count -gt 0) { $folder = $stack.Pop() }; continue }
        $words = @([regex]::Matches($piece, '(?:"[^"]*"|''[^'']*''|[^\s"''])+') | ForEach-Object { $_.Value })
        $first = 0
        while ($first -lt $words.Count -and $words[$first] -match '^(sudo|command|env|exec|nohup|time|then|do|else|if|!|\w+=.*)$') { $first++ }
        if ($first -gt 0) { $words = @(if ($first -lt $words.Count) { $words[$first..($words.Count - 1)] }) }
        if ($words.Count -gt 2 -and $words[0] -match '^cmd(\.exe)?$' -and $words[1] -ieq '/c') { $words = @($words | Select-Object -Skip 2) }
        if ($words.Count -eq 0) { continue }

        # 'for f in docs/*' and 'foreach ($f in Get-ChildItem docs)': the variable stands for the parent's content
        if ($piece -match '^\s*(?:for\s+)?\$?(?<name>\w+)\s+in\s+(?<list>.+)$') {
            $name = $Matches['name']
            if (@(($Matches['list'] -split '\s+') | Where-Object { $_ -and (Test-CoversInput $folder $_) }).Count -gt 0) { $loopNames += $name }
            continue
        }
        $verb = ($words[0].Trim('"', "'") -split '[\\/]')[-1] -replace '\.exe$', ''
        $rest = @($words | Select-Object -Skip 1)
        $flags = @($rest | Where-Object { $_ -match '^-' })
        # PowerShell lists: 'Remove-Item src,docs'
        $paths = @($rest | Where-Object { $_ -notmatch '^-' } | ForEach-Object { [regex]::Matches($_, '(?:"[^"]*"|''[^'']*''|[^,"''])+') } | ForEach-Object { $_.Value })
        $covers = { param($List) @($List | Where-Object { (Test-CoversInput $folder $_) -or ($_ -match '^["'']?\$(\w+)(\.FullName|\.PSPath)?["'']?$' -and $loopNames -contains $Matches[1] -and ($current -or $Matches[1] -notin @('_', 'PSItem'))) }).Count -gt 0 }

        if ($verb -match '^(cd|pushd|chdir|sl|Set-Location|Push-Location)$') {
            if ($verb -in @('pushd', 'Push-Location')) { $stack.Push($folder) }
            $folder = if ($paths.Count -gt 0) { Resolve-GuardPath $folder $paths[-1] } else { '/~' }
            continue
        }
        if ($verb -in @('popd', 'Pop-Location')) { if ($stack.Count -gt 0) { $folder = $stack.Pop() }; continue }

        $changer = $verb -match $remove -or $verb -match $move -or ($verb -match $edit -and $piece -cmatch '\s(?:-\w*i|--in-place)')
        # '(Get-ChildItem docs).Delete()', '... | ForEach-Object { $_.Delete() }', '... | % Delete'
        if ($words[0] -match '^(?:\$(?<name>\w+))?\.(?:Delete|MoveTo)$' -and $(if ($Matches['name']) { $current -and $loopNames -contains $Matches['name'] } else { $listed })) { return $true }
        if ($listed -and $verb -match '^(%|foreach|ForEach-Object)$' -and $piece -match '\s(?:Delete|MoveTo)\b') { return $true }

        if ($verb -match $remove) {
            if ((& $covers $paths) -or ($listed -and $paths.Count -eq 0)) { return $true }
        } elseif ($verb -match $move -or ($verb -eq 'git' -and $rest -contains 'mv')) {
            $sources = @($paths | Where-Object { $_ -notin @('mv') })
            $named = [regex]::Match($piece, '(?i)\s(?:-Destination|-NewName|-t|--target-directory)[\s=]+(\S+)')
            if ($named.Success) { $sources = @($sources | Where-Object { $_ -ne $named.Groups[1].Value }) }
            elseif ($sources.Count -gt 1) { $sources = @($sources | Select-Object -SkipLast 1) }
            if ((& $covers $sources) -or ($listed -and $verb -match $move -and $sources.Count -le 1)) { return $true }
        } elseif ($verb -match $edit) {
            if ($piece -cmatch '\s(?:-\w*i|--in-place)' -and (& $covers $paths)) { return $true }
        } elseif ($verb -match $write) {
            # The parent itself is a folder, so only a wildcard or a loop over its files writes to documents
            if ($verb -match '^(Clear-Content|clc)$' -and $listed -and $paths.Count -eq 0) { return $true }
            $targets = $paths
            if ($verb -match '-Content$|^(sc|ac|clc|Out-File)$') {
                $named = [regex]::Match($piece, '(?i)\s-(?:(?:Literal|File)?Path)\s+(\S+)')
                $targets = if ($named.Success) { @($named.Groups[1].Value -split ',') } elseif ($verb -match '^(Clear-Content|clc)$') { $paths } else { @($paths | Select-Object -First 1) }
            }
            if (& $covers @($targets | Where-Object { $_ -match '[*?$]' })) { return $true }
        } elseif ($verb -match $copy -and $piece -match '[*?]') {
            $named = [regex]::Match($piece, '(?i)\s(?:-Destination|-t|--target-directory)[\s=]+(\S+)')
            $target = if ($named.Success) { $named.Groups[1].Value } elseif ($paths.Count -gt 1) { $paths[-1] } else { '' }
            if ($target -match '[*?]' -and (& $covers @($target))) { return $true }
        } elseif ($verb -match '^(chmod|chown)$') {
            if (($flags -cmatch '^(-\w*R\w*|--recursive)$') -and (& $covers $paths)) { return $true }
        } elseif ($verb -eq 'find') {
            $changes = $piece -match '\s-delete\b' -or $piece -match '\s-(?:exec|execdir|ok|okdir)\s+(?:\S*/)?(?:rm|rmdir|mv|shred|truncate|unlink|sed\s(?:.*\s)?-\w*i|perl\s(?:.*\s)?-\w*i)'
            $starts = @(foreach ($word in $rest) { if ($word -match '^[-!]') { break }; $word })
            $spares = $piece -match '(?:-not|!)\s+-i?(?:path|wholename)\s+\S*01_Input|-i?(?:path|wholename)\s+\S*01_Input\S*\s+-prune\b'
            # 'find . -path './docs/*' -delete'
            $starts += @([regex]::Matches($piece, '(?<!(?:-not|!)\s+)-i?(?:path|wholename)\s+(\S+)') | ForEach-Object { $_.Groups[1].Value })
            if (-not $spares -and (& $covers $starts)) { if ($changes) { return $true }; $listed = $true }
        } elseif ($verb -match '^(ls|dir|gci|gi|Get-ChildItem|Get-Item)$') {
            if (& $covers $paths) { $listed = $true }
        } elseif ($verb -match '^(grep|rg)$') {
            if (& $covers @($paths | Select-Object -Skip 1)) { $listed = $true }
        } elseif ($verb -eq 'git' -and $piece -match '\bgit(?:\.exe)?(?:\s+-C\s+(?<at>\S+))?\s+(?<sub>ls-files|grep|diff)\s(?<args>.*)$') {
            $sub = $Matches['sub']; $at = if ($Matches['at']) { Resolve-GuardPath $folder $Matches['at'] } else { $folder }
            $before, $behind = $Matches['args'] -split '(?:^|\s)--(?:\s|$)', 2
            $names = @("$before" -split '\s+' | Where-Object { $_ -and $_ -notmatch '^-' })
            if ($sub -eq 'grep' -and $before -notmatch '(?:^|\s)-\w*e\s') { $names = @($names | Select-Object -Skip 1) } # the text to look for
            $names += @("$behind" -split '\s+' | Where-Object { $_ })
            if (@($names | Where-Object { Test-CoversInput $at $_ }).Count -gt 0) { $listed = $true }
        } elseif ($verb -eq 'xargs') {
            if ($listed -and @($rest | Where-Object { $_ -match $remove -or $_ -match $move -or $_ -match '(^|/)(rm|mv|shred|truncate|unlink)$' }).Count -gt 0) { return $true }
            if ($listed -and @($rest | Where-Object { $_ -match $edit }).Count -gt 0 -and $piece -match '\s-\w*i') { return $true }
        } elseif ($verb -eq 'rsync') {
            if ($piece -match '\s--delete' -and $paths.Count -gt 0 -and (& $covers @($paths[-1]))) { return $true }
            if ($piece -match '\s--remove-source-files\b' -and (& $covers @($paths | Select-Object -First ([Math]::Max(0, $paths.Count - 1))))) { return $true }
        } elseif ($verb -eq 'robocopy') {
            $folders = @($paths | Where-Object { $_ -notmatch '^/[A-Za-z]+(:\S*)?$' })
            if ($piece -match '\s/(MIR|PURGE)\b' -and $folders.Count -gt 1 -and (& $covers @($folders[1]))) { return $true }
            if ($piece -match '\s/MOVE?\b' -and $folders.Count -gt 0 -and (& $covers @($folders[0]))) { return $true }
        } elseif ($verb -eq 'git' -and $piece -match '^\s*(?:\S+\s+)*?git(?:\.exe)?(?<global>(?:\s+-[Cc]\s+\S+|\s+--[\w-]+(?:=\S+)?)*)\s+(?<sub>rm|checkout|restore)(?<args>\s.*)$') {
            $sub = $Matches['sub']; $arguments = $Matches['args']
            $at = $folder
            foreach ($option in [regex]::Matches($Matches['global'], '\s-C\s+(\S+)')) { $at = Resolve-GuardPath $at $option.Groups[1].Value }
            $named = @($arguments -split '\s+' | Where-Object { $_ -and $_ -notmatch '^-' })
            $hit = @($named | Where-Object { Test-CoversInput $at $_ }).Count -gt 0
            # Taking the folder from another commit changes committed documents too; without one, see Get-CommandDiscards
            $fromCommit = if ($sub -eq 'restore') { $arguments -cmatch '\s(-s|--source)[\s=]*\S' } else { $named.Count -gt 1 -and $arguments -cnotmatch '\s(-b|-B|--orphan)\s' -and -not (Test-CoversInput $at $named[0]) }
            if ($hit -and ($sub -eq 'rm' -or $fromCommit)) { return $true }
        }
    }
    return $false
}

function Test-InputPath {
    param([string]$TargetPath)
    if ($HarnessPaths.Input.Contains('/') -and $TargetPath -match '(^|[\\/])\.{1,2}[\\/]') {
        $resolved = (Resolve-GuardPath '' $TargetPath) -replace '^/', ''
        return ((ConvertTo-GuardText $resolved) -imatch '(^|/)01_Input(/|$)')
    }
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
    # What a 'cd $(...)' runs itself; Convert-GuardSyntax leaves only the folder of it
    foreach ($inner in [regex]::Matches($Command, "(?i)(?<![\w./\\-])(?:cd|pushd|chdir|sl|Set-Location|Push-Location)\s+[`"']?$guardParentheses")) {
        if (Test-CommandWritesInput $inner.Groups['in'].Value) { return $true }
    }
    $Command = ConvertTo-GuardText (Convert-GuardSyntax $Command)
    if (Test-CommandCoversInput $Command) { return $true }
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
        $document = "[`"']?\`$\{?$($loop.Groups['var'].Value)\}?[`"']?(?=[\s;]|$)"
        if ($loop.Groups['body'].Value -imatch "(?:^|[;&|\r\n])\s*(?:$mutate)\s+(?:-\S+\s+|\d+\w?\s+|[ugoa]*\+[rwxX]+\s+)*$document" -or
            $loop.Groups['body'].Value -imatch "(?:^|[;&|\r\n])\s*(?:sed|perl)\s(?:[^;\r\n]*\s)?-\w*i[^;\r\n]*\s$document" -or
            $loop.Groups['body'].Value -imatch "(?<![\d&=-])>{1,2}\s*$document") { return $true }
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
            if ($stage -imatch "$prefix(?:sed|perl)\s(?:.*\s)?-\w*i") {
                # A plain substitution that only mentions the folder: 'sed -i "s#01_Input#x#" README.md'
                $files = $stage -replace '\s(["'']?)s([#/,@!])(?:(?!\2)[^''"])*\2(?:(?!\2)[^''"])*\2[gIip\d]*\1(?=\s)', ' '
                if ($insideInput -or $files -imatch '01_Input') { return $true }
            }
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
    $Command = Expand-ShellCommand (ConvertTo-GuardText (Convert-GuardSyntax $Command))
    $Command = $Command -replace '(["''])([^\s"'']*)\1', '$2' -replace '"[^"\r\n]*"|''[^''\r\n]*''', 'QUOTED'
    $lost = ''
    foreach ($part in ($Command -split '\r?\n|;|&&|\|\||\||(?<![>&\d])&(?![>&\d])|[(){}]')) {
        if ($part -cnotmatch '^\s*(?:(?:sudo|command|env|exec|time|then|do|else|if|!)\s+|\w+=\S*\s+)*git(?:\.exe)?(?:\s+-[Cc]\s+\S+|\s+--[\w-]+(?:=\S+)?)*\s+(?<verb>clean|stash|reset|checkout|switch|restore)(?<rest>\s.*)?$') { continue }
        $verb = $Matches['verb']
        $rest = "$($Matches['rest'])" -replace '\d?>.*$', ''
        $paths = @(($rest -creplace '\s(-e|--exclude|-\w*m|--message)[\s=]+\S+', ' ') -split '\s+' | Where-Object { $_ -and $_ -notmatch '^-' })
        # A parent of the folder counts like the whole repository
        $nested = $HarnessPaths.Input.Contains('/')
        $wholeTree = @($paths | Where-Object { $_ -match '^(\.|\./|:/|(\./|:/)?\*)$' -or ($nested -and (Test-CoversInput '' $_)) }).Count -gt 0
        $kind = ''
        if ($verb -eq 'clean') {
            if ($rest -cnotmatch '\s(-\w*f\w*|--force)\b' -or $rest -cmatch '\s(-\w*n\w*|--dry-run)\b' -or $rest -match '\s(-e|--exclude)[\s=]*/?01_Input') { continue }
            if ($nested -and @([regex]::Matches($rest, '\s(?:-e|--exclude)[\s=]*/?(\S+)') | Where-Object { Test-CoversInput '' $_.Groups[1].Value }).Count -gt 0) { continue }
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
    $parents = @(if ($HarnessPaths.Input.Contains('/')) { $all = $HarnessPaths.Input -split '/'; for ($i = 1; $i -lt $all.Count; $i++) { '(?:\./)?' + [regex]::Escape(($all[0..($i - 1)] -join '/')) + '[\\/]*\*?' } })
    $added = (@('-A', '--all', '\.', '\./', ':/', '\*', '[^\s;&|]*01_Input[^\s;&|]*') + $parents) -join '|'
    if ($lost -eq 'tracked' -and $Command -cmatch ('(?:^|[;&|({\r\n])\s*git(?:\s+-C\s+\S+)?\s+(?:add|stage)\s(?:[^;&|\r\n]*\s)?(?:' + $added + ')(?=[\s;&|]|$)(?:(?!\bgit\s+commit\b)[\s\S])*\bgit\s[^;&|\r\n]*\b(?:stash|reset|checkout|switch|restore)\b')) { $lost = 'untracked' }
    return $lost
}
