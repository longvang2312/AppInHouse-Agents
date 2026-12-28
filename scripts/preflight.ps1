<#
.SYNOPSIS
    Generic Preflight Check (v2.3): verifies 01_Input/ add-only immutability (Git + optional SHA-256 manifest),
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

    [switch]$LockInputHashes,

    [string]$BaseRef = ''
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot

# === CONFIGURE FOR YOUR PROJECT ===
$BuildCommand = ''   # e.g., 'dotnet build --no-incremental' or 'npm run build'
$TestCommand  = ''   # e.g., 'dotnet test --no-build' or 'npm test'
# ==================================

function Test-TemplateMode {
    param([string]$Root)
    $overviewPath = Join-Path $Root '.agent\knowledge\01-project-overview.md'
    if (-not (Test-Path $overviewPath)) { return $false }
    $raw = Get-Content -Path $overviewPath -Raw -Encoding UTF8
    return ($raw -match '<Project Name>')
}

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

function Test-ManifestAppendOnly {
    param([string]$Root, [string]$CompareRef)
    $refToUse = if (-not [string]::IsNullOrWhiteSpace($CompareRef)) { $CompareRef } else { 'HEAD' }
    $oldLines = @(& git -C $Root show "${refToUse}:01_Input/.input-manifest.sha256" 2>$null)
    if ($LASTEXITCODE -ne 0) {
        return $null
    }
    $manifestFull = Join-Path $Root '01_Input\.input-manifest.sha256'
    if (-not (Test-Path $manifestFull)) {
        return "01_Input/.input-manifest.sha256 was deleted (forbidden)."
    }
    $newLineSet = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::Ordinal)
    foreach ($nl in (Get-Content -Path $manifestFull -Encoding UTF8)) {
        $t = $nl.Trim()
        if (-not [string]::IsNullOrWhiteSpace($t)) { [void]$newLineSet.Add($t) }
    }
    foreach ($ol in $oldLines) {
        $t = $ol.Trim()
        if ([string]::IsNullOrWhiteSpace($t)) { continue }
        if (-not $newLineSet.Contains($t)) {
            return "01_Input/.input-manifest.sha256 violation: existing entry was modified or removed ('$t'). Only appending new entries is allowed."
        }
    }
    return $null
}

try {
    Write-Host "=== Coding Agent v2.3 Preflight ===" -ForegroundColor Cyan
    $failed = $false
    $skippedSteps = New-Object System.Collections.Generic.List[string]
    $isTemplateMode = Test-TemplateMode -Root $repoRoot
    $inputDir = Join-Path $repoRoot '01_Input'
    $manifestPath = Join-Path $inputDir '.input-manifest.sha256'

    # Optional: explicitly lock/refresh 01_Input/ SHA-256 manifest (PO/Human action only; append-only for existing files)
    if ($LockInputHashes) {
        $hashes = Get-InputFilesHashMap -InputDir $inputDir
        if (Test-Path $manifestPath) {
            foreach ($line in (Get-Content -Path $manifestPath -Encoding UTF8)) {
                if ($line -match '^([a-fA-F0-9]{64})\s+(.+)$') {
                    $rel = $Matches[2].Trim().Replace('\', '/')
                    $oldHash = $Matches[1].ToLowerInvariant()
                    if (-not $hashes.Contains($rel)) {
                        Write-Host "[FAIL] Cannot refresh manifest: existing locked file '$rel' was deleted." -ForegroundColor Red
                        exit 1
                    }
                    if ($hashes[$rel] -ne $oldHash) {
                        Write-Host "[FAIL] Cannot refresh manifest: existing locked file '$rel' was modified." -ForegroundColor Red
                        exit 1
                    }
                }
            }
        }
        $lines = New-Object System.Collections.Generic.List[string]
        foreach ($k in $hashes.Keys) {
            $lines.Add("$($hashes[$k])  $k")
        }
        $lines | Set-Content -Path $manifestPath -Encoding UTF8
        Write-Host "[LOCK] Updated $manifestPath ($($hashes.Count) file(s))." -ForegroundColor Green
        exit 0
    }

    # 1. Git working tree & 01_Input/ add-only immutability verification
    $compareRef = ''
    if (Test-Path (Join-Path $repoRoot '.git')) {
        $branch  = (& git branch --show-current 2>&1)
        $headSha = (& git rev-parse --short HEAD 2>$null)
        $dirty   = @(& git status --porcelain -uall)
        Write-Host "Branch : $branch (HEAD: $headSha)"

        if (-not [string]::IsNullOrWhiteSpace($BaseRef)) {
            $null = & git rev-parse --verify $BaseRef 2>$null
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[FAIL] BaseRef '$BaseRef' does not exist in Git." -ForegroundColor Red
                $failed = $true
            } else {
                $mb = (& git merge-base $BaseRef HEAD 2>$null)
                $compareRef = if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($mb)) { $mb.Trim() } else { $BaseRef }
            }
        }

        $inputViolations = New-Object System.Collections.Generic.List[string]
        $inputAdded = New-Object System.Collections.Generic.List[string]

        if (-not [string]::IsNullOrWhiteSpace($compareRef)) {
            $diffLines = @(& git diff --name-status -M $compareRef -- 01_Input/ 2>$null)
            foreach ($dl in $diffLines) {
                if ([string]::IsNullOrWhiteSpace($dl)) { continue }
                $cols = $dl -split "`t"
                $st = $cols[0].Trim().Substring(0, 1)
                if ($cols.Count -ge 3 -and ($st -eq 'R' -or $st -eq 'C')) {
                    $inputViolations.Add("$($cols[1]) -> $($cols[2]) (status=$st)")
                } elseif ($cols.Count -ge 2) {
                    $p = $cols[1].Trim().Replace('\', '/')
                    if ($p -ieq '01_Input/.input-manifest.sha256') {
                        if ($st -eq 'D') {
                            $inputViolations.Add("01_Input/.input-manifest.sha256 deleted")
                        } elseif ($st -eq 'M') {
                            $mErr = Test-ManifestAppendOnly -Root $repoRoot -CompareRef $compareRef
                            if ($mErr) { $inputViolations.Add($mErr) }
                        }
                    } elseif ($st -eq 'A') {
                        $inputAdded.Add($p)
                    } else {
                        $inputViolations.Add("$p (status=$st)")
                    }
                }
            }
        } else {
            foreach ($entry in $dirty) {
                if ($entry.Length -le 3) { continue }
                $xy = $entry.Substring(0, 2)
                $payload = $entry.Substring(3).Trim()
                if ($payload -notmatch '(?i)(^|"| -> "?)01_Input/') { continue }

                if ($payload -match '^(.+?)\s+->\s+(.+)$') {
                    $inputViolations.Add("$payload (renamed)")
                } else {
                    $p = $payload.Trim('"').Replace('\', '/')
                    if ($p -ieq '01_Input/.input-manifest.sha256') {
                        if ($xy.Contains('D')) {
                            $inputViolations.Add("01_Input/.input-manifest.sha256 deleted")
                        } elseif ($xy.Contains('M')) {
                            $mErr = Test-ManifestAppendOnly -Root $repoRoot -CompareRef 'HEAD'
                            if ($mErr) { $inputViolations.Add($mErr) }
                        }
                    } elseif ($xy -eq '??' -or $xy.StartsWith('A')) {
                        $inputAdded.Add($p)
                    } else {
                        $inputViolations.Add("$entry")
                    }
                }
            }
        }

        if ($inputViolations.Count -gt 0) {
            Write-Host "[FAIL] 01_Input/ is ADD-ONLY for users (READ-ONLY for agents)! Existing files cannot be modified, deleted, or renamed:" -ForegroundColor Red
            $inputViolations | ForEach-Object { Write-Host "       $_" -ForegroundColor Red }
            $failed = $true
        } elseif ($inputAdded.Count -gt 0) {
            Write-Host "Input  : 01_Input/ existing files untouched; $($inputAdded.Count) new spec file(s) added (OK)" -ForegroundColor Green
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

    # 1b. Optional SHA-256 manifest check for 01_Input/ (existing files must match; new files allowed with reminder)
    if (Test-Path $manifestPath) {
        $currentHashes = Get-InputFilesHashMap -InputDir $inputDir
        $expectedHashes = [ordered]@{}
        foreach ($line in (Get-Content -Path $manifestPath -Encoding UTF8)) {
            if ($line -match '^([a-fA-F0-9]{64})\s+(.+)$') {
                $expectedHashes[$Matches[2].Trim().Replace('\', '/')] = $Matches[1].ToLowerInvariant()
            }
        }
        $hashErrors = 0
        $newUnlocked = 0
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
                Write-Host "[INFO] 01_Input/ new file '$k' not yet locked in manifest (run -LockInputHashes to lock)." -ForegroundColor Yellow
                $newUnlocked++
            }
        }
        if ($hashErrors -gt 0) {
            $failed = $true
        } else {
            Write-Host "Hash   : 01_Input/ SHA-256 manifest verified ($($expectedHashes.Count) locked file(s), $newUnlocked new)" -ForegroundColor Green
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
        $global:LASTEXITCODE = 0
        Invoke-Expression $BuildCommand
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[FAIL] Build failed." -ForegroundColor Red
            $failed = $true
        } else {
            Write-Host "[PASS] Build clean." -ForegroundColor Green
        }
    } elseif ($isTemplateMode) {
        Write-Host "`n[WARN] `$BuildCommand is not configured in scripts/preflight.ps1 (Template Mode: skipped)." -ForegroundColor Yellow
        $skippedSteps.Add('Build')
    } else {
        Write-Host "`n[FAIL] `$BuildCommand is not configured in scripts/preflight.ps1 (required outside Template Mode)." -ForegroundColor Red
        $failed = $true
    }

    # 4. Test check (optional -Test)
    if ($Test) {
        if (-not [string]::IsNullOrWhiteSpace($TestCommand)) {
            Write-Host "`n[TEST]  $TestCommand" -ForegroundColor Cyan
            $global:LASTEXITCODE = 0
            Invoke-Expression $TestCommand
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[FAIL] Tests failed." -ForegroundColor Red
                $failed = $true
            } else {
                Write-Host "[PASS] All tests passed." -ForegroundColor Green
            }
        } elseif ($isTemplateMode) {
            Write-Host "[WARN] `$TestCommand is not configured in scripts/preflight.ps1 (Template Mode: skipped)." -ForegroundColor Yellow
            $skippedSteps.Add('Test')
        } else {
            Write-Host "[FAIL] `$TestCommand is not configured in scripts/preflight.ps1 (required with -Test outside Template Mode)." -ForegroundColor Red
            $failed = $true
        }
    }

    if ($failed) {
        Write-Host "`nPreflight FAILED." -ForegroundColor Red
        exit 1
    }
    if ($skippedSteps.Count -gt 0) {
        Write-Host "`nPreflight PASSED WITH WARNINGS (skipped: $($skippedSteps -join ', '))." -ForegroundColor Yellow
        exit 0
    }
    Write-Host "`nPreflight PASSED." -ForegroundColor Green
    exit 0
}
finally {
    Pop-Location
}
