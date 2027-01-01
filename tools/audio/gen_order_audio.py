#!/usr/bin/env python
"""Sounds of Order 67 in SUNC: the agent's line over the phone and the light sword.

Usage:  powershell -File tools/audio/gen_order_voice.ps1
        python tools/audio/gen_order_audio.py            (everything)
        python tools/audio/gen_order_audio.py saber_cut  (only the named sounds)
Writes game/assets/audio/voice/agent_order67.wav, saber_*.wav, force_choke.wav, neck_snap.wav.
Deterministic; numpy + gen_audio.py helpers only.
"""
import os
import sys

import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_audio as ga  # noqa: E402
from gen_audio import SR, N, T, rngs, white, pnoise, lp, hp, bp, sine_f, sat, reverb, norm, fade, write_wav, read_wav  # noqa: E402

LOOPS = {"saber_hum_loop", "saber_spin_loop"}


def agent_order67():
    x, sr = read_wav(os.path.join(ga.TTS_DIR, "agent_order67.wav"))
    voiced = np.flatnonzero(np.abs(x) > np.max(np.abs(x)) * 0.008)
    x = x[max(0, voiced[0] - sr // 40):voiced[-1] + sr // 20]
    n_out = int(len(x) * SR / sr * 1.08)      # the same pitch-down as the agent's first call
    x = np.interp(np.linspace(0, len(x) - 1, n_out), np.arange(len(x)), x)
    x = lp(x, 8000, 2)
    x = x / (np.max(np.abs(x)) + 1e-9)
    x = np.concatenate([np.zeros(N(0.35)), x, np.zeros(N(0.55))])
    return norm(fade(ga.phone_fx(x, 667), 0.01, 0.06), -2.0)


def plasma(f):
    """Tone of the blade for a frequency curve: a buzzing stack of partials, two of them slightly apart."""
    y = np.zeros(len(f))
    for h, a in ((1, 1.0), (2, 0.55), (3, 0.42), (4, 0.2), (5, 0.16), (7, 0.08)):
        y += a * sine_f(f * h)
    return y + 0.7 * sine_f(f * 1.5) + 0.35 * sine_f(f * 3.02)


def saber_hum_loop():
    d = 2.0
    t = T(N(d))
    y = np.zeros(len(t))
    # every frequency is a multiple of 0.5 Hz: the loop has no seam
    for f, a in ((86.0, 1.0), (87.5, 0.8), (129.0, 0.5), (172.0, 0.45), (259.5, 0.26), (344.5, 0.15), (516.0, 0.07)):
        y += a * np.sin(2 * np.pi * f * t + f)
    y *= 1 + 0.09 * np.sin(2 * np.pi * 3.5 * t)
    return y + 0.3 * bp(pnoise(len(t), rngs(671)), 900, 4200, 2, True)


def saber_spin_loop():
    """The thrown blade spinning like a disc: the hum chopped by every half turn."""
    t = T(N(1.0))
    chop = 0.5 + 0.5 * np.sin(2 * np.pi * 9 * t)
    y = np.sin(2 * np.pi * 118 * t) + 0.6 * np.sin(2 * np.pi * 177 * t) + 0.4 * np.sin(2 * np.pi * 236 * t)
    air = bp(pnoise(len(t), rngs(672)), 500, 3800, 2, True)
    return y * (0.35 + 0.8 * chop) + 1.3 * air * chop ** 2


def saber_on():
    t = T(N(0.75))
    f = 40 + 70 * np.clip(t / 0.2, 0, 1) ** 0.6 - 22 * np.clip((t - 0.2) / 0.3, 0, 1)
    spit = bp(white(len(t), rngs(673)), 1200, 9000) * np.exp(-t / 0.07) * 1.9
    rise = plasma(f) * np.clip(t / 0.05, 0, 1) * (0.35 + 0.65 * np.exp(-t / 0.28)) * np.clip((0.75 - t) / 0.25, 0, 1)
    return reverb(sat(spit + rise * 0.7, 1.7), 0.5, 0.12, 6000, 674)


def saber_off():
    t = T(N(0.6))
    f = 92 * np.exp(-t / 0.35)
    hiss = ga.sweep(white(len(t), rngs(675)), "bp", 4200, 300) * np.exp(-t / 0.16)
    return reverb(sat(plasma(f) * np.exp(-t / 0.18) * 0.8 + hiss, 1.5), 0.4, 0.1, 5000, 676)


def saber_swing(i):
    """A pass of the blade: its tone leans up and falls back as it goes by."""
    d = (0.42, 0.38, 0.5)[i - 1]
    t = T(N(d))
    u = t / d
    bell = np.exp(-((u - 0.38) / 0.2) ** 2)
    f = 84 + (72, 88, 60)[i - 1] * bell - 20 * u
    air = bp(white(len(t), rngs(680 + i)), 350, 2600) * bell ** 2
    return sat(plasma(f) * (0.15 + bell) * np.clip((d - t) / 0.12, 0, 1) * 0.75 + air * 0.9, 1.6)


def saber_cut():
    r = rngs(690)
    t = T(N(0.55))
    zap = bp(white(len(t), r), 1500, 8500) * np.exp(-t / 0.045) * 1.5
    sizzle = hp(white(len(t), r), 3500) * (r.random(len(t)) > 0.86) * np.exp(-t / 0.19) * 1.6
    thump = sine_f(ga.penv(190, 52, 0.05, len(t))) * np.exp(-t / 0.08) * 1.2
    return reverb(sat(zap + sizzle + thump + plasma(np.full(len(t), 132.0)) * np.exp(-t / 0.09) * 0.5, 1.8), 0.35, 0.08, 7000, 691)


def force_choke():
    """A pressure with no source: the room's air drawn in, a slow beat below it."""
    d = 1.9
    t = T(N(d))
    env = np.clip(t / 0.35, 0, 1) ** 1.5 * np.clip((d - t) / 0.4, 0, 1)
    low = np.sin(2 * np.pi * 41 * t) + 0.7 * np.sin(2 * np.pi * 43.5 * t) + 0.4 * np.sin(2 * np.pi * 61 * t)
    air = ga.sweep(white(len(t), rngs(692)), "bp", 180, 900) * 1.4
    return reverb(sat((low + air) * env, 1.4), 0.9, 0.25, 2500, 693)


def neck_snap():
    r = rngs(694)
    t = T(N(0.3))
    y = np.zeros(len(t))
    for at, g in ((0.0, 1.0), (0.018, 0.7), (0.041, 0.9), (0.07, 0.4)):
        k = T(N(0.05))
        ga.add(y, (bp(white(len(k), r), 700, 5200) * np.exp(-k / 0.006) + 0.5 * sine_f(ga.penv(420, 150, 0.01, len(k))) * np.exp(-k / 0.012)), at, g)
    return reverb(sat(y, 2.0), 0.3, 0.1, 5000, 695)


SOUNDS = {
    "voice/agent_order67": agent_order67, "saber_hum_loop": saber_hum_loop, "saber_spin_loop": saber_spin_loop,
    "saber_on": saber_on, "saber_off": saber_off, "saber_cut": saber_cut, "force_choke": force_choke, "neck_snap": neck_snap,
    "saber_swing_1": lambda: saber_swing(1), "saber_swing_2": lambda: saber_swing(2), "saber_swing_3": lambda: saber_swing(3),
}


def main():
    for name in sys.argv[1:] or SOUNDS:
        y = np.nan_to_num(SOUNDS[name]())
        if name in LOOPS:
            y = norm(y, -3.0)
        elif not name.startswith("voice/"):
            y = norm(fade(y, 0.002, 0.04), -1.5)
        write_wav(os.path.join(ga.OUT, name + ".wav"), y)
        print(f"{name:22s} {len(y) / SR:5.2f}s peak={np.max(np.abs(y)):.2f} rms={np.sqrt(np.mean(y ** 2)):.3f} seam={abs(y[0] - y[-1]):.3f}")


if __name__ == "__main__":
    main()
