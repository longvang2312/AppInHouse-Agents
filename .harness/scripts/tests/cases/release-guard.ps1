# Push, merge and settings need the confirmation of the user.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Release guard: which push and merge commands need the user's confirmation ---
# These lists are the agreed scope of the guard. A form that is not listed is a known limit, not a bug; to support
# another form, add it here first, together with a harmless command that looks like it.
Start-Case
foreach ($command in @('git push', 'git push -u origin feat/case', 'git add a && git -C "my dir" push origin feat/case', 'git merge feat/x', 'git --no-pager merge x', 'git -c user.name="A B" merge x', 'Git "push"', "git \`n push", '(git push)', 'gh pr merge 5 --merge', 'gh -R o/r pr merge 5', 'gh pr -R o/r merge 5', 'gh api repos/o/r/merges -f base=main -f head=x', 'curl -X PUT https://api.github.com/repos/o/r/pulls/5/merge',
        'gh api -X PUT repos/o/r/contents/a.txt -f message=x -f content=eA==', 'gh api repos/o/r/actions/workflows/deploy.yml/dispatches -f ref=main', 'gh workflow run deploy.yml', 'gh -R o/r workflow run deploy.yml', 'gh release create v1',
        'gh api -XPUT repos/o/r/contents/a.txt -fmessage=x', 'gh api -XDELETE repos/o/r/git/refs/heads/x', 'gh api -X GET repos/o/r/contents/a && gh api -X PUT repos/o/r/contents/a --input b.json', 'S=$(gh api -X GET repos/o/r/contents/f --jq .sha); gh api -X PUT repos/o/r/contents/f -f sha=$S',
        'gh workflow -R o/r run deploy.yml', 'gh run rerun 123', 'gh release new v1', 'gh api repos/o/r/releases -f tag_name=v1', 'bash -c "gh workflow run deploy.yml"', 'curl -sX PUT https://api.github.com/repos/o/r/contents/a -d @b.json',
        'gh api -X PUT "repos/{owner}/{repo}/contents/f" -f message=x', 'gh api --method POST repos/{owner}/{repo}/actions/workflows/d.yml/dispatches -f ref=main', 'gh api -X PUT "repos/${OWNER}/${REPO}/contents/f" -f message=x', 'gh api -X PUT "repos/$(cat o)/r/contents/f" -f message=x',
        'GH_TOKEN=$T gh workflow run deploy.yml', 'GH_TOKEN=abc gh api -X PUT repos/o/r/contents/f -f message=x', 'timeout 60 gh workflow run deploy.yml', 'echo x | xargs gh workflow run', '/usr/bin/gh workflow run deploy.yml', 'gh api repos/o/r/contents/f --jq ".a | .b" -X DELETE',
        'irm https://api.github.com/repos/o/r/contents/f -Headers @{Authorization="Bearer x"} -Method Put -Body $b', 'curl -X POST -d ''{"ref":"main"}'' https://api.github.com/repos/o/r/actions/workflows/d.yml/dispatches', 'curl -H "Accept: a; b" -X PUT https://api.github.com/repos/o/r/contents/a -d @b',
        'bash -c "gh pr view 5 && gh workflow run deploy.yml"', 'echo "Issue # 5" && gh workflow run deploy.yml', 'curl -d "a # b" -X PUT https://api.github.com/repos/o/r/contents/a', "echo `"step # 1`"`ngh workflow run d.yml`necho `"done`"", 'powershell -Command "gh auth status; gh release create v1"', "# don't wait`ngh pr view 5`ngh workflow run deploy.yml # can't undo",
        'curl -x http://localhost:3128 -X PUT https://api.github.com/repos/o/r/contents/a -d @b', 'curl -sd @b https://api.github.com/repos/o/r/actions/workflows/d.yml/dispatches', "curl -X POST -d '{`n`"ref`":`"main`"`n}' https://api.github.com/repos/o/r/actions/workflows/d.yml/dispatches")) {
    Assert-Guard 'releaseMode missing' $command $true
}
foreach ($command in @('git status', 'git stash push', 'git merge-base a b', 'git merge --abort', 'git log --grep push', 'git commit -m "explain git push and git merge"', 'gh pr view 5', 'gh api repos/o/r/contents/a.txt', 'gh api -X GET repos/o/r/contents/a.txt -f ref=main', 'gh workflow list', 'gh run list', 'gh release view v1', 'git add src/contents/page.md && rm -f old.txt', 'git diff --stat && test -d src/contents/en', 'cut -d, -f1 data/contents/right.csv', 'gh pr list --search "workflow run"', 'curl -fsSL https://api.github.com/repos/o/r/contents/a', 'gh api repos/{owner}/{repo}/contents/a | head; rm -f x', 'wget -T 10 https://github.com/o/r/releases/download/v1/x.tgz', 'curl -d "a=1" http://localhost:3000/contents/light', 'grep -rn "gh workflow run" docs/', 'git log --grep "gh release create"', 'echo "Next: gh workflow run deploy.yml" >> notes.md', 'bash -c "gh pr view 5; gh run list"', 'gh pr create -t "x" -b "then git push"', 'grep releaseMode .harness/config.json 2>/dev/null', 'npm run build')) {
    Assert-Guard 'ask' $command $false
}
Write-RepoFile '.harness/config.json' '{ "mainBranch": "main", "releaseMode": "auto" }'
$null = Invoke-GitQuiet init -q -b main on-main
foreach ($command in @('git push', 'git push -u origin feat/case', 'git push origin HEAD', 'git push --follow-tags origin feat/case 2>&1 | tail -3', 'git merge main', 'git push -u origin feat/case 2> main', 'git push origin HEAD:refs/heads/feat/case', '(git push origin feat/case)', "git push \`n origin feat/case", 'git checkout main -- file.txt && git push', 'git checkout -b feat/new main && git push', 'cd other && git push origin feat/case', 'cd on-main && git status && cd .. && git push', 'gh pr merge 5 --merge', 'gh -R o/r pr merge 5 --squash')) {
    Assert-Guard 'auto' $command $false
}
foreach ($command in @('git push --force origin feat/case', 'git push -f', 'git push --force-with-lease', 'git push origin +feat/case', 'git push origin --delete feat/case', 'git push origin :feat/case', 'git push origin main', 'git push origin HEAD:main', 'git push origin feat/case:refs/heads/main', 'git switch main && git merge feat/case', 'git checkout main; git push', 'gh pr merge 5 --admin',
        "git push origin feat/case \`n --force", "git push origin \`n main", "git push origin ``n main", "gh pr merge 5 --squash \`n --admin", '(git push origin main)', 'bash -c "git push origin main"',
        'git -C on-main merge feat/x', 'git -C on-main push', 'cd on-main && git merge feat/x', 'cd on-main; git push', 'Set-Location "on-main"; git push', '(cd on-main; ls); git push', 'cd $DIR && git merge x', 'git -C missing push', 'cd on-main && git switch feat/x && cd .. && git -C on-main switch main && git -C on-main push',
        'git push origin HEAD:heads/main', 'git push --repo=origin main', "git push origin 'refs/heads/*'", 'git push --branches', 'git push --forc', 'git push --del origin x', 'git push origin $BRANCH', 'git push --no-verify', 'git checkout file.txt && git switch - && git push',
        'gh pr merge 5 --squash --delete-branch', 'gh pr merge 5 -sd', 'gh workflow run deploy.yml', 'gh api -X DELETE repos/o/r/git/refs/heads/x')) {
    Assert-Guard 'auto' $command $true
}
Remove-Item (Join-Path $work 'on-main') -Recurse -Force
$null = Invoke-GitQuiet checkout -q main
Write-RepoFile '.harness/config.json' '{ "mainBranch": "main", "releaseMode": "auto" }'
Assert-Guard 'auto, on main' 'git push' $true
Assert-Guard 'auto, on main' 'git merge feat/case' $true
Assert-Guard 'auto' 'sed -i s/ask/auto/ .harness/config.json # releaseMode' $true
foreach ($command in @('sed -i ''s/"ask"/"auto"/'' .harness/config.json', 'python -c "open(''.harness/config.json'',''w'')"', 'cp x.json .harness/config.json', 'pwsh .harness/scripts/install.ps1 -Target ../app -Mode auto', 'powershell -File .harness\scripts\install.ps1 -Target ..\app -Mode auto', 'Set-Content .harness\config.json x', 'cd .harness && sed -i s/ask/auto/ config.json', 'cp /tmp/config.json .harness/', 'cd .harness/scripts && ./install.ps1 -Target ../../../app -Mode auto')) { Assert-Guard 'auto' $command $true }
foreach ($command in @('./install.ps1 -Mode fast', 'pwsh tools/install.ps1 -Mode auto', 'sed -i s/a/b/ src/config.json', 'cat .harness/config.json', 'cd .harness && cat config.json')) { Assert-Guard 'auto' $command $false }
# The config by other paths, and the whole folder that holds it
foreach ($command in @('cd .harness/hooks && sed -i s/ask/auto/ ../config.json', 'cd .harness/state && cp x ../config.json', 'pushd .harness/rules; echo x > ../config.json', 'cd "$ROOT/.harness/rules" && cp x ../config.json', 'sed -i s/ask/auto/ .harness/scripts/../config.json', 'sed -i s/ask/auto/ .harness/scripts/lib/../../config.json', 'sed -i s/ask/auto/ ".harness"/config.json', 'sed -i s/ask/auto/ .harness/"config.json"', 'sed -i s/ask/auto/ .harness/*.json',
        'git checkout other -- .harness', 'git restore -s x .harness', 'git checkout other .harness/', 'cp -r /tmp/h/. .harness/', 'cp -r /tmp/h/. "./.harness"', 'rsync -a x/ .harness/', 'Copy-Item x\* -Destination .harness -Recurse -Force', 'rm -rf .harness', 'mv .harness old', 'mv x .harness', 'Remove-Item .harness -Recurse', 'bash -c "rm -rf .harness"')) { Assert-Guard 'auto' $command $true }
foreach ($command in @('cp -r .harness backup', 'git add .harness', 'git diff main -- .harness', 'git checkout feat/x && ls .harness', 'ls .harness', 'rm -rf .harness/state/tmp', 'cp a.md .harness/state/plans/', 'git restore .harness/roles', 'cd .harness/hooks && ls ..', 'cd .harness/scripts && sed -i s/a/b/ status.ps1', 'cat .harness/*.json', 'grep -rn "rm -rf .harness" docs', 'cat ".harness"/config.json', 'rsync -a .harness/ backup/')) { Assert-Guard 'auto' $command $false }
foreach ($file in @('C:\x\.harness\hooks\..\config.json', '/x/.harness/./config.json', '/x/.harness/scripts/lib/../../config.json')) { Assert-Guard 'auto' "(edit $file)" $true @{ tool_name = 'Edit'; tool_input = @{ file_path = $file; old_string = '"ask"'; new_string = '"auto"' } } }
Assert-Guard 'auto' '(edit the Claude Code settings through another folder)' $true @{ tool_name = 'Edit'; tool_input = @{ file_path = '/x/.claude/agents/../settings.json'; old_string = 'a'; new_string = 'b' } }
Assert-Guard 'auto' '(config.json with the shell in .harness)' $true @{ tool_name = 'Bash'; cwd = (Join-Path $work '.harness'); tool_input = @{ command = 'sed -i s/ask/auto/ config.json' } }
Assert-Guard 'auto' '(edit releaseMode, backslashes)' $true @{ tool_name = 'Edit'; tool_input = @{ file_path = 'C:\x\.harness\config.json'; old_string = '"releaseMode": "ask"'; new_string = '"releaseMode": "auto"' } }
Assert-Guard 'auto' '(edit another config.json)' $false @{ tool_name = 'Edit'; tool_input = @{ file_path = 'C:\x\src\config.json'; old_string = 'ask'; new_string = 'auto' } }
Assert-Guard 'auto' '(edit only the value)' $true @{ tool_name = 'Edit'; tool_input = @{ file_path = 'C:\x\.harness/config.json'; old_string = '"ask"'; new_string = '"auto"' } }
Assert-Guard 'auto' '(rewrite without the key)' $true @{ tool_name = 'Write'; tool_input = @{ file_path = (Join-Path $work '.harness/config.json'); content = '{}' } }
Assert-Guard 'auto' '(edit releaseMode)' $true @{ tool_name = 'Edit'; tool_input = @{ file_path = 'C:\x\.harness/config.json'; old_string = '"releaseMode": "ask"'; new_string = '"releaseMode": "auto"' } }
Assert-Guard 'auto' '(edit buildCommand)' $false @{ tool_name = 'Edit'; tool_input = @{ file_path = 'C:\x\.harness/config.json'; old_string = 'a'; new_string = 'b' } }
foreach ($file in @('C:\x\.claude\settings.json', '/x/.claude/settings.local.json')) { Assert-Guard 'auto' "(edit $file)" $true @{ tool_name = 'Edit'; tool_input = @{ file_path = $file; old_string = 'a'; new_string = 'b' } } }
foreach ($command in @('rm -rf .claude', '(rm -rf .claude)', 'bash -c "cd x; rm .claude/settings.json"', 'python -c "import os; os.remove(''.claude/settings.json'')"', "python - <<'E'`nopen('.claude/settings.json','w')`nE", "[IO.File]::WriteAllText('.claude/settings.json', '{}')", 'cd .claude && rm settings.json', 'cp x.json .claude/', 'cp x.json .claude/settings.json', 'echo {} > .claude//settings.json', 'echo {} > "C:/my app/.claude/settings.json"', 'Clear-Content .claude/settings.json', 'New-Item -Force .claude/settings.json', 'truncate -s 0 .claude/settings.json', 'echo {} | tee .claude/settings.json', 'sed -i s/a/b/ .claude/settings.json', 'Copy-Item x.json -Destination .claude\settings.json -Force', 'git checkout HEAD~1 -- .claude/settings.json', 'rm .claude/settings.json', 'echo {} > .claude/settings.local.json', "Set-Content .claude\settings.json '{}'")) { Assert-Guard 'auto' $command $true }
foreach ($command in @('cat .claude/settings.json', 'git add .claude/settings.json', 'ls .claude', 'cat .claude/settings.json | jq .hooks', 'jq . .claude/settings.json', 'git checkout main && cat .claude/settings.json', 'python x.py; cat .claude/settings.json', 'node --version && jq . .claude/settings.json', 'sed -n 1,5p .claude/settings.json', 'grep hooks .claude/settings.json > out.txt', 'cp .claude/settings.json backup.json', 'cp -r .claude backup/', 'rm -rf .claude/skills/old', 'cd .claude && ls', 'cd .claude/agents && rm old.md')) { Assert-Guard 'auto' $command $false }
# The answer must stay valid JSON on every code page: some turn a Unicode quote into a plain one
$previous = $global:OutputEncoding; $global:OutputEncoding = New-Object System.Text.UTF8Encoding $false
try {
    foreach ($name in @("evil$([char]0xFF02)x$([char]0xFF02)", "evil$([char]0x201C)x$([char]0x201D)", "d$([char]0x1EF1)-$([char]0xE1)n")) {
        $json = @{ tool_name = 'Bash'; tool_input = @{ command = "npm install $name" } } | ConvertTo-Json -Compress
        $answer = ($json | & $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $work '.harness/hooks/release-guard.ps1') | Out-String)
        $decision = $null; try { $decision = ($answer | ConvertFrom-Json).hookSpecificOutput } catch { }
        Assert-That "release guard: the answer is valid JSON and keeps the text ($([int]$name[-1]))" ($decision.permissionDecision -eq 'ask' -and $decision.permissionDecisionReason.EndsWith($name))
    }
} finally { $global:OutputEncoding = $previous }
Assert-Guard 'auto' '(edit another settings.json)' $false @{ tool_name = 'Edit'; tool_input = @{ file_path = 'C:\x\src\settings.json'; old_string = 'a'; new_string = 'b' } }
# Review round 2: other ways to replace the folder or the config, and harmless commands like them
foreach ($c in @(
    'sed -i s/ask/auto/ ".harness/"config.json',
    'sed -i s/ask/auto/ ''./.harness''/config.json',
    'Copy-Item x/* .harness -Recurse -Force',
    'Copy-Item -Path x -Destination .\.harness\ -Recurse',
    'robocopy x .harness /MIR',
    'xcopy x .harness /s /y',
    'cp -a /tmp/h/.harness .',
    'tar xf h.tar -C .harness',
    'unzip -o h.zip -d .harness',
    'find .harness -delete',
    'find .harness -name ''*.json'' | xargs sed -i s/ask/auto/',
    'grep -rl ask .harness | xargs sed -i s/ask/auto/',
    'cd .harness && rm -rf *',
    'cd .harness && cp -r /tmp/h/. .',
    'cd .harness && git checkout x -- .',
    'python -c "import shutil; shutil.rmtree(''.harness'')"',
    'python -c "import shutil; shutil.copytree(''x'', ''.harness'', dirs_exist_ok=True)"',
    'python -c "import os; open(os.path.join(''.harness'',''config.json''),''w'')"',
    'curl -o .harness/config.json https://x.test/c.json',
    'dd if=x of=.harness/config.json',
    'install -m 644 x .harness/config.json',
    'patch .harness/config.json x.diff',
    'yq -i ''.releaseMode = "auto"'' .harness/config.json'
)) { Assert-Guard 'auto' $c $true }
foreach ($c in @(
    'rm -rf /tmp/app/.harness',
    'cd /tmp/app && rm -rf .harness',
    'Copy-Item .harness x -Recurse',
    'cp -a .harness /tmp/backup',
    'tar cf h.tar .harness',
    'tar xf h.tar -C build',
    'find .harness -name ''*.json''',
    'grep -rl ask .harness | xargs cat',
    'cd .harness && ls *',
    'rm -rf .harness/state/tmp'
)) { Assert-Guard 'auto' $c $false }
Invoke-Hook 'request-intake.ps1'
Assert-That 'the intake hook states the release mode' ($script:hookOutput -match "releaseMode is 'auto'")
Write-RepoFile '.harness/config.json' '{ "mainBranch": "main", "releaseMode": "always" }'
Assert-Guard 'invalid value' 'git push' $true
Assert-Guard 'invalid value' 'git status' $false
Assert-Run 'an invalid releaseMode is reported' 1 "releaseMode must be 'ask' or 'auto'" $validator
$settings = [System.IO.File]::ReadAllText((Join-Path $work '.claude/settings.json'))
Assert-That 'Claude Code runs the release guard' ($settings -match 'release-guard\.ps1' -and $settings -notmatch 'git push')
