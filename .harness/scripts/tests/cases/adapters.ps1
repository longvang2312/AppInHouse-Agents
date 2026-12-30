# Skill mirrors, reading lists and entry files of the AI tools.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Every shipped adapter tells agents to ask before editing ---
foreach ($rel in @('AGENTS.md', 'CLAUDE.md', 'GEMINI.md', '.windsurfrules', '.github/copilot-instructions.md', '.cursor/rules/00-harness.mdc', '.harness/workflows/intake-reminder.txt')) {
    Assert-That "$rel links the request intake workflow" ([System.IO.File]::ReadAllText((Join-Path $work $rel)) -match '\.harness/workflows/intake\.md')
}

# --- Skills of the project next to generated ones ---
Start-Case
$sync = 'sync-adapters.ps1'
$claude = Join-Path $work '.claude/skills'
$core = @(Get-ChildItem (Join-Path $work '.github/skills') -Directory | ForEach-Object { $_.Name })
Assert-That 'the 8 roles keep their skill names' (($core -join ' ') -eq '01-orchestrator-architect 02-implementation-backend 03-data-engineer 04-qa-engineer 05-security-reviewer 06-documentation-engineer 07-frontend-ui-ux 08-devops-deployment')
$skill = { param($n, $body) "---`nname: $n`ndescription: test`n---`n$body`n" }
Write-RepoFile '.claude/skills/brand/SKILL.md' 'mine'
Write-RepoFile ".claude/skills/$($core[1])/SKILL.md" 'my own skill with a harness name'
Write-RepoFile '.cursor/skills/.gitignore' "drafts/`n"
$null = Save-Commit 'project skills'
Write-RepoFile ".claude/skills/$($core[0])/SKILL.md" 'mirror made by an older version'
Write-RepoFile 'ext/shared/SKILL.md' (& $skill 'shared' 'v1')
Write-RepoFile 'ext/brand/SKILL.md' (& $skill 'brand' 'external')
$ext = @('-ExtraSkillDirs', (Join-Path $work 'ext'))
Assert-Run 'sync warns about name collisions' 0 "Kept 'brand'" $sync $ext
Assert-That 'sync keeps the skills of the project' ([System.IO.File]::ReadAllText("$claude/brand/SKILL.md") -eq 'mine' -and [System.IO.File]::ReadAllText("$claude/$($core[1])/SKILL.md") -match 'my own skill')
Assert-That 'sync replaces an older mirror and adds external skills' ([System.IO.File]::ReadAllText("$claude/$($core[0])/SKILL.md") -notmatch 'older version' -and (Test-Path "$claude/shared/SKILL.md"))
Assert-That 'sync keeps the project rules in a nested .gitignore' ([System.IO.File]::ReadAllText((Join-Path $work '.cursor/skills/.gitignore')).StartsWith("drafts/`n#"))
Write-RepoFile '.claude/skills/later/SKILL.md' 'added later'
$seen = @(Invoke-GitQuiet status --porcelain -uall '--' .claude/skills)
Assert-That 'Git sees new project skills but no generated ones' ($seen.Count -eq 1 -and $seen[0] -match 'later/SKILL\.md')
Assert-Run 'check accepts project skills' 0 'left alone: .*later' $sync (@('-Check') + $ext)
Assert-Run 'check reports a generated skill that left the source' 1 "Stale skill 'shared'" $sync @('-Check')
Assert-Run 'sync removes a generated skill that left the source' 0 "\[REMOVE\] 'shared'" $sync @('-Sync')
Assert-That 'only the generated skill is removed' (-not (Test-Path "$claude/shared") -and (Test-Path "$claude/later/SKILL.md") -and (Test-Path "$claude/brand/SKILL.md"))

Start-Case
$github = @('-Check', '-Targets', 'github')
Assert-Run 'check passes for the committed skills' 0 'in sync' $sync $github
Edit-RepoFile '.harness/roles/04-qa.md' '\z' "`nmore`n"
Assert-Run 'check reports a changed role file' 1 "Content mismatch for '04-qa-engineer'[\s\S]*'SKILL\.md' differs" $sync $github
Assert-Run 'sync writes it to the committed skills' 0 'SYNC' $sync @('-Sync', '-Targets', 'github')
Assert-That 'the generated SKILL.md is the role file' ([System.IO.File]::ReadAllText((Join-Path $work '.github/skills/04-qa-engineer/SKILL.md')) -eq [System.IO.File]::ReadAllText((Join-Path $work '.harness/roles/04-qa.md')))
Assert-Run 'check passes after the sync of a role' 0 'in sync' $sync $github
Write-RepoFile ".github/skills/$($core[0])/notes.md" 'x'
Assert-Run 'check reports an extra file next to a generated SKILL.md' 1 "notes\.md' is not in the source" $sync $github
foreach ($case in @(@("---`nname: ../../src`ndescription: x`n---`n", 'must be a plain name'), @("---`nname: 04-qa-engineer`ndescription: x`n---`n", "has the same name '04-qa-engineer'"), @("---`nname: 09-x`n---`n", "Missing 'description'"), @('no front matter', 'Missing YAML frontmatter'))) {
    Start-Case
    Write-RepoFile '.harness/roles/09-x.md' $case[0]
    Assert-Run "a role file is refused: $($case[1])" 1 $case[1] $sync @('-Sync')
}

# External skills are folders: all their files count, not only SKILL.md
Start-Case
Write-RepoFile 'ext/tool/SKILL.md' (& $skill 'tool' 'v1')
$local = @('-Targets', 'agents') + $ext
$null = & (Join-Path $work ".harness/scripts/$sync") -Sync -Targets agents -ExtraSkillDirs (Join-Path $work 'ext') *>&1
Write-RepoFile 'ext/tool/references/a.md' 'v1'
Assert-Run 'check reports a file missing next to SKILL.md' 1 "Content mismatch[\s\S]*a\.md' is missing" $sync (@('-Check') + $local)
Assert-Run 'sync copies it' 0 'SYNC' $sync (@('-Sync') + $local)
Assert-Run 'check passes after the sync' 0 'in sync' $sync (@('-Check') + $local)
foreach ($root in @('ext', '.agents/skills')) { Write-RepoFile "$root/tool/references/[id].md" 'same' }
Assert-Run 'check accepts a file name with brackets' 0 'in sync' $sync (@('-Check') + $local)
foreach ($case in @(@('ext', 0xFF), @('.agents/skills', 0xFE))) { [System.IO.File]::WriteAllBytes((Join-Path $work "$($case[0])/tool/references/b.png"), [byte[]](0x89, $case[1], 0x80, 0x01)) }
Assert-Run 'check compares binary files byte by byte' 1 "b\.png' differs" $sync (@('-Check') + $local)
Write-RepoFile 'ext/tool/references/a.md' 'v2'
Assert-Run 'check reports a changed file next to SKILL.md' 1 "a\.md' differs" $sync (@('-Check') + $local)
Remove-Item (Join-Path $work 'ext/tool/references') -Recurse -Force
Assert-Run 'check reports a file that left the source' 1 "a\.md' is not in the source" $sync (@('-Check') + $local)

# --- Mirrors made by 2.x: the list has another header, but is still the list of the harness ---
Start-Case
$oldHeader = '# Skills generated by scripts/sync-adapters.ps1 (do not edit below this line)'
$newHeader = '# Skills generated by the AI agent harness (do not edit below this line)'
$entries = (@($core) + 'gone' | ForEach-Object { "/$_/" }) -join "`n"
Write-RepoFile '.github/skills/.harness-synced' "$oldHeader`n$entries`n"
Write-RepoFile '.claude/skills/.gitignore' "drafts/`n$oldHeader`n$entries`n"
foreach ($root in @('.github/skills', '.claude/skills')) { Write-RepoFile "$root/gone/SKILL.md" 'left the harness'; Write-RepoFile "$root/$($core[0])/SKILL.md" 'text of 2.21.0' }
Write-RepoFile '.claude/skills/brand/SKILL.md' 'mine'
Assert-Run 'check knows the skills made by 2.x' 1 "Stale skill 'gone'[\s\S]*Content mismatch for '$($core[0])'" $sync $github
Assert-Run 'sync takes over the mirrors of 2.x without a warning' 0 '\A(?![\s\S]*\[WARN\])[\s\S]*\[REMOVE\] ''gone''' $sync @('-Sync')
foreach ($rel in @('.github/skills/.harness-synced', '.claude/skills/.gitignore')) {
    $written = [System.IO.File]::ReadAllText((Join-Path $work $rel))
    Assert-That "one list in $rel, with the new header" ([regex]::Matches($written, '# Skills generated').Count -eq 1 -and $written.Contains($newHeader) -and [regex]::Matches($written, [regex]::Escape("/$($core[0])/")).Count -eq 1 -and -not $written.Contains('/gone/'))
}
Assert-That 'the rules and skills of the project stay' ([System.IO.File]::ReadAllText((Join-Path $work '.claude/skills/.gitignore')).StartsWith("drafts/`n#") -and [System.IO.File]::ReadAllText("$claude/brand/SKILL.md") -eq 'mine' -and -not (Test-Path "$claude/gone"))

# --- One reading list per role: adapters only point to the skill ---
Start-Case
$verify = 'check-adapters.ps1'
Assert-Run 'the shipped adapters point to the shared reading lists, without a warning' 0 '\A(?![\s\S]*\[WARN\])' $verify @('-CiOnly')
Write-RepoFile '.claude/agents/my-agent.md' 'my own agent, reads .harness/rules/core.md'
Assert-Run 'an agent the project added is its own business' 0 '' $verify @('-CiOnly')
Edit-RepoFile '.claude/agents/data-agent.md' '03-db' '02-be'
Assert-Run 'an agent that points to the wrong skill fails' 1 "data-agent\.md' does not point to '\.harness/roles/03-db" $verify @('-CiOnly')
foreach ($rel in @('CLAUDE.md', 'GEMINI.md', '.windsurfrules', '.cursor/rules/00-harness.mdc', '.github/copilot-instructions.md', '.cursor/commands/review-task.md', '.github/prompts/plan-wave.prompt.md', '.claude/agents/qa-agent.md')) {
    Start-Case
    Edit-RepoFile $rel '\z' "`nAlso read .harness/rules/contextual/db.md`n"
    $own = $rel -match 'commands|prompts|agents/'
    Assert-Run "$rel with its own reading list: $(if ($own) { 'fails' } else { 'warns' })" $(if ($own) { 1 } else { 0 }) 'keeps its own reading list' $verify @('-CiOnly')
}
Start-Case
Write-RepoFile 'CLAUDE.md' "Follow AGENTS.md. See docs/api.md for the API."
$null = Invoke-GitQuiet rm -q docs/runbooks/README.md
Assert-Run 'an entry file of the project with a missing file only warns; project-owned folders may change' 0 "WARN\] \[Read First\] 'CLAUDE\.md' names a file that does not exist: docs/api\.md" $verify @('-CiOnly')
Edit-RepoFile '.cursor/commands/review-task.md' '05-sec' '02-be'
Edit-RepoFile '.harness/roles/07-fe.md' '`\.harness/rules/contextual/ui\.md`, ' ''
Edit-RepoFile '.harness/roles/02-be.md' '(?m)^After the files for every role' 'After `.harness/state/progress.md` and the files for every role'
Edit-RepoFile '.claude/agents/data-agent.md' '\z' "`nRead all of .harness\rules too`n"
Assert-Run 'a wrong command skill, a missing role rule, a repeated shared file and a list given as a folder fail' 1 "02-be\.md' repeats \.harness/state/progress\.md[\s\S]*07-fe\.md' does not list \.harness/rules/contextual/ui\.md[\s\S]*data-agent\.md' keeps its own reading list[\s\S]*review-task\.md' does not point to '\.harness/roles/05-sec" $verify @('-CiOnly')
Start-Case
foreach ($rel in @('.harness/roles/04-qa.md', '.harness/roles/05-sec.md')) { Edit-RepoFile $rel '(?m)^(After the files for every role.*?)`\.harness/rules/contextual/security\.md`' '$1the security rules' }
Edit-RepoFile '.harness/roles/05-sec.md' '`\.harness/rules/review\.md`' 'the review rules'
Assert-Run 'a reviewer role without the security or review rules fails' 1 "04-qa\.md' does not list \.harness/rules/contextual/security\.md[\s\S]*05-sec\.md' does not list \.harness/rules/(review|contextual/security)\.md[\s\S]*05-sec\.md' does not list \.harness/rules/(review|contextual/security)\.md" $verify @('-CiOnly')
foreach ($path in @('.harness/rules/core.md', '.harness/rules/contextual/security.md', '.harness/observability/failure-log.md', 'docs/project-overview.md', 'docs/tech-stack.md')) {
    Start-Case
    Edit-RepoFile '.claude/agents/data-agent.md' '\z' "`nAlso read $path`n"
    Assert-Run "a subagent that lists $path fails" 1 "data-agent\.md' keeps its own reading list" $verify @('-CiOnly')
}
Start-Case
Edit-RepoFile '.claude/agents/documentation-agent.md' 'Read First' 'Read'
Edit-RepoFile '.cursor/commands/plan-wave.md' '01-arch' '01-gone'
Edit-RepoFile '.harness/roles/08-ops.md' 'After the files for every role \(`AGENTS\.md`, Section 2\): ' ''
Edit-RepoFile 'AGENTS.md' '(?m)^- `\.harness/rules/core\.md`.*$' ''
$null = Invoke-GitQuiet rm -q .harness/observability/failure-log.md
$null = Invoke-GitQuiet rm -q .harness/rules/contextual/db.md
Assert-Run 'missing pointers, shared rules and files are reported' 1 "AGENTS\.md' does not list \.harness/rules/core\.md[\s\S]*AGENTS\.md' names a file that does not exist: \.harness/observability/failure-log\.md[\s\S]*03-db\.md' names a file that does not exist[\s\S]*08-ops\.md' does not list AGENTS\.md[\s\S]*documentation-agent\.md' does not point to 'Read First'[\s\S]*01-gone" $verify @('-CiOnly')

# --- Length of the files that every session loads ---
Start-Case
$contract = [System.IO.File]::ReadAllText((Join-Path $work 'AGENTS.md')) -replace "`r`n", "`n"
$room = 80 - $contract.TrimEnd().Split("`n").Count
Assert-That 'the shipped AGENTS.md is within its limits' ($room -ge 0 -and [System.Text.Encoding]::UTF8.GetByteCount($contract) -le 8192)
Write-RepoFile 'AGENTS.md' (($contract.TrimEnd() + ("`n-" * $room) + "`n") -replace "`n", "`r`n")
Assert-Run 'AGENTS.md with exactly 80 lines passes, also with CRLF' 0 '\A(?![\s\S]*\[Length\])' $verify @('-CiOnly')
Write-RepoFile 'AGENTS.md' ($contract.TrimEnd() + ("`n-" * ($room + 1)) + "`n")
Assert-Run 'AGENTS.md with 81 lines fails' 1 "\[Length\] 'AGENTS\.md' has 81 lines" $verify @('-CiOnly')
Write-RepoFile 'AGENTS.md' ($contract.TrimEnd() + ('x' * 8192) + "`n")
Assert-Run 'AGENTS.md above 8 KB fails' 1 "\[Length\] 'AGENTS\.md' has \d+ lines and \d+ bytes" $verify @('-CiOnly')
foreach ($rel in @('CLAUDE.md', 'GEMINI.md', '.windsurfrules', '.cursor/rules/00-harness.mdc', '.github/copilot-instructions.md')) {
    Start-Case
    Edit-RepoFile $rel '\z' ("more`n" * 11)
    Assert-Run "a long $rel only warns" 0 "WARN\] \[Length\] '$([regex]::Escape($rel))' has 1\d lines" $verify @('-CiOnly')
}

# --- Hooks named in .claude/settings.json must exist: a missing one blocks nothing and nobody notices ---
Start-Case
& (Join-Path $work '.harness/scripts/sync-adapters.ps1') -Sync *> $null
Assert-Run 'the shipped hooks are found' 0 'PASSED structural' $verify
Edit-RepoFile '.claude/settings.json' '\.harness/hooks/stop-check\.ps1' '.harness/hooks/gone.ps1'
Assert-Run 'a hook that does not exist fails' 1 'Hook script referenced in settings\.json not found: \.harness/hooks/gone\.ps1' $verify
Start-Case
& (Join-Path $work '.harness/scripts/sync-adapters.ps1') -Sync *> $null
Edit-RepoFile '.claude/settings.json' '\.harness/hooks/' 'scripts/hooks/'
Assert-Run 'hooks at the old place fail' 1 'not found: scripts/hooks/release-guard\.ps1' $verify
