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

# Planning and reporting artifacts: a diff containing only these needs no task handoff.
# Handoff templates are part of the harness, not planning artifacts.
$HarnessPlanningRegex = '^(PROGRESS\.md$|docs/handoffs/(?!.*TEMPLATE\.md$)|docs/architecture/|02_Process/|03_Output/)'

# Reads harness.config.json. A missing file yields defaults; invalid JSON or an invalid pattern throws.
function Get-HarnessConfig {
    param([string]$Root)
    $config = @{ mainBranch = 'main'; buildCommand = ''; testCommand = ''; extraHighRiskPatterns = @(); releaseMode = 'ask' }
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
    if ($json.PSObject.Properties['releaseMode']) {
        $config.releaseMode = "$($json.releaseMode)".Trim().ToLowerInvariant()
        if ($config.releaseMode -notin @('ask', 'auto')) { throw "harness.config.json: releaseMode must be 'ask' or 'auto', not '$($json.releaseMode)'" }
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
