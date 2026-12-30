# Open boxes in every notation.
# Run by run-tests.ps1 in a temporary repository of its own; not a script to start directly.

# --- Open boxes in the Acceptance Criteria section count in every notation ---
foreach ($template in @('TASK-TEMPLATE.md', 'MINI-TASK-TEMPLATE.md')) {
    Start-Case
    Write-RepoFile 'src/core/a.txt' 'a'; $sha = Save-Commit 'code'
    Write-Handoff -Status REVIEW_PASSED -Commit $sha -Template $template -ExtraWhitelist 'src/core/**'; $null = Save-Commit 'review'
    Assert-Run "${template}: all ACs checked passes" 0 'PASSED validation' $validator $localArgs
    $filled = [System.IO.File]::ReadAllText((Join-Path $work $handoff))
    foreach ($line in @('- [ ] AC9: not bold', '  - [ ] **AC9**: indented', '* [ ] **AC9**: star', '1. [ ] AC9: numbered', '- [] AC9: no space', '- [~] **AC9**: partly', '> - [ ] AC9: quoted', '[ ] AC9: no bullet', '- [TODO] **AC9**: text in the box', '- - [ ] AC9: nested', "- ``````bash`n  # comment`n  ## comment`n  ```````n- [ ] AC9: after a code block in a list", "1. ``````bash`n   x`n   ```````n- [ ] AC9: after a code block in a numbered list", "``````bash`nnot closed`n- [ ] AC9: after an open code block", "``````bash`n# a comment, not a heading`nnpm start`n```````n- [ ] AC9: after a code block", "### Details`n- [ ] AC9: below a subheading")) {
        Write-RepoFile $handoff ($filled -replace '(?m)^(- \[x\] \*\*AC2)', "$line`n`n`$1")
        Assert-Run "${template}: an open box fails: $line" 1 '1 unchecked item\(s\) in the Acceptance Criteria section' $validator $localArgs
    }
    Write-RepoFile $handoff ($filled -replace '(?m)^- \[x\] \*\*AC2', '- [X] **AC2')
    Assert-Run "${template}: a capital X counts as checked" 0 'PASSED validation' $validator $localArgs
    foreach ($code in @("- ``````bash`n  # x`n  ``````", "1. ``````bash`n   x`n   ``````", "> ``````bash`n> x`n> ``````", "``````bash`nnot closed")) {
        $before = $filled -replace '(?m)^(## \d\. Acceptance Criteria)', "$code`n`n`$1"
        Write-RepoFile $handoff ($before -replace '(?m)^(- \[x\] \*\*AC2)', "  - [ ] **AC9**: open`n`$1")
        Assert-Run "${template}: a code block before the section hides nothing: $(($code -split "`n")[0])" 1 '1 unchecked item\(s\)' $validator $localArgs
        Write-RepoFile $handoff (($filled -replace '(?m)^(- \[x\] \*\*AC2)', "$code`n`n`$1") + "`n## 9. Notes`n  - [ ] **AC1**: bullet of a checkpoint`n")
        Assert-Run "${template}: a code block in the section does not extend it: $(($code -split "`n")[0])" 0 'PASSED validation' $validator $localArgs
    }
    Write-RepoFile $handoff ($filled -replace '(?m)^(- \[x\] \*\*AC2)', "- [link](x.md), [1] and `n- [x] AC9: done`n`$1")
    Assert-Run "${template}: links and other checked boxes are not open" 0 'PASSED validation' $validator $localArgs
    Write-RepoFile $handoff "$filled`n## 9. Notes`n  - [ ] **AC1**: bullet of a checkpoint`n"
    Assert-Run "${template}: an indented box in another section is a note" 0 'PASSED validation' $validator $localArgs
}
Start-Case
Write-Handoff; Edit-RepoFile $handoff '(?m)^status: .*$' 'status: "BLOCKED_RESCOPE" # waiting for the user'
Assert-Run 'handoff status reads a quoted status with a comment' 0 '"BLOCKED_RESCOPE",[\s\S]*RESCOPE_REQUIRED' 'handoff-status.ps1' @('-Json')
