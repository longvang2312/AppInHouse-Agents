<#
.SYNOPSIS
    Tests for the 01_Input/ agent guard. The sample commands are only analyzed as text, never executed.
    The lists below are the agreed scope of the guard: commands it must block and commands it must let through.
    A command can be written in endless ways; a form that is not listed is a known limit, not a bug. To support
    another form, add it to a list first, together with a harmless command that looks like it.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .harness\scripts\tests\input-guard-tests.ps1
#>
$ErrorActionPreference = 'Stop'
$scripts = Split-Path -Parent $PSScriptRoot
. (Join-Path $scripts 'lib\input-guard.ps1')
$hooks = Join-Path (Split-Path -Parent $scripts) 'hooks'
# First with the folder at the root, under the name the patterns use; further below at its real path
$realPath = $HarnessPaths.Input
$HarnessPaths.Input = '01_Input'
$HarnessPathRegex.Input = '01_Input'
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
    'git checkout HEAD~1 -- 01_Input/a.md', 'git restore 01_Input/a.md', 'git rm 01_Input/a.md', 'git -C . clean -fd 01_Input', 'git clean -fd -e src 01_Input', 'git clean -fd -e 01_Input; rm 01_Input/a.md'
    'curl -o 01_Input/a.md https://example.com', 'unzip x.zip -d 01_Input'
    "python -c `"open('01_Input/a.md','w').write('x')`"", "python -c `"from pathlib import Path; Path('01_Input/a.md').write_text('x')`"", "node -e `"fs.writeFileSync('01_Input/a.md','x')`"", "bash -c `"rm 01_Input/a.md`""
    'Remove-Item 01_Input\a.md', 'Set-Content -Path 01_Input\a.md -Value x', "'x' | Out-File 01_Input\a.md", 'Copy-Item x.md 01_Input\', 'Copy-Item -Path x.md -Destination 01_Input\a.md', 'Copy-Item x.md 01_Input -Force'
    'Get-ChildItem 01_Input | Remove-Item', "[IO.File]::WriteAllText('01_Input/a.md', 'x')", 'if (1) { Remove-Item 01_Input\a.md }'
    'find 01_Input -name "*.md" -delete', 'find 01_Input -type f -exec rm {} \;', 'find 01_Input -type f -exec rm -f {} +'
    'Get-ChildItem 01_Input | ForEach-Object { $_.Delete() }', '(Get-Item 01_Input\a.md).Delete()', 'Get-ChildItem 01_Input | % { Remove-Item $_.FullName }'
    "find 01_Input -name '*.md' -exec sed -i 's/a/b/' {} +", 'find 01_Input -type f -exec /bin/rm {} +', "find 01_Input -type f -exec sh -c 'rm `$1' _ {} \;", "grep -rl foo 01_Input | xargs sed -i 's/a/b/'", 'find 01_Input -type f | xargs -I{} rm {}'
    "[IO.Directory]::Delete('01_Input/x', `$true)", "[IO.File]::Replace('a', '01_Input/x', `$null)", 'Get-ChildItem 01_Input | ForEach-Object { Set-Content $_ x }', 'Get-ChildItem 01_Input | ForEach-Object Delete'
    'Get-ChildItem 01_Input -Recurse | ForEach-Object { if ($_.Length -eq 0) { Remove-Item $_.FullName } }', "Get-ChildItem 01_Input | ForEach-Object {`n  Write-Host `$_`n  Remove-Item `$_.FullName`n}"
    'Get-ChildItem 01_Input | ForEach-Object { $_ | Remove-Item }', 'Get-ChildItem 01_Input | ForEach-Object { $f = $_.FullName; Remove-Item $f }', 'foreach ($f in Get-ChildItem 01_Input) { Remove-Item $f.FullName }'
    'for f in 01_Input/*.md; do rm "$f"; done', 'for f in 01_Input/*.md; do mv "$f" docs/; done', 'for f in 01_Input/*; do rm -f -- "${f}"; done'
    'for f in 01_Input/*.md; do truncate -s 0 "$f"; done', 'for f in 01_Input/*.md; do chmod 644 "$f"; done', 'bash -c "for f in 01_Input/*.md; do rm \"$f\"; done"', 'Get-ChildItem 01_Input | ForEach-Object { Move-Item -Destination docs -Path $_.FullName }'
    'Get-ChildItem 01_Input | % { Remove-Item -Force -ErrorAction SilentlyContinue $_.FullName }', 'Get-ChildItem 01_Input | % { $_ | Move-Item -Destination docs }', '(cd 01_Input && rm a.md); ls', 'cmd /c del 01_Input\a.md'
    'tar -C 01_Input -xzf x.tgz', 'tar --strip-components=1 -xzf x.tgz -C 01_Input', 'tar -v -xf x.tar -C 01_Input', 'tar xf x.tar --directory=01_Input', 'tar --extract -f x.tar -C 01_Input'
    "python -c `"for p in Path('01_Input').glob('*'): p.rename(p.name)`"", "python -c `"(Path('01_Input')/'a.md').rename('b')`"", 'bash -c "for f in 01_Input/*; do rm \"\$f\"; done"', 'curl.exe -o 01_Input/a https://example.com', 'sort -uo 01_Input/a x'
    'cd 01_Input/sub && rm ../a.md', 'cd 01_Input && rm -rf ../*', 'cd 01_Input && rm -rf ../', 'cd 01_Input && rm ../$x', 'cd 01_Input && rm ../docs/../*', 'cd 01_Input; Move-Item ../x.md'
    'pushd 01_Input; pushd sub; popd; rm a.md', 'cd 01_Input; pushd ../docs; ls; popd; rm a.md'
    'pushd 01_Input; rm a.md; popd', 'n=$(cd 01_Input && rm a.md); ls', 'cd 01_Input && mv a.md ../docs/', 'cd 01_Input && rm ../01_Input/a.md', 'powershell -Command "Set-Location 01_Input; del a.md"', 'pushd 01_Input; popd; rm 01_Input/a.md'
    'tar -xzf x.tgz -C 01_Input', 'wget -P 01_Input https://example.com/a', 'wget -O 01_Input/a https://example.com/a', 'curl -sSLo 01_Input/a.md https://example.com', 'sort -o 01_Input/a.csv x.csv', 'Invoke-WebRequest https://example.com -OutFile 01_Input/a', 'Expand-Archive x.zip -DestinationPath 01_Input', 'iwr https://example.com -o 01_Input/a', 'unzip -qd 01_Input x.zip'
    "python -c `"from pathlib import Path; Path('01_Input/a.md').rename('b.md')`"", "python -c `"import os; os.replace('01_Input/a.md','b.md')`""
    'Get-ChildItem 01_Input | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }', 'Get-ChildItem 01_Input | ForEach-Object { Move-Item "$($_.FullName)" docs }', 'powershell -Command "Get-ChildItem 01_Input | Remove-Item"'
    "Get-ChildItem -Recurse | Where-Object { `$_.FullName -match '01_Input' } | ForEach-Object { Remove-Item `$_.FullName }", "Get-ChildItem -Recurse | Where-Object { `$_.FullName -like '*01_Input*' } | Remove-Item"
     'Get-ChildItem 01_Input | Where-Object { $_.Length -eq 0 } | Remove-Item', "find 01_Input -type f | xargs -d '\n' rm", 'find 01_Input -type f | xargs -n 1 rm', "find docs -name '*.pdf' -exec cp {} 01_Input/ \;"
)
$allowed = @(
    'cat 01_Input/a.md', 'ls -la 01_Input', 'grep -rn "x" 01_Input/', 'cat x 2>/dev/null; cat 01_Input/a.md', 'cat 01_Input/a.md 2>/dev/null', 'cat 01_Input/a.md 2>&1 | head'
    'cp 01_Input/a.md /tmp/a.md', 'cp -r 01_Input backup/', 'cat 01_Input/a.md > 02_Process/n.md', 'cat 01_Input/a.md >> 02_Process/n.md', 'cat 01_Input/a.md | tee 02_Process/n.md', 'cd 01_Input && cat a.md'
    'rm old.txt; cat 01_Input/a.md', 'git add 01_Input', 'git diff 01_Input/', 'git log -- 01_Input > /tmp/log.txt', "git commit -F - <<'E'`nfix: remove 01_Input/ limits`n- rm and mv in 01_Input/ are blocked`nE`necho done > /tmp/o"
    "python -c `"print(open('01_Input/a.md').read())`"", "python -c `"open('out.md','w').write(open('01_Input/a.md').read())`""
    'Get-Content 01_Input\a.md', 'Copy-Item 01_Input\a.md docs\', 'Copy-Item -Destination docs -Path 01_Input\a.md', 'Get-Content 01_Input\a.md | Set-Content docs\a.md', 'sort 01_Input/a.csv'
    'rm -rf build', 'find 01_Input -name "*.md"', 'find 01_Input -type f -exec cat {} \;', 'find build -delete; ls 01_Input'
    'Get-ChildItem 01_Input | ForEach-Object { $_.Name }', 'git clean -fd -e 01_Input'
    "find . -path ./01_Input -prune -o -name '*.pyc' -delete", "find . -not -path './01_Input/*' -name '*.tmp' -delete", "find . ! -path './01_Input/*' -type f -exec rm {} +"
    'Get-ChildItem 01_Input | ForEach-Object { Write-Host "will rm nothing" }', 'Get-ChildItem 01_Input | ForEach-Object { Set-Content "out/$($_.Name)" x }'
    'Get-ChildItem 01_Input | ForEach-Object { $_.Name }; Remove-Item build'
    # Reading Office files, archives and text with inline code
    'unzip -p 01_Input/a.docx word/document.xml', 'unzip -p "01_Input/Yeu cau.xlsx" xl/sharedStrings.xml', 'unzip -o 01_Input/a.zip -d out', 'tar -czf out/a.tgz -C 01_Input .', 'tar -xzf 01_Input/a.tgz -C out', 'sort -d 01_Input/words.txt', 'curl -d @01_Input/a.json http://localhost:3000/import'
    "python -c `"print(open('01_Input/a.md').read().replace('a','b'))`"", "node -e `"console.log(fs.readFileSync('01_Input/a.md','utf8').replace(/a/g,'b'))`"", 'Expand-Archive 01_Input/a.zip -DestinationPath out'
    # Lists of names kept in a document
    'cat 01_Input/modules.txt | xargs mkdir -p', 'for m in $(cat 01_Input/modules.txt); do mkdir -p "$m"; done', 'Get-Content 01_Input/old.txt | ForEach-Object { Remove-Item $_ }', 'foreach ($m in Get-Content 01_Input/modules.txt) { New-Item $m -ItemType Directory }'
    # Leaving the folder again
    'n=$(cd 01_Input && ls | wc -l); mkdir -p out', 'pushd 01_Input; ls; popd; mkdir -p out', 'Push-Location 01_Input; gci; Pop-Location; New-Item out -ItemType Directory', 'powershell -Command "Set-Location 01_Input; dir"; mkdir out', 'cd 01_Input && mkdir -p ../out', 'cd 01_Input && rm -f "../out/a.txt"'
    "Get-ChildItem 01_Input | ForEach-Object {`n  Remove-Item -Force tmp.txt`n  `$_.FullName`n}", "python -c `"import pandas as pd; pd.read_csv('01_Input/a.csv').rename(columns={'a':'b'})`"", 'tar -tf 01_Input/a.tar', 'tar -cf out/docx.tar -C 01_Input docx'
    # Other work next to the folder
    '(cd 01_Input && ls); mkdir -p out', 'bash -c "cd 01_Input && ls"; mkdir -p out', 'Get-ChildItem | Where-Object Name -ne 01_Input | Remove-Item -Recurse', 'Get-ChildItem 01_Input | ForEach-Object { Add-Content -Path log.txt $_.FullName }'
    # Reading each document and writing the result elsewhere
    'for f in 01_Input/*.pdf; do mkdir -p "02_Process/$(basename "$f" .pdf)"; done', 'for f in 01_Input/*.md; do mkdir -p out/$f; done', 'for f in 01_Input/*.md; do pandoc "$f" -o out.docx; touch "out/$(basename $f).done"; done'
    'for f in 01_Input/*.md; do rm -f "out/$(basename $f)"; cp "$f" out/; done', 'Get-ChildItem 01_Input | ForEach-Object { Copy-Item $_.FullName out; Remove-Item tmp.txt }', 'Get-ChildItem 01_Input | ForEach-Object { Remove-Item "out/$($_.Name)"; Copy-Item $_.FullName out }'
    'foreach ($f in Get-ChildItem 01_Input) { New-Item "out/$($f.BaseName)" -ItemType Directory }', 'Get-ChildItem 01_Input | ForEach-Object { $n = $_.BaseName; Remove-Item "out/$n.tmp" }', 'cat 01_Input/a.md | % { rm tmp.txt }'
    "Get-ChildItem -Recurse | Where-Object { `$_.FullName -notlike '*01_Input*' } | Remove-Item", 'powershell -Command "Get-ChildItem 01_Input | Select-Object Name"'
     'for f in 01_Input/*.md; do cp "$f" out/; done; rm -rf build', 'foreach ($f in Get-ChildItem 01_Input) { Copy-Item $f.FullName out }', "find 01_Input -name '*.pdf' -exec cp {} docs/ \;", 'Get-ChildItem 01_Input | Where-Object { $_.Length -gt 0 } | Select-Object Name'
)
foreach ($c in $blocked) { Assert "should block: $c" (Test-CommandWritesInput $c) }
foreach ($c in $allowed) { Assert "should allow: $c" (-not (Test-CommandWritesInput $c)) }

$discards = @(
    'git clean -fdx', 'git clean -f', 'git -C app clean -fd', 'cd app && git clean -fd .', 'git clean --force -d', 'git stash', 'git stash -u', 'git stash push -m x', 'git reset --hard', 'git reset --hard HEAD~1'
    'git switch -f main', 'git switch --discard-changes main', 'git restore :/', 'git restore "."', 'git checkout -- *', 'git clean -fdx :/', 'git clean -fdx *', 'git -C "D:/my repo" reset --hard', 'if true; then git reset --hard; fi', '{ git stash -u; }', 'bash -c "git clean -fdx"'
    'git stash -um "wip"', 'git stash push -um "wip"', 'git -c "core.autocrlf=false" reset --hard', "# don't`ngit reset --hard`n# can't"
    'git status & git reset --hard', 'PowerShell -Command "git reset --hard"', 'cmd /c "git reset --hard"', 'GIT_PAGER= git stash -u', 'git checkout .', 'git checkout -- .', 'git checkout -f main', 'git restore .', 'git restore --staged --worktree .'
)
$keeps = @(
    'git clean -n', 'git clean -fdn', 'git clean -fdx src', 'git clean -fd -e 01_Input', 'git stash list', 'git stash pop', 'git stash push -- src/a.txt', 'git reset HEAD~1', 'git checkout main', 'git checkout -b feat/x', 'git checkout -- src/a.txt'
    'git restore --staged .', 'git restore src/a.txt', 'git commit -m "git clean -fdx"', 'echo git clean -f', 'git stash push src/a.txt', 'git stash push -m "x" src/a.txt', 'git switch main', 'git switch -c feat/x', 'git commit -m "fix; git reset --hard"'
)
foreach ($c in $discards) { Assert "should count as discarding: $c" ([bool](Get-CommandDiscards $c)) }
foreach ($c in $keeps) { Assert "should not count as discarding: $c" (-not (Get-CommandDiscards $c)) }

# The guard follows $HarnessPaths: the same samples with the folder at another path, written with either slash
$HarnessPaths.Input = 'docs/inputs'
$HarnessPathRegex.Input = [regex]::Escape('docs/inputs')
foreach ($c in $blocked) { Assert "should block at another path: $c" (Test-CommandWritesInput $c.Replace('01_Input\', 'docs\inputs\').Replace('01_Input', 'docs/inputs')) }
foreach ($c in $allowed) { Assert "should allow at another path: $c" (-not (Test-CommandWritesInput $c.Replace('01_Input\', 'docs\inputs\').Replace('01_Input', 'docs/inputs'))) }
Assert 'a file path is recognized at another path' ((Test-InputPath 'D:\app\docs\inputs\a.md') -and -not (Test-InputPath 'docs/inputs-old/a.md'))
# A folder below another one: commands that start in the parent, or change the parent as a whole, reach the documents too
$nestedBlocked = @(
    'rm docs/inputs/a.md', 'cd docs/inputs && rm a.md', 'rm -rf ./docs/inputs', 'cd docs && rm inputs/a.md', 'cd docs && rm -rf inputs', 'cd docs; Remove-Item .\inputs\a.md', 'cd docs && cd inputs && rm a.md', 'pushd docs; rm inputs/a.md; popd'
    'cd docs/outputs && rm ../inputs/a.md', 'rm docs/outputs/../inputs/a.md', 'rm docs/./inputs/a.md', 'cd "$CLAUDE_PROJECT_DIR/docs" && rm -rf inputs', '(cd docs && rm -rf inputs)', 'bash -c "cd docs && rm -rf inputs"', 'cd docs && echo x > inputs/a.md', 'cd docs && cp ../x.md inputs/'
    'cd docs/inputs && cd .. && rm -rf inputs', "cd '$HarnessRoot/docs' && rm -rf inputs", 'cd src && cd ../docs && rm -rf inputs', '7z x a.7z -odocs/inputs'
    'rm -rf docs', 'rm -rf docs/', 'rm -rf ./docs', 'rm -rf "docs"', 'rm -rf docs/*', 'rm -rf docs/in*', 'rm -rf docs/{inputs,outputs}', 'rm -rf src docs', "rm -rf '$HarnessRoot/docs'", 'sudo rm -rf docs', 'cd docs && rm -rf *', 'cd docs && rm -rf .', 'cd docs && rm -rf in*', 'cd src && rm -rf ../docs', 'mkdir x; rm -rf docs', 'if true; then rm -rf docs; fi'
    'mv docs old', 'mv docs/* old/', 'git mv docs old', 'Move-Item docs old', 'Move-Item -Destination old -Path docs', 'Rename-Item docs old', 'ren docs old', 'Remove-Item docs -Recurse', 'Remove-Item -Recurse -Force .\docs', 'Remove-Item src,docs -Recurse', 'cmd /c rd /s /q docs', 'powershell -Command "Remove-Item docs -Recurse"', 'bash -c "rm -rf docs"', 'chmod -R a-w docs'
    'find docs -delete', 'find docs -type f -exec rm {} +', "find docs -name '*.md' -delete", 'find docs \( -name a -o -name b \) -delete', 'cd docs && find . -delete', 'find docs -type f | xargs rm', "grep -rl foo docs | xargs sed -i 's/a/b/'", 'Get-ChildItem docs -Recurse | Remove-Item', 'Get-ChildItem docs | ForEach-Object { Remove-Item $_.FullName -Recurse }', 'for f in docs/*; do rm -rf "$f"; done', 'foreach ($d in Get-ChildItem docs) { Remove-Item $d -Recurse }'
    'git rm -r docs', 'git -C . rm -r docs', 'git rm -rq --cached docs', 'git checkout HEAD~1 -- docs', 'git checkout main docs', 'git restore --source=HEAD~1 docs', 'git restore -s main -- docs', 'git -C docs rm -r inputs'
    'rsync -a --delete x/ docs/', 'rsync -a --remove-source-files docs/ x/', 'robocopy x docs /MIR', 'robocopy docs x /E /MOVE', "python -c `"import shutil; shutil.rmtree('docs')`"", "node -e `"fs.rmSync('docs',{recursive:true})`"", "[IO.Directory]::Delete('docs', `$true)"
)
$nestedAllowed = @(
    'rm mydocs/inputs/a.md', 'rm docs/inputs-old/a.md', 'rm docs/inputs.md', 'rm docs/outputs/a.md', 'rm -rf docs/outputs', 'cat docs/inputs/a.md', 'cp docs/inputs/a.md src/', 'git mv docs/architecture docs/decisions', 'rm docs/*.md', 'cp a.md docs/', 'cd docs && ls inputs', 'cd docs && cat inputs/a.md > outputs/a.md', 'cd docs && cp inputs/a.md outputs/'
    'mv a.md docs/', 'Move-Item a.md docs', 'mv -t docs a.md', 'mkdir -p docs', 'ls docs', 'find docs -name "*.md"', 'grep -rl docs src | xargs rm', 'ls docs/*.md | xargs rm', 'cp -r docs backup', 'rm -rf web/docs', 'rm -rf /tmp/site/docs', 'cd /tmp/site && rm -rf docs', 'cd web && rm -rf docs', 'cd docs && ls; cd ../src && rm -rf inputs', '(cd docs && ls); rm -rf inputs', 'rm -rf inputs'
    'rsync -a --delete docs/ backup/', 'rsync -a x/ docs/', 'robocopy docs x /MIR', 'git add docs', 'git diff docs', 'git log -- docs', 'git commit -m "docs: move; rm -rf docs"', 'git checkout -b docs main', 'git checkout docs/new-page', "find docs -not -path 'docs/inputs/*' -name '*.tmp' -delete", 'find docs -path docs/inputs -prune -o -name "*.tmp" -delete', 'Get-ChildItem docs | ForEach-Object { $_.Name }', 'Get-ChildItem docs | ForEach-Object { Remove-Item tmp.txt }'
    'for f in docs/*; do echo "$f"; done', 'chmod a+r docs', 'echo rm -rf docs', 'npm run docs', 'rm -rf build && ls docs'
)
# A folder the guard cannot know counts as the root; commands that change files in place reach the documents with a wildcard
$nestedBlocked += @(
    'cd "$(git rev-parse --show-toplevel)" && rm -rf docs', 'cd "$(git rev-parse --show-toplevel)/docs" && rm -rf inputs', 'cd $(git rev-parse --show-toplevel) && rm -rf docs', 'cd `git rev-parse --show-toplevel` && rm -rf docs', 'Set-Location (git rev-parse --show-toplevel); Remove-Item docs -Recurse'
    'cd $PWD; rm -rf docs', 'cd docs; rm -rf $PWD/inputs', 'cd $PSScriptRoot; Remove-Item docs -Recurse', 'cd $ROOT && rm -rf docs', 'cd "$(rm docs/inputs/a.md)"', 'D=docs; rm $D/inputs/a.md', '$d = "docs"; Remove-Item "$d/inputs/a.md"'
    'sed -i s/a/b/ docs/**/*.md', 'sed --in-place s/a/b/ docs/*/a.md', "perl -pi -e 's/a/b/' docs/*/a.md", 'for f in docs/**/*.md; do sed -i s/a/b/ "$f"; done', 'for f in docs/*/*.md; do truncate -s0 "$f"; done', 'truncate -s0 docs/*/a.md', 'echo x | tee docs/*/a.md', 'echo x > docs/*/a.md', 'Set-Content docs\*\a.md x', 'Clear-Content -Path docs\*\*.md'
    'Get-ChildItem docs -Recurse | Clear-Content', 'Get-ChildItem docs -Recurse -File | ForEach-Object { (Get-Content $_.FullName) -replace "a","b" | Set-Content $_.FullName }', 'Get-ChildItem docs -Recurse | ForEach-Object { $t = Get-Content $_.FullName; Set-Content $_.FullName $t.Trim() }', 'foreach ($f in Get-ChildItem docs -Recurse) { $t = 1; Set-Content -Path $f.FullName -Value $t }'
    'cp x docs/in*/', 'Copy-Item x -Destination docs\in*', 'echo x > docs/"inputs"/a.md', 'rm "docs"/inputs/a.md', "rm docs/'inputs'/a.md", 'rm -rf "docs"/"inputs"'
    "python -c `"import os; open(os.path.join('docs','inputs','a.md'),'w')`"", "python -c `"from pathlib import Path; (Path('docs')/'inputs'/'a.md').unlink()`"", "node -e `"fs.writeFileSync(path.join('docs','inputs','a.md'),'x')`""
)
$nestedAllowed += @(
    'cd "$(mktemp -d)" && rm -rf docs', 'cd "$(git rev-parse --show-toplevel)" && rm -rf build && ls docs', 'cd $PWD; rm -rf build', 'sed -i s/a/b/ docs/*.md', 'sed -i s/a/b/ docs/outputs/*.md', 'sed -n 1p docs/**/*.md', "perl -ne 'print' docs/*/a.md", 'for f in docs/**/*.md; do sed -n 1p "$f"; done', 'truncate -s0 docs/outputs/a.md', 'Set-Content out.txt docs', 'cat docs/*/a.md > out.txt', 'cat docs/*/a.md | tee out.txt'
    'Get-ChildItem docs -Recurse | Set-Content names.txt', 'Get-ChildItem docs -Recurse | ForEach-Object { $t = Get-Content $_.FullName; Set-Content "out/$($_.Name)" $t }', 'Get-ChildItem docs | ForEach-Object { $n = 1; Move-Item a.tmp b.tmp }', 'cp docs/*/a.md out/', 'cp -t out docs/*/a.md', 'Copy-Item docs\*\a.md -Destination out', 'cat docs/"inputs"/a.md'
    "python -c `"import os; print(open(os.path.join('docs','inputs','a.md')).read())`"", "python -c `"from pathlib import Path; print((Path('docs')/'inputs'/'a.md').read_text())`"", 'D=docs; cat $D/inputs/a.md', 'D=docs; rm $D/outputs/a.md'
)
# Review round 2: bulk edits and deletes, folders only the shell knows, paths put together
$nestedBlocked += @(
    'cd "$(dirname "$0")/.." && rm -rf docs',
    'cd "$(dirname "$0")/../docs" && rm -rf inputs',
    'cd $(dirname $0)/.. && rm -rf docs',
    'cd "$(dirname "${BASH_SOURCE[0]}")/.." && rm -rf docs',
    'cd "$SCRIPT_DIR/.." && rm -rf docs',
    'Set-Location (Split-Path $PSScriptRoot)\..; Remove-Item docs -Recurse',
    'cd ${ROOT:-.}/docs && rm -rf inputs',
    'cd "$(dirname "$(pwd)")/docs" && rm -rf inputs',
    'cd $(cd $(dirname $0); pwd)/docs && rm -rf inputs',
    'rm -rf `pwd`/docs',
    'rm -rf $(pwd)/docs',
    'rm -rf "$(git rev-parse --show-toplevel)/docs"',
    'git grep -l a docs | xargs sed -i s/a/b/',
    'git grep -l a -- docs | xargs sed -i s/a/b/',
    'git grep -lz a docs | xargs -0 sed -i s/a/b/',
    'git ls-files docs | xargs sed -i s/a/b/',
    'git ls-files docs | xargs rm',
    'for f in $(find docs -name ''*.md''); do rm $f; done',
    'for f in $(git ls-files docs); do sed -i s/a/b/ "$f"; done',
    'find docs -name ''*.md'' | while read -r f; do rm "$f"; done',
    'for f in docs/*/*.md; do echo x > "$f"; done',
    'find . -path ''./docs/*'' -delete',
    'find . -path ''./docs/*'' | xargs sed -i s/a/b/',
    'find docs -type f -exec bash -c ''rm "$1"'' _ {} \;',
    'Get-ChildItem docs -Recurse | Where-Object { $_.Extension -eq ''.md'' } | Remove-Item',
    'Get-ChildItem docs -Recurse | Where-Object { $_.Length -gt 0 } | ForEach-Object { Set-Content $_.FullName ''x'' }',
    'foreach ($f in (Get-ChildItem docs -Recurse)) { Remove-Item $f.FullName }',
    'foreach ($f in (Get-ChildItem docs -Recurse)) { Set-Content $f.FullName ''x'' }',
    '(Get-ChildItem docs -Recurse).Delete()',
    'Get-ChildItem docs -Recurse | ForEach-Object { $_.Delete() }',
    'Remove-Item (Get-ChildItem docs -Recurse)',
    'sed -i s/a/b/ `grep -rl a docs`',
    'sed -i s/a/b/ $(grep -rl a docs)',
    '$d = Join-Path $PWD ''docs''; Remove-Item $d/inputs/a.md',
    'Join-Path docs inputs | Remove-Item -Recurse',
    'Remove-Item (Join-Path docs inputs) -Recurse',
    '[IO.File]::Delete([IO.Path]::Combine(''docs'',''inputs'',''a.md''))',
    'node -e "const p=require(''path''); fs.rmSync(p.join(''docs'',''inputs''))"',
    'D=docs; rm -rf $D',
    'F=docs/inputs/a.md; echo x > $F',
    'env -C docs rm -rf inputs',
    'for f in docs/inputs/*; do sed -i s/a/b/ "$f"; done',
    'for f in docs/inputs/*.md; do echo x > $f; done',
    'ls docs/inputs/*.md | while read f; do rm "$f"; done',
    'sed -i ''s/a/b/w docs/inputs/a.md'' README.md',
    'sed -i "s#docs/inputs#x#" docs/inputs/a.md'
)
$nestedAllowed += @(
    'T=$(mktemp -d); cd $T && rm -rf docs',
    'T="$(mktemp -d)"; rm -rf "$T/docs"',
    'cd "$TEMP" && rm -rf docs',
    'rm -rf "$TMPDIR/docs"',
    'rm -rf $OUT/docs',
    'OUT=build; rm -rf "$OUT/docs"',
    'cd "$CLAUDE_PROJECT_DIR/.." && rm -rf docs',
    'cd "$(dirname "$0")/.." && rm -rf build && ls docs',
    'sed -i "s#docs/inputs#x#" README.md',
    'sed -i ''s/docs\/a/b/g'' README.md',
    'git grep -l docs | xargs sed -i s/a/b/',
    'git grep -l a docs | xargs cat',
    'git ls-files docs | xargs wc -l',
    'git grep -l a src | xargs sed -i s/a/b/',
    'for f in $(find docs -name ''*.md''); do cat $f; done',
    'for f in $(find src -name ''*.md''); do rm $f; done',
    'find docs -name ''*.md'' | while read -r f; do wc -l "$f"; done',
    'find . -path ''./docs/*'' -name ''*.md''',
    'find . -path ''./docs/outputs/*'' -delete',
    'find . -not -path ''./docs/*'' -name ''*.tmp'' -delete',
    'find docs -type f -exec bash -c ''wc -l "$1"'' _ {} \;',
    'Get-ChildItem docs -Recurse | Where-Object { $_.Extension -eq ''.md'' } | Select-Object Name',
    'Get-ChildItem docs | Where-Object { $_.Name } | ForEach-Object { Remove-Item tmp.txt }',
    'Get-ChildItem docs; Get-ChildItem build | Remove-Item',
    'foreach ($f in (Get-ChildItem docs -Recurse)) { Get-Content $f.FullName }',
    '(Get-ChildItem docs -Recurse).Count',
    'cat $(grep -rl a docs)',
    'Join-Path docs inputs | Get-ChildItem',
    'Get-ChildItem (Join-Path docs inputs)',
    'D=docs; ls $D',
    'F=docs/inputs/a.md; cat $F > out.txt',
    'env -C docs ls inputs',
    'for f in docs/inputs/*; do sed -n 1p "$f"; done',
    'ls docs/inputs/*.md | while read f; do cat "$f"; done'
)
foreach ($c in $nestedBlocked) { Assert "should block for a nested folder: $c" (Test-CommandWritesInput $c) }
foreach ($c in $nestedAllowed) { Assert "should allow for a nested folder: $c" (-not (Test-CommandWritesInput $c)) }
foreach ($c in @('git clean -fd docs', 'git checkout -- docs', 'git checkout docs', 'git restore docs', 'git restore ./docs/', 'git stash push -- docs', 'git stash push -u docs', 'git clean -fd docs/*', 'git add docs && git stash')) { Assert "should count as discarding for a nested folder: $c" ([bool](Get-CommandDiscards $c)) }
Assert 'new documents added with their parent folder count as lost' ((Get-CommandDiscards 'git add docs && git stash') -eq 'untracked')
foreach ($c in @('git clean -fd docs/outputs', 'git clean -fd -e docs/inputs docs', 'git clean -fd -e docs', 'git clean -fdn docs', 'git restore docs/outputs', 'git restore --staged docs', 'git checkout -- docs/a.md', 'git stash push -- docs/outputs', 'git switch docs')) { Assert "should not count as discarding for a nested folder: $c" (-not (Get-CommandDiscards $c)) }
foreach ($c in @($discards)) { Assert "should still count as discarding: $c" ([bool](Get-CommandDiscards $c)) }
# The folder of the project may have special characters in its name
$realRoot = $HarnessRoot
foreach ($name in @("O'Brien", 'app (1)', 'a & b', 'a;b', '{x}', 'a,b', 'a$b [1]')) {
    $HarnessRoot = "C:/work/$name"
    foreach ($c in @("rm -rf `"$HarnessRoot/docs`"", "cd `"$HarnessRoot`" && rm -rf docs", "cd `"$HarnessRoot/docs`"; rm -rf *", "cd `"$HarnessRoot/docs`"; rm -rf inputs")) {
        if ($name -match '\$') { $c = $c.Replace('$', '\$') }
        Assert "should block below '$name': $c" (Test-CommandWritesInput $c)
    }
    Assert "should allow below '$name'" (-not (Test-CommandWritesInput "cd `"$HarnessRoot`" && rm -rf build && ls docs"))
}
$HarnessRoot = $realRoot
# A hook that takes too long does not block. Bounds are generous: they catch exponential and quadratic growth only
foreach ($slow in @(('../' * 40), ('../' * 10000), ('A=1 ' * 6000), ('then ' * 6000), ('cd $( ' * 3000))) {
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $answer = Test-CommandWritesInput "ls $slow`nrm -rf docs/inputs"
    $slowName = "$($slow.Substring(0, 5).Trim()) x $($slow.Length)"
    Assert "a long command is still blocked: $slowName" $answer
    Assert "a long command is checked in time: $slowName ($([int]$clock.Elapsed.TotalSeconds) s)" ($clock.Elapsed.TotalSeconds -lt 15)
}
Assert 'a path with .. is recognized' ((Test-InputPath 'D:\app\docs\outputs\..\inputs\a.md') -and (Test-InputPath 'docs/./inputs/a.md') -and -not (Test-InputPath 'docs/inputs/../outputs/a.md') -and -not (Test-InputPath 'D:\app\mydocs\inputs\a.md'))
$HarnessPaths.Input = $realPath
$HarnessPathRegex.Input = [regex]::Escape($realPath)

# The hook itself, as Claude Code calls it
$psExe = (Get-Process -Id $PID).Path
function Invoke-Hook { param([string]$Tool, [hashtable]$ToolInput, [string]$Hooks = $hooks, [string]$Cwd = '')
    $ErrorActionPreference = 'Continue'
    # UTF-8, as Claude Code sends it; Windows PowerShell only looks at the global variable
    $previous = $global:OutputEncoding
    $global:OutputEncoding = New-Object System.Text.UTF8Encoding $false
    $null = (@{ tool_name = $Tool; tool_input = $ToolInput; cwd = $Cwd } | ConvertTo-Json -Compress) |
        & $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Hooks 'protect-input.ps1') 2>&1
    $global:OutputEncoding = $previous
    return $LASTEXITCODE
}
Assert 'hook blocks Write into the folder' ((Invoke-Hook 'Write' @{ file_path = 'D:\app\docs\inputs\a.md'; content = 'x' }) -eq 2)
Assert 'hook ignores file content' ((Invoke-Hook 'Write' @{ file_path = 'docs/a.md'; content = 'rm docs/inputs/a.md' }) -eq 0)
Assert 'hook blocks a shell write' ((Invoke-Hook 'Bash' @{ command = 'rm docs/inputs/a.md' }) -eq 2)
Assert 'hook allows a shell read' ((Invoke-Hook 'Bash' @{ command = 'cat docs/inputs/a.md' }) -eq 0)

foreach ($unreadable in @('{broken', '')) {
    $answer = $unreadable | & $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $hooks 'protect-input.ps1') | Out-String
    Assert "hook asks when it cannot read the call: '$unreadable'" ($LASTEXITCODE -eq 0 -and $answer -match '"permissionDecision":"ask"')
}

# Commands that discard everything are blocked only while 01_Input/ has uncommitted documents
$app = Join-Path ([System.IO.Path]::GetTempPath()) ("input-guard-D$([char]0x1EF1) $([char]0xE1)n-" + [guid]::NewGuid().ToString('N')) # a Vietnamese folder name
try {
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $app '.harness/scripts'), (Join-Path $app '01_Input')
    Copy-Item $hooks -Destination (Join-Path $app '.harness') -Recurse
    Copy-Item (Join-Path $scripts 'lib') -Destination (Join-Path $app '.harness/scripts') -Recurse
    # Here the folder lies at the root of the repository; the part about 'nested' uses the real path
    $pathsFile = Join-Path $app '.harness/scripts/lib/harness-paths.ps1'
    [System.IO.File]::WriteAllText($pathsFile, ([System.IO.File]::ReadAllText($pathsFile) -replace "(?m)^(\s+Input\s+= ')[^']*'", "`${1}01_Input'"))
    $null = & git -C $app init -q
    $appHooks = Join-Path $app '.harness/hooks'
    Assert 'hook allows git clean while 01_Input/ has nothing new' ((Invoke-Hook 'Bash' @{ command = 'git clean -fdx' } $appHooks) -eq 0)
    [System.IO.File]::WriteAllText((Join-Path $app '01_Input/new.md'), 'x')
    Assert 'hook blocks git clean while 01_Input/ has a new document' ((Invoke-Hook 'Bash' @{ command = 'git clean -fdx' } $appHooks) -eq 2)
    Assert 'hook blocks it as well when Claude Code names the folder' ((Invoke-Hook 'Bash' @{ command = 'git clean -fdx' } $appHooks $app) -eq 2)
    Assert 'hook allows git clean in another folder' ((Invoke-Hook 'Bash' @{ command = 'git clean -fdx' } $appHooks (Split-Path -Parent $app)) -eq 0)
    Assert 'hook allows commands that keep new documents' ((Invoke-Hook 'Bash' @{ command = 'git reset --hard; git stash' } $appHooks) -eq 0)
    foreach ($c in @('git add -A && git stash', '{ git add -A; git stash; }', 'git add . && git reset --hard', 'git stash -um "wip"')) {
        Assert "hook blocks a new document being lost: $c" ((Invoke-Hook 'Bash' @{ command = $c } $appHooks) -eq 2)
    }
    foreach ($c in @('git add src/a.ts && git commit -m x && git reset --hard HEAD', 'git remote add up x; git stash', 'git add -A && git commit -m x && git reset --hard HEAD', 'git stash; git worktree add ../x main')) {
        Assert "hook allows, new documents stay: $c" ((Invoke-Hook 'Bash' @{ command = $c } $appHooks) -eq 0)
    }
    Assert 'hook still allows git clean without 01_Input/' ((Invoke-Hook 'Bash' @{ command = 'git clean -fdx -e 01_Input' } $appHooks) -eq 0)
    $null = & git -C $app add 01_Input/new.md
    Assert 'hook blocks a hard reset of a staged document' ((Invoke-Hook 'Bash' @{ command = 'git reset --hard' } $appHooks) -eq 2)
    $null = & git -C $app -c user.name=t -c user.email=t@example.invalid commit -q -m x
    [System.IO.File]::WriteAllText((Join-Path $app '.gitignore'), '*.log')
    [System.IO.File]::WriteAllText((Join-Path $app '01_Input/customer.log'), 'x')
    Assert 'hook blocks git clean -x with an ignored document' ((Invoke-Hook 'Bash' @{ command = 'git clean -fdx' } $appHooks) -eq 2)
    Assert 'hook allows git clean that keeps the ignored document' ((Invoke-Hook 'Bash' @{ command = 'git clean -fd' } $appHooks) -eq 0)

    # The same hook with the folder below docs/
    $nested = Join-Path $app 'nested'
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $nested '.harness/scripts'), (Join-Path $nested 'docs/inputs'), (Join-Path $nested 'docs/outputs')
    Copy-Item $hooks -Destination (Join-Path $nested '.harness') -Recurse
    Copy-Item (Join-Path $scripts 'lib') -Destination (Join-Path $nested '.harness/scripts') -Recurse
    $null = & git -C $nested init -q
    $nestedHooks = Join-Path $nested '.harness/hooks'
    $docs = Join-Path $nested 'docs'
    Assert 'nested: hook blocks a write from the root' ((Invoke-Hook 'Bash' @{ command = 'rm -rf docs/inputs' } $nestedHooks $nested) -eq 2)
    Assert 'nested: hook blocks removing the parent' ((Invoke-Hook 'Bash' @{ command = 'rm -rf docs' } $nestedHooks $nested) -eq 2)
    Assert 'nested: hook blocks a relative path when the shell is in the parent' ((Invoke-Hook 'Bash' @{ command = 'rm -rf inputs' } $nestedHooks $docs) -eq 2)
    Assert 'nested: hook allows other folders of the parent' ((Invoke-Hook 'Bash' @{ command = 'rm -rf outputs/old && cat inputs/a.md' } $nestedHooks $docs) -eq 0)
    Assert 'nested: hook allows the same name elsewhere' ((Invoke-Hook 'Bash' @{ command = 'rm -rf inputs docs' } $nestedHooks (Split-Path -Parent $app)) -eq 0)
    # Another checkout of a project with this harness, such as a worktree, holds documents of the user as well
    $other = Join-Path $app 'other'
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $other '.harness/hooks'), (Join-Path $other 'docs/inputs'), (Join-Path $app 'plain/docs')
    Copy-Item (Join-Path $hooks 'protect-input.ps1') (Join-Path $other '.harness/hooks')
    foreach ($c in @('cd ../other && rm -rf docs', 'rm -rf ../other/docs', 'cd ../other/docs && rm -rf inputs')) { Assert "nested: hook blocks it in another checkout: $c" ((Invoke-Hook 'Bash' @{ command = $c } $nestedHooks $nested) -eq 2) }
    foreach ($c in @('cd ../plain && rm -rf docs', 'cd ../other && rm -rf build && ls docs')) { Assert "nested: hook allows: $c" ((Invoke-Hook 'Bash' @{ command = $c } $nestedHooks $nested) -eq 0) }
    Assert 'nested: hook allows git restore of the parent while nothing is lost' ((Invoke-Hook 'Bash' @{ command = 'git clean -fd docs' } $nestedHooks $nested) -eq 0)
    [System.IO.File]::WriteAllText((Join-Path $nested 'docs/inputs/new.md'), 'x')
    Assert 'nested: hook blocks git clean of the parent while it holds a new document' ((Invoke-Hook 'Bash' @{ command = 'git clean -fd docs' } $nestedHooks $nested) -eq 2)
    Assert 'nested: hook allows git clean that spares the folder' ((Invoke-Hook 'Bash' @{ command = 'git clean -fd -e docs/inputs docs' } $nestedHooks $nested) -eq 0)

    # Without the library that knows the rules nothing was checked, so the user decides
    Remove-Item (Join-Path $nested '.harness/scripts/lib/input-guard.ps1')
    foreach ($call in @('{"tool_name":"Bash","tool_input":{"command":"rm -rf docs"}}', '{"tool_name":"Write","tool_input":{"file_path":"docs/inputs/a.md"}}')) {
        $answer = $call | & $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $nestedHooks 'protect-input.ps1') | Out-String
        Assert "hook asks when input-guard.ps1 is missing: $call" ($LASTEXITCODE -eq 0 -and $answer -match '"permissionDecision":"ask"')
    }

    # An update keeps a harness-common.ps1 that the project has edited, so the guard may meet an older one without paths
    $library = Join-Path $app '.harness/scripts/lib/harness-common.ps1'
    $older = [System.IO.File]::ReadAllText($library) -replace '(?m)^if \(-not \$HarnessPaths\).*$', ''
    Assert 'the older library in this test knows no paths' ($older -notmatch 'harness-paths')
    [System.IO.File]::WriteAllText($library, $older)
    Assert 'hook blocks a shell write next to an older library' ((Invoke-Hook 'Bash' @{ command = 'rm -rf 01_Input' } $appHooks) -eq 2)
    Assert 'hook blocks Write next to an older library' ((Invoke-Hook 'Write' @{ file_path = '01_Input/a.md' } $appHooks) -eq 2)
    Assert 'hook allows other files next to an older library' ((Invoke-Hook 'Write' @{ file_path = '/home/u/app/src/a.md' } $appHooks) -eq 0)
    Remove-Item (Join-Path $app '.harness/scripts/lib/harness-paths.ps1')
    $answer = '{"tool_name":"Bash","tool_input":{"command":"rm -rf 01_Input"}}' | & $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $appHooks 'protect-input.ps1') | Out-String
    Assert 'hook asks when its paths are missing' ($LASTEXITCODE -eq 0 -and $answer -match '"permissionDecision":"ask"' -and $answer -match 'docs/inputs/')
} finally {
    if (Test-Path $app) { Remove-Item -Path $app -Recurse -Force }
}

Write-Host "$($script:passed) passed, $($script:failures) failed."
if ($script:failures -gt 0) { exit 1 }
exit 0
