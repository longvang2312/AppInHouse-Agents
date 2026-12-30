<#
.SYNOPSIS
    Installs this harness into another Git repository, or updates it there. Run it from a clean checkout of the
    template repository; the same command does both.

    - Harness files are copied and recorded in <target>/.harness-lock (version + hash of each file).
    - On update, a file is replaced only if the project has not edited it. If both sides changed, the project's
      file is kept and the new version is written next to it as '<file>.harness-new' for a manual merge.
    - Project files (.harness/state/progress.md, .harness/config.json, docs/project-overview.md, ...) are created once, never updated.
    - -Mode sets "releaseMode" in the project's .harness/config.json: 'ask' (agents ask before every push and merge)
      or 'auto' (after the user approves the task, agents push, open the PR and merge it once CI passes).
      Without -Mode, a first install asks which one; an update keeps what the project has.
    - Harness files deleted by the project stay deleted. Nothing is committed.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\install.ps1 -Target D:\Projects\MyApp -DryRun
    powershell -ExecutionPolicy Bypass -File .harness\scripts\install.ps1 -Target D:\Projects\MyApp -Mode auto
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Target,

    # Whether agents may push and merge without asking (see above)
    [ValidateSet('ask', 'auto')]
    [string]$Mode,

    # Report what would happen without writing anything
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\harness-paths.ps1')
. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')
$source = $HarnessRoot

$lockName = $HarnessPaths.Lock
$latin1 = [System.Text.Encoding]::GetEncoding(28591)

# Belong to the template repository itself; never copied
$excludePatterns = @('^README\.md$', '^INSTALL\.md$', '^\.gitignore$', '^\.github/skills/\.harness-synced$', "^$($HarnessPathRegex.Scripts)/install\.ps1$", "^$($HarnessPathRegex.Scripts)/tests/install-tests\.ps1$", "^$($HarnessPathRegex.Handoffs)/(?!(.*/)?_TEMPLATE-).*\.md$")
# Belong to the project once created (all of docs/, .harness/config.json, failure-log.md, and .harness/state/ except _TEMPLATE-*)
$seedFiles = @('Config', 'FailureLog', 'Overview', 'TechStack' | ForEach-Object { $HarnessPathRegex[$_] + '$' })
$seedFolders = @('Input', 'Output', 'Runbooks', 'Decisions' | ForEach-Object { $HarnessPathRegex[$_] + '/' }) +
    "$($HarnessPathRegex.State)/(?!(.*/)?_TEMPLATE-)"
$seedPattern = "^($(($seedFiles + $seedFolders) -join '|'))"
$ignoreEntries = @($HarnessPaths.LocalConfig, $HarnessPaths.LocalMcp)

function Stop-Install {
    param([string]$Message)
    Write-Host "[FAIL] $Message" -ForegroundColor Red
    exit 1
}

# File content with LF line endings (one character per byte, so binary content survives unchanged)
function Read-Normalized {
    param([string]$FullPath)
    $text = $latin1.GetString([System.IO.File]::ReadAllBytes($FullPath))
    if ($text.IndexOf([char]0) -ge 0) { return $text }
    return $text.Replace("`r`n", "`n")
}

# Git blob id of the content, so it can be compared with the template's Git history
function Get-BlobId {
    param([string]$Text)
    $body = $latin1.GetBytes($Text)
    $header = $latin1.GetBytes("blob $($body.Length)$([char]0)")
    $sha = [System.Security.Cryptography.SHA1]::Create()
    try {
        return ([System.BitConverter]::ToString($sha.ComputeHash([byte[]]($header + $body)))).Replace('-', '').ToLowerInvariant()
    } finally { $sha.Dispose() }
}

function Write-TargetFile {
    param([string]$RelPath, [string]$Text)
    if ($DryRun) { return }
    $full = Join-Path $Target $RelPath
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $full)
    [System.IO.File]::WriteAllBytes($full, $latin1.GetBytes($Text))
}

# True when the template once shipped exactly this content (repositories created before .harness-lock existed)
function Test-ShippedBefore {
    param([string]$RelPath, [string]$BlobId)
    foreach ($line in @(Invoke-GitQuiet -C $source log --raw --no-abbrev --format= '--' $RelPath)) {
        if ($line -match '^:\d+ \d+ [0-9a-f]+ ([0-9a-f]+) ' -and $Matches[1] -eq $BlobId) { return $true }
    }
    return $false
}

# The config text with releaseMode set; everything else in it stays as it is
function Set-ReleaseMode {
    param([string]$Text, [string]$Value)
    if (-not $Text.Contains('{')) { $Text = "{}`n" } # an empty file
    $existing = [regex]'(?i)("releaseMode"\s*:\s*)("[^"]*"|[\w.-]+)'
    if ($existing.IsMatch($Text)) { return $existing.Replace($Text, ('${1}"' + $Value + '"'), 1) }
    $nl = if ($Text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $comma = if ($Text -match '^[^{]*\{\s*\}') { $nl } else { ',' }
    return ([regex]'\{').Replace($Text, ('{' + $nl + '  "releaseMode": "' + $Value + '"' + $comma), 1)
}

# --- Preconditions ---
if (-not (Test-TemplateMode -Root $source)) { Stop-Install 'Run this script from the harness template repository, not from a project that uses it.' }
if (-not (Test-Path $Target -PathType Container)) { Stop-Install "Target folder not found: $Target" }
$Target = (Resolve-Path $Target).ProviderPath.TrimEnd('\', '/')
if ($Target -ieq $source) { Stop-Install 'Target is the template repository itself.' }
if (-not (Test-Path (Join-Path $Target '.git'))) { Stop-Install "Target is not the root of a Git repository (run 'git init' there first): $Target" }
if (@(Invoke-GitQuiet -C $source status --porcelain).Count -gt 0) { Stop-Install 'The template repository has uncommitted changes. Commit or stash them first.' }
if ((-not $DryRun) -and @(Invoke-GitQuiet -C $Target status --porcelain).Count -gt 0) {
    Stop-Install 'The target repository has uncommitted changes. Commit or stash them first, so the harness changes can be reviewed on their own.'
}

# The project's releaseMode ('' when it has none)
$configName = $HarnessPaths.Config
$configPath = Join-Path $Target $configName
$projectMode = ''
if ($Mode) { $Mode = $Mode.ToLowerInvariant() }
if (Test-Path $configPath) {
    $configText = [System.IO.File]::ReadAllText($configPath)
    if ($configText.Trim()) {
        $config = $null
        try { $config = $configText | ConvertFrom-Json } catch { }
        if ($config -isnot [System.Management.Automation.PSCustomObject]) { Stop-Install "$configName in the target is not a valid JSON object. Fix it first: $configPath" }
        $projectMode = "$($config.releaseMode)".Trim().ToLowerInvariant()
    }
    if (-not $Mode -and $projectMode -notin @('', 'ask', 'auto')) { Stop-Install "$configName in the target has an unknown releaseMode '$projectMode'. Use 'ask' or 'auto', or add -Mode to this command." }
}

# --- Existing lock: "version <v>", "seed <path>", "<blob id> <path>" ---
$version = (Read-Normalized (Join-Path $source $HarnessPaths.Version)).Trim()
$oldVersion = ''
$lockedFiles = @{}
$lockedSeeds = @{}
$lockPath = Join-Path $Target $lockName
if (Test-Path $lockPath) {
    foreach ($line in (Get-Content -Path $lockPath -Encoding UTF8)) {
        if ($line -match '^version (\S+)$') { $oldVersion = $Matches[1] }
        elseif ($line -match '^seed (.+)$') { $lockedSeeds[$Matches[1]] = $true }
        elseif ($line -match '^([0-9a-f]{40}) (.+)$') {
            $lockedId = $Matches[1]
            $lockedRel = $Matches[2]
            # These paths may be deleted below: accept only relative paths with '/' that stay inside the target
            if ($lockedRel -notmatch '\\|^/|^[A-Za-z]:|(^|/)\.\.(/|$)') { $lockedFiles[$lockedRel] = $lockedId }
            else { Write-Host "[WARN] Ignored unsafe path in ${lockName}: $lockedRel" -ForegroundColor Yellow }
        }
    }
    if (-not $oldVersion) { Stop-Install "$lockName is damaged (no version line). Restore it from Git." }
    if ($oldVersion -match '^\D*(\d+)' -and [int64]$Matches[1] -lt 3) {
        Stop-Install "Target has harness $oldVersion (2.x). Upgrading from 2.x to 3.x is not supported; install 3.0.0 fresh or remove the old harness first."
    }
    if ($oldVersion -match '^\d+(\.\d+)+$' -and $version -match '^\d+(\.\d+)+$' -and [version]$oldVersion -gt [version]$version) {
        Stop-Install "Target already has harness $oldVersion, newer than this checkout ($version). Pull the template first."
    }
} else {
    foreach ($oldFile in @('scripts/validate-handoff.ps1', 'harness.config.json')) {
        if (Test-Path -LiteralPath (Join-Path $Target $oldFile)) { Stop-Install "Target appears to have harness 2.x (found $oldFile). Upgrading from 2.x to 3.x is not supported." }
    }
}

$action = if ($oldVersion) { "Update $oldVersion -> $version" } else { "Install $version" }
Write-Host "=== Harness: $action ===$(if ($DryRun) { ' (dry run)' })" -ForegroundColor Cyan
Write-Host "Target: $Target"

# Trap 9: warn if the project already has its own project-overview.md without <Project Name>
$overviewDest = Join-Path $Target $HarnessPaths.Overview
if (-not $oldVersion -and (Test-Path -LiteralPath $overviewDest -PathType Leaf)) {
    if (([System.IO.File]::ReadAllText($overviewDest)) -notmatch '<Project Name>') {
        Write-Host "[WARN] Target already has $($HarnessPaths.Overview) without '<Project Name>': Template Mode will be OFF immediately after install, so CI will require an APPROVED handoff and configured build/test commands on the first PR." -ForegroundColor Yellow
    }
}

$added = @(); $updated = @(); $removed = @(); $kept = @(); $conflicts = @()
$unchanged = 0
$newLock = New-Object System.Collections.Generic.List[string]
$newLock.Add("version $version")
$managed = @{}
$hasInputFolder = Test-Path (Join-Path $Target $HarnessPaths.Input)

foreach ($rel in @(Invoke-GitQuiet -C $source -c core.quotepath=off ls-files)) {
    if (@($excludePatterns | Where-Object { $rel -cmatch $_ }).Count -gt 0) { continue }
    $dest = Join-Path $Target $rel

    if ($rel -cmatch $seedPattern) {
        $newLock.Add("seed $rel")
        # An existing docs/inputs/ is the user's: add nothing to it
        $skip = $hasInputFolder -and $rel -clike "$($HarnessPaths.Input)/*"
        if (-not (Test-Path $dest) -and -not $lockedSeeds.ContainsKey($rel) -and -not $skip) {
            Write-TargetFile $rel (Read-Normalized (Join-Path $source $rel))
            $added += $rel
        }
        continue
    }

    $managed[$rel] = $true
    $newText = Read-Normalized (Join-Path $source $rel)
    $newId = Get-BlobId $newText
    $baseId = $lockedFiles[$rel]
    $newLock.Add("$newId $rel")

    if (-not (Test-Path $dest)) {
        if ($baseId) { $kept += "$rel (deleted by project)"; continue }
        Write-TargetFile $rel $newText
        $added += $rel
        continue
    }
    $currentId = Get-BlobId (Read-Normalized $dest)
    if ($currentId -eq $newId) { $unchanged++; continue }
    if ($baseId -and $newId -eq $baseId) { $kept += "$rel (edited by project)"; continue }
    if ($currentId -eq $baseId -or ((-not $baseId) -and (Test-ShippedBefore $rel $currentId))) {
        Write-TargetFile $rel $newText
        $updated += $rel
    } else {
        Write-TargetFile "$rel.harness-new" $newText
        $conflicts += $rel
    }
}

# Files the harness no longer ships
foreach ($rel in @($lockedFiles.Keys | Sort-Object)) {
    if ($managed.ContainsKey($rel)) { continue }
    $dest = Join-Path $Target $rel
    if (-not (Test-Path $dest)) { continue }
    if ((Get-BlobId (Read-Normalized $dest)) -eq $lockedFiles[$rel]) {
        if (-not $DryRun) { Remove-Item -LiteralPath $dest -Force }
        $removed += $rel
    } else {
        $kept += "$rel (no longer part of the harness, but edited by project)"
    }
}

# releaseMode: the only setting this script writes into an existing .harness/config.json, and only when it was chosen
$configIsNew = $added -contains $configName
$configText = "{}`n"
if ($configIsNew) { $configText = Read-Normalized (Join-Path $source $configName) }
elseif (Test-Path $configPath) { $configText = $latin1.GetString([System.IO.File]::ReadAllBytes($configPath)) }
$chosenMode = $Mode
$modeNote = ''
if (-not $chosenMode -and -not $oldVersion -and -not $projectMode) {
    if ($DryRun) {
        $modeNote = ' (without -Mode, the real run asks you)'
    } elseif ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        Write-Host "`nAfter you approve a finished task, may AI agents push and merge it without asking again?"
        Write-Host '  1. ask  - always ask before every push and merge (recommended)'
        Write-Host '  2. auto - push, open a pull request, and merge it once CI passes'
        try {
            do { $answer = (Read-Host 'Choose 1 or 2 [1]').Trim().ToLowerInvariant() } until ($answer -in @('', '1', '2', 'ask', 'auto'))
            $chosenMode = if ($answer -in @('2', 'auto')) { 'auto' } else { 'ask' }
        } catch { $chosenMode = '' } # started with -NonInteractive
    }
}
$releaseMode = if ($chosenMode) { $chosenMode } elseif ($projectMode) { $projectMode } else { 'ask' }
if ($chosenMode -and $chosenMode -ne $projectMode) {
    $newConfig = Set-ReleaseMode $configText $chosenMode
    if ($newConfig -ne $configText) {
        Write-TargetFile $configName $newConfig
        if (-not $configIsNew) { $updated += "$configName (releaseMode: $chosenMode)" }
    }
}

# .gitignore belongs to the project: only append the entries the harness needs
$ignorePath = Join-Path $Target '.gitignore'
$ignoreExists = Test-Path $ignorePath
$ignoreText = if ($ignoreExists) { $latin1.GetString([System.IO.File]::ReadAllBytes($ignorePath)) } else { '' }
$present = @($ignoreText -split '\r?\n' | ForEach-Object { $_.Trim() })
$missing = @($ignoreEntries | Where-Object { $present -notcontains $_ })
if ($missing.Count -gt 0) {
    $nl = if ($ignoreText.Contains("`r`n")) { "`r`n" } else { "`n" }
    $gap = if ($ignoreText -eq '') { '' } elseif ($ignoreText.EndsWith("`n")) { $nl } else { "$nl$nl" }
    Write-TargetFile '.gitignore' ($ignoreText + $gap + "# AI agent harness: local settings$nl" + ($missing -join $nl) + $nl)
    if ($ignoreExists) { $updated += '.gitignore' } else { $added += '.gitignore' }
}
Write-TargetFile $lockName (($newLock -join "`n") + "`n")

# --- Report ---
foreach ($group in @(@('Added', $added, 'Green'), @('Updated', $updated, 'Green'), @('Removed', $removed, 'Yellow'), @('Kept', $kept, 'Yellow'))) {
    if ($group[1].Count -gt 0) {
        Write-Host "`n$($group[0]) ($($group[1].Count)):" -ForegroundColor $group[2]
        $group[1] | ForEach-Object { Write-Host "  $_" }
    }
}
if ($conflicts.Count -gt 0) {
    Write-Host "`nNeeds a manual merge ($($conflicts.Count)) - your file was kept, the harness version is in '<file>.harness-new':" -ForegroundColor Red
    $conflicts | ForEach-Object { Write-Host "  $_" }
    Write-Host '  Merge each one, then delete the .harness-new file.'
}
Write-Host "`nRelease mode: $releaseMode$modeNote. To change it later, edit releaseMode in $configName."
Write-Host "`n$($added.Count) added, $($updated.Count) updated, $($removed.Count) removed, $($kept.Count) kept, $($conflicts.Count) to merge, $unchanged unchanged."
if ($DryRun) {
    Write-Host 'Dry run: nothing was written.' -ForegroundColor Cyan
} else {
    Write-Host "Next, in the target repository: review with git diff, run $($HarnessPaths.Scripts)/init.ps1, then commit." -ForegroundColor Cyan
}
exit 0
