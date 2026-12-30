<#
.SYNOPSIS
    Checks the optional feature list (.harness/state/feature_list.json) and verifies single features.
    - Without -FeatureId: validates the list, the number of active items and, when more than one is active, that
      their owned_paths do not overlap. Changes nothing. A missing list is fine: it is optional.
    - With -FeatureId: runs the verification command of that item in its own PowerShell process. When it passes, the
      item becomes "passing" and gets the UTC time and the HEAD commit as evidence. When it fails, nothing is changed.
    "passing" only means that the command succeeded. It does not replace REVIEW_PASSED or APPROVED in .harness/state/tasks/.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\verify-features.ps1
    powershell -ExecutionPolicy Bypass -File .harness\scripts\verify-features.ps1 -MaxActive 2
    powershell -ExecutionPolicy Bypass -File .harness\scripts\verify-features.ps1 -FeatureId F01
#>
[CmdletBinding()]
param(
    # A relative path starts at the repository root. Default: Features in lib/harness-paths.ps1
    [string]$Path,

    [string]$FeatureId,

    # How many items may be "active" at the same time
    [ValidateRange(1, 2147483647)]
    [int]$MaxActive = 1
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\harness-paths.ps1')
. (Join-Path $PSScriptRoot 'lib\harness-common.ps1')
$repoRoot = $HarnessRoot
if (-not $PSBoundParameters.ContainsKey('Path')) { $Path = $HarnessPaths.Features }

$validStates = @('not_started', 'active', 'blocked', 'passing')
$listPath = if ([System.IO.Path]::IsPathRooted($Path)) { $Path } else { Join-Path $repoRoot $Path }

function Stop-Check {
    param([string[]]$Messages)
    Write-Host "`nFeature list check FAILED ($Path):" -ForegroundColor Red
    foreach ($m in $Messages) { Write-Host "  - $m" -ForegroundColor Red }
    exit 1
}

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

# The items of the list. Stops the script with every schema problem at once
function Read-FeatureList {
    if (-not (Test-Path -LiteralPath $listPath -PathType Leaf)) { Stop-Check 'The file is missing or is not a file. Restore it from Git, or pass the path of a JSON file.' }
    # Strict UTF-8: other encodings would lose their accented characters when the list is updated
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

        $complete = $true
        foreach ($field in @('id', 'behavior', 'verification', 'state', 'handoff', 'evidence')) {
            $property = $item.PSObject.Properties[$field]
            if ($null -eq $property) { $problems.Add("$name has no '$field'. Add the field; see $($HarnessPaths.FeaturesExample)."); $complete = $false }
            elseif ($property.Value -isnot [string]) { $problems.Add("$name has a '$field' that is not text. Put the value in double quotes."); $complete = $false }
            elseif ($field -in @('id', 'behavior', 'verification') -and -not $property.Value.Trim()) { $problems.Add("$name has an empty '$field'. Fill it in."); $complete = $false }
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

        if ($seen.ContainsKey($item.id.Trim())) { $problems.Add("$name uses a duplicate id. Handoffs and -FeatureId need unique ids: give one of the items a new id.") }
        $seen[$item.id.Trim()] = $true
        if ($validStates -cnotcontains $item.state) { $problems.Add("$name has the invalid state '$($item.state)'. Use one of: $($validStates -join ', ').") }
        elseif ($item.state -ne 'not_started' -and -not $item.handoff.Trim()) { $problems.Add("$name is '$($item.state)' without a handoff. Set 'handoff' to the path of its file in $($HarnessPaths.Handoffs)/.") }
        if ($item.state -ceq 'passing' -and -not $item.evidence.Trim()) { $problems.Add("$name is 'passing' without evidence. Set it back to 'active' and run .harness/scripts/verify-features.ps1 -FeatureId $($item.id).") }
    }
    if ($problems.Count -gt 0) { Stop-Check $problems.ToArray() }
    return $items
}

function ConvertTo-JsonText {
    param([string]$Text)
    $out = New-Object System.Text.StringBuilder
    foreach ($c in $Text.ToCharArray()) {
        if ($c -eq '"' -or $c -eq '\') { $null = $out.Append('\').Append($c) }
        elseif ($c -eq "`n") { $null = $out.Append('\n') }
        elseif ($c -eq "`r") { $null = $out.Append('\r') }
        elseif ($c -eq "`t") { $null = $out.Append('\t') }
        elseif ([int]$c -lt 32) { $null = $out.Append('\u{0:x4}' -f [int]$c) }
        else { $null = $out.Append($c) }
    }
    return '"' + $out.ToString() + '"'
}

# Writes the layout of features.example.json. ConvertTo-Json formats differently in each PowerShell version and
# turns characters such as ' and & into codes in Windows PowerShell, so every update would rewrite the whole file.
function Write-FeatureList {
    param([object[]]$Items)
    $bytes = [System.IO.File]::ReadAllBytes($listPath)
    $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $nl = if ([System.IO.File]::ReadAllText($listPath).Contains("`r`n")) { "`r`n" } else { "`n" }
    $blocks = foreach ($item in $Items) {
        $lines = foreach ($p in $item.PSObject.Properties) {
            # Windows PowerShell converts $null to nothing instead of 'null'
            $value = if ($null -eq $p.Value) { 'null' }
            elseif ($p.Value -is [string]) { ConvertTo-JsonText $p.Value }
            elseif ($p.Value -is [array] -and @($p.Value | Where-Object { $_ -isnot [string] }).Count -eq 0) { '[' + (@($p.Value | ForEach-Object { ConvertTo-JsonText $_ }) -join ', ') + ']' }
            else { ConvertTo-Json -InputObject $p.Value -Depth 20 -Compress }
            "    $(ConvertTo-JsonText $p.Name): $value"
        }
        "  {$nl" + (@($lines) -join ",$nl") + "$nl  }"
    }
    $text = "[$nl" + (@($blocks) -join ",$nl") + "$nl]$nl"
    try { $null = $text | ConvertFrom-Json } catch { Stop-Check "The update would not be valid JSON, so nothing was written: $($_.Exception.Message)" }
    [System.IO.File]::WriteAllText($listPath, $text, (New-Object System.Text.UTF8Encoding $hasBom))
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
        if (-not $feature.handoff.Trim()) { Stop-Check "'$($feature.id)' has no handoff, and a feature that is passing needs one. Set 'handoff' to the path of its file in $($HarnessPaths.Handoffs)/, then run this again." }

        # What is tested now, taken before the command can change anything
        $head = "$(Invoke-GitQuiet rev-parse --verify HEAD)".Trim()
        if ($LASTEXITCODE -ne 0 -or -not $head) { Stop-Check 'Git has no commit here, so the evidence could not name one. Commit the code first.' }
        $listFull = [System.IO.Path]::GetFullPath($listPath)
        $dirty = @(Invoke-GitQuiet status --porcelain -uall --no-renames | Where-Object {
            $_ -and [System.IO.Path]::GetFullPath((Join-Path $repoRoot $_.Substring(3).Trim('"'))) -ne $listFull
        })

        Write-Host "[VERIFY] $($feature.id): $($feature.behavior)" -ForegroundColor Cyan
        Write-Host "         $($feature.verification)"
        Invoke-IsolatedCommand $feature.verification
        if ($commandExitCode -ne 0) {
            Write-Host "[FAIL] $($feature.id): the verification failed (exit code $commandExitCode). Its state stays '$($feature.state)'. Fix the cause above and run this again." -ForegroundColor Red
            exit 1
        }

        # Read again: the list may have changed while the command was running
        $features = @(Read-FeatureList)
        $current = $features | Where-Object { $_.id -eq $feature.id } | Select-Object -First 1
        if ($null -eq $current -or $current.verification -cne $feature.verification) { Stop-Check "'$($feature.id)' changed while its verification was running. Nothing was recorded; run this again." }
        $current.state = 'passing'
        $current.evidence = "$([DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)) commit $head"
        if ($dirty.Count -gt 0) {
            $current.evidence += ' + uncommitted changes'
            Write-Host "[WARN] $($dirty.Count) uncommitted file(s): the tested code is not exactly commit $($head.Substring(0, 7)). Commit and run this again for clean evidence." -ForegroundColor Yellow
        }
        Write-FeatureList $features
        Write-Host "[PASS] $($current.id) is passing. Evidence: $($current.evidence)" -ForegroundColor Green
        exit 0
    }

    if ($features.Count -gt 0) {
        $idWidth = [Math]::Max(2, ($features | ForEach-Object { $_.id.Length } | Measure-Object -Maximum).Maximum)
        $row = "{0,-$idWidth}  {1,-11}  {2}"
        Write-Host ($row -f 'ID', 'State', 'Behavior') -ForegroundColor Cyan
        foreach ($f in $features) { Write-Host ($row -f $f.id, $f.state, $f.behavior) }
    }
    $counts = foreach ($s in $validStates) { "${s}: $(@($features | Where-Object { $_.state -eq $s }).Count)" }
    Write-Host "`nTotal: $($features.Count) | $($counts -join ' | ')"

    $problems = New-Object System.Collections.Generic.List[string]
    $active = @($features | Where-Object { $_.state -eq 'active' })
    if ($active.Count -gt $MaxActive) {
        $problems.Add("$($active.Count) features are active ($(@($active | ForEach-Object { $_.id }) -join ', ')), but only $MaxActive may be. Unfinished work piles up otherwise. Finish one or set it back to 'not_started'; for planned parallel work, pass -MaxActive $($active.Count).")
    }
    if ($active.Count -gt 1) {
        $missing = @($active | Where-Object { @($_.owned_paths | Where-Object { $_ }).Count -eq 0 })
        if ($missing.Count -gt 0) {
            $problems.Add("Active without 'owned_paths': $(@($missing | ForEach-Object { $_.id }) -join ', '). Parallel work needs them to show that no two features change the same files. Add the path prefixes, e.g. [`"src/billing/`"].")
        }
        for ($i = 0; $i -lt $active.Count; $i++) {
            for ($j = $i + 1; $j -lt $active.Count; $j++) {
                foreach ($a in @($active[$i].owned_paths | Where-Object { $_ })) {
                    foreach ($b in @($active[$j].owned_paths | Where-Object { $_ })) {
                        if (Test-PrefixOverlap (Get-NormalizedPrefix $a) (Get-NormalizedPrefix $b)) {
                            $problems.Add("$($active[$i].id) and $($active[$j].id) overlap: '$a' and '$b'. Two agents would change the same files. Narrow the paths, or work on these features one after the other.")
                        }
                    }
                }
            }
        }
    }
    if ($problems.Count -gt 0) { Stop-Check $problems.ToArray() }
    Write-Host 'Feature list PASSED.' -ForegroundColor Green
    exit 0
}
finally {
    Pop-Location
}
