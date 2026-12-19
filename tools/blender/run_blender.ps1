# Runs a Blender asset script with output redirection (Blender here may only write to LocalLow),
# then copies the produced files into the project.
# Usage: powershell -File tools/blender/run_blender.ps1 blender/scripts/build_weapons.py [more scripts...]
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Scripts)
$root = 'd:\development\vibecodding\UltraAcadem'
Set-Location $root
$stage = Join-Path $env:USERPROFILE 'AppData\LocalLow\UltraAcadem'
$blender = 'D:\Blender\blender.exe'
foreach ($s in $Scripts) {
    $name = [IO.Path]::GetFileNameWithoutExtension($s)
    $log = Join-Path $root "logs\blender-$name.log"
    & $blender -b --factory-startup -P (Join-Path $root 'tools\blender\redirect.py') -P (Join-Path $root $s) 2>&1 |
        Out-File -Encoding utf8 $log
    $errors = Select-String -Path $log -Pattern 'Traceback|Error:|ERROR' | Select-Object -First 12
    $oks = (Select-String -Path $log -Pattern 'ASSET_OK').Count
    "=== $name  ASSET_OK=$oks  log=logs\blender-$name.log"
    $errors | ForEach-Object { '  ' + $_.Line.Trim() }
}
if (Test-Path $stage) {
    Get-ChildItem $stage -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($stage.Length + 1)
        $dst = Join-Path $root $rel
        New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
        Copy-Item $_.FullName $dst -Force
    }
}
"models in project: " + (Get-ChildItem (Join-Path $root 'game\assets\models') -Filter *.glb -ErrorAction SilentlyContinue).Count
