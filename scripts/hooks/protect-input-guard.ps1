<#
.SYNOPSIS
    PreToolUse Hook: Blocks any write, edit, or delete operation targeting the READ-ONLY 01_Input/ directory.
    Reads JSON hook payload from stdin (Claude Code hook format). Exits with code 2 to block.
#>
$ErrorActionPreference = 'SilentlyContinue'
$inputText = [Console]::In.ReadToEnd()

if ([string]::IsNullOrWhiteSpace($inputText)) {
    exit 0
}

if ($inputText -match '(?i)(^|["''\s\\/])01_Input([\\/"''\s]|$)') {
    if ($inputText -match '(?i)"tool_name"\s*:\s*"(Edit|Write|NotebookEdit)"' -or
        ($inputText -match '(?i)"tool_name"\s*:\s*"Bash"' -and $inputText -match '(?i)(Remove-Item|rm\s|del\s|Set-Content|Out-File|>>|>\s*.*01_Input|mv\s|Move-Item)')) {
        [Console]::Error.WriteLine("[BLOCKED] 01_Input/ is READ-ONLY per AGENTS.md. Modifying or deleting source files is forbidden.")
        exit 2
    }
}

exit 0
