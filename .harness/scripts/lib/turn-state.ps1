<#
.SYNOPSIS
    Shared by the UserPromptSubmit and Stop hooks: finds which files changed since the user's last message.
    State lives in <git dir>/harness-turns/, so it is never committed.
#>

function Get-TurnStatePath {
    param([string]$Root, [string]$SessionId)
    $gitDir = Invoke-GitQuiet -C $Root rev-parse --absolute-git-dir
    if ($LASTEXITCODE -ne 0 -or -not $gitDir) { return $null }
    $safeId = $SessionId -replace '[^A-Za-z0-9_-]', ''
    if (-not $safeId) { return $null }
    return (Join-Path (Join-Path $gitDir 'harness-turns') "$safeId.json")
}

# Tree id of the working folder including untracked (not ignored) files. Uses a copy of the index,
# so the user's staged files are not touched.
function Get-WorkTreeId {
    param([string]$Root)
    $gitDir = Invoke-GitQuiet -C $Root rev-parse --absolute-git-dir
    if ($LASTEXITCODE -ne 0 -or -not $gitDir) { return $null }
    $tmp = Join-Path $gitDir ("harness-index-" + [guid]::NewGuid().ToString('N'))
    $index = Join-Path $gitDir 'index'
    $previous = $env:GIT_INDEX_FILE
    try {
        if (Test-Path $index) { Copy-Item -Path $index -Destination $tmp }
        $env:GIT_INDEX_FILE = $tmp
        $null = Invoke-GitQuiet -C $Root add -A
        if ($LASTEXITCODE -ne 0) { return $null }
        $tree = Invoke-GitQuiet -C $Root write-tree
        if ($LASTEXITCODE -ne 0) { return $null }
        return "$tree".Trim()
    } finally {
        if ($null -eq $previous) { Remove-Item Env:GIT_INDEX_FILE -ErrorAction SilentlyContinue } else { $env:GIT_INDEX_FILE = $previous }
        Remove-Item -Path $tmp, "$tmp.lock" -Force -ErrorAction SilentlyContinue
    }
}
