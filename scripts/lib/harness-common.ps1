<#
.SYNOPSIS
    Shared helpers for the harness scripts (dot-source this file; do not run it directly).
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>

function Test-TemplateMode {
    param([string]$Root)
    $overviewPath = Join-Path $Root '.agent\knowledge\01-project-overview.md'
    if (-not (Test-Path $overviewPath)) { return $false }
    $raw = Get-Content -Path $overviewPath -Raw -Encoding UTF8
    return ($raw -match '<Project Name>')
}

# Reads harness.config.json. A missing file yields defaults; invalid JSON or an invalid pattern throws.
function Get-HarnessConfig {
    param([string]$Root)
    $config = @{ mainBranch = 'main'; buildCommand = ''; testCommand = ''; extraHighRiskPatterns = @() }
    $configPath = Join-Path $Root 'harness.config.json'
    if (-not (Test-Path $configPath)) { return $config }

    try {
        $json = Get-Content -Path $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        throw "harness.config.json is not valid JSON: $_"
    }
    foreach ($key in @('mainBranch', 'buildCommand', 'testCommand')) {
        if ($json.PSObject.Properties[$key] -and -not [string]::IsNullOrWhiteSpace($json.$key)) {
            $config[$key] = ([string]$json.$key).Trim()
        }
    }
    if ($json.PSObject.Properties['extraHighRiskPatterns']) {
        $config.extraHighRiskPatterns = @($json.extraHighRiskPatterns | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        foreach ($pattern in $config.extraHighRiskPatterns) {
            try { $null = [regex]::new($pattern) } catch { throw "harness.config.json: invalid regex in extraHighRiskPatterns: '$pattern'" }
        }
    }
    return $config
}

# Runs git without stderr. With $ErrorActionPreference = 'Stop', Windows PowerShell 5.1 turns redirected
# native stderr into a terminating error; the function-local 'Continue' prevents that.
# Callers read $LASTEXITCODE. Do not pass a bare '--' argument: PowerShell consumes it.
function Invoke-GitQuiet {
    $ErrorActionPreference = 'Continue'
    & git @args 2>$null
}

# Returns an error message if a line of the committed 01_Input/ manifest was changed or removed, else $null
function Test-ManifestAppendOnly {
    param([string]$Root, [string]$CompareRef)
    $refToUse = if (-not [string]::IsNullOrWhiteSpace($CompareRef)) { $CompareRef } else { 'HEAD' }
    $oldLines = @(Invoke-GitQuiet -C $Root show "${refToUse}:01_Input/.input-manifest.sha256")
    if ($LASTEXITCODE -ne 0) {
        return $null # Manifest did not exist before; creating it is allowed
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
