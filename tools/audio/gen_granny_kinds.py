#!/usr/bin/env python
"""Sounds of the new granny kinds (design.md, variants 4-7): Jar (Банщица), Moon (Самогонщица), Basin (С тазом)
and the Elder's megaphone (Старшая по подъезду).

Usage:  python tools/audio/gen_granny_kinds.py                    (all)
        python tools/audio/gen_granny_kinds.py basin_clang_1 ...  (only the named sounds)
Writes game/assets/audio/<name>.wav. Deterministic (fixed seeds); numpy + gen_audio.py helpers only.
"""
import os
import sys

import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_audio as ga  # noqa: E402
from gen_audio import SR, N, T, rngs, white, pnoise, lp, hp, bp, sine_f, penv, sat, reverb, norm, fade, write_wav  # noqa: E402


def jar_throw():
    """Old woman's effortful grunt as she winds up, then the air whoosh of the swing."""
    r = rngs(1001)
    buf = np.zeros(N(0.5))
    dg = 0.28
    tg = T(N(dg))
    amp = np.minimum(1, tg / 0.02) * np.minimum(1, (dg - tg) / 0.1)
    grunt = ga.glottal_voice(dg, [(0, 230), (0.06, 265), (dg, 150)], [(0, "u"), (dg, "o")], r,
                             0.05, (5.5, 0.04), 0.7, 3.0, amp, 1.05, 0)
    ga.add(buf, grunt, 0.0, 0.9)
    dw = 0.36
    tw = T(N(dw))
    env = np.sin(np.clip(tw / dw, 0, 1) * np.pi) ** 2
    whoosh = ga.sweep(white(N(dw), r), "bp", 450, 2400, 10, 1.6, curve=lambda u: np.sin(u * np.pi * 0.5) ** 1.3)
    ga.add(buf, whoosh * env * 1.6, 0.12, 1.0)
    y = reverb(buf, 0.2, 0.05, 4000, 1002)
    return norm(fade(y, 0.002, 0.05), -1.0)


def jar_smash():
    """Three-litre jar hits the floor: a hard knock, a short shower of glass, then brine splashing out."""
    r = rngs(1002)
    n = N(0.8)
    t = T(n)
    buf = np.zeros(n)
    ga.add(buf, ga.thud(N(0.25), 170, 60, 0.02, 0.05, 0.4, r, 1500), 0.0, 1.0)
    buf += hp(white(n, r), 2500) * np.exp(-t / 0.004) * 0.9
    glass = np.zeros(n)
    for _ in range(28):
        t0 = 0.03 + abs(r.normal(0, 0.12))
        m = N(r.uniform(0.02, 0.06))
        tm = T(m)
        ring = np.sin(2 * np.pi * r.uniform(2500, 8000) * tm) * np.exp(-tm / r.uniform(0.004, 0.012))
        ga.add(glass, ring, t0, r.uniform(0.05, 0.22))
    buf += glass
    ns = N(0.6)
    ts = T(ns)
    splash = bp(white(ns, r), 500, 3500, 2) * np.minimum(1, ts / 0.01) * np.exp(-ts / 0.18) * 1.3
    ga.add(buf, splash, 0.06, 0.7)
    ga.add(buf, ga.bubbles(ns, 14, r, 250, 900, 0.02, 0.4, 0.5), 0.1, 0.8)
    y = reverb(sat(buf, 1.5), 0.3, 0.06, 5000, 1003)
    return norm(fade(y, 0.001, 0.05), -1.0)


def basin_clang(i):
    """A bullet on the cast-iron basin: a sharp ricochet whine, then a short low ring of the bowl.
    Plays often, so it is kept at -3 dBFS and low-passed at 5 kHz."""
    r = rngs(1010 + i)
    d = (0.5, 0.6)[i - 1]
    f0 = (300.0, 330.0)[i - 1]
    n = N(d)
    t = T(n)
    rico = bp(white(n, r), 1800, 5000, 2) * np.exp(-t / 0.012) * np.minimum(1, t / 0.0005)
    ring = ga.metal_hit([f0, f0 * 2.32, f0 * 4.25], [0.14, 0.07, 0.03], n, r, 0.1, (900, 4000), 0.006,
                        [1.0, 0.45, 0.2])
    y = lp(rico * 1.2 + ring, 5000, 2)
    y = reverb(y, 0.15, 0.04, 4000, 1012 + i)
    return norm(fade(y, 0.0005, 0.05), -3.0)


def basin_drop():
    """The basin knocked out of the hands: it hits the ground and rolls, bouncing with ever smaller clangs."""
    r = rngs(1020)
    n = N(1.3)
    t = T(n)
    buf = np.zeros(n)
    times = [0.0, 0.12, 0.25, 0.35, 0.43, 0.50, 0.56, 0.61, 0.66, 0.71, 0.76, 0.83, 0.90, 1.0]
    for k, t0 in enumerate(times):
        g = 0.82 ** k
        ga.add(buf, ga.thud(N(0.08), 150, 60, 0.01, 0.03, 0.4, r, 1200), t0, 0.7 * g)
        ga.add(buf, ga.metal_hit([310, 640, 1020], [0.16, 0.06, 0.03], N(0.6), r, 0.12, (900, 5000), 0.006,
                                 [1.0, 0.4, 0.2]), t0, 0.6 * g)
    # rolling rattle between the bounces
    rattle = bp(white(n, r), 1200, 4500, 2) * np.exp(-t / 0.4) * np.abs(np.sin(np.pi * 22 * t)) ** 4
    buf += rattle * 0.25
    y = reverb(sat(buf, 1.4), 0.4, 0.08, 4500, 1021)
    return norm(fade(y, 0.001, 0.08), -1.0)


def fuse_loop():
    """Burning fuse: a steady hiss, a dense crackle of tiny sparks and a slow flicker.
    Everything is circular with whole cycles in 1.2 s, so the loop has no seam."""
    r = rngs(1030)
    L = N(1.2)
    t = T(L)
    hiss = bp(pnoise(L, r), 1800, 7500, 2, True)
    hiss = hiss / (np.std(hiss) + 1e-9) * 0.3
    flick = 1 + 0.25 * np.sin(2 * np.pi * 5 * t / 1.2) + 0.1 * np.sin(2 * np.pi * 11 * t / 1.2 + 1.0)
    crackle = np.zeros(L)
    for _ in range(50):
        m = N(r.uniform(0.001, 0.004))
        tm = T(m)
        pop = white(m, r) * np.exp(-tm / 0.0008) * r.uniform(0.3, 1.0)
        j = r.integers(0, L)
        crackle[(j + np.arange(m)) % L] += pop
    y = hiss * flick + crackle * 0.5 + lp(pnoise(L, r), 250, 2, True) * 0.08
    y = sat(y / (np.std(y) * 3.0), 1.2)
    return norm(y, -3.0)


def moon_blast():
    """A moonshine bottle blows up: a bright short crack and boom, glass clatter and a crackling flame.
    Shorter and higher than explosion_big."""
    r = rngs(1040)
    n = N(1.3)
    t = T(n)
    crack = hp(white(n, r), 1500) * np.exp(-t / 0.02) * 1.5 + bp(white(n, r), 400, 4000, 2) * np.exp(-t / 0.08) * 1.2
    boom = sine_f(penv(150, 50, 0.08, n)) * np.exp(-t / 0.16) * 1.2
    glass = np.zeros(n)
    for _ in range(40):
        t0 = 0.02 + abs(r.normal(0, 0.18))
        m = N(r.uniform(0.02, 0.05))
        tm = T(m)
        ring = np.sin(2 * np.pi * r.uniform(2500, 8000) * tm) * np.exp(-tm / r.uniform(0.005, 0.014))
        ga.add(glass, ring, t0, r.uniform(0.05, 0.25))
    flame = bp(white(n, r), 500, 3500, 2) * np.exp(-t / 0.5) * np.minimum(1, t / 0.03) * 0.7
    for _ in range(30):
        m = N(0.004)
        tm = T(m)
        ga.add(flame, white(m, r) * np.exp(-tm / 0.0015) * r.uniform(0.3, 0.8), r.uniform(0.1, 1.1), 1.0)
    y = reverb(sat(crack + boom + glass + flame, 1.8), 0.6, 0.12, 6000, 1041)
    return norm(fade(y * np.clip((1.3 - t) / 0.3, 0, 1), 0.001, 0.05), -1.0)


def _horn_band(x):
    """The horn's band, 400-3000 Hz. Cascaded steep edges, so the clipped harmonics stay out."""
    for _ in range(2):
        x = hp(x, 400, 4)
        x = lp(x, 3000, 4)
    return x


def megaphone(i):
    """An old woman's angry shout through a megaphone: unintelligible syllables, overdriven and band-limited
    to 400-3000 Hz, with a short feedback squeal at the start. Voice made like granny_scream."""
    r = rngs(1050 + i)
    d = (0.95, 1.15)[i - 1]
    n = N(d)
    t = T(n)
    onsets = ((0.18, 0.40, 0.62), (0.18, 0.44, 0.66, 0.92))[i - 1]
    w = 0.19
    amp = np.zeros(n)
    for c in onsets:
        amp += np.clip(1 - np.abs(t - c - w / 2) / (w / 2), 0, 1) ** 0.8
    if i == 1:
        keys = [(0, 300), (0.2, 390), (0.5, 340), (d, 260)]
        vowels = [(0, "a"), (0.3, "o"), (0.6, "e"), (d, "u")]
    else:
        keys = [(0, 330), (0.25, 430), (0.6, 380), (d, 280)]
        vowels = [(0, "o"), (0.3, "a"), (0.65, "i"), (d, "u")]
    voice = ga.glottal_voice(d, keys, vowels, r, 0.06, (6.5, 0.05), 0.8, 4.0, np.clip(amp, 0, 1.3), 1.05, 1)
    buf = np.zeros(n)
    ga.add(buf, voice, 0.0)
    for c in onsets:  # plosive starts of the syllables
        ga.add(buf, ga._spit(r, 0.05, 0.5), c - 0.01)
    y = _horn_band(buf)
    # feedback squeal of the horn, inside the band
    m = N(0.16)
    tq = T(m)
    sq = sine_f(2500 + 300 * tq / 0.16) * np.minimum(1, tq / 0.004) * np.exp(-tq / 0.07)
    ga.add(y, sq, 0.0, 0.6)
    # overload, then cut the harmonics the clipping made
    y = _horn_band(sat(y / (np.max(np.abs(y)) + 1e-9), 3.0))
    return norm(fade(y, 0.002, 0.04), -1.0)


SOUNDS = (
    ("jar_throw", jar_throw),
    ("jar_smash", jar_smash),
    ("basin_clang_1", lambda: basin_clang(1)),
    ("basin_clang_2", lambda: basin_clang(2)),
    ("basin_drop", basin_drop),
    ("fuse_loop", fuse_loop),
    ("moon_blast", moon_blast),
    ("megaphone_1", lambda: megaphone(1)),
    ("megaphone_2", lambda: megaphone(2)),
)


if __name__ == "__main__":
    only = sys.argv[1:]
    for name, fn in SOUNDS:
        if only and name not in only:
            continue
        y = fn()
        write_wav(os.path.join(ga.OUT, name + ".wav"), y)
        clip = int(np.sum(np.abs(y) >= 0.999))
        print(f"sound {name:14s} {len(y) / SR:5.2f}s peak={np.max(np.abs(y)):.3f} "
              f"rms={np.sqrt(np.mean(y ** 2)):.3f} clip={clip} seam={abs(y[0] - y[-1]):.4f}")
