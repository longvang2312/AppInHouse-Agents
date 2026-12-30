<#
.SYNOPSIS
    Creates an isolated Git worktree for a parallel task: ../<repo>-<task_id> on branch feat/<task-file-stem>.
    Checks that the task file is committed and part of the new branch, warns if docs/inputs/ has uncommitted files,
    refuses if owned_paths overlap with another open task (PENDING included) or cannot be read, and runs sync-adapters.ps1 -Sync in the new worktree.
    Never removes any worktree.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\spawn-worktree.ps1 -Task T-002
    powershell -ExecutionPolicy Bypass -File .harness\scripts\spawn-worktree.ps1 -Task T-002 -BaseRef main
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Task,

    [string]$BaseRef = ''
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\harness-paths.ps1')
. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')
$repoRoot = $HarnessRoot
$handoffsRoot = Join-Path $repoRoot $HarnessPaths.Handoffs

function Stop-Spawn {
    param([string]$Message)
    Write-Host "[FAIL] $Message" -ForegroundColor Red
    exit 1
}

# What a pattern certainly covers: the text before its first wildcard. Open = the wildcard cuts a file or folder name
# ('src/a*'), so every name that starts with this text counts too. False alarms are better than a missed overlap.
function Get-PatternPrefixes {
    param([string[]]$Patterns, [string]$TaskRelPath)
    # Leading '.' and '/' are dropped on both sides, as in Test-GlobMatch of validate-handoff.ps1
    $shared = @($TaskRelPath, $HarnessPaths.Progress | ForEach-Object { $_.TrimStart('./') })
    foreach ($p in $Patterns) {
        if ([string]::IsNullOrWhiteSpace($p)) { continue }
        $norm = $p.Trim().Replace('\', '/').TrimStart('./')
        if ($shared -contains $norm) { continue } # every task commits its own file and the generated progress.md
        $static = $norm -replace '[*?\[].*$', ''
        [pscustomobject]@{ Prefix = (Get-NormalizedPrefix $static); Open = ($static -ne $norm -and -not $static.EndsWith('/')) }
    }
}

function Test-PatternOverlap {
    param([object]$A, [object]$B)
    if (Test-PrefixOverlap $A.Prefix $B.Prefix) { return $true }
    return (($A.Open -and $B.Prefix.StartsWith($A.Prefix, [System.StringComparison]::OrdinalIgnoreCase)) -or
        ($B.Open -and $A.Prefix.StartsWith($B.Prefix, [System.StringComparison]::OrdinalIgnoreCase)))
}

if (-not (Test-Path (Join-Path $repoRoot '.git'))) { Stop-Spawn "Not a Git repository: $repoRoot" }
if (-not (Test-Path $handoffsRoot)) { Stop-Spawn "Tasks directory not found: $handoffsRoot" }

# 1. Locate the task file by task_id
$targetFile = $null
$targetMeta = $null
$allLocal = @()
$allStatuses = @('PENDING', 'APPROVED') + $HarnessHoldingStatuses + $HarnessClosedStatuses
$unknown = @() # tasks whose status cannot be read: they may be open
foreach ($f in @(Get-ChildItem -Path $handoffsRoot -Recurse -Filter '*.md' | Where-Object { $_.Name -notmatch $HarnessTemplateRegex } | Sort-Object FullName)) {
    $rel = $f.FullName.Substring($repoRoot.Length + 1).Replace('\', '/')
    $meta = Parse-HandoffFrontmatter ([System.IO.File]::ReadAllText($f.FullName))
    if ($null -eq $meta -or $meta['status'] -notin $allStatuses) { $unknown += $rel }
    if ($null -eq $meta) { continue }
    $obj = [pscustomobject]@{ File = $f; RelPath = $rel; Meta = $meta }
    $allLocal += $obj
    if ($meta['task_id'] -ieq $Task.Trim()) {
        $targetFile = $obj
        $targetMeta = $meta
    }
}
if ($null -eq $targetFile) { Stop-Spawn "No task with task_id '$Task' found in $($HarnessPaths.Handoffs)/." }
$taskId = $targetMeta['task_id']
if ($taskId -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') {
    Stop-Spawn "Unsafe task_id '$taskId' in $($targetFile.RelPath): use only letters, digits, '.', '_' and '-'."
}

# 2. The task file must be committed so the new worktree contains it
$null = Invoke-GitQuiet -C $repoRoot ls-files --error-unmatch '--' $targetFile.RelPath
if ($LASTEXITCODE -ne 0) {
    Stop-Spawn "Task file '$($targetFile.RelPath)' is not committed yet. Commit it first so the new worktree has it."
}
$taskDirty = @(Invoke-GitQuiet -C $repoRoot status --porcelain '--' $targetFile.RelPath | Where-Object { $_ })
if ($taskDirty.Count -gt 0) {
    Stop-Spawn "Task file '$($targetFile.RelPath)' has uncommitted changes. Commit it first so the new worktree has the latest version."
}

# 3. Warn if docs/inputs/ has uncommitted files (they will not exist in the new worktree)
$dirtyInputs = @(Invoke-GitQuiet -C $repoRoot status --porcelain -uall '--' "$($HarnessPaths.Input)/" | Where-Object { $_ })
if ($dirtyInputs.Count -gt 0) {
    Write-Host "[WARN] $($HarnessPaths.Input)/ has $($dirtyInputs.Count) uncommitted file(s); they will not be present in the new worktree." -ForegroundColor Yellow
}

# 4. Refuse if owned_paths overlap with any other open task (local or on other branches). PENDING counts: tasks are planned
# and committed together, so the next one to start is still PENDING.
$openStatuses = @('PENDING') + $HarnessHoldingStatuses
$myPrefixes = @(Get-PatternPrefixes -Patterns $targetMeta['owned_paths'] -TaskRelPath $targetFile.RelPath)
if ($unknown.Count -gt 0) { Stop-Spawn "Cannot read the status of $($unknown -join ', '), so it is not known whether that task is open. Run $($HarnessPaths.Scripts)/validate-handoff.ps1 and correct the file first." }
$openOthers = New-Object System.Collections.Generic.List[object]
foreach ($item in $allLocal) {
    if ($item.RelPath -ieq $targetFile.RelPath -or $item.Meta['task_id'] -ieq $taskId -or $item.Meta['task_id'] -ieq $targetMeta['supersedes']) { continue }
    if ($item.Meta['status'] -in $openStatuses) {
        $openOthers.Add([pscustomobject]@{ TaskId = $item.Meta['task_id']; Status = $item.Meta['status']; Where = 'this branch'; RelPath = $item.RelPath; Meta = $item.Meta })
    }
}
$refs = @(Invoke-GitQuiet -C $repoRoot for-each-ref --no-merged HEAD '--format=%(refname)' refs/heads refs/remotes | Where-Object { $_ -and $_ -notmatch '/HEAD$' })
# A task that is finished on any branch is finished; other branches may still have an older copy, unless it was reopened
# there. The same rule as Get-HeldElsewhere in validate-handoff.ps1.
$ended = "^status: *.?($((@('APPROVED') + $HarnessClosedStatuses) -join '|'))"
$done = @(foreach ($ref in @('HEAD') + @(Invoke-GitQuiet -C $repoRoot for-each-ref '--format=%(refname)' refs/heads refs/remotes | Where-Object { $_ -and $_ -notmatch '/HEAD$' })) {
    Invoke-GitQuiet -C $repoRoot grep -l -E $ended $ref '--' $HarnessPaths.Handoffs | ForEach-Object { ($_ -split ':', 2)[1] }
}) | Select-Object -Unique
foreach ($ref in $refs) {
    $hits = @(Invoke-GitQuiet -C $repoRoot grep -l -E "^status: *.?($($openStatuses -join '|'))" $ref '--' $HarnessPaths.Handoffs | Where-Object { $_ -match '\.md$' -and $_ -notmatch $HarnessTemplateRegex })
    foreach ($hit in $hits) {
        $r, $p = $hit -split ':', 2
        if ($p -ieq $targetFile.RelPath) { continue }
        if ($done -contains $p -and -not (Invoke-GitQuiet -C $repoRoot log -1 --format=%H -G $ended $r '--' $p)) { continue }
        $txt = @(Invoke-GitQuiet -C $repoRoot show "${r}:$p") -join "`n"
        $om = Parse-HandoffFrontmatter $txt
        if ($null -eq $om -or $om['task_id'] -ieq $taskId -or $om['task_id'] -ieq $targetMeta['supersedes']) { continue }
        # Other branches keep the PENDING copy of a task that this branch already knows
        if ($om['status'] -eq 'PENDING' -and @($allLocal | Where-Object { $_.Meta['task_id'] -ieq $om['task_id'] }).Count -gt 0) { continue }
        $branchLabel = $r -replace '^refs/(heads|remotes)/', ''
        $openOthers.Add([pscustomobject]@{ TaskId = $om['task_id']; Status = $om['status']; Where = "branch '$branchLabel'"; RelPath = $p; Meta = $om })
    }
}

# Patterns that cannot be read would look like 'no overlap'
$unreadable = @(foreach ($item in @([pscustomobject]@{ TaskId = $taskId; RelPath = $targetFile.RelPath; Meta = $targetMeta }) + $openOthers.ToArray()) {
    foreach ($problem in @(Get-OwnedPathsProblems $item.Meta)) { "$($item.TaskId) ($($item.RelPath)): $problem" }
})
if ($unreadable.Count -gt 0) { Stop-Spawn "Cannot compare owned_paths: $(($unreadable | Select-Object -Unique) -join ' ')" }

$overlaps = New-Object System.Collections.Generic.List[string]
foreach ($other in $openOthers) {
    $theirPrefixes = @(Get-PatternPrefixes -Patterns $other.Meta['owned_paths'] -TaskRelPath $other.RelPath)
    foreach ($a in $myPrefixes) {
        foreach ($b in $theirPrefixes) {
            if (Test-PatternOverlap $a $b) {
                $overlaps.Add("$($other.TaskId) ($($other.Status), $($other.Where)): '$($a.Prefix)' overlaps '$($b.Prefix)'")
                break
            }
        }
    }
}
if ($overlaps.Count -gt 0) {
    Stop-Spawn "owned_paths of $taskId overlap with open task(s): $(($overlaps | Select-Object -Unique) -join '; '). Narrow the patterns with @arch, or do these tasks one after the other on normal branches."
}

# 5. Create worktree at ../<repo>-<task_id> on branch feat/<stem>
$repoName = Split-Path -Leaf $repoRoot
$parentDir = Split-Path -Parent $repoRoot
$targetDir = Join-Path $parentDir "$repoName-$taskId"
if (Test-Path $targetDir) { Stop-Spawn "Target worktree folder already exists: $targetDir" }

$stem = $targetFile.File.BaseName
$branch = "feat/$stem"
$null = Invoke-GitQuiet -C $repoRoot show-ref --verify --quiet "refs/heads/$branch"
if ($LASTEXITCODE -eq 0) { Stop-Spawn "Branch '$branch' already exists." }

$startRef = if (-not [string]::IsNullOrWhiteSpace($BaseRef)) { $BaseRef } else { 'HEAD' }
$null = Invoke-GitQuiet -C $repoRoot rev-parse --verify "$startRef^{commit}"
if ($LASTEXITCODE -ne 0) { Stop-Spawn "Base ref '$startRef' does not exist in Git." }
$taskBlob = "$(Invoke-GitQuiet -C $repoRoot rev-parse --verify "HEAD:$($targetFile.RelPath)")"
$baseBlob = "$(Invoke-GitQuiet -C $repoRoot rev-parse --verify "${startRef}:$($targetFile.RelPath)")"
if (-not $taskBlob -or $baseBlob -ne $taskBlob) {
    Stop-Spawn "Base ref '$startRef' does not have the current version of '$($targetFile.RelPath)', so the new worktree would not either. Merge the plan into '$startRef' first, or leave out -BaseRef."
}

$null = Invoke-GitQuiet -C $repoRoot worktree add -b $branch $targetDir $startRef
if ($LASTEXITCODE -ne 0) { Stop-Spawn "git worktree add failed for branch '$branch' at '$targetDir'." }

# 6. Sync IDE adapters in the new worktree
$syncScript = Join-Path $targetDir (Join-Path $HarnessPaths.Scripts 'sync-adapters.ps1')
if (Test-Path $syncScript) {
    & $syncScript -Sync
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[WARN] sync-adapters.ps1 -Sync returned exit code $LASTEXITCODE in $targetDir." -ForegroundColor Yellow
    }
}

Write-Host "[OK] Created worktree for $taskId at $targetDir (branch: $branch)." -ForegroundColor Green
exit 0
