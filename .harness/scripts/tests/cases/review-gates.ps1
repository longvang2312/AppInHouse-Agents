# Maker-checker, merge gate, planning pull requests, preparing the next task, high-risk work.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Maker-checker ---
Start-Case
Write-RepoFile 'src/core/a.txt' 'a'; $sha = Save-Commit 'code'
Write-Handoff -Status REVIEW_PASSED -Commit $sha -Reviewer '@be'
Assert-Run 'self-review fails with the template comment in place' 1 'Maker-checker violation' $validator $localArgs
foreach ($legacy in @('@backend', '@coder')) {
    Write-Handoff -Status REVIEW_PASSED -Commit $sha -Reviewer $legacy
    Assert-Run "review by the old alias $legacy of the same role fails" 1 'Maker-checker violation' $validator $localArgs
}
$oldAliases = [ordered]@{
    '@pm' = '@arch'; '@backend' = '@be'; '@coder' = '@be'; '@data' = '@db'; '@reviewer' = '@qa'
    '@ui' = '@fe'; '@devops' = '@ops'; '@deploy' = '@ops'
}
foreach ($old in $oldAliases.Keys) {
    Write-Handoff -Status REVIEW_PASSED -Commit $sha -Reviewer $oldAliases[$old]
    Write-RepoFile $handoff ([System.IO.File]::ReadAllText((Join-Path $work $handoff)) -replace '(?m)^implementer: "[^"]*"', "implementer: `"$old`"")
    Assert-Run "old alias $old as implementer cannot be reviewed by $($oldAliases[$old])" 1 'Maker-checker violation' $validator $localArgs
}
Write-Handoff -Status REVIEW_PASSED -Commit $sha -Reviewer '@qa + @sec'
Assert-Run 'independent review passes' 0 '' $validator $localArgs

# --- CI merge gate ---
$null = Save-Commit 'review passed'
Assert-Run 'REVIEW_PASSED is not enough to merge' 1 'is not in owned_paths of any APPROVED handoff' $validator $ciArgs
Write-Handoff -Status APPROVED -Commit $sha
Write-RepoFile '.harness/state/progress.md' 'updated'; $null = Save-Commit 'approve + progress'
Assert-Run 'APPROVED with a .harness/state/progress.md update merges' 0 '' $validator $ciArgs
Write-RepoFile 'README.md' 'late edit'; $null = Save-Commit 'late readme'
Assert-Run 'README edit after review is stale' 1 'Stale verification' $validator $ciArgs

Start-Case
Write-RepoFile 'src/core/a.txt' 'a'; Write-RepoFile 'README.md' 'edit'; $sha = Save-Commit 'code + readme'
Write-Handoff -Status APPROVED -Commit $sha -ExtraOwnedPath 'README.md'; $null = Save-Commit 'approve'
Assert-Run 'a README edit in owned_paths before review merges' 0 '' $validator $ciArgs

# --- Planning-only pull requests ---
Start-Case
Write-Handoff -Status PENDING; Write-RepoFile '.harness/state/plans/PLAN-wave1.md' 'plan'; $null = Save-Commit 'plan'
Assert-Run 'planning-only PR with a PENDING handoff merges' 0 '' $validator $ciArgs
Write-RepoFile 'src/core/a.txt' 'a'; $null = Save-Commit 'code'
Assert-Run 'PENDING handoff does not authorize code' 1 'any APPROVED handoff' $validator $ciArgs

Start-Case
Write-RepoFile '.harness/state/tasks/_TEMPLATE-STANDARD.md' 'weakened'; $null = Save-Commit 'template'
Assert-Run 'handoff template change without a handoff fails' 1 'without any added or modified handoff' $validator $ciArgs

# --- Preparing the next task next to an approved one ---
Start-Case
Write-RepoFile 'src/core/a.txt' 'a'; $sha = Save-Commit 'code'
Write-Handoff -Status APPROVED -Commit $sha
Write-Handoff -Id T-002 -Status PENDING -Confirmed ''; $null = Save-Commit 'approve + next'
Assert-Run 'a handoff for the next task keeps the approval valid' 0 '' $validator $ciArgs

Start-Case
foreach ($n in 1..5) { Write-RepoFile "src/core/$n.txt" 'a' }
$sha = Save-Commit 'five files'
Write-Handoff -Status APPROVED -Commit $sha
Write-Handoff -Id T-002 -Template '_TEMPLATE-FAST.md' -ExtraOwnedPath 'src/core/**' -Status PENDING -Confirmed ''; $null = Save-Commit 'approve + next fast'
Assert-Run 'a prepared Fast Lane task is not charged with the files of the approved one' 0 '' $validator $ciArgs

Edit-RepoFile '.harness/state/tasks/T-002-demo.md' '(?m)^requirements_confirmed: null' 'requirements_confirmed: 2026-01-01'
Remove-Item (Join-Path $work $handoff)
Assert-Run 'a PENDING Fast Lane task alone still has its limits' 1 'Fast Lane violation: diff contains 5' $validator $localArgs

# --- Reviewers and high-risk work ---
Write-Handoff -Status APPROVED -Commit $sha -Reviewer '@doc'
Assert-Run 'only @qa and @sec can review' 1 "reviewer must be '@qa'" $validator $localArgs
Write-Handoff -Status APPROVED -Commit $sha -Reviewer '@sec'
Assert-Run '@sec alone is not a review' 1 "'@qa' is part of every review" $validator $localArgs
Write-Handoff -Status APPROVED -Commit $sha
Edit-RepoFile $handoff '(?m)^implementer: "[^"]*"' 'implementer: "@be / @db"'
Assert-Run 'one task for entity and migration names both implementers' 0 '' $validator $localArgs
Write-Handoff -Status APPROVED -Commit $sha
Edit-RepoFile $handoff '(?m)^risk_level: .*$' 'risk_level: HIGH'
Assert-Run 'HIGH risk needs @sec' 1 'Security review missing: risk_level HIGH' $validator $localArgs
Start-Case
Write-RepoFile 'src/auth/login.txt' 'a'; $sha = Save-Commit 'auth'
Write-Handoff -Status APPROVED -Commit $sha -ExtraOwnedPath 'src/auth/**'
Assert-Run 'a high-risk file needs @sec whatever the risk_level' 1 "Security review missing: high-risk file 'src/auth/login.txt'" $validator $localArgs
Write-Handoff -Status APPROVED -Commit $sha -ExtraOwnedPath 'src/auth/**' -Reviewer '@qa + @sec'
Assert-Run 'a high-risk file reviewed by @sec passes' 0 '' $validator $localArgs

# --- enabledRoles and highRiskPaths (Step 11) ---
Start-Case
Write-Handoff
Edit-RepoFile $handoff '(?m)^implementer: "[^"]*"' 'implementer: "@doc"'
Assert-Run 'disabled role @doc as implementer fails' 1 "Role '@doc' in implementer '@doc' is not enabled" $validator $localArgs
Edit-RepoFile $handoff '(?m)^implementer: "[^"]*"' 'implementer: "@db"'
Assert-Run '@db is allowed even when not in enabledRoles' 0 '' $validator $localArgs
Edit-RepoFile $handoff '(?m)^implementer: "[^"]*"' 'implementer: "@be / @db"'
Assert-Run '@be / @db is allowed when @db is not in enabledRoles' 0 '' $validator $localArgs
Edit-RepoFile $handoff '(?m)^implementer: "[^"]*"' 'implementer: ","'
Assert-Run 'an implementer that names no role fails' 1 "implementer ',' names no role" $validator $localArgs
Write-RepoFile '.harness/config.json' '{ "mainBranch": "main", "buildCommand": "git --version", "testCommand": "git --version", "enabledRoles": ["@arch", "@be", "@fe", "@qa", "@doc"], "highRiskPaths": [] }'
Write-Handoff -ExtraOwnedPath '.harness/config.json'
Edit-RepoFile $handoff '(?m)^implementer: "[^"]*"' 'implementer: "@doc"'
Assert-Run 'enabling @doc in enabledRoles lets it pass' 0 '' $validator $localArgs
Assert-Run 'status.ps1 prints enabled roles' 0 'Enabled roles: @arch, @be, @fe, @qa, @doc' 'status.ps1'
Write-Handoff -Template '_TEMPLATE-FAST.md' -ExtraOwnedPath 'src/auth/**'
Assert-Run 'empty highRiskPaths still keeps built-in high-risk patterns' 1 'touches high-risk area' $validator $localArgs
Write-RepoFile '.harness/config.json' '{ "mainBranch": "main", "enabledRoles": ["@arch", "@be", "@fe", "@qa", "@unknown"] }'
Assert-Run 'unknown role in enabledRoles fails' 1 "unknown role in enabledRoles: '@unknown'" $validator $localArgs
Write-RepoFile '.harness/config.json' '{ "mainBranch": "main", "enabledRoles": ["@be", "@fe", "@qa"] }'
Assert-Run 'disabling @arch in enabledRoles fails' 1 "cannot disable '@arch'" $validator $localArgs

# Last case of this group: it moves 'main'
Start-Case
Write-RepoFile 'src/core/a.txt' 'a'; $sha = Save-Commit 'code'
Write-Handoff -Status APPROVED -Commit $sha -Reviewer '@sec'; $null = Save-Commit 'approved by an older version'
$null = Invoke-GitQuiet branch -f main HEAD
Assert-Run 'a finished handoff reviewed by @sec alone stays valid once it is in the base branch' 0 '' $validator $localArgs
