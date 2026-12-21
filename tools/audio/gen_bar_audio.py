#!/usr/bin/env python
"""Sounds of the Co.Mein mission: the bar door, a glass of cider, the hiccup, the raid bursting in and the yellow
e-scooter (its motor whine and the power-on beep).

Usage:  python tools/audio/gen_bar_audio.py              (all)
        python tools/audio/gen_bar_audio.py hiccup ...   (only the named sounds)
Writes game/assets/audio/<name>.wav. Deterministic; numpy + gen_audio.py helpers only.
"""
import os
import sys

import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_audio as ga  # noqa: E402
from gen_audio import SR, N, T, rngs, white, pnoise, lp, hp, bp, sine_f, sat, reverb, norm, fade, write_wav  # noqa: E402


def scooter_motor_loop():
    """A hub motor: a clean electric whine with its PWM squeal and the tyres hissing on packed snow. Exactly 1 s
    with whole-hertz partials and circular noise, so the loop has no seam; the game bends the pitch with speed."""
    n = N(1.0)
    t = T(n)
    wob = 1.0 + 0.08 * np.sin(2 * np.pi * 3 * t)                    # the controller's ripple, 3 whole cycles
    y = (np.sin(2 * np.pi * 330 * t) * 0.55 + np.sin(2 * np.pi * 660 * t) * 0.22
         + np.sin(2 * np.pi * 990 * t) * 0.10 + np.sin(2 * np.pi * 1320 * t) * 0.05) * wob
    y += np.sin(2 * np.pi * 2475 * t) * 0.045 + np.sin(2 * np.pi * 4950 * t) * 0.02    # the PWM squeal
    hum = np.sin(2 * np.pi * 55 * t) * 0.18 + np.sin(2 * np.pi * 110 * t) * 0.08        # the deck buzzing
    tyre = bp(pnoise(n, rngs(901)), 300, 2600, 2, True)
    tyre = tyre / (np.std(tyre) + 1e-9) * 0.09
    crunch = hp(pnoise(n, rngs(902)), 3000, 2, True)
    crunch = crunch / (np.std(crunch) + 1e-9) * 0.035 * (0.6 + 0.4 * np.sin(2 * np.pi * 7 * t) ** 2)
    y = sat(y + hum + tyre + crunch, 1.4)
    return norm(y, -3.0)


def cider_gulp():
    """One swallow: a wet glug in the throat, a soft thump and a little fizz of the cider."""
    r = rngs(911)
    n = N(0.55)
    t = T(n)
    a = 0.05
    env = np.clip((t - a) / 0.03, 0, 1) * np.exp(-np.maximum(t - a, 0) / 0.09)
    glug = sine_f(ga.penv(420, 150, 0.05, n)) * env * 0.9
    throat = lp(white(n, r), 700) * env * 1.6
    thump = ga.thud(n, 160, 60, 0.03, 0.06, 0.0) * 0.6
    thump = np.concatenate([np.zeros(N(a + 0.02)), thump])[:n]
    bub = ga.bubbles(n, 9, r, 300, 1100, 0.018, 0.35, 0.4)
    fizz = hp(white(n, r), 5000) * 0.05 * np.exp(-t / 0.3)
    y = glug + throat + thump + bub + fizz
    y = reverb(y, 0.25, 0.06, 5000, 912)
    return norm(fade(y, 0.003, 0.06), -3.0)


def door_open():
    """A glass door on a push bar: the latch clacks, the hinge creaks, the closer sighs and the street noise
    rushes in."""
    r = rngs(921)
    n = N(1.1)
    t = T(n)
    latch = ga._clack(r, 0.1, (1100, 2300, 3700), 1.0)
    y = np.zeros(n)
    ga.add(y, latch, 0.0, 1.0)
    ga.add(y, ga._clack(r, 0.08, (800, 1900, 3100), 0.6), 0.06, 0.6)
    creak_t = np.clip((t - 0.1) / 0.6, 0, 1)
    cf = 210 + 90 * creak_t + 25 * np.sin(2 * np.pi * 7 * t)
    ph = np.cumsum(cf) / SR % 1
    creak = ga.resonator((ph < 0.1) * 1.0 - 0.1, 1450, 9) * 0.35
    creak = creak * np.clip((t - 0.1) / 0.05, 0, 1) * np.clip((0.75 - t) / 0.12, 0, 1)
    air = bp(white(n, r), 300, 3000) * 0.25 * np.clip((t - 0.15) / 0.3, 0, 1) * np.exp(-np.maximum(t - 0.45, 0) / 0.25)
    glass = ga.metal_hit((2950, 4210, 5630), (0.08, 0.06, 0.04), n, r, 0.1) * 0.12
    y += creak + air + glass
    y = reverb(y, 0.5, 0.12, 4500, 922)
    return norm(fade(y, 0.001, 0.1), -2.0)


def door_bang():
    """The raid: the door slammed open into the wall, the glass rattling in its frame, a thud inside the hall."""
    r = rngs(931)
    n = N(1.6)
    t = T(n)
    slam = ga.thud(n, 140, 48, 0.05, 0.18, 0.5, r, 900) * 1.4
    crack = hp(white(n, r), 1500) * np.exp(-t / 0.012) * 0.8
    rattle = np.zeros(n)
    for k in range(9):
        hit = ga.metal_hit((r.uniform(2400, 3200), r.uniform(4000, 5200), r.uniform(6000, 7400)),
                           (0.05, 0.04, 0.03), N(0.2), r, 0.25)
        ga.add(rattle, hit, 0.03 + k * 0.045 + r.uniform(0, 0.02), 0.5 * np.exp(-k / 4.0))
    bounce = ga.thud(n, 110, 50, 0.04, 0.1, 0.3, r) * 0.5
    bounce = np.concatenate([np.zeros(N(0.32)), bounce])[:n]
    y = sat(slam + crack + rattle * 0.6 + bounce, 1.6)
    y = reverb(y, 1.1, 0.3, 4000, 932)
    return norm(fade(y, 0.0005, 0.2), -1.0)


def hiccup():
    """A drunk 'hic': a sharp glottal catch on a short rising vowel, the breath snapping in."""
    r = rngs(941)
    v = ga.glottal_voice(0.2, [(0, 170), (0.06, 260), (0.2, 200)], [(0, "i"), (0.12, "e")], r,
                         jitter=0.04, vib=(6.0, 0.02), rasp=0.55, drive=2.2, shift=0.85,
                         amp=None)
    n = len(v)
    t = T(n)
    v = v * np.minimum(1, t / 0.006) * np.exp(-t / 0.07)
    snap = bp(white(n, r), 800, 5000) * np.exp(-t / 0.008) * 0.9
    gasp = bp(white(n, r), 1200, 4500) * 0.12 * np.clip((t - 0.06) / 0.04, 0, 1) * np.exp(-np.maximum(t - 0.1, 0) / 0.05)
    y = np.concatenate([v * 0.9 + snap + gasp, np.zeros(N(0.15))])
    y = reverb(y, 0.3, 0.08, 5000, 942)
    return norm(fade(y, 0.001, 0.05), -3.0)


def scooter_beep():
    """The scooter powering up: two short rising controller beeps."""
    n = N(0.42)
    y = np.zeros(n)
    for t0, f in ((0.0, 1760.0), (0.16, 2349.0)):
        m = N(0.11)
        tt = T(m)
        b = (np.sin(2 * np.pi * f * tt) + 0.3 * ga.square(f, m) * 0.5) * np.minimum(1, tt / 0.004) * np.minimum(1, (0.11 - tt) / 0.01)
        ga.add(y, lp(b, 6000), t0, 1.0)
    y = reverb(y, 0.25, 0.05, 6000, 951)
    return norm(fade(y, 0.001, 0.03), -6.0)


SOUNDS = (("scooter_motor_loop", scooter_motor_loop), ("cider_gulp", cider_gulp), ("door_open", door_open),
          ("door_bang", door_bang), ("hiccup", hiccup), ("scooter_beep", scooter_beep))


if __name__ == "__main__":
    only = sys.argv[1:]
    for name, fn in SOUNDS:
        if only and name not in only:
            continue
        y = fn()
        write_wav(os.path.join(ga.OUT, name + ".wav"), y)
        print(f"sound {name:20s} {len(y) / SR:5.2f}s peak={np.max(np.abs(y)):.2f} seam={abs(y[0] - y[-1]):.3f}")
