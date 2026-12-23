"""Regenerate intro takes with PyTorch and https://models.silero.ai/models/tts/ru/v5_ru.pt."""
from pathlib import Path
import subprocess
import sys

import numpy as np
import torch

from gen_audio import INTRO_LINES, SR, TTS_DIR, process_voice, write_wav


def adjust_pace(path, index):
    # Preserve the low register while giving longer instructions more room.
    tempo = [1.0, 0.9, 0.9, 0.86, 0.86, 0.9, 0.91, 1.0][index]
    if tempo == 1.0:
        return
    pcm = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(path), "-af", f"atempo={tempo}",
        "-f", "f32le", "pipe:1",
    ])
    write_wav(str(path), np.frombuffer(pcm, "<f4"))


def synthesize(model_path):
    torch.set_num_threads(4)
    torch.manual_seed(42)
    model = torch.package.PackageImporter(model_path).load_pickle("tts_models", "model")
    print(model.speakers, flush=True)
    # Force the local place name and split the opening commands for a short beat.
    takes = []
    for i, (speaker, subtitle, _) in enumerate(INTRO_LINES):
        voice = "aidar" if speaker == "АНТОН" else "eugene"
        text = subtitle.replace("Академа", "Акад+ема").replace("«Ярче»", "+Ярче")
        text = text.replace("Я спецагент и", "Я спецаг+ент, и").replace("рухляди", "р+ухляди")
        text = text.replace("Понял!", "П+онял!")
        parts = ["Ант+он!", "Вр+емени м+ало!"] if i == 0 else [text]
        clips = []
        for part in parts:
            samples = model.apply_tts(text=part, speaker=voice, sample_rate=48000).numpy()
            active = np.flatnonzero(abs(samples) > 0.003)
            samples = samples[max(0, active[0]-1920):active[-1]+3840]
            if clips:
                clips.append(np.zeros(4800))
            clips.append(samples)
        x = np.concatenate(clips)
        speed = [1.01, 1.035, 1.015, 1.03, 1.01, 1.035, 1.0, 1.06][i]
        count = round(len(x) * SR / (48000 * speed))
        takes.append(np.interp(np.linspace(0, len(x)-1, count), np.arange(len(x)), x))
        print(voice, round(count / SR, 2), text, flush=True)
    for i, take in enumerate(takes, 1):
        path = Path(TTS_DIR) / f"agent_{i:02d}.wav"
        write_wav(str(path), take)
        adjust_pace(path, i - 1)
    (Path(TTS_DIR) / "voice_used.txt").write_text("Silero v5_ru: eugene (agent), aidar (Anton)", encoding="utf8")
    process_voice()


if __name__ == "__main__":
    synthesize(sys.argv[1])
