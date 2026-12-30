# Skill mirrors, reading lists and entry files of the AI tools.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Every shipped adapter tells agents to ask before editing ---
foreach ($rel in @('AGENTS.md', 'CLAUDE.md', 'GEMINI.md', '.windsurfrules', '.github/copilot-instructions.md', '.cursor/rules/00-core-agents.mdc', '.agent/workflows/intake-reminder.txt')) {
    Assert-That "$rel links the request intake workflow" ([System.IO.File]::ReadAllText((Join-Path $work $rel)) -match '00-request-intake\.md')
}

# --- Skills of the project next to generated ones ---
Start-Case
$sync = 'sync-adapters.ps1'
$claude = Join-Path $work '.claude/skills'
$core = @(Get-ChildItem (Join-Path $work '.agent/skills') -Directory | ForEach-Object { $_.Name })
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
Write-RepoFile ".agent/skills/$($core[0])/references/a.md" 'v1'
Assert-Run 'check reports a file missing next to SKILL.md' 1 "Content mismatch[\s\S]*a\.md' is missing" $sync $github
Assert-Run 'sync copies it' 0 'SYNC' $sync @('-Sync', '-Targets', 'github')
Assert-Run 'check passes after the sync' 0 'in sync' $sync $github
foreach ($root in @('.agent', '.github')) { Write-RepoFile "$root/skills/$($core[0])/references/[id].md" 'same' }
Assert-Run 'check accepts a file name with brackets' 0 'in sync' $sync $github
foreach ($case in @(@('.agent', 0xFF), @('.github', 0xFE))) { [System.IO.File]::WriteAllBytes((Join-Path $work "$($case[0])/skills/$($core[0])/references/b.png"), [byte[]](0x89, $case[1], 0x80, 0x01)) }
Assert-Run 'check compares binary files byte by byte' 1 "b\.png' differs" $sync $github
Write-RepoFile ".agent/skills/$($core[0])/references/a.md" 'v2'
Assert-Run 'check reports a changed file next to SKILL.md' 1 "a\.md' differs" $sync $github
Remove-Item (Join-Path $work ".agent/skills/$($core[0])/references") -Recurse -Force
Assert-Run 'check reports a file that left the source' 1 "a\.md' is not in the source" $sync $github

# --- One reading list per role: adapters only point to the skill ---
Start-Case
$verify = 'verify-adapters.ps1'
Assert-Run 'the shipped adapters point to the shared reading lists, without a warning' 0 '\A(?![\s\S]*\[WARN\])' $verify @('-CiOnly')
Write-RepoFile '.claude/agents/my-agent.md' 'my own agent, reads .agent/rules/00-cowork-and-handoff-rules.md'
Assert-Run 'an agent the project added is its own business' 0 '' $verify @('-CiOnly')
Edit-RepoFile '.claude/agents/data-agent.md' '03-data-engineer' '02-implementation-backend'
Assert-Run 'an agent that points to the wrong skill fails' 1 "data-agent\.md' does not point to '\.agent/skills/03-data-engineer" $verify @('-CiOnly')
foreach ($rel in @('CLAUDE.md', 'GEMINI.md', '.windsurfrules', '.cursor/rules/00-core-agents.mdc', '.github/copilot-instructions.md', '.cursor/commands/review-task.md', '.github/prompts/plan-wave.prompt.md', '.claude/agents/qa-agent.md')) {
    Start-Case
    Edit-RepoFile $rel '\z' "`nAlso read .agent/rules/02-database-rules.md`n"
    $own = $rel -match 'commands|prompts|agents/'
    Assert-Run "$rel with its own reading list: $(if ($own) { 'fails' } else { 'warns' })" $(if ($own) { 1 } else { 0 }) 'keeps its own reading list' $verify @('-CiOnly')
}
Start-Case
Write-RepoFile 'CLAUDE.md' "Follow AGENTS.md. See docs/api.md for the API."
$null = Invoke-GitQuiet rm -q docs/runbooks/README.md
Assert-Run 'an entry file of the project with a missing file only warns; project-owned folders may change' 0 "WARN\] \[Read First\] 'CLAUDE\.md' names a file that does not exist: docs/api\.md" $verify @('-CiOnly')
Edit-RepoFile '.cursor/commands/review-task.md' '05-security-reviewer' '02-implementation-backend'
Edit-RepoFile '.agent/skills/07-frontend-ui-ux/SKILL.md' '`\.agent/rules/04-frontend-ui-ux-rules\.md`, ' ''
Edit-RepoFile '.claude/agents/data-agent.md' '\z' "`nRead all of .agent\rules too`n"
Assert-Run 'a wrong command skill, a missing role rule and a list given as a folder fail' 1 "07-frontend-ui-ux/SKILL\.md' does not list \.agent/rules/04[\s\S]*data-agent\.md' keeps its own reading list[\s\S]*review-task\.md' does not point to '\.agent/skills/05-security-reviewer" $verify @('-CiOnly')
Start-Case
Edit-RepoFile '.claude/agents/documentation-agent.md' 'Read First' 'Read'
Edit-RepoFile '.cursor/commands/plan-wave.md' '01-orchestrator-architect' '01-gone'
Edit-RepoFile '.agent/skills/08-devops-deployment/SKILL.md' ', `\.agent/rules/07-agent-state-rules\.md`' ''
$null = Invoke-GitQuiet rm -q .agent/rules/02-database-rules.md
Assert-Run 'missing pointers, shared rules and files are reported' 1 "03-data-engineer/SKILL\.md' names a file that does not exist[\s\S]*08-devops-deployment/SKILL\.md' does not list \.agent/rules/07[\s\S]*documentation-agent\.md' does not point to 'Read First'[\s\S]*01-gone" $verify @('-CiOnly')
