# Runs Blender asset scripts headless and logs the output to logs\blender-<script>.log.
# Usage: powershell -File tools/blender/run_blender.ps1 blender/scripts/build_weapons.py [more scripts...]
# Exit code: 0 when every script succeeded, 1 otherwise (missing script, Blender exit code != 0,
# a Python traceback in the log, Blender not found).
#
# The project root is derived from this file's location (tools\blender\..\..).
# Blender is looked up in this order: $env:BLENDER, D:\Blender\blender.exe,
# the Microsoft Store alias (WindowsApps\blender-launcher.exe), `blender` on PATH.
#
# D:\Blender\blender.exe carries a Low integrity label and may only write under
# %USERPROFILE%\AppData\LocalLow: for it (or when $env:BLENDER_STAGING = 1) the writes into game\ and
# blender\previews\ are redirected by redirect.py into a FRESH stage directory per script run
# (LocalLow\UltraAcadem\<timestamp>-<guid>, passed in $env:ULTRA_STAGE). Only after a successful run the
# files of that stage are copied into the project; the stage is always deleted afterwards, so stale
# outputs of an earlier or failed build can never be copied over the project.
# Other Blenders (e.g. the Store build) write into the project directly.
#
# Logs: an old log is deleted before every run. The Store launcher captures no stdout, so scripts that
# matter (build_drone.py) write their own logs\blender-*.log; a log is only summarized if it was
# written by the current run, otherwise the summary says "diagnostics unavailable".
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Scripts)

function Get-FullPath([string]$p) {
    try { return [IO.Path]::GetFullPath($p.Trim('"')) } catch { return $p }
}

$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).ProviderPath
Set-Location -LiteralPath $root
$env:ULTRA_ROOT = $root

$legacy = Get-FullPath 'D:\Blender\blender.exe'
$store = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\blender-launcher.exe'
$blender = $null
if ($env:BLENDER -and (Test-Path -LiteralPath $env:BLENDER.Trim('"'))) { $blender = $env:BLENDER.Trim('"') }
elseif (Test-Path -LiteralPath $legacy) { $blender = $legacy }
elseif (Test-Path -LiteralPath $store) { $blender = $store }
else {
    $cmd = Get-Command blender -ErrorAction SilentlyContinue
    if ($cmd) { $blender = $cmd.Source }
}
if (-not $blender) { Write-Error 'Blender not found: set $env:BLENDER to blender.exe'; exit 1 }
$blender = Get-FullPath $blender   # normalised: D:/Blender/blender.exe and D:\Blender\..\Blender\blender.exe match
$useStage = ($env:BLENDER_STAGING -eq '1') -or ($blender -ieq $legacy)
$stageBase = Join-Path $env:USERPROFILE 'AppData\LocalLow\UltraAcadem'
$logDir = Join-Path $root 'logs'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
"blender: $blender  stage: $useStage  root: $root"

$failed = 0
foreach ($s in $Scripts) {
    $name = [IO.Path]::GetFileNameWithoutExtension($s)
    $script = if ([IO.Path]::IsPathRooted($s)) { $s } else { Join-Path $root $s }
    $log = Join-Path $logDir "blender-$name.log"
    if (-not (Test-Path -LiteralPath $script -PathType Leaf)) {
        "=== $name  FAILED: script not found: $script"
        $failed++
        continue
    }
    if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue }

    $stage = $null
    if ($useStage) {
        $stage = Join-Path $stageBase ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Force -Path $stage | Out-Null
        $env:ULTRA_STAGE = $stage
    } else {
        Remove-Item Env:ULTRA_STAGE -ErrorAction SilentlyContinue
    }
    $blArgs = @('-b', '--factory-startup', '--python-exit-code', '1')
    if ($useStage) { $blArgs += @('-P', (Join-Path $root 'tools\blender\redirect.py')) }
    $blArgs += @('-P', $script)

    $started = Get-Date
    $global:LASTEXITCODE = $null
    $out = & $blender @blArgs 2>&1
    $code = $LASTEXITCODE          # captured right after the run, before anything else can overwrite it
    if ($null -eq $code) { $code = -1 }

    $captured = @($out | ForEach-Object { "$_" })
    $diag = $false
    if ($captured.Count -gt 0) {
        $captured | Out-File -LiteralPath $log -Encoding utf8
        $diag = $true
    } elseif ((Test-Path -LiteralPath $log) -and ((Get-Item -LiteralPath $log).LastWriteTime -ge $started.AddSeconds(-1))) {
        $diag = $true              # the script wrote its own log during this run
    } elseif (Test-Path -LiteralPath $log) {
        Remove-Item -LiteralPath $log -Force -ErrorAction SilentlyContinue
    }
    $errors = @(); $oks = 0
    if ($diag) {
        $errors = @(Select-String -LiteralPath $log -Pattern 'Traceback|Error:|ERROR' | Select-Object -First 12)
        $oks = @(Select-String -LiteralPath $log -Pattern 'ASSET_OK').Count
    }
    $traceback = $diag -and ($errors | Where-Object { $_.Line -match 'Traceback' })
    $ok = ($code -eq 0) -and (-not $traceback)

    if ($ok) {
        $diagText = if ($diag) { "ASSET_OK=$oks  log=logs\blender-$name.log" } else { 'diagnostics unavailable (no output captured, script wrote no log)' }
        "=== $name  OK  exit=$code  $diagText"
        if ($useStage) {
            $copied = 0
            Get-ChildItem -LiteralPath $stage -Recurse -File | ForEach-Object {
                $rel = $_.FullName.Substring($stage.Length + 1)
                $dst = Join-Path $root $rel
                New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null
                Copy-Item -LiteralPath $_.FullName -Destination $dst -Force
                $copied++
            }
            "    copied back $copied file(s) from the stage"
        }
    } else {
        $failed++
        $diagText = if ($diag) { "log=logs\blender-$name.log" } else { 'diagnostics unavailable (no output captured, script wrote no log)' }
        "=== $name  FAILED  exit=$code  $diagText"
        $errors | ForEach-Object { '  ' + $_.Line.Trim() }
        if ($useStage) { '    nothing copied back from the stage' }
    }
    if ($stage -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
}
Remove-Item Env:ULTRA_STAGE -ErrorAction SilentlyContinue
"models in project: " + @(Get-ChildItem -LiteralPath (Join-Path $root 'game\assets\models') -Filter *.glb -ErrorAction SilentlyContinue).Count
if ($failed -gt 0) { "FAILED scripts: $failed"; exit 1 }
exit 0
