<#
.SYNOPSIS
    PreToolUse Hook (v2.3): Blocks agent write, edit, copy, or delete operations targeting 01_Input/.
    Parses JSON hook payload from stdin (Claude Code hook format). Exits with code 2 to block.
    Note: This hook is a local assistant guardrail only; CI (ci-pr.yml) is the authoritative gate.
    Compatible with Windows PowerShell 5.1 and PowerShell 7+ (pwsh).
#>
$ErrorActionPreference = 'SilentlyContinue'
$inputText = [Console]::In.ReadToEnd()

if ([string]::IsNullOrWhiteSpace($inputText)) {
    exit 0
}

try {
    $payload = $inputText | ConvertFrom-Json
} catch {
    exit 0
}

if ($null -eq $payload -or [string]::IsNullOrWhiteSpace($payload.tool_name)) {
    exit 0
}

$toolName  = [string]$payload.tool_name
$toolInput = $payload.tool_input

function Test-TargetsInputDir {
    param([string]$TargetPath)
    if ([string]::IsNullOrWhiteSpace($TargetPath)) { return $false }
    $norm = $TargetPath.Replace('\', '/')
    return ($norm -imatch '(^|/)01_Input(/|$)')
}

# 1. File-editing tools: inspect ONLY target path fields, NEVER file content
if ($toolName -in @('Edit', 'Write', 'NotebookEdit')) {
    $paths = @()
    if ($null -ne $toolInput) {
        if ($toolInput.PSObject.Properties['file_path'])     { $paths += [string]$toolInput.file_path }
        if ($toolInput.PSObject.Properties['notebook_path']) { $paths += [string]$toolInput.notebook_path }
        if ($toolInput.PSObject.Properties['path'])          { $paths += [string]$toolInput.path }
    }
    foreach ($p in $paths) {
        if (Test-TargetsInputDir -TargetPath $p) {
            [Console]::Error.WriteLine("[BLOCKED] 01_Input/ is READ-ONLY for agents per AGENTS.md (target: '$p').")
            exit 2
        }
    }
    exit 0
}

# 2. Shell tools (Bash / PowerShell): allow read-only commands; block write/copy/mutate commands targeting 01_Input/
if ($toolName -in @('Bash', 'PowerShell')) {
    $cmd = ''
    if ($null -ne $toolInput -and $toolInput.PSObject.Properties['command']) {
        $cmd = [string]$toolInput.command
    }
    if ([string]::IsNullOrWhiteSpace($cmd)) {
        exit 0
    }

    if ($cmd -imatch '(^|["''\s\\/])01_Input([\\/"''\s]|$)') {
        $mutatingPattern = '(?i)(\bRemove-Item\b|\brm\s|\bdel\s|\bSet-Content\b|\bAdd-Content\b|\bClear-Content\b|\bOut-File\b|\bNew-Item\b|\bCopy-Item\b|\bMove-Item\b|\bRename-Item\b|\bcp\s|\bmv\s|\btee\b|\btouch\s|\bsed\s+[^\r\n]*-i|>>|>\s*[^\r\n]*01_Input)'
        if ($cmd -match $mutatingPattern) {
            [Console]::Error.WriteLine("[BLOCKED] 01_Input/ is READ-ONLY for agents per AGENTS.md. Modifying, copying into, or deleting files in 01_Input/ is forbidden.")
            exit 2
        }
    }
}

exit 0
