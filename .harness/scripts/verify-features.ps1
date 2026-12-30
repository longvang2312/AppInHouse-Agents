<#
.SYNOPSIS
    Checks the optional feature list (.harness/state/feature_list.json) and verifies single features.
    - Without -FeatureId: validates the list schema and owned_paths. Changes nothing. A missing list is fine.
    - With -FeatureId: runs the verification command of that item in its own PowerShell process and prints the result
      (UTC time and HEAD commit) for the agent to record in the task handoff. Never modifies the feature list.
    Task status lives only in .harness/state/tasks/: 'state', 'handoff', and 'evidence' are rejected here.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\verify-features.ps1
    powershell -ExecutionPolicy Bypass -File .harness\scripts\verify-features.ps1 -FeatureId F01
#>
[CmdletBinding()]
param(
    # A relative path starts at the repository root. Default: Features in lib/harness-paths.ps1
    [string]$Path,

    [string]$FeatureId
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\harness-paths.ps1')
. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')
$repoRoot = $HarnessRoot
if (-not $PSBoundParameters.ContainsKey('Path')) { $Path = $HarnessPaths.Features }

$listPath = if ([System.IO.Path]::IsPathRooted($Path)) { $Path } else { Join-Path $repoRoot $Path }

function Stop-Check {
    param([string[]]$Messages)
    Write-Host "`nFeature list check FAILED ($Path):" -ForegroundColor Red
    foreach ($m in $Messages) { Write-Host "  - $m" -ForegroundColor Red }
    exit 1
}

# The items of the list. Stops the script with every schema problem at once
function Read-FeatureList {
    if (-not (Test-Path -LiteralPath $listPath -PathType Leaf)) { Stop-Check 'The file is missing or is not a file. Restore it from Git, or pass the path of a JSON file.' }
    try { $text = [System.IO.File]::ReadAllText($listPath, (New-Object System.Text.UTF8Encoding $false, $true)) } catch { Stop-Check "The file cannot be read as UTF-8: $($_.Exception.Message) Save it as UTF-8." }
    if (-not $text.TrimStart().StartsWith('[')) { Stop-Check "The file must contain a JSON array of features. See $($HarnessPaths.FeaturesExample)." }
    # ForEach-Object: Windows PowerShell returns the array as one object, PowerShell 7 returns its items
    try { $items = @($text | ConvertFrom-Json | ForEach-Object { $_ }) } catch { Stop-Check "The file is not valid JSON: $($_.Exception.Message)" }

    $problems = New-Object System.Collections.Generic.List[string]
    $seen = @{}
    for ($i = 0; $i -lt $items.Count; $i++) {
        $item = $items[$i]
        $name = "Item $($i + 1)"
        if ($item -isnot [System.Management.Automation.PSCustomObject]) { $problems.Add("$name is not a JSON object. Each item needs the fields shown in $($HarnessPaths.FeaturesExample)."); continue }
        if ($item.id -is [string] -and $item.id.Trim()) { $name += " ('$($item.id)')" }

        foreach ($removed in @('state', 'handoff', 'evidence')) {
            if ($null -ne $item.PSObject.Properties[$removed]) {
                $problems.Add("$name has forbidden field '$removed'. Task status lives only in $($HarnessPaths.Handoffs)/; remove '$removed' from the feature list.")
            }
        }

        $complete = $true
        foreach ($field in @('id', 'behavior', 'verification')) {
            $property = $item.PSObject.Properties[$field]
            if ($null -eq $property) { $problems.Add("$name has no '$field'. Add the field; see $($HarnessPaths.FeaturesExample)."); $complete = $false }
            elseif ($property.Value -isnot [string]) { $problems.Add("$name has a '$field' that is not text. Put the value in double quotes."); $complete = $false }
            elseif (-not $property.Value.Trim()) { $problems.Add("$name has an empty '$field'. Fill it in."); $complete = $false }
        }

        $owned = $item.PSObject.Properties['owned_paths']
        if ($null -ne $owned) {
            if ($owned.Value -isnot [array]) { $problems.Add("$name has 'owned_paths' that is not an array. Write it as [`"src/billing/`"].") }
            else {
                foreach ($prefix in $owned.Value) {
                    # A wildcard or '..' would be compared as plain text, so a real overlap would stay hidden
                    if ($prefix -isnot [string] -or -not $prefix.Trim() -or $prefix -match '[*?\[\]]|^\s*[\\/]|^\s*[A-Za-z]:|(^|[\\/])\s*\.\.\s*([\\/]|$)') {
                        $problems.Add("$name has the invalid owned path '$prefix'. Use a plain path prefix inside the repository, without wildcards or '..', e.g. 'src/billing/'.")
                    }
                }
            }
        }
        if (-not $complete) { continue }

        if ($seen.ContainsKey($item.id.Trim())) { $problems.Add("$name uses a duplicate id. Tasks and -FeatureId need unique ids: give one of the items a new id.") }
        $seen[$item.id.Trim()] = $true
    }
    if ($problems.Count -gt 0) { Stop-Check $problems.ToArray() }
    return $items
}

Push-Location $repoRoot
try {
    $verifyOne = $PSBoundParameters.ContainsKey('FeatureId')
    if (-not (Test-Path -LiteralPath $listPath)) {
        if ($verifyOne) { Stop-Check "The file does not exist, so '$FeatureId' cannot be verified. Copy $($HarnessPaths.FeaturesExample) to $($HarnessPaths.Features) first." }
        Write-Host "No feature list at $Path (optional). To use one, copy $($HarnessPaths.FeaturesExample)."
        exit 0
    }
    $features = @(Read-FeatureList)

    if ($verifyOne) {
        $feature = $features | Where-Object { $_.id.Trim() -eq $FeatureId.Trim() } | Select-Object -First 1
        if ($null -eq $feature) { Stop-Check "There is no feature '$FeatureId'. Known ids: $(@($features | ForEach-Object { $_.id }) -join ', ')." }

        $head = "$(Invoke-GitQuiet rev-parse --verify HEAD)".Trim()
        $dirty = @(Invoke-GitQuiet status --porcelain -uall --no-renames | Where-Object { $_ })

        Write-Host "[VERIFY] $($feature.id): $($feature.behavior)" -ForegroundColor Cyan
        Write-Host "         $($feature.verification)"
        Invoke-IsolatedCommand $feature.verification
        if ($commandExitCode -ne 0) {
            Write-Host "[FAIL] $($feature.id): the verification failed (exit code $commandExitCode). Fix the cause above and run this again." -ForegroundColor Red
            exit 1
        }

        $stamp = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
        $evidence = if ($head) { "$stamp commit $head" } else { $stamp }
        if ($dirty.Count -gt 0) {
            $evidence += ' + uncommitted changes'
            Write-Host "[WARN] $($dirty.Count) uncommitted file(s): commit and run this again for clean evidence." -ForegroundColor Yellow
        }
        Write-Host "[PASS] $($feature.id) verification passed. Evidence (record in task handoff): $evidence" -ForegroundColor Green
        exit 0
    }

    if ($features.Count -gt 0) {
        $idWidth = [Math]::Max(2, ($features | ForEach-Object { $_.id.Length } | Measure-Object -Maximum).Maximum)
        $row = "{0,-$idWidth}  {1}"
        Write-Host ($row -f 'ID', 'Behavior') -ForegroundColor Cyan
        foreach ($f in $features) { Write-Host ($row -f $f.id, $f.behavior) }
    }
    Write-Host "`nTotal: $($features.Count)"
    Write-Host 'Feature list PASSED.' -ForegroundColor Green
    exit 0
}
finally {
    Pop-Location
}
