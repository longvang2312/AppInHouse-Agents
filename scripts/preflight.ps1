<#
.SYNOPSIS
    Generic Preflight Check (v2.2): verifies 01_Input/ immutability (Git + optional SHA-256 manifest),
    Git working tree state, Handoff validation, and project-configured Build and Test commands.
    Safe by design: NEVER runs git reset, git clean, or deletes user changes.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1
    powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1 -Test -RequireCleanWorkingTree
    powershell -ExecutionPolicy Bypass -File scripts\preflight.ps1 -LockInputHashes
#>
[CmdletBinding()]
param(
    [switch]$Test,

    [Alias('CleanExit')]
    [switch]$RequireCleanWorkingTree,

    [switch]$LockInputHashes
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot

# === CONFIGURE FOR YOUR PROJECT ===
$BuildCommand = ''   # e.g., 'dotnet build --no-incremental' or 'npm run build'
$TestCommand  = ''   # e.g., 'dotnet test --no-build' or 'npm test'
# ==================================

function Get-InputFilesHashMap {
    param([string]$InputDir)
    $map = [ordered]@{}
    if (-not (Test-Path $InputDir)) { return $map }
    Get-ChildItem -Path $InputDir -Recurse -File |
        Where-Object { $_.Name -ne '.input-manifest.sha256' } |
        Sort-Object FullName |
        ForEach-Object {
            $rel = $_.FullName.Substring($InputDir.Length + 1).Replace('\', '/')
            $map[$rel] = (Get-FileHash -Path $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    return $map
}

try {
    Write-Host "=== Coding Agent v2.2 Preflight ===" -ForegroundColor Cyan
    $failed = $false
    $inputDir = Join-Path $repoRoot '01_Input'
    $manifestPath = Join-Path $inputDir '.input-manifest.sha256'

    # Optional: explicitly lock/refresh 01_Input/ SHA-256 manifest (PO/Architect action only)
    if ($LockInputHashes) {
        $hashes = Get-InputFilesHashMap -InputDir $inputDir
        $lines = New-Object System.Collections.Generic.List[string]
        foreach ($k in $hashes.Keys) {
            $lines.Add("$($hashes[$k])  $k")
        }
        $lines | Set-Content -Path $manifestPath -Encoding UTF8
        Write-Host "[LOCK] Updated $manifestPath ($($hashes.Count) file(s))." -ForegroundColor Green
        exit 0
    }

    # 1. Git working tree & 01_Input/ read-only verification
    if (Test-Path (Join-Path $repoRoot '.git')) {
        $branch  = (& git branch --show-current 2>&1)
        $headSha = (& git rev-parse --short HEAD 2>$null)
        $dirty   = @(& git status --porcelain -uall)
        Write-Host "Branch : $branch (HEAD: $headSha)"

        $inputDirty = @($dirty | Where-Object { $_ -imatch '(^.{3}| -> )"?01_Input/' })
        if ($inputDirty.Count -gt 0) {
            Write-Host "[FAIL] 01_Input/ is READ-ONLY! Detected unauthorized Git changes:" -ForegroundColor Red
            $inputDirty | ForEach-Object { Write-Host "       $_" -ForegroundColor Red }
            $failed = $true
        } else {
            Write-Host "Input  : 01_Input/ untouched in Git (OK)" -ForegroundColor Green
        }

        if ($dirty.Count -gt 0) {
            $color = if ($RequireCleanWorkingTree) { 'Red' } else { 'Yellow' }
            Write-Host "Dirty  : $($dirty.Count) modified/untracked path(s)" -ForegroundColor $color
            if ($RequireCleanWorkingTree) {
                $dirty | ForEach-Object { Write-Host "         $_" -ForegroundColor Red }
                Write-Host "[FAIL] -RequireCleanWorkingTree requires a clean working tree (no files were auto-modified)." -ForegroundColor Red
                $failed = $true
            }
        } else {
            Write-Host "Dirty  : clean" -ForegroundColor Green
        }
    } else {
        Write-Host "Git    : not initialized (.git not found)" -ForegroundColor Yellow
    }

    # 1b. Optional SHA-256 manifest check for 01_Input/
    if (Test-Path $manifestPath) {
        $currentHashes = Get-InputFilesHashMap -InputDir $inputDir
        $expectedHashes = [ordered]@{}
        foreach ($line in (Get-Content -Path $manifestPath -Encoding UTF8)) {
            if ($line -match '^([a-fA-F0-9]{64})\s+(.+)$') {
                $expectedHashes[$Matches[2].Trim().Replace('\', '/')] = $Matches[1].ToLowerInvariant()
            }
        }
        $hashErrors = 0
        foreach ($k in $expectedHashes.Keys) {
            if (-not $currentHashes.Contains($k)) {
                Write-Host "[FAIL] 01_Input/ manifest violation: missing file '$k'." -ForegroundColor Red
                $hashErrors++
            } elseif ($currentHashes[$k] -ne $expectedHashes[$k]) {
                Write-Host "[FAIL] 01_Input/ manifest violation: hash mismatch on '$k'." -ForegroundColor Red
                $hashErrors++
            }
        }
        foreach ($k in $currentHashes.Keys) {
            if (-not $expectedHashes.Contains($k)) {
                Write-Host "[FAIL] 01_Input/ manifest violation: unexpected file '$k'." -ForegroundColor Red
                $hashErrors++
            }
        }
        if ($hashErrors -gt 0) {
            $failed = $true
        } else {
            Write-Host "Hash   : 01_Input/ SHA-256 manifest verified ($($expectedHashes.Count) file(s))" -ForegroundColor Green
        }
    }

    # 2. Handoff schema & state-machine validation
    $validateScript = Join-Path $PSScriptRoot 'validate-handoff.ps1'
    if (Test-Path $validateScript) {
        Write-Host "`n[CHECK] Validating Handoffs..." -ForegroundColor Cyan
        & $validateScript
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[FAIL] Handoff validation failed." -ForegroundColor Red
            $failed = $true
        }
    }

    # 3. Build check
    if (-not [string]::IsNullOrWhiteSpace($BuildCommand)) {
        Write-Host "`n[BUILD] $BuildCommand" -ForegroundColor Cyan
        Invoke-Expression $BuildCommand
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[FAIL] Build failed." -ForegroundColor Red
            $failed = $true
        } else {
            Write-Host "[PASS] Build clean." -ForegroundColor Green
        }
    } else {
        Write-Host "`n[SKIP] `$BuildCommand is not configured in scripts/preflight.ps1" -ForegroundColor Yellow
    }

    # 4. Test check (optional -Test)
    if ($Test) {
        if (-not [string]::IsNullOrWhiteSpace($TestCommand)) {
            Write-Host "`n[TEST]  $TestCommand" -ForegroundColor Cyan
            Invoke-Expression $TestCommand
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[FAIL] Tests failed." -ForegroundColor Red
                $failed = $true
            } else {
                Write-Host "[PASS] All tests passed." -ForegroundColor Green
            }
        } else {
            Write-Host "[SKIP] `$TestCommand is not configured in scripts/preflight.ps1" -ForegroundColor Yellow
        }
    }

    if ($failed) {
        Write-Host "`nPreflight FAILED." -ForegroundColor Red
        exit 1
    }
    Write-Host "`nPreflight PASSED." -ForegroundColor Green
    exit 0
}
finally {
    Pop-Location
}
