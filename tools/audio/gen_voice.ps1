# Synthesizes agent lines to raw TTS wavs in tools/audio/_tts (Pavel OneCore voice, fallback Irina).
# Then gen_audio.py applies phone fx and writes game/assets/audio/voice/agent_XX.wav
$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot '_tts'
New-Item -ItemType Directory -Force $out | Out-Null
$lines = @(
 'Антон? Слушай внимательно, времени мало.',
 'Говорит спецагент. Фамилия не важна. Бабки Академгородка окончательно озверели и нападают на всех подряд.',
 'Мирных жителей и студентов мы вывели из зоны поражения. В районе остались только они. И ты.',
 'В магазине «Ярче» на другом конце района лежит детонатор. Бомба уже заложена.',
 'Прорвись к магазину и нажми красную кнопку — пойдёт отсчёт. Потом садись в машину у входа и гони по шоссе из города.',
 'У тебя дробовик и автомат. Патроны бесконечные, но магазин перезаряжай вовремя.',
 'И главное: не подпускай их близко. Если бабка прыгает — уворачивайся рывком. Одно касание, и тебе конец.',
 'Удачи, студент. Академ на тебя рассчитывает.'
)
$v = New-Object -ComObject SAPI.SpVoice
$used = 'default'
try {
  $t = New-Object -ComObject SAPI.SpObjectToken
  $t.SetId('HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Speech_OneCore\Voices\Tokens\MSTTS_V110_ruRU_PavelM')
  $v.Voice = $t; $used = 'Microsoft Pavel (OneCore ru-RU)'
} catch {
  foreach ($x in $v.GetVoices()) { if ($x.GetDescription() -like '*Russian*') { $v.Voice = $x; $used = $x.GetDescription(); break } }
}
$v.Rate = 0
for ($i = 0; $i -lt $lines.Count; $i++) {
  $f = Join-Path $out ('agent_{0:D2}.wav' -f ($i + 1))
  $fs = New-Object -ComObject SAPI.SpFileStream
  $fs.Open($f, 3, $false); $v.AudioOutputStream = $fs
  $v.Speak($lines[$i], 0) | Out-Null
  $fs.Close()
}
Set-Content -Path (Join-Path $out 'voice_used.txt') -Value $used -Encoding utf8
Write-Host "Voice: $used"
