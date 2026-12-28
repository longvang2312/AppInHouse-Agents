<#
.SYNOPSIS
    Tests for the 01_Input/ agent guard. The sample commands are only analyzed as text, never executed.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File scripts\tests\input-guard-tests.ps1
#>
$ErrorActionPreference = 'Stop'
$scripts = Split-Path -Parent $PSScriptRoot
. (Join-Path $scripts 'lib\input-guard.ps1')
$script:passed = 0
$script:failures = 0

function Assert { param([string]$Name, [bool]$Condition)
    if ($Condition) { $script:passed++ } else { $script:failures++; Write-Host "[FAIL] $Name" -ForegroundColor Red }
}

$blocked = @(
    'rm 01_Input/a.md', 'rm -rf "01_Input"', 'sudo rm 01_Input/a.md', 'cd 01_Input && rm a.md', 'ls 01_Input/*.md | xargs rm'
    'echo x > 01_Input/a.md', 'echo x >01_Input/a.md', 'echo x>>01_Input/a.md', 'echo x > "D:/My Projects/app/01_Input/a.md"', 'cd 01_Input; echo x > a.md'
    'cat x | tee 01_Input/a.md', 'touch 01_Input/a.md', 'truncate -s0 01_Input/a.md', 'mkdir -p 01_Input/sub', 'sed -i s/a/b/ 01_Input/a.md', 'dd if=x of=01_Input/a.md'
    'cp x.md 01_Input/', 'cp x.md 01_Input/ 2>/dev/null', 'cp -t 01_Input x.md', 'mv 01_Input/a.md docs/', 'mv x.md 01_Input/'
    'git checkout HEAD~1 -- 01_Input/a.md', 'git restore 01_Input/a.md', 'git rm 01_Input/a.md', 'git -C . clean -fd 01_Input'
    'curl -o 01_Input/a.md https://example.com', 'unzip x.zip -d 01_Input'
    "python -c `"open('01_Input/a.md','w').write('x')`"", "python -c `"from pathlib import Path; Path('01_Input/a.md').write_text('x')`"", "node -e `"fs.writeFileSync('01_Input/a.md','x')`"", "bash -c `"rm 01_Input/a.md`""
    'Remove-Item 01_Input\a.md', 'Set-Content -Path 01_Input\a.md -Value x', "'x' | Out-File 01_Input\a.md", 'Copy-Item x.md 01_Input\', 'Copy-Item -Path x.md -Destination 01_Input\a.md', 'Copy-Item x.md 01_Input -Force'
    'Get-ChildItem 01_Input | Remove-Item', "[IO.File]::WriteAllText('01_Input/a.md', 'x')", 'if (1) { Remove-Item 01_Input\a.md }'
)
$allowed = @(
    'cat 01_Input/a.md', 'ls -la 01_Input', 'grep -rn "x" 01_Input/', 'cat x 2>/dev/null; cat 01_Input/a.md', 'cat 01_Input/a.md 2>/dev/null', 'cat 01_Input/a.md 2>&1 | head'
    'cp 01_Input/a.md /tmp/a.md', 'cp -r 01_Input backup/', 'cat 01_Input/a.md > 02_Process/n.md', 'cat 01_Input/a.md >> 02_Process/n.md', 'cat 01_Input/a.md | tee 02_Process/n.md', 'cd 01_Input && cat a.md'
    'rm old.txt; cat 01_Input/a.md', 'git add 01_Input', 'git diff 01_Input/', 'git log -- 01_Input > /tmp/log.txt', "git commit -F - <<'E'`nfix: remove 01_Input/ limits`n- rm and mv in 01_Input/ are blocked`nE`necho done > /tmp/o"
    "python -c `"print(open('01_Input/a.md').read())`"", "python -c `"open('out.md','w').write(open('01_Input/a.md').read())`""
    'Get-Content 01_Input\a.md', 'Copy-Item 01_Input\a.md docs\', 'Copy-Item -Destination docs -Path 01_Input\a.md', 'Get-Content 01_Input\a.md | Set-Content docs\a.md', 'sort 01_Input/a.csv'
    'rm -rf build'
)
foreach ($c in $blocked) { Assert "should block: $c" (Test-CommandWritesInput $c) }
foreach ($c in $allowed) { Assert "should allow: $c" (-not (Test-CommandWritesInput $c)) }

# The hook itself, as Claude Code calls it
$psExe = (Get-Process -Id $PID).Path
function Invoke-Hook { param([string]$Tool, [hashtable]$ToolInput)
    $ErrorActionPreference = 'Continue'
    $null = (@{ tool_name = $Tool; tool_input = $ToolInput } | ConvertTo-Json -Compress) |
        & $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $scripts 'hooks/protect-input-guard.ps1') 2>&1
    return $LASTEXITCODE
}
Assert 'hook blocks Write into the folder' ((Invoke-Hook 'Write' @{ file_path = 'D:\app\01_Input\a.md'; content = 'x' }) -eq 2)
Assert 'hook ignores file content' ((Invoke-Hook 'Write' @{ file_path = 'docs/a.md'; content = 'rm 01_Input/a.md' }) -eq 0)
Assert 'hook blocks a shell write' ((Invoke-Hook 'Bash' @{ command = 'rm 01_Input/a.md' }) -eq 2)
Assert 'hook allows a shell read' ((Invoke-Hook 'Bash' @{ command = 'cat 01_Input/a.md' }) -eq 0)

Write-Host "$($script:passed) passed, $($script:failures) failed."
if ($script:failures -gt 0) { exit 1 }
exit 0
