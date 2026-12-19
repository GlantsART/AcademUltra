# Runs one task through DeepSeek Harness headless with the OpenAI Codex provider (gpt-6.2-astra),
# then verifies from the persisted session which provider/model actually answered.
# Usage: powershell -File tools/dsh/run_gpt.ps1 -Task tools/dsh/tasks/<name>.md -Name <name>
param(
    [Parameter(Mandatory = $true)][string]$Task,
    [Parameter(Mandatory = $true)][string]$Name,
    [string]$SessionId = ''
)
$ErrorActionPreference = 'Continue'
# PowerShell 5.1 pipes to native programs as ASCII by default: Cyrillic task text would turn into '?'.
$utf8 = New-Object System.Text.UTF8Encoding $false
$OutputEncoding = $utf8
[Console]::OutputEncoding = $utf8
[Console]::InputEncoding = $utf8
$root = 'd:\development\vibecodding\UltraAcadem'
Set-Location $root
$dsh = Join-Path $env:LOCALAPPDATA 'Programs\DeepSeek Harness\resources\runtime\cli\bin\dsh.cmd'
$overlay = Join-Path $root 'tools\dsh\headless-openai.yml'
$log = Join-Path $root "logs\gpt-$Name.jsonl"
$taskText = Get-Content -Raw -Encoding utf8 (Join-Path $root $Task)
$pre = Join-Path $root 'tools\dsh\tasks\_preamble.md'
$leaf = Split-Path $Task -Leaf
if ($leaf -ne 'map.md' -and -not $leaf.StartsWith('fix_') -and (Test-Path $pre)) {
    $taskText = (Get-Content -Raw -Encoding utf8 $pre) + "`n`n" + $taskText
}

$start = Get-Date
$dshArgs = @('--profile', 'headless', '--patch', $overlay, '--json', '--permission-mode', 'workspace-write', '--approval-policy', 'never')
if ($SessionId) { $dshArgs += @('--session-id', $SessionId) }
$taskText | & $dsh @dshArgs - 2>&1 | Out-File -Encoding utf8 $log
$code = $LASTEXITCODE
$mins = [math]::Round(((Get-Date) - $start).TotalMinutes, 1)

$sid = $null
foreach ($line in Get-Content $log -Encoding utf8) {
    if ($line -match '"sessionId":"(session-[0-9a-f-]+)"') { $sid = $Matches[1]; break }
}
"=== $Name exit=$code minutes=$mins session=$sid"
if ($sid) { node (Join-Path $root 'tools\dsh\session_models.js') $sid }
$final = Get-Content $log -Encoding utf8 | Where-Object { $_ -match '^\{"type":"final"' } | Select-Object -Last 1
if ($final) { "FINAL: " + $final.Substring(0, [math]::Min(3000, $final.Length)) } else { "NO_FINAL"; Get-Content $log -Tail 15 }
