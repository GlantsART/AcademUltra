# Synthesizes the story lines of stages 3-4 (Anton, Ildar) from mission_lines.tsv into raw TTS wavs in
# tools/audio/_tts (Pavel OneCore voice; Anton a bit faster, Ildar slower). Then run gen_mission_audio.py,
# which gives each speaker his own sound and writes game/assets/audio/voice/*.wav + game/data/mission_lines.json.
param([string]$Prefix = '')
$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot '_tts'
New-Item -ItemType Directory -Force $out | Out-Null
$rows = Get-Content -Encoding utf8 (Join-Path $PSScriptRoot 'mission_lines.tsv') | Select-Object -Skip 1 | Where-Object { $_.Trim() }
$v = New-Object -ComObject SAPI.SpVoice
try {
  $t = New-Object -ComObject SAPI.SpObjectToken
  $t.SetId('HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Speech_OneCore\Voices\Tokens\MSTTS_V110_ruRU_PavelM')
  $v.Voice = $t
} catch {
  foreach ($x in $v.GetVoices()) { if ($x.GetDescription() -like '*Russian*') { $v.Voice = $x; break } }
}
$pavel = $v.Voice
foreach ($row in $rows) {
  $c = $row -split "`t"
  $id = $c[0]; $speaker = $c[1]; $tts = $c[3]
  if (!$id.StartsWith($Prefix)) { continue }
  if ($speaker -eq 'sonya') {
    $irina = New-Object -ComObject SAPI.SpObjectToken
    $irina.SetId('HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Speech_OneCore\Voices\Tokens\MSTTS_V110_ruRU_IrinaM')
    $v.Voice = $irina
  } else { $v.Voice = $pavel }
  $v.Rate = if ($speaker -eq 'ildar' -or $id -in 'rescue_grief','rescue_goodbye') { -2 } elseif ($speaker -eq 'sonya') { 2 } else { 1 }
  $f = Join-Path $out ($id + '.wav')
  $fs = New-Object -ComObject SAPI.SpFileStream
  $fs.Open($f, 3, $false); $v.AudioOutputStream = $fs
  $v.Speak($tts, 0) | Out-Null
  $fs.Close()
  Write-Host "$id ($speaker)"
}
