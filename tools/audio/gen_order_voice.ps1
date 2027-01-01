# Raw TTS of the agent's line for Order 67 (SUNC) into tools/audio/_tts, the same voice as gen_voice.ps1
# (Pavel OneCore, fallback: any Russian voice). Then run gen_order_audio.py: phone filter and the saber sounds.
$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot '_tts'
New-Item -ItemType Directory -Force $out | Out-Null
$v = New-Object -ComObject SAPI.SpVoice
try {
  $t = New-Object -ComObject SAPI.SpObjectToken
  $t.SetId('HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Speech_OneCore\Voices\Tokens\MSTTS_V110_ruRU_PavelM')
  $v.Voice = $t
} catch {
  foreach ($x in $v.GetVoices()) { if ($x.GetDescription() -like '*Russian*') { $v.Voice = $x; break } }
}
$v.Rate = -2
# the text comes from a UTF-8 file: Windows PowerShell reads a script without a BOM in the ANSI code page
$text = (Get-Content -Encoding utf8 (Join-Path $PSScriptRoot 'order_line.txt') -Raw).Trim()
$fs = New-Object -ComObject SAPI.SpFileStream
$fs.Open((Join-Path $out 'agent_order67.wav'), 3, $false)
$v.AudioOutputStream = $fs
$v.Speak($text, 0) | Out-Null
$fs.Close()
Write-Host "agent_order67: $($v.Voice.GetDescription())"
