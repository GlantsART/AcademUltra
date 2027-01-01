#!/usr/bin/env python
"""Sounds cut from real CC0 recordings (Freesound): the steps on every kind of ground and the reloads.

Usage:  python cut_recordings.py            (all)
        python cut_recordings.py ak_mag_in footstep_tile ...   (only names that begin so)
Needs numpy and ffmpeg. The recordings are downloaded once into tools/audio/_src (not in the repository).
Authors and licences: game/assets/audio/SOURCES.md.
"""
import os
import subprocess
import sys
import urllib.request

import numpy as np

from gen_audio import HERE, N, OUT, SR, add, fade, hp, write_wav

SRC = os.path.join(HERE, "_src")
URL = "https://cdn.freesound.org/previews/%d/%d_%d-hq.mp3"
AUTHOR = {674742: 7157894, 725401: 7157894, 755495: 15802209, 673317: 14265036, 613849: 9250976, 800336: 17220861,
          813622: 16752880, 530588: 9250976, 546826: 2247456, 732880: 1544275}   # Freesound user id, part of the address

# ground: recording, low cut (Hz), length (s), where the six steps begin (s)
STEPS = {
    "snow": (613849, 60, 0.34, (1.0, 1.9, 2.77, 3.67, 5.5, 7.44)),
    "asphalt": (800336, 60, 0.30, (2.58, 3.18, 4.262, 6.29, 8.995, 10.55)),
    "stone": (813622, 45, 0.30, (0.0, 1.0, 2.17, 3.42, 4.765, 6.09)),
    "tile": (530588, 50, 0.30, (0.91, 2.995, 6.05, 6.995, 8.95, 9.86)),
    "lino": (546826, 50, 0.30, (2.24, 3.02, 6.28, 8.765, 10.565, 13.265)),
    "ice": (732880, 90, 0.32, (1.08, 1.70, 3.76, 4.28, 7.0, 9.66)),
}
STEP_LOUD = -17.0     # dB: loudest 60 ms of a step, weighted (loud())

_cache = {}


def recording(sid):
    """The whole recording, mono, 44.1 kHz."""
    if sid in _cache:
        return _cache[sid]
    os.makedirs(SRC, exist_ok=True)
    path = os.path.join(SRC, f"{sid}.mp3")
    if not os.path.exists(path):
        req = urllib.request.Request(URL % (sid // 1000, sid, AUTHOR[sid]), headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=60) as r:
            data = r.read()
        with open(path, "wb") as f:
            f.write(data)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    _cache[sid] = np.frombuffer(raw, "<f4").astype(float)
    return _cache[sid]


def cut(sid, a, b, low=40, fade_in=0.003, fade_out=0.05):
    """Seconds a..b of a recording without the rumble below `low`; filtered with a margin, so the cut has no click."""
    x = recording(sid)
    i, j = N(a), min(N(b), len(x))
    lead = min(i, N(0.3))
    y = hp(x[i - lead:min(j + N(0.3), len(x))], low, 3)
    return fade(y[lead:lead + j - i], fade_in, fade_out)


def weighted(x):
    """About what the ear weighs (BS.1770): no bass, a lift above 1.5 kHz."""
    X = np.fft.rfft(x, len(x) + 4096)
    f = np.fft.rfftfreq(len(x) + 4096, 1 / SR)
    g = (1 + 0.585 * (f / 1500) ** 2 / (1 + (f / 1500) ** 2)) / np.sqrt(1 + (60 / np.maximum(f, 1)) ** 4)
    return np.fft.irfft(X * g, len(x) + 4096)[:len(x)]


def loud(x, window=0.06):
    """Level of the loudest `window` seconds, dB."""
    p = np.cumsum(np.concatenate([[0.0], weighted(x) ** 2]))
    n = min(N(window), len(x))
    return 10 * np.log10(np.max(p[n:] - p[:-n]) / n + 1e-12)


def limit(x, ceiling=0.89):
    """Look-ahead limiter: short peaks go under the ceiling without distortion."""
    n = N(0.0015)
    over = np.maximum(1.0, np.abs(x) / ceiling)
    pad = np.concatenate([np.ones(n), over, np.ones(n)])
    held = np.max(np.lib.stride_tricks.sliding_window_view(pad, 2 * n + 1), axis=1)
    w = np.hanning(2 * n + 1)
    gain = np.convolve(np.concatenate([np.full(n, held[0]), held, np.full(n, held[-1])]), w / w.sum(), "valid")
    return np.clip(x / gain, -ceiling, ceiling)


def level(x, db, window=0.06):
    for _ in range(3):
        x = limit(x * 10 ** ((db - loud(x, window)) / 20))
    return x


def denoise(x, noise, depth=0.06, size=1024):
    """Spectral gate: turns down what does not rise above the noise of a quiet place in the same recording."""
    hop = size // 4
    w = np.hanning(size + 1)[:-1]

    def frames(s):
        s = np.concatenate([np.zeros(size), s, np.zeros(size)])
        return np.array([np.fft.rfft(s[i:i + size] * w) for i in range(0, len(s) - size, hop)])

    floor = np.sqrt(np.mean(np.abs(frames(noise)[4:-4]) ** 2, axis=0))
    spec = frames(x)
    gain = np.clip((np.abs(spec) / (floor * 2.5 + 1e-12)) ** 2 - 0.4, depth, 1)
    gain = (np.roll(gain, 1, 1) + gain + np.roll(gain, -1, 1)) / 3
    out = np.zeros(len(x) + 3 * size)
    for k, s in enumerate(spec * gain):
        out[k * hop:k * hop + size] += np.fft.irfft(s, size) * w / 1.5
    return out[size:size + len(x)]


# ------------------------------------------------------------------- steps
def step(kind, i):
    sid, low, length, starts = STEPS[kind]
    x = cut(sid, starts[i - 1], starts[i - 1] + length + 0.2, low, 0.001, 0.01)
    # the foot touches the ground 6 ms into the file, whatever the recording has before it
    e = np.sqrt(np.convolve(x ** 2, np.ones(N(0.002)) / N(0.002), "same"))
    k = max(int(np.argmax(e > e.max() * 0.07)) - N(0.006), 0)
    return level(fade(x[k:k + N(length)], 0.002, length * 0.45), STEP_LOUD)


# ----------------------------------------------------------------- reloads
def ak_mag_out():
    """Starts with the click of the catch; the magazine rocks out 0.15 s later (reload_rig.gd: AK_UNLOCK, AK_ROCKED)."""
    return level(cut(674742, 0.052, 0.60, 50, fade_out=0.2), -13.0)


def ak_mag_in():
    """The lug meets the gun at once, the catch snaps 0.19 s later (reload_rig.gd: AK_IN_LEAD)."""
    return level(cut(674742, 0.925, 1.50, 45, 0.006, 0.12), -12.0)


def shell_insert(i):
    """A cartridge scrapes into the tube, the latch clicks after about 0.08 s (reload_rig.gd: SHELL_SOUND)."""
    a, b = ((1.492, 1.74), (4.115, 4.345), (6.575, 6.80))[i - 1]
    noise = cut(673317, 0.1, 0.95, 160)
    x = denoise(cut(673317, a - 0.1, b + 0.1, 160), noise)
    return level(fade(x[N(0.1):-N(0.1)], 0.004, 0.09), -14.5)


def shotgun_pump():
    """Remington 870: back at 0.17 s, forward at 0.41 s, as the fore-end moves in weapons.gd."""
    return level(cut(755495, 1.28, 1.95, 45, 0.004, 0.25), -14.0)


def shotgun_reload():
    """One hand on the scooter: three cartridges and the pump in one file."""
    buf = np.zeros(N(1.45))
    for i, t in enumerate((0.0, 0.27, 0.54)):
        add(buf, shell_insert(i + 1), t, 0.9)
    add(buf, shotgun_pump(), 0.80)
    return fade(buf, 0.002, 0.06)


def launcher_reload():
    """The grenade grinds into the tube for 0.6 s (launcher_rig.gd: PUSH), then two clicks lock it."""
    buf = np.zeros(N(1.55))
    add(buf, cut(725401, 6.10, 6.90, 50, 0.05, 0.12), 0.0)
    add(buf, cut(725401, 7.22, 7.80, 50, 0.02, 0.15), 0.93)
    return level(buf, -12.0)


def registry():
    reg = {"ak_mag_out": ak_mag_out, "ak_mag_in": ak_mag_in, "shotgun_pump": shotgun_pump,
           "shotgun_reload": shotgun_reload, "launcher_reload": launcher_reload}
    for i in (1, 2, 3):
        reg[f"shell_insert_{i}"] = lambda i=i: shell_insert(i)
    for kind in STEPS:
        for i in range(1, 7):
            reg[f"footstep_{kind}_{i}"] = lambda kind=kind, i=i: step(kind, i)
    return reg


if __name__ == "__main__":
    print(f"{'file':22s} {'sec':>5s} {'peak':>6s} {'loud':>6s}")
    for name, fn in registry().items():
        if sys.argv[1:] and not name.startswith(tuple(sys.argv[1:])):
            continue
        x = fn()
        write_wav(os.path.join(OUT, name + ".wav"), x)
        print(f"{name:22s} {len(x) / SR:5.2f} {20 * np.log10(np.max(np.abs(x))):6.1f} {loud(x):6.1f}")
