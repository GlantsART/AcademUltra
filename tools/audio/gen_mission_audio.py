#!/usr/bin/env python
"""Sounds of stages 3-4: Anton's and Ildar's voices (from the raw TTS of gen_mission_voice.ps1), the minigun and
Ildar's pistol.

Usage:  powershell -File tools/audio/gen_mission_voice.ps1
        python tools/audio/gen_mission_audio.py
        python tools/audio/gen_mission_audio.py sounds pistol_shot   (only the named sounds)
Writes game/assets/audio/voice/<id>.wav, game/assets/audio/minigun_*.wav, pistol_shot.wav and game/data/mission_lines.json
({id: {speaker, text, file, duration}}). Deterministic; numpy + gen_audio.py helpers only.
"""
import csv
import json
import os
import sys

import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_audio as ga  # noqa: E402
from gen_audio import SR, N, T, rngs, white, lp, hp, bp, sine_f, sat, reverb, norm, fade, write_wav, read_wav  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
LINES = os.path.join(HERE, "mission_lines.tsv")
JSON_OUT = os.path.join(ga.ROOT, "game", "data", "mission_lines.json")


def resample(x, sr, factor):
    """To 44.1 kHz, stretched by `factor` (>1: slower and lower)."""
    n_out = int(len(x) * SR / sr * factor)
    return np.interp(np.linspace(0, len(x) - 1, n_out), np.arange(len(x)), x)


def anton(x, sr, seed):
    x = resample(x, sr, 0.95)                      # a little higher and quicker: young
    x = hp(lp(x, 9000), 90)
    x = x / (np.max(np.abs(x)) + 1e-9)
    return reverb(x, 0.35, 0.08, 6000, seed)       # outdoors between the houses: a short, faint echo


def ildar(x, sr, seed):
    x = resample(x, sr, 1.06)                      # lower, slower: he is fading
    x = lp(x, 4200)
    n = len(x)
    t = T(n)
    env = lp(np.abs(x), 25)
    env = env / (np.max(env) + 1e-9)
    shake = 1.0 - 0.14 * (0.5 + 0.5 * np.sin(2 * np.pi * 5.2 * t + 1.3))      # weak, trembling voice
    breath = bp(white(n, rngs(seed)), 600, 3500) * (0.05 + 0.22 * env)       # breathy
    y = x / (np.max(np.abs(x)) + 1e-9) * shake + breath * 0.5
    return reverb(y, 0.3, 0.06, 5000, seed)


def voices():
    os.makedirs(ga.VOICE_OUT, exist_ok=True)
    out = {}
    with open(LINES, encoding="utf-8") as f:
        rows = list(csv.DictReader(f, delimiter="\t"))
    for i, row in enumerate(rows):
        lid, speaker = row["id"], row["speaker"]
        src = os.path.join(ga.TTS_DIR, lid + ".wav")
        if not os.path.exists(src):
            raise SystemExit(f"missing {src}: run tools/audio/gen_mission_voice.ps1 first")
        x, sr = read_wav(src)
        y = ildar(x, sr, 700 + i) if speaker == "ildar" else anton(x, sr, 700 + i)
        y = np.concatenate([np.zeros(N(0.08)), y, np.zeros(N(0.15))])
        y = norm(fade(y, 0.01, 0.08), -3.0 if speaker == "ildar" else -2.0)
        write_wav(os.path.join(ga.VOICE_OUT, lid + ".wav"), y)
        out[lid] = {"speaker": speaker, "text": row["subtitle"], "file": f"res://assets/audio/voice/{lid}.wav",
                    "duration": round(len(y) / SR, 3)}
        print(f"voice {lid:14s} {out[lid]['duration']:5.2f}s  {speaker}")
    with open(JSON_OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)


# ---------------------------------------------------------------- minigun

RPS = 25        # shots per second of the loop (the game fires at the same rate)
WHINE = 760.0   # motor tone, Hz: a whole number of cycles per second keeps the loop seamless


def _shot(n, r):
    t = T(n)
    crack = hp(white(n, r), 2200) * np.exp(-t / 0.004) * 1.3
    body = bp(white(n, r), 300, 3000) * np.exp(-t / 0.018) * 0.9
    thump = np.sin(2 * np.pi * 120 * t) * np.exp(-t / 0.03) * 0.8
    return crack + body + thump


def _whine(n, f0, f1, seed):
    """Electric motor: tone with a few harmonics, rising or falling from f0 to f1."""
    t = T(n)
    f = f0 + (f1 - f0) * (t / t[-1]) ** 0.7
    y = sine_f(f) * 0.5 + sine_f(f * 2) * 0.22 + sine_f(f * 3.01) * 0.1
    rattle = bp(white(n, rngs(seed)), 1500, 6000) * (0.08 + 0.1 * np.abs(np.sin(2 * np.pi * f / 6 * t)))
    return y * 0.35 + rattle


def minigun_fire_loop():
    n = N(1.0)
    r = rngs(811)
    y = np.zeros(n)
    step = n // RPS
    for k in range(RPS):
        s = _shot(int(step * 2.5), r) * r.uniform(0.85, 1.1)
        i0 = k * step
        for j in range(len(s)):        # wrap the tail round the end: the loop has no seam
            y[(i0 + j) % n] += s[j]
    t = T(n)
    motor = np.sin(2 * np.pi * WHINE * t) * 0.12 + np.sin(2 * np.pi * WHINE * 2 * t) * 0.05
    rattle = bp(white(n, rngs(812)), 1200, 5000, 2, True) * 0.12
    y = sat(y + motor + rattle, 1.8)
    y = reverb(y, 0.5, 0.2, 4000, 813, circ=True)
    return norm(y, -1.5)


def minigun_spin_up():
    n = N(0.45)
    y = _whine(n, 120, WHINE, 821) * np.minimum(1.0, T(n) / 0.15)
    return norm(fade(y, 0.005, 0.02), -6.0)


def minigun_spin_down():
    n = N(0.9)
    t = T(n)
    y = _whine(n, WHINE, 90, 822) * np.exp(-t / 0.45)
    return norm(fade(y, 0.002, 0.1), -6.0)


def pistol_shot():
    """Ildar's Makarov: a sharp, light crack, less body than the AK."""
    r = rngs(831)
    n = N(0.45)
    t = T(n)
    crack = hp(white(n, r), 2500) * np.exp(-t / 0.003) * 1.5
    mid = bp(white(n, r), 400, 4000) * np.exp(-t / 0.02) * 1.0
    boom = sine_f(ga.penv(260, 70, 0.02, n)) * np.exp(-t / 0.06) * 1.1
    tail = lp(white(n, r), 1200) * np.exp(-t / 0.09) * 0.35
    y = sat(crack + mid + boom + tail, 2.0)
    y = reverb(y, 0.4, 0.2, 4000, 832)
    return norm(fade(y, 0.0005, 0.05), -1.5)


def sounds(only=()):
    for name, fn in (("minigun_fire_loop", minigun_fire_loop), ("minigun_spin_up", minigun_spin_up),
                     ("minigun_spin_down", minigun_spin_down), ("pistol_shot", pistol_shot)):
        if only and name not in only:
            continue
        y = fn()
        write_wav(os.path.join(ga.OUT, name + ".wav"), y)
        print(f"sound {name:18s} {len(y) / SR:5.2f}s peak={np.max(np.abs(y)):.2f} seam={abs(y[0] - y[-1]):.3f}")


if __name__ == "__main__":
    what = sys.argv[1:] or ["voice", "sounds"]
    if "voice" in what:
        voices()
    if "sounds" in what:
        sounds([w for w in what if w not in ("voice", "sounds")])
