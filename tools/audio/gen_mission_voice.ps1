param([string]$Model = "$PSScriptRoot/../../build/intro/v5_ru.pt")
# Requires PyTorch, SciPy, NumPy, FFmpeg and https://models.silero.ai/models/tts/ru/v5_ru.pt
$previousPath = $env:PYTHONPATH
try {
    $lib = Join-Path $PSScriptRoot "../../build/intro/lib"
    if (Test-Path $lib) { $env:PYTHONPATH = "$lib;$previousPath" }
    python "$PSScriptRoot/gen_mission_voice.py" $Model @args
    if ($LASTEXITCODE) { throw "Mission synthesis failed" }
} finally {
    $env:PYTHONPATH = $previousPath
}
