"""Render Russian mission dialogue with Silero v5_ru, PyTorch, SciPy and FFmpeg."""
import csv
from pathlib import Path
import subprocess
import sys
import numpy as np
import torch
from gen_audio import SR, TTS_DIR, write_wav
from gen_mission_audio import LINES

VOICES = dict(anton="aidar", agent="eugene", ildar="aidar", sonya="xenia", granny="baya")
# Pitch ratio, speaking rate and gap between explicitly separated phrases.
DIRECTION = {
    "command": (1.01, .96, .18), "gloat": (.98, .91, .23), "laugh": (1.05, .94, .17),
    "weak": (.96, .77, .44), "scold": (.93, 1.03, .12), "shout": (1.055, 1.06, .08),
    "joy": (1.185, 1.04, .13), "alarm": (1.19, 1.01, .19), "casual": (1.15, 1, .14),
    "sad": (1.105, .82, .46), "grief": (1.16, .91, .32), "anger": (1.2, .95, .09),
    "relief": (1.14, .95, .19), "tipsy": (1.11, .83, .25),
}


def render(model, row):
    pitch, speed, gap = DIRECTION[row["mood"]]
    parts = []
    for phrase in (row["tts"] or row["subtitle"]).split("|"):
        x = model.apply_tts(text=phrase, speaker=VOICES[row["speaker"]], sample_rate=48000).numpy()
        active = np.flatnonzero(abs(x) > .003)
        x = x[max(0, active[0]-1800):active[-1]+3100]
        if parts:
            parts.append(np.zeros(round(SR * gap)))
        pcm = subprocess.check_output([
            "ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(round(48000*pitch)),
            "-ac", "1", "-i", "pipe:0", "-af", f"atempo={speed/pitch}", "-ar", str(SR),
            "-f", "f32le", "pipe:1"], input=x.astype("<f4").tobytes())
        parts.append(np.frombuffer(pcm, "<f4"))
    return np.concatenate(parts)


if __name__ == "__main__":
    torch.set_num_threads(4)
    model = torch.package.PackageImporter(sys.argv[1]).load_pickle("tts_models", "model")
    with open(LINES, encoding="utf8") as f:
        for i, row in enumerate(csv.DictReader(f, delimiter="\t")):
            if sys.argv[2:] and row["id"] not in sys.argv[2:]:
                continue
            torch.manual_seed(101 + i)
            samples = render(model, row)
            write_wav(str(Path(TTS_DIR) / (row["id"] + ".wav")), samples)
            print(row["id"], round(len(samples)/SR, 2), flush=True)
