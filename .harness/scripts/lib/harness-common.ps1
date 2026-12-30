<#
.SYNOPSIS
    Shared helpers for the harness scripts (dot-source this file; do not run it directly).
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>

if (-not $HarnessPaths) { . (Join-Path $PSScriptRoot 'harness-paths.ps1') }

# True while the project has not filled in its name. With -BaseRefs, the base branch must agree, so a branch
# cannot switch the gates off by putting the placeholder back. A base without the file is a first installation.
function Test-TemplateMode {
    param([string]$Root, [string[]]$BaseRefs = @())
    $overviewPath = Join-Path $Root $HarnessPaths.Overview
    if (-not (Test-Path $overviewPath)) { return $false }
    $raw = Get-Content -Path $overviewPath -Raw -Encoding UTF8
    if ($raw -notmatch '<Project Name>') { return $false }
    $found = $false
    foreach ($ref in $BaseRefs) {
        if ([string]::IsNullOrWhiteSpace($ref)) { continue }
        $null = Invoke-GitQuiet -C $Root rev-parse --verify "$ref^{commit}"
        if ($LASTEXITCODE -ne 0) { continue }
        $found = $true
        $base = @(Invoke-GitQuiet -C $Root show "${ref}:$($HarnessPaths.Overview)") -join "`n"
        if ($LASTEXITCODE -eq 0 -and $base -notmatch '<Project Name>') { return $false }
    }
    if ($BaseRefs.Count -gt 0 -and -not $found) {
        # No base branch to ask (e.g. mainBranch not configured yet): look at the earlier versions on this branch
        foreach ($sha in @(Invoke-GitQuiet -C $Root log --format=%H HEAD '--' $HarnessPaths.Overview)) {
            $old = @(Invoke-GitQuiet -C $Root show "${sha}:$($HarnessPaths.Overview)") -join "`n"
            if ($LASTEXITCODE -eq 0 -and $old -notmatch '<Project Name>') { return $false }
        }
    }
    return $true
}

function Clean-YamlScalar {
    param([string]$Val)
    if ($null -eq $Val) { return '' }
    $v = $Val.Trim()
    # Quoted scalar: take the content up to the closing quote (a trailing comment may follow)
    if ($v -match '^"([^"]*)"\s*(#.*)?$' -or $v -match "^'([^']*)'\s*(#.*)?$") {
        return $Matches[1].Trim()
    }
    if ($v.StartsWith('#')) { return '' }
    $hashIdx = $v.IndexOf(' #')
    if ($hashIdx -ge 0) { $v = $v.Substring(0, $hashIdx).Trim() }
    $v = $v.Trim('"').Trim("'")
    if ($v -ieq 'null' -or $v -eq '~') { return '' }
    return $v
}

# The status in the frontmatter of a handoff, quoted or with a comment behind it; '' when there is none
function Get-HandoffStatus {
    param([string]$Text)
    if ($Text -notmatch '(?s)\A---\r?\n(.*?)\r?\n---') { return '' }
    if ($Matches[1] -notmatch '(?m)^status\s*:\s*(.*)$') { return '' }
    return (Clean-YamlScalar -Val $Matches[1])
}

# Reads the YAML frontmatter of a handoff; $null when there is none. Only plain keys are read: a quoted key counts as missing.
function Parse-HandoffFrontmatter {
    param([string]$Content)
    if ($Content -notmatch '(?s)\A---\r?\n(.*?)\r?\n---') {
        return $null
    }

    $meta = @{
        verification   = @{ commit = ''; preflight = '' }
        review_history = (New-Object System.Collections.Generic.List[hashtable])
        owned_paths    = (New-Object System.Collections.Generic.List[string])
        owned_unread   = (New-Object System.Collections.Generic.List[string])
    }

    $yamlBlock = $Matches[1]
    $lines = $yamlBlock -split '\r?\n'
    $section = ''
    $currentReview = $null

    foreach ($line in $lines) {
        if ([string]::IsNullOrWhiteSpace($line) -or $line.TrimStart().StartsWith('#')) {
            continue
        }

        # Renamed in 3.0.0 and not read: the validator reports it, and its patterns authorize nothing
        if ($line -match '^\s*["'']?whitelist["'']?\s*:') {
            $section = 'whitelist_removed'
            $meta['whitelist_removed'] = $true
            continue
        }

        if ($line -match '^([a-zA-Z0-9_]+)\s*:\s*(.*)$') {
            $key = $Matches[1].Trim()
            $rawVal = $Matches[2].Trim()
            $currentReview = $null

            if ($key -eq 'owned_paths') {
                $section = 'owned_paths'
                if ((Clean-YamlScalar -Val $rawVal) -notin @('', '[]')) { $section = 'owned_unread'; $meta['owned_unread'].Add($line.Trim()) }
            } elseif ($key -eq 'verification') {
                $section = 'verification'
            } elseif ($key -eq 'review_history') {
                $section = 'review_history'
            } else {
                $section = ''
                $meta[$key] = Clean-YamlScalar -Val $rawVal
            }
            continue
        }

        if ($section -eq 'owned_paths' -and $line -match '^\s*-\s*(.+)$') {
            $item = Clean-YamlScalar -Val $Matches[1]
            if (-not [string]::IsNullOrWhiteSpace($item)) {
                $meta['owned_paths'].Add($item.Replace('\', '/'))
            }
            continue
        }

        if ($section -eq 'verification' -and $line -match '^\s+([a-zA-Z0-9_]+)\s*:\s*(.*)$') {
            $subKey = $Matches[1].Trim()
            $meta['verification'][$subKey] = Clean-YamlScalar -Val $Matches[2]
            continue
        }

        if ($section -eq 'review_history') {
            if ($line -match '^\s*-\s*([a-zA-Z0-9_]+)\s*:\s*(.*)$') {
                $currentReview = @{}
                $currentReview[$Matches[1].Trim()] = Clean-YamlScalar -Val $Matches[2]
                $meta['review_history'].Add($currentReview)
                continue
            }
            if ($null -ne $currentReview -and $line -match '^\s+([a-zA-Z0-9_]+)\s*:\s*(.*)$') {
                $currentReview[$Matches[1].Trim()] = Clean-YamlScalar -Val $Matches[2]
                continue
            }
        }

        # Nothing above reads this line. In or after owned_paths it must not pass silently: the patterns below it may belong
        # to something else, so they authorize nothing. Elsewhere a key in the first column ends the section.
        if ($section -in @('owned_paths', 'owned_unread')) {
            $section = 'owned_unread'
            $meta['owned_unread'].Add($line.Trim())
        } elseif ($line -match '^[^\s-]') {
            $section = ''
        }
    }

    if ([string]::IsNullOrWhiteSpace($meta['verification']['preflight']) -and $meta.ContainsKey('preflight')) {
        $meta['verification']['preflight'] = $meta['preflight']
    }

    return $meta
}

# Why the owned_paths of a parsed handoff cannot be used; nothing when they can
function Get-OwnedPathsProblems {
    param([hashtable]$Meta)
    if ($Meta['whitelist_removed']) {
        "The key 'whitelist' was renamed to 'owned_paths' in 3.0.0 and is no longer read, so it authorizes nothing. Rename the key; the patterns stay the same."
    }
    if ($Meta['owned_unread'].Count -gt 0) {
        "owned_paths: '$($Meta['owned_unread'] -join "', '")' cannot be read, so it authorizes nothing. Write one pattern per line as '  - `"src/module/**`"' and start other keys in the first column, without quotes."
    } elseif ($Meta['owned_paths'].Count -eq 0 -and -not $Meta['whitelist_removed']) {
        'owned_paths cannot be empty.'
    }
}

# True for a date that exists, as YYYY-MM-DD
function Test-IsoDate {
    param([string]$Val)
    $date = [datetime]::MinValue
    return [datetime]::TryParseExact($Val, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$date)
}

# Checkboxes of a handoff. Done and Open: '- [x] **AC1**' at the start of a line, anywhere in the file.
# OtherOpen: every other box inside an Acceptance Criteria section that is not checked, e.g. indented, not bold, with
# another bullet, '[~]', or '[TODO] **AC2**'. Outside that section other boxes are notes, e.g. in a session checkpoint.
# Code blocks are not recognized on purpose: Markdown has too many forms of them, and a wrong guess would hide an open
# box. So boxes inside them count, and a '# comment' in one never ends the section: a numbered section, as in the
# templates, ends only at the next numbered heading of its level or above.
function Get-AcCounts {
    param([string]$Text)
    $standard = '(?m)^-\s*\[ \]\s*\*\*AC'
    $bullet = '(?:[-*+]|\w{1,3}[.)])\s*'
    $box = "^[\s>]*(?:(?:$bullet)+\[(?:\s*|[^\w\]])\](?!\()|\[\s+\](?!\()|(?:$bullet)*\[(?!\s*x\s*\])[^\]]*\]\s*\*\*AC)"
    $otherOpen = 0
    $level = 0 # of the heading of the section we are in; 0 = outside
    $numbered = $false
    foreach ($line in ($Text -split '\r?\n')) {
        if ($line -match '^(#{2,6})\s+(\d+[.)])?(.*)$') { # level 1 is the title of the task
            $depth = $Matches[1].Length
            $hasNumber = [bool]$Matches[2]
            $isAc = $Matches[3] -match 'Acceptance Criteria'
            if ($level -and $depth -le $level -and ($hasNumber -or -not $numbered)) { $level = 0 }
            if (-not $level -and $isAc) { $level = $depth; $numbered = $hasNumber }
        }
        if ($level -and $line -notmatch $standard -and $line -match $box) { $otherOpen++ }
    }
    return @{
        Done      = [regex]::Matches($Text, '(?m)^-\s*\[[xX]\]\s*\*\*AC').Count
        Open      = [regex]::Matches($Text, $standard).Count
        OtherOpen = $otherOpen
    }
}

# The JSON that Claude Code sends to a hook. It is UTF-8, but [Console]::In would decode it with the code page of
# Windows, so a folder name such as 'Du an' with Vietnamese accents would no longer exist. Throws on empty or invalid JSON.
function Read-HookPayload {
    $reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), (New-Object System.Text.UTF8Encoding $false))
    $payload = $reader.ReadToEnd() | ConvertFrom-Json -ErrorAction Stop
    if ($null -eq $payload) { throw 'The hook received no data.' }
    return $payload
}

# Handoff statuses that end a task without approval
$HarnessClosedStatuses = @('FAILED', 'CANCELLED')
# Statuses without a verified commit: such a handoff may be added or edited next to a verified task
$HarnessUnverifiedStatuses = @('PENDING', 'IN_PROGRESS', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE') + $HarnessClosedStatuses

# A task in one of these statuses holds the files of its owned_paths: no other task may change them
$HarnessHoldingStatuses = @('IN_PROGRESS', 'READY_FOR_REVIEW', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE', 'REVIEW_PASSED')
# Allowed status changes, one per commit. '' = a new handoff. Every open status may also become CANCELLED.
# REVIEW_PASSED and APPROVED go back when the verification became stale.
$HarnessTransitions = @{
    ''                  = @('PENDING', 'IN_PROGRESS', 'READY_FOR_REVIEW', 'BLOCKED_RESCOPE', 'FAILED')
    'PENDING'           = @('IN_PROGRESS')
    'IN_PROGRESS'       = @('PENDING', 'READY_FOR_REVIEW')
    'READY_FOR_REVIEW'  = @('IN_PROGRESS', 'REVIEW_PASSED', 'CHANGES_REQUESTED', 'BLOCKED_RESCOPE')
    'CHANGES_REQUESTED' = @('IN_PROGRESS', 'READY_FOR_REVIEW', 'BLOCKED_RESCOPE')
    'REVIEW_PASSED'     = @('APPROVED', 'IN_PROGRESS', 'READY_FOR_REVIEW')
    'APPROVED'          = @('IN_PROGRESS', 'READY_FOR_REVIEW')
    'BLOCKED_RESCOPE'   = @('FAILED')
}

# Planning and reporting artifacts: a diff containing only these needs no task handoff.
# Handoff templates are part of the harness, not planning artifacts.
$HarnessPlanningRegex = "^($($HarnessPathRegex.Progress)`$|$($HarnessPathRegex.Handoffs)/(?!(.*/)?_TEMPLATE-)|$($HarnessPathRegex.Decisions)/|$($HarnessPathRegex.Plans)/(?!_TEMPLATE-)|$($HarnessPathRegex.Features)`$|$($HarnessPathRegex.Output)/)"

# Reads .harness/config.json. A missing file yields defaults; invalid JSON or an invalid pattern throws.
function Get-HarnessConfig {
    param([string]$Root)
    $validRoles = @('@arch', '@be', '@db', '@qa', '@sec', '@doc', '@fe', '@ops')
    $config = @{
        mainBranch    = 'main'
        lintCommand   = ''
        buildCommand  = ''
        testCommand   = ''
        e2eCommand    = ''
        highRiskPaths = @()
        enabledRoles  = @('@arch', '@be', '@fe', '@qa')
        releaseMode   = 'ask'
    }
    $configPath = Join-Path $Root $HarnessPaths.Config
    if (-not (Test-Path $configPath)) { return $config }

    try {
        $json = Get-Content -Path $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        throw "$($HarnessPaths.Config) is not valid JSON: $_"
    }
    foreach ($key in @('mainBranch', 'lintCommand', 'buildCommand', 'testCommand', 'e2eCommand')) {
        if ($json.PSObject.Properties[$key] -and -not [string]::IsNullOrWhiteSpace($json.$key)) {
            $config[$key] = ([string]$json.$key).Trim()
        }
    }
    if ($json.PSObject.Properties['releaseMode']) {
        $config.releaseMode = "$($json.releaseMode)".Trim().ToLowerInvariant()
        if ($config.releaseMode -notin @('ask', 'auto')) { throw "$($HarnessPaths.Config): releaseMode must be 'ask' or 'auto', not '$($json.releaseMode)'" }
    }
    if ($json.PSObject.Properties['enabledRoles']) {
        $roles = @($json.enabledRoles | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { "$_".Trim().ToLowerInvariant() } | Select-Object -Unique)
        foreach ($r in $roles) {
            if ($validRoles -notcontains $r) { throw "$($HarnessPaths.Config): unknown role in enabledRoles: '$r' (valid: $($validRoles -join ', '))" }
        }
        foreach ($required in @('@arch', '@qa')) {
            if ($roles -notcontains $required) { throw "$($HarnessPaths.Config): enabledRoles cannot disable '$required'." }
        }
        $config.enabledRoles = $roles
    }
    if ($json.PSObject.Properties['highRiskPaths']) {
        $config.highRiskPaths = @($json.highRiskPaths | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        foreach ($pattern in $config.highRiskPaths) {
            try { $null = [regex]::new($pattern) } catch { throw "$($HarnessPaths.Config): invalid regex in highRiskPaths: '$pattern'" }
        }
    }
    return $config
}

# Runs git without stderr. With $ErrorActionPreference = 'Stop', Windows PowerShell 5.1 turns redirected
# native stderr into a terminating error; the function-local 'Continue' prevents that.
# Callers read $LASTEXITCODE. Do not pass a bare '--' argument: PowerShell consumes it.
# File names come back as readable UTF-8 (git's quoting off, console decoding set for this call only).
function Invoke-GitQuiet {
    $ErrorActionPreference = 'Continue'
    $previous = $null
    try {
        if ([Console]::OutputEncoding.CodePage -ne 65001) {
            $previous = [Console]::OutputEncoding
            [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
        }
    } catch { $previous = $null }
    try { & git -c core.quotepath=off @args 2>$null }
    finally { if ($previous) { try { [Console]::OutputEncoding = $previous } catch { } } }
}

function Resolve-CompareRef {
    param([string]$Root, [string]$RefName)
    if ([string]::IsNullOrWhiteSpace($RefName)) { return '' }
    $null = Invoke-GitQuiet -C $Root rev-parse --verify "$RefName^{commit}"
    if ($LASTEXITCODE -ne 0) {
        return $null
    }
    $mb = (Invoke-GitQuiet -C $Root merge-base $RefName HEAD)
    if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($mb)) {
        return $mb.Trim()
    }
    return $RefName
}

# Resolves a branch name via both 'origin/<name>' and '<name>', keeping the merge-base closest to HEAD
# (either copy may be stale). Returns $null when neither exists.
function Resolve-BranchCompareRef {
    param([string]$Root, [string]$Branch)
    $best = $null
    foreach ($candidate in @("origin/$Branch", $Branch)) {
        $mb = Resolve-CompareRef -Root $Root -RefName $candidate
        if ($null -eq $mb) { continue }
        if ($null -eq $best) { $best = $mb; continue }
        $null = Invoke-GitQuiet -C $Root merge-base --is-ancestor $best $mb
        if ($LASTEXITCODE -eq 0) { $best = $mb }
    }
    return $best
}

# A recorded commit must be a real commit ID: a branch name or 'HEAD~1' would move along with later edits.
function Test-CommitId {
    param([string]$Root, [string]$Sha)
    if ($Sha -notmatch '^[0-9a-fA-F]{7,40}$') { return $false }
    $full = "$(Invoke-GitQuiet -C $Root rev-parse --verify "$Sha^{commit}")".Trim()
    return ($LASTEXITCODE -eq 0 -and $full.StartsWith($Sha, [System.StringComparison]::OrdinalIgnoreCase))
}

# Files changed since the verified commit (committed or not) that need a new verification.
# Not stale: -Allowed, .harness/state/progress.md, docs/inputs/, and files that only came in by merging the base branch
# (same content as the base, and not part of what the task itself had changed at the verified commit).
# Stale as well: merged files that were put back to an older version, which undoes the work of another task.
# -CompareRef must come from -BaseRef or mainBranch, never from the handoff, which could name its own branch.
function Get-StalePaths {
    param([string]$Root, [string]$Commit, [string]$CompareRef, [string[]]$Allowed = @())
    $untracked = @(Invoke-GitQuiet -C $Root ls-files --others --exclude-standard)
    $changed = @(Invoke-GitQuiet -C $Root diff --name-only --no-renames $Commit) + $untracked
    $ownOrDifferent = $null
    if ($CompareRef) {
        $fork = Invoke-GitQuiet -C $Root merge-base $CompareRef $Commit
        if ($LASTEXITCODE -eq 0 -and $fork) {
            $different = @(Invoke-GitQuiet -C $Root diff --name-only --no-renames $CompareRef)
            $merged = @(Invoke-GitQuiet -C $Root diff --name-only --no-renames $fork $CompareRef)
            $changed += @($merged | Where-Object { $different -contains $_ })
            $ownOrDifferent = $different + $untracked + @(Invoke-GitQuiet -C $Root diff --name-only --no-renames $fork $Commit)
        }
    }
    foreach ($entry in @($changed | Where-Object { $_ } | Sort-Object -Unique)) {
        $p = $entry.Trim('"').Replace('\', '/')
        if ($p -ieq $HarnessPaths.Progress -or $p -imatch "^$($HarnessPathRegex.Input)/" -or $Allowed -contains $p) { continue }
        if ($null -ne $ownOrDifferent -and $ownOrDifferent -notcontains $entry) { continue }
        $p
    }
}

# Code of the child process that runs one command, passed in $env:HARNESS_COMMAND.
# It may only add a failure, never turn one into a success: a tool can also report it with $host.SetShouldExit(n).
# - SetShouldExit instead of 'exit': 'exit' drops tables of objects that are not printed yet.
# - 'finally' and 'foreach': 'break' in the command must not skip the last check.
# - A script or tool that ends with a multiple of 256 gives 1: Linux keeps only the low 8 bits, so 256 would arrive as 0.
#   Known limit: 'exit 256' or $host.SetShouldExit(256) in the command itself still arrives as 0 on Linux.
# No double quotes in this text: Windows PowerShell removes them when it starts a program.
$HarnessIsolatedRunner = @'
$ErrorActionPreference = 'Stop'
$global:LASTEXITCODE = 0
$HARNESS_COMMAND = $env:HARNESS_COMMAND
$env:HARNESS_COMMAND = $null
try {
    foreach ($once in 1) {
        try { Invoke-Expression $HARNESS_COMMAND } catch { Write-Host ([string]$_) -ForegroundColor Red; $global:LASTEXITCODE = 1 }
    }
} finally {
    if ($global:LASTEXITCODE -ne 0) { $host.SetShouldExit($(if ($global:LASTEXITCODE % 256) { $global:LASTEXITCODE } else { 1 })) }
}
'@

# 'src\billing\', './src/billing' and 'src//billing' are the same prefix: 'src/billing'. '' = the whole repository.
# Windows ignores dots and spaces at the end of a folder name, so they are dropped too.
function Get-NormalizedPrefix {
    param([string]$Prefix)
    return (@($Prefix.Trim().Replace('\', '/') -split '/' | ForEach-Object { $_.TrimEnd('.', ' ') } | Where-Object { $_ }) -join '/')
}

# Case is ignored: on Windows and macOS 'src/A' and 'src/a' are the same folder
function Test-PrefixOverlap {
    param([string]$A, [string]$B)
    if (-not $A -or -not $B) { return $true }
    return ("$A/".StartsWith("$B/", [System.StringComparison]::OrdinalIgnoreCase) -or "$B/".StartsWith("$A/", [System.StringComparison]::OrdinalIgnoreCase))
}

# Runs one command in its own PowerShell process and sets $script:commandExitCode of the calling script. An 'exit', a 'cd',
# or a missing tool in the command can then not stop or change what the caller does after it.
# The output is not piped or captured: a pipe would wait for background processes the command leaves behind.
# -Command with plain text, not -EncodedCommand: that makes Windows PowerShell write CLIXML to a redirected stderr.
function Invoke-IsolatedCommand {
    param([string]$Command)
    # With 'Stop', Windows PowerShell fails on the first stderr line when the caller redirects stderr
    $ErrorActionPreference = 'Continue'
    $previousValue = $env:HARNESS_COMMAND
    # The same PowerShell as this one; from PATH when it is not in $PSHOME (e.g. installed as a .NET tool)
    $name = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh' } else { 'powershell' }
    $shell = @("$name.exe", $name | ForEach-Object { Join-Path $PSHOME $_ } | Where-Object { Test-Path $_ -PathType Leaf }) + $name | Select-Object -First 1
    $script:commandExitCode = 1
    try {
        $env:HARNESS_COMMAND = $Command
        & $shell -NoProfile -NonInteractive -Command $HarnessIsolatedRunner
        $script:commandExitCode = $LASTEXITCODE
    } catch {
        # e.g. the command is longer than the system allows
        Write-Host "$($_.Exception.Message)" -ForegroundColor Red
    } finally {
        $env:HARNESS_COMMAND = $previousValue
    }
}
