#!/usr/bin/env python
"""Procedural audio generator for "Академ Ультра".

Deterministic (fixed seeds). numpy + stdlib only.
Usage:  python gen_audio.py            (all sounds + voice post-process)
        python gen_audio.py ak_shot ...  (only named sounds)
Voice: run gen_voice.ps1 first (raw TTS into tools/audio/_tts); this script
applies the phone filter and writes voice/agent_XX.wav + game/data/agent_lines.json.
"""
import json
import os
import sys
import wave
import numpy as np

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "audio")
VOICE_OUT = os.path.join(OUT, "voice")
TTS_DIR = os.path.join(HERE, "_tts")
JSON_OUT = os.path.join(ROOT, "game", "data", "agent_lines.json")

# Speaker, subtitle, pause before next line (seconds). Keep existing WAV IDs.
INTRO_LINES = [
    ("СПЕЦАГЕНТ", "Антон! Времени мало!", 0.19),
    ("СПЕЦАГЕНТ", "Бабки Академа совсем обнаглели и нападают на всех подряд.", 0.23),
    ("СПЕЦАГЕНТ", "Я спецагент и помогу тебе спасти родной дом от старой рухляди.", 0.26),
    ("СПЕЦАГЕНТ", "Тебе нужно добраться до магазина «Ярче» и нажать на детонатор,", 0.06),
    ("СПЕЦАГЕНТ", "который опустит на город ядовитый газ и убьёт бабок.", 0.24),
    ("СПЕЦАГЕНТ", "Мирных жителей уже вывезли из города.", 0.2),
    ("СПЕЦАГЕНТ", "Разберись с теми, кто будет тебе мешать.", 0.28),
    ("АНТОН", "Понял!", 0.35),
]

# ----------------------------------------------------------------- basics
def N(d):
    return int(round(d * SR))

def T(n):
    return np.arange(n) / SR

def rngs(seed):
    return np.random.default_rng(seed)

def white(n, r):
    return r.standard_normal(n)

def pnoise(n, r):
    """Periodic noise (exactly circular) - white spectrum, random phase."""
    sp = np.fft.rfft(r.standard_normal(n))
    return np.fft.irfft(sp, n)

def fit(x, n):
    if len(x) >= n:
        return x[:n]
    return np.concatenate([x, np.zeros(n - len(x))])

def edec(n, tau):
    return np.exp(-T(n) / tau)

def add(buf, snd, t0, gain=1.0):
    i = N(t0)
    if i >= len(buf):
        return buf
    m = min(len(snd), len(buf) - i)
    if m > 0:
        buf[i:i + m] += snd[:m] * gain
    return buf

# ------------------------------------------------------------ filters (FFT)
def _flt(x, magfn, circ=False):
    n = len(x)
    pad = 0 if circ else min(n, 8192)
    m = n + pad
    X = np.fft.rfft(x, m)
    f = np.fft.rfftfreq(m, 1 / SR)
    Y = X * magfn(f)
    y = np.fft.irfft(Y, m)
    return y[:n]

def lp(x, fc, order=2, circ=False):
    return _flt(x, lambda f: 1 / np.sqrt(1 + (f / fc) ** (2 * order)), circ)

def hp(x, fc, order=2, circ=False):
    return _flt(x, lambda f: 1 / np.sqrt(1 + (fc / np.maximum(f, 1e-3)) ** (2 * order)), circ)

def bp(x, lo, hi, order=2, circ=False):
    return _flt(x, lambda f: (1 / np.sqrt(1 + (f / hi) ** (2 * order))) *
                (1 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** (2 * order))), circ)

def peak(x, f0, q, gain, circ=False):
    return _flt(x, lambda f: 1 + (gain - 1) / (1 + (q * (f / f0 - f0 / np.maximum(f, 1e-3))) ** 2), circ)

def resonator(x, f0, q, circ=False):
    """Narrow bandpass resonance (unity gain at f0)."""
    return _flt(x, lambda f: 1 / np.sqrt(1 + (q * (f / f0 - f0 / np.maximum(f, 1e-3))) ** 2), circ)

class Biquad:
    """Real time-domain biquad (RBJ) for the rare cases a causal filter is wanted."""
    @staticmethod
    def lowpass(x, fc, q=0.707):
        w = 2 * np.pi * fc / SR
        al = np.sin(w) / (2 * q)
        b0 = (1 - np.cos(w)) / 2; b1 = 1 - np.cos(w); b2 = b0
        a0 = 1 + al; a1 = -2 * np.cos(w); a2 = 1 - al
        y = np.zeros(len(x)); x1 = x2 = y1 = y2 = 0.0
        for i, v in enumerate(x):
            o = (b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0
            x2, x1, y2, y1 = x1, v, y1, o
            y[i] = o
        return y

def sweep(x, kind, f0, f1, K=12, bw=2.0, curve=None):
    """Time-varying filter by crossfading K static filtered copies. Cutoff glides f0->f1 (geometric)."""
    n = len(x)
    u = np.linspace(0, 1, n)
    if curve is not None:
        u = curve(u)
    fs = f0 * (f1 / f0) ** np.linspace(0, 1, K)
    out = np.zeros(n)
    for k in range(K):
        if kind == "lp":
            y = lp(x, fs[k])
        elif kind == "hp":
            y = hp(x, fs[k])
        else:
            y = bp(x, fs[k] / bw, fs[k] * bw)
        w = np.clip(1 - np.abs(u * (K - 1) - k), 0, 1)
        out += y * w
    return out

def sat(x, drive=2.0):
    return np.tanh(x * drive) / np.tanh(drive)

def fade(x, fi=0.002, fo=0.015):
    x = x.copy()
    a, b = N(fi), N(fo)
    if a > 0:
        x[:a] *= np.linspace(0, 1, a) ** 1.5 if x.ndim == 1 else np.linspace(0, 1, a)[:, None]
    if b > 0:
        ramp = np.linspace(1, 0, b)
        x[-b:] *= ramp if x.ndim == 1 else ramp[:, None]
    return x

def fftconv(x, h):
    n = len(x) + len(h) - 1
    m = 1 << (n - 1).bit_length()
    return np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(h, m), m)[:n]

def make_ir(t60, r, lpfc=5000.0, pre=0.008, dens=1.0):
    n = N(t60 * 1.2)
    t = T(n)
    ir = r.standard_normal(n) * np.exp(-6.9 * t / t60)
    ir = lp(ir, lpfc, 1)
    ir[:N(pre)] = 0
    ir *= (1 - np.exp(-t / 0.01))      # soft onset
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    return ir

def reverb(x, t60=1.0, wet=0.3, lpfc=5000.0, seed=1, circ=False):
    """Diffuse reverb (decaying-noise tail, built from a sparse early multi-tap + dense late field)."""
    r = rngs(seed)
    ir = make_ir(t60, r, lpfc)
    # early reflections multi-tap
    for _ in range(12):
        d = N(r.uniform(0.012, 0.09))
        if d < len(ir):
            ir[d] += r.uniform(0.02, 0.06) * (1 if r.random() > .5 else -1)
    if circ:
        n = len(x)
        h = np.zeros(n); h[:min(n, len(ir))] = ir[:n]
        y = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(h), n)
    else:
        y = fftconv(x, ir)[:len(x)]
    return x + wet * y * 3.0

def norm(x, db=-1.0):
    p = np.max(np.abs(x)) + 1e-12
    return x * (10 ** (db / 20) / p)

def loop_xfade(x, L, xf):
    """x has length >= L+xf. Returns seamless loop of length L."""
    out = x[:L].copy()
    w = np.linspace(0, 1, xf)
    if x.ndim == 2:
        w = w[:, None]
    out[:xf] = x[:xf] * w + x[L:L + xf] * (1 - w)
    return out

def write_wav(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.nan_to_num(x)
    ch = 1 if x.ndim == 1 else 2
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(ch); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(pcm.tobytes())

def read_wav(path):
    with wave.open(path, "rb") as w:
        n, ch, sw, sr = w.getnframes(), w.getnchannels(), w.getsampwidth(), w.getframerate()
        raw = w.readframes(n)
    assert sw == 2
    a = np.frombuffer(raw, "<i2").astype(np.float64) / 32768
    if ch > 1:
        a = a.reshape(-1, ch)
        a = a.mean(axis=1) if ch == 2 else a[:, 0]
    return a, sr

# ----------------------------------------------------------------- synth atoms
def sine_f(f):
    return np.sin(2 * np.pi * np.cumsum(f) / SR)

def penv(f0, f1, tau, n):
    t = T(n)
    return f1 + (f0 - f1) * np.exp(-t / tau)

def bl_saw(f, n, maxh=30):
    f = float(f)
    H = int(max(1, min(maxh, 9000 / f)))
    t = T(n)
    y = np.zeros(n)
    for k in range(1, H + 1):
        y += np.sin(2 * np.pi * f * k * t) / k
    return y * (2 / np.pi)

def tri(f, n):
    ph = (T(n) * f) % 1
    return 4 * np.abs(ph - 0.5) - 1

def square(f, n, duty=0.5):
    return np.where(((T(n) * f) % 1) < duty, 1.0, -1.0)

def metal_hit(freqs, taus, n, r, noise=0.3, ncut=(1500, 7000), ntau=0.01, gains=None):
    t = T(n)
    y = np.zeros(n)
    for i, (f, ta) in enumerate(zip(freqs, taus)):
        g = 1.0 if gains is None else gains[i]
        y += g * np.sin(2 * np.pi * f * t + r.uniform(0, 6.28)) * np.exp(-t / ta)
    nz = bp(white(n, r), ncut[0], ncut[1]) * np.exp(-t / ntau)
    return y + noise * nz * 3

def thud(n, f0=120, f1=45, tau=0.06, dtau=0.12, nz=0.3, r=None, ncut=600):
    t = T(n)
    y = sine_f(penv(f0, f1, tau, n)) * np.exp(-t / dtau)
    if r is not None and nz > 0:
        y += nz * lp(white(n, r), ncut) * np.exp(-t / (dtau * 0.7)) * 3
    return y

def bubbles(n, count, r, flo=250, fhi=900, dur=0.025, amp=1.0, tmax=None):
    y = np.zeros(n)
    tmax = tmax if tmax is not None else n / SR - dur
    m = N(dur)
    t = T(m)
    for _ in range(count):
        f0 = r.uniform(flo, fhi)
        ch = np.sin(2 * np.pi * np.cumsum(f0 * (1 + 1.5 * t / dur)) / SR) * np.exp(-t / (dur * 0.4))
        i = N(r.uniform(0, max(tmax, 0.001)))
        mm = min(m, n - i)
        if mm > 0:
            y[i:i + mm] += ch[:mm] * amp * r.uniform(0.4, 1.0)
    return y

def squelch(n, r, amt=1.0, cut=900):
    t = T(n)
    body = lp(white(n, r), cut) * (1 + 0.8 * lp(white(n, r), 40) * 6) * np.exp(-t / (n / SR * 0.35))
    return body * 2.5 + bubbles(n, int(14 * amt), r, 200, 1100, 0.02, 0.5, n / SR * 0.8)

# ------------------------------------------------------------------ voice synth
VOWELS = {  # formants (Hz): shrill female-ish, "a/и/э/о/у"
    "a": (850, 1220, 2810, 3600),
    "i": (310, 2150, 3000, 3700),
    "e": (610, 1900, 2750, 3600),
    "o": (500, 950, 2700, 3500),
    "u": (330, 800, 2600, 3400),
}

def formant_filter(x, v, shift=1.0, bws=(90, 120, 180, 250)):
    fm = np.array(VOWELS[v]) * shift
    amps = (1.0, 0.8, 0.55, 0.35)
    def mag(f):
        m = np.zeros_like(f)
        for fi, bw, a in zip(fm, bws, amps):
            m += a / np.sqrt(1 + ((f * f - fi * fi) / (f * bw + 1e-6)) ** 2)
        return m * 2.5
    return _flt(x, mag)

def contour(keys, n):
    """keys: list of (time_sec, value) -> array."""
    ts, vs = zip(*keys)
    return np.interp(T(n), ts, vs)

def glottal_voice(dur, f0keys, vowels, r, jitter=0.03, vib=(5.5, 0.04), rasp=0.4,
                  drive=3.0, amp=None, shift=1.0, breaks=0, saw_mix=0.5):
    n = N(dur)
    t = T(n)
    f0 = contour(f0keys, n)
    jit = lp(white(n, r), 35)
    jit = jit / (np.std(jit) + 1e-9) * jitter
    f0 = f0 * (1 + jit + vib[1] * np.sin(2 * np.pi * vib[0] * t + r.uniform(0, 6)))
    for _ in range(breaks):  # register breaks (insane squeak jumps)
        a = r.uniform(0.1, dur - 0.2)
        w = np.clip(1 - np.abs(t - a - 0.04) / 0.05, 0, 1)
        f0 = f0 * (1 + r.choice([-0.35, 0.5]) * (w > 0))
    ph = np.cumsum(f0) / SR
    fr = ph % 1
    src = (1 - 2 * fr) + saw_mix * ((fr < 0.12) * 1.0) - 0.3
    src = src - np.mean(src)
    src = lp(src, 5000, 1)
    # vowel morph
    times = np.array([v[0] for v in vowels])
    out = np.zeros(n)
    for k, (tk, vk) in enumerate(vowels):
        w = np.zeros(len(vowels)); w[k] = 1
        wt = np.interp(t, times, w)
        if np.max(wt) > 0:
            out += formant_filter(src, vk, shift) * wt
    # raspy aspiration noise, pulsed with glottis
    asp = bp(white(n, r), 700, 6000) * (0.4 + 0.6 * (1 - fr) ** 2)
    out = out + rasp * asp * (np.std(out) / (np.std(asp) + 1e-9)) * 0.7
    if amp is None:
        amp = np.minimum(1, t / 0.03) * np.minimum(1, (dur - t) / 0.08)
    out = out * amp
    out = sat(out / (np.max(np.abs(out)) + 1e-9), drive)
    return hp(out, 180, 2)

# ------------------------------------------------------------------ weapons
def ak_shot():
    r = rngs(101); n = N(0.55); t = T(n)
    crack = hp(white(n, r), 1800) * np.exp(-t / 0.005) * 1.4
    mid = bp(white(n, r), 250, 3500) * np.exp(-t / 0.035) * 1.1
    boom = sine_f(penv(190, 48, 0.035, n)) * np.exp(-t / 0.10) * 1.6
    sub = sine_f(penv(80, 40, 0.1, n)) * np.exp(-t / 0.16) * 0.9
    tail = lp(white(n, r), 900) * np.exp(-t / 0.13) * 0.55
    y = crack + mid + boom + sub + tail
    y = sat(y, 2.2)
    y = reverb(y, 0.35, 0.18, 3500, 11)
    return y

def sword_slash():
    """Fast blade pass, percussive cut and short inharmonic steel ring."""
    r = rngs(928)
    n = N(0.50)
    t = T(n)
    swing = np.exp(-((t - 0.060) / 0.038)**2)
    air = bp(white(n, r), 260, 2100) + 0.32 * bp(white(n, r), 3400, 9800)
    whistle = sine_f(1750 - 1420 * np.clip(t / 0.115, 0, 1))
    x = swing * (2.1 * air + 0.11 * whistle)
    edge = metal_hit([1167, 2051, 3217, 4943, 7671], [0.076, 0.119, 0.075, 0.049, 0.027],
                     n, r, 0.66, (1700, 12000), 0.013, [0.3, 0.48, 0.32, 0.17, 0.08])
    add(x, edge, 0.067, 0.82)
    add(x, thud(n, 265, 64, 0.018, 0.034, 0.58, r, 1300), 0.068, 0.96)
    return reverb(np.tanh(x * 1.5), 0.35, 0.055, seed=929)

def _knife_swing(i):
    """Fast air pass of a blade, no impact. Two heights so the repeats don't sound identical."""
    r = rngs(600 + i); n = N(0.30); t = T(n)
    lo, hi, whi = ((1300, 3300, 1900), (800, 2100, 1200))[i - 1]
    env = np.exp(-((t - 0.11) / 0.065) ** 2)
    air = sweep(white(n, r), "bp", lo, hi, 10, 1.5, curve=lambda u: u ** 0.7)
    whistle = sine_f(whi * (1 - 0.45 * np.clip(t / 0.2, 0, 1))) * 0.06
    return env * (air * 1.6 + whistle)

def knife_draw():
    """Steel sliding out of the sheath (stick-slip scrape), then a short ring as the blade clears the mouth."""
    r = rngs(610); n = N(0.45); t = T(n)
    scrape = sweep(white(n, r), "bp", 1400, 4200, 10, 1.6, curve=lambda u: u ** 0.8)
    stick = 0.6 + 0.4 * np.sin(2 * np.pi * (34 + 6 * t / 0.36) * t)
    env = np.minimum(1, t / 0.03) * np.clip((0.36 - t) / 0.06, 0, 1)
    y = scrape * stick * env * 0.9
    m = N(0.14); tr = T(m)
    ring = metal_hit((2300, 3700, 5400), (0.05, 0.035, 0.02), m, r, 0.3, (3000, 9000), 0.004, [0.6, 0.4, 0.25])
    add(y, ring * np.clip((0.14 - tr) / 0.03, 0, 1) * 0.5, 0.30)
    return y

def knife_flip():
    """Light metal rustle of a spinning blade, accelerating then easing, and a quiet grip click."""
    r = rngs(620); buf = np.zeros(N(0.30)); K = 18
    add(buf, bp(white(N(0.30), r), 1800, 7000) * np.sin(np.pi * np.clip(T(N(0.30)) / 0.28, 0, 1)) ** 2 * 0.12, 0.0)
    for k in range(1, K + 1):
        m = N(0.006)
        tick = bp(white(m, r), 2500, 9000) * np.hanning(m)
        add(buf, tick, 0.26 * (k / K) ** 1.4, r.uniform(0.4, 1.0) * 0.6)
    add(buf, _clack(r, 0.05, (2800, 4100), 0.45), 0.25)
    return buf

def knife_wall():
    """Steel hits concrete: a bright, short strike with a small ring and a bit of grit."""
    r = rngs(630); n = N(0.35); t = T(n)
    strike = metal_hit((1500, 2750, 4300, 6400), (0.05, 0.035, 0.022, 0.012), n, r, 0.55, (1800, 9000), 0.003,
                       [0.8, 0.5, 0.3, 0.15])
    body = thud(n, 210, 70, 0.008, 0.03, 0.5, r, 1100) * 0.7
    grit = bp(white(n, r), 900, 4200) * np.exp(-t / 0.012) * 0.5
    return sat(strike + body + grit, 1.3)

def ice_freeze():
    """Ice setting: a soft crunch of tiny clicks rising in pitch, then a faint glassy ring. Quiet, not sharp."""
    r = rngs(640); n = N(0.55); buf = np.zeros(n); K = 42
    for k in range(K):
        tk = 0.03 + 0.37 * (k / (K - 1)) ** 0.9 + r.uniform(-0.006, 0.006)
        f = 1500 + 2600 * (k / (K - 1)) + r.uniform(-150, 150)
        m = N(0.014); t = T(m)
        ping = np.sin(2 * np.pi * f * t) * np.exp(-t / 0.0045)
        grit = bp(white(m, r), 2500, 8000) * np.exp(-t / 0.0025) * 0.5
        env = np.minimum(1, t / 0.0008) * np.clip((0.014 - t) / 0.003, 0, 1)
        add(buf, (ping * 0.6 + grit) * env * r.uniform(0.45, 0.8) * (0.8 + 0.2 * k / K), tk)
    d = 0.22; m = N(d); t = T(m); f = 2349.0
    ring = (np.sin(2 * np.pi * f * t) * np.exp(-t / 0.10) + 0.35 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t / 0.05)
            + 0.12 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t / 0.025))
    ring *= np.minimum(1, t / 0.002) * np.clip((d - t) / 0.06, 0, 1) * 0.35
    add(buf, ring, 0.33)
    return lp(buf, 7000, 2)

def shotgun_shot():
    r = rngs(102); n = N(0.95); t = T(n)
    crack = hp(white(n, r), 1200) * np.exp(-t / 0.009) * 1.6
    mid = bp(white(n, r), 150, 3000) * np.exp(-t / 0.07) * 1.4
    boom = sine_f(penv(140, 32, 0.08, n)) * np.exp(-t / 0.28) * 2.2
    sub = sine_f(penv(60, 28, 0.2, n)) * np.exp(-t / 0.4) * 1.2
    tail = lp(white(n, r), 700) * np.exp(-t / 0.3) * 0.8
    y = crack + mid + boom + sub + tail
    y = sat(y, 2.6)
    y = reverb(y, 0.6, 0.25, 3000, 12)
    return y

def _clack(r, d=0.12, f=(900, 1700, 2600), g=1.0):
    n = N(d)
    y = metal_hit(f, (0.012, 0.009, 0.006), n, r, 0.5, (1200, 6000), 0.004)
    y += thud(n, 220, 90, 0.01, 0.03, 0, None) * 0.8
    return y * g

def shotgun_pump():
    r = rngs(103); buf = np.zeros(N(0.6))
    add(buf, _clack(r, 0.15, (700, 1300, 2100), 0.9), 0.02)
    add(buf, bp(white(N(0.1), r), 800, 3500) * np.hanning(N(0.1)) * 0.25, 0.1)
    add(buf, _clack(r, 0.15, (1000, 1900, 2900), 1.1), 0.30)
    return buf

def ak_reload():
    r = rngs(104); buf = np.zeros(N(1.65))
    # mag release click + mag out
    add(buf, _clack(r, 0.08, (2200, 3300), 0.7), 0.05)
    sl = bp(white(N(0.25), r), 1000, 5000) * np.hanning(N(0.25)) * 0.3
    add(buf, sl, 0.12)
    add(buf, thud(N(0.15), 160, 80, 0.02, 0.05, 0.3, r) * 0.7, 0.25)
    # mag in clunk
    add(buf, sl * 0.8, 0.62)
    add(buf, _clack(r, 0.15, (1400, 2300, 3200), 1.0), 0.84)
    add(buf, thud(N(0.2), 130, 60, 0.02, 0.07, 0.3, r), 0.84)
    # bolt rack
    ra = bp(white(N(0.22), r), 1500, 6000) * np.hanning(N(0.22)) * 0.4
    add(buf, ra, 1.12)
    add(buf, _clack(r, 0.15, (900, 1800, 2700), 1.1), 1.30)
    add(buf, _clack(r, 0.15, (1100, 2000, 3000), 1.0), 1.46)
    return buf

def shotgun_reload():
    r = rngs(105); buf = np.zeros(N(1.45))
    for i, tt in enumerate((0.06, 0.34, 0.62)):
        s = metal_hit((1500 + 150 * i, 2400), (0.02, 0.012), N(0.12), r, 0.5, (2000, 7000), 0.006)
        s += thud(N(0.12), 300, 140, 0.01, 0.03, 0, None) * 0.6
        add(buf, s, tt, 0.9)
        add(buf, bp(white(N(0.06), r), 600, 2500) * np.hanning(N(0.06)) * 0.2, tt - 0.04)
    add(buf, _clack(r, 0.15, (700, 1300, 2100), 0.9), 0.92)
    add(buf, _clack(r, 0.15, (1000, 1900, 2900), 1.1), 1.18)
    return buf

def shell_insert():
    # brass and plastic slide into the port, then the latch clicks
    r = rngs(108); buf = np.zeros(N(0.24))
    add(buf, bp(white(N(0.07), r), 700, 2600) * np.hanning(N(0.07)) * 0.3, 0.0)
    s = metal_hit((1600, 2450), (0.018, 0.011), N(0.12), r, 0.5, (2000, 7000), 0.006)
    s += thud(N(0.12), 300, 140, 0.01, 0.03, 0, None) * 0.6
    add(buf, s, 0.035, 0.9)
    return buf

def ak_mag_out():
    r = rngs(109); buf = np.zeros(N(0.42))
    add(buf, _clack(r, 0.08, (2200, 3300), 0.7), 0.0)
    add(buf, bp(white(N(0.2), r), 1000, 5000) * np.hanning(N(0.2)) * 0.28, 0.07)
    add(buf, thud(N(0.15), 160, 80, 0.02, 0.05, 0.3, r) * 0.6, 0.13)
    return buf

def ak_mag_in():
    # the lug scrapes in, the latch snaps
    r = rngs(110); buf = np.zeros(N(0.40))
    add(buf, bp(white(N(0.07), r), 1000, 5000) * np.hanning(N(0.07)) * 0.3, 0.0)
    add(buf, _clack(r, 0.15, (1400, 2300, 3200), 1.0), 0.05)
    add(buf, thud(N(0.2), 130, 60, 0.02, 0.07, 0.3, r), 0.05)
    return buf

def dry_fire():
    r = rngs(106); n = N(0.18)
    y = metal_hit((3100, 4700, 1900), (0.004, 0.003, 0.008), n, r, 0.4, (3000, 9000), 0.002)
    y += thud(n, 200, 100, 0.01, 0.02, 0, None) * 0.5
    return y

def weapon_switch():
    r = rngs(107); buf = np.zeros(N(0.35))
    add(buf, bp(white(N(0.14), r), 700, 4000) * np.hanning(N(0.14)) * 0.4, 0.0)
    add(buf, _clack(r, 0.14, (1200, 2100, 3000), 0.9), 0.12)
    add(buf, thud(N(0.12), 150, 80, 0.015, 0.04, 0.2, r) * 0.6, 0.12)
    return buf

# --------------------------------------------------------------------- gore
def hit_flesh(i):
    r = rngs(120 + i); n = N(0.28); t = T(n)
    y = thud(n, 130 - 15 * i, 50, 0.03, 0.08 + 0.02 * i, 0.9, r, 700 + 200 * i) * 1.2
    y += bp(white(n, r), 1000, 4000) * np.exp(-t / 0.012) * 0.8
    y += squelch(n, r, 0.4, 700) * 0.35
    return sat(y, 1.5)

def gore_splat(i):
    r = rngs(130 + i); n = N(0.55 + 0.05 * i); t = T(n)
    y = squelch(n, r, 1.0 + 0.4 * i, 700 + 150 * i) * 0.9
    y += bp(white(n, r), 600, 3500) * np.exp(-t / 0.02) * 0.9
    y += thud(n, 110, 45, 0.04, 0.1, 0.4, r) * 0.8
    return sat(y, 1.4)

def bone_crack():
    """Several dry splinters, one heavy break, then two smaller aftershocks."""
    r = rngs(463)
    y = np.zeros(N(0.38))
    n = N(0.13)
    for offset, gain in [(0, .33), (.019, .4), (.042, 1), (.071, .66), (.104, .36), (.162, .24)]:
        f = r.uniform(480, 1100)
        click = bp(white(n, r), 1600, 7900) * edec(n, .005)
        ring = np.sin(2 * np.pi * T(n) * f) * edec(n, .012)
        add(y, click + .37 * ring + .9 * bp(white(n, r), 270, 2400) * edec(n, .02), offset, gain)
    add(y, thud(N(.26), 173, 47, .024, .048, .55, r), .04, .75)
    return sat(y, 1.65)

def rage_breath_loop():
    """Three uneven inhalations and shorter, rough exhalations at the camera's cadence."""
    r = rngs(464)
    cycle = 2 * np.pi / 5.5
    y = np.zeros(N(3 * cycle))
    for i in range(3):
        for exhale in (False, True):
            n = N(cycle * (.43 if exhale else .49))
            air = white(n, r)
            centre = (410 if exhale else 830) * r.uniform(.92, 1.08)
            breath = bp(air, centre*.70, centre*1.25, 4) + .22 * bp(air, 1260, 2800)
            if exhale:
                breath += .36 * bp(air, 130, 310) + .023 * sine_f(penv(119, 75, .19, n))
            env = np.sin(np.pi*T(n)*SR/n) ** (.89 if exhale else 1.47)
            env *= 1 + .18*np.sin(T(n)*54 + i)
            add(y, breath * env, cycle*(i + (.52 if exhale else .01)), r.uniform(.82, 1.04))
    return y

def limb_rip():
    r = rngs(140); n = N(1.0); t = T(n); y = np.zeros(n)
    m = N(0.5)
    tm = T(m)
    tear = bp(white(m, r), 500, 3500)
    am = np.clip(1 + 1.6 * lp(white(m, r), 80) * 5, 0, 3)
    tear = tear * am * np.minimum(1, tm / 0.05) * np.minimum(1, (0.5 - tm) / 0.1)
    rough = (np.sin(2 * np.pi * 55 * tm) > 0) * 0.6 + 0.4
    y[:m] += tear * rough * 1.2
    y += np.pad(sine_f(penv(300, 120, 0.2, m)) * 0.2 * np.exp(-tm / 0.3), (0, n - m))
    sp = np.zeros(n)
    add(sp, squelch(N(0.5), r, 1.8, 900) * 1.1, 0.42)
    add(sp, thud(N(0.3), 100, 40, 0.04, 0.1, 0.4, r), 0.45)
    y += sp
    return sat(y, 1.6)

def head_pop():
    r = rngs(141); n = N(0.75); t = T(n)
    pop = sine_f(penv(400, 70, 0.012, n)) * np.exp(-t / 0.05) * 1.6
    burst = bp(white(n, r), 300, 5000) * np.exp(-t / 0.02) * 1.5
    y = pop + burst + thud(n, 90, 40, 0.05, 0.12, 0.3, r)
    sp = np.zeros(n)
    add(sp, squelch(N(0.55), r, 1.8, 1000), 0.04)
    y += sp * 0.9
    return sat(y, 1.6)

def blood_drip():
    r = rngs(142); n = N(0.25); t = T(n)
    f = 500 + 1200 * np.minimum(1, t / 0.04)
    y = sine_f(f) * np.exp(-t / 0.035)
    y += 0.4 * sine_f(f * 1.5) * np.exp(-t / 0.02)
    y += hp(white(n, r), 3000) * np.exp(-t / 0.004) * 0.3
    return y

# ---------------------------------------------------------------- grannies
def granny_scream(i):
    r = rngs(200 + i)
    durs = (1.35, 1.6, 1.15, 1.45)
    d = durs[i - 1]
    base = (480, 560, 420, 520)[i - 1]
    keys = [(0, base * 0.8), (0.12, base * 1.15), (d * 0.5, base * 1.45 + 60 * i),
            (d * 0.8, base * 1.25), (d, base * 0.7)]
    seqs = [
        [(0, "a"), (0.4, "i"), (d * 0.75, "e"), (d, "a")],
        [(0, "e"), (0.3, "a"), (0.9, "i"), (d, "a")],
        [(0, "i"), (0.5, "a"), (d, "e")],
        [(0, "a"), (0.35, "e"), (0.8, "i"), (d, "u")],
    ]
    tt = np.linspace(0, d, 1000)
    n = N(d)
    t = T(n)
    amp = np.minimum(1, t / 0.02) * np.minimum(1, (d - t) / 0.12)
    trem = 1 + 0.35 * np.sin(2 * np.pi * (11 + 3 * i) * t) * (t > 0.3)
    amp = amp * trem * (0.85 + 0.15 * lp(white(n, r), 20) * 8)
    y = glottal_voice(d, keys, seqs[i - 1], r, jitter=0.045, vib=(6 + i * .4, 0.05), rasp=0.7,
                      drive=4.5, amp=np.clip(amp, 0, 1.4), shift=1.12, breaks=2 + i % 2)
    # second harmony shriek layer (octave-ish, quieter)
    y2 = glottal_voice(d, [(k[0], k[1] * 1.5) for k in keys], seqs[i - 1], rngs(300 + i), 0.06,
                       (7, 0.06), 0.5, 5, np.clip(amp, 0, 1.4), 1.2, 1)
    y = y + 0.35 * y2
    return reverb(y, 0.5, 0.12, 5000, 20 + i)

def granny_jump():
    r = rngs(210); d = 0.85
    keys = [(0, 320), (0.25, 450), (0.6, 880), (d, 1000)]
    n = N(d); t = T(n)
    amp = np.minimum(1, t / 0.03) * np.minimum(1, (d - t) / 0.09)
    y = glottal_voice(d, keys, [(0, "a"), (0.4, "e"), (d, "i")], r, 0.04, (7, 0.05), 0.6, 4.5,
                      amp, 1.18, 1)
    y += 0.3 * sweep(white(n, r), "bp", 800, 5000, 8) * amp
    return reverb(y, 0.4, 0.1, 5000, 22)

def granny_death(i):
    r = rngs(220 + i); d = (0.95, 1.2)[i - 1]
    n = N(d); t = T(n)
    keys = [(0, 330 - 30 * i), (0.2, 360), (d, 130)]
    gate = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * (18 + 5 * i) * t + 2 * lp(white(n, r), 20) * 4))
    amp = np.minimum(1, t / 0.02) * np.minimum(1, (d - t) / 0.2) * np.clip(gate, 0, 1) * np.exp(-t / 1.0)
    y = glottal_voice(d, keys, [(0, "a"), (0.4, "o"), (d, "u")], r, 0.07, (4, 0.08), 0.8, 3.5,
                      amp, 0.95, 1)
    y += bubbles(n, 22, r, 150, 600, 0.03, 0.5, d * 0.9) * (np.exp(-t / 0.7))
    y += lp(white(n, r), 1200) * amp * 0.3
    return reverb(y, 0.35, 0.1, 4000, 25)

def granny_cackle(i):
    r = rngs(230 + i); d = (1.5, 1.8)[i - 1]
    n = N(d); t = T(n)
    cnt = (7, 9)[i - 1]
    # accelerating burst times
    times = np.cumsum(np.linspace(0.2, 0.13, cnt)) - 0.2 + 0.05
    amp = np.zeros(n)
    asp = np.zeros(n)
    for k, tk in enumerate(times):
        bl = 0.1
        a = np.clip(1 - np.abs(t - tk - bl / 2) / (bl / 2), 0, 1) ** 0.7
        amp += a * (0.7 + 0.3 * (k % 2))
        h = np.clip(1 - np.abs(t - tk + 0.01) / 0.03, 0, 1)
        asp += h
    f0 = contour([(0, 380), (d * 0.5, 460), (d, 330)], n)
    keys = [(0, 400), (d * 0.5, 480 + 30 * i), (d, 330)]
    y = glottal_voice(d, keys, [(0, "e"), (d * 0.5, "i"), (d, "e")], r, 0.05, (6, 0.06), 0.6, 4,
                      np.minimum(amp, 1.1), 1.1, 1)
    y += 0.5 * hp(white(n, r), 2500) * asp * 0.4
    # final wheeze tail
    wh = bp(white(n, r), 1200, 5000) * np.clip((t - times[-1] - 0.1) / 0.1, 0, 1) * np.clip((d - t) / 0.2, 0, 1) * 0.12 * (1 + np.sin(2 * np.pi * 9 * t))
    y += wh
    return reverb(y, 0.45, 0.12, 5000, 30 + i)

def granny_mutter_loop():
    r = rngs(240); L = N(6.0); xf = N(0.6); n = L + xf
    t = T(n)
    mix = np.zeros(n)
    for v in range(9):
        rv = rngs(250 + v)
        f0 = rv.uniform(170, 330)
        nsyl = rv.integers(18, 30)
        amp = np.zeros(n)
        for _ in range(nsyl):
            c = rv.uniform(0, n / SR); w = rv.uniform(0.05, 0.14)
            amp += np.clip(1 - np.abs(t - c) / w, 0, 1) ** 1.2 * rv.uniform(0.3, 1)
        keys = [(0, f0), (n / SR * 0.3, f0 * rv.uniform(0.8, 1.3)), (n / SR * 0.6, f0 * rv.uniform(0.8, 1.4)), (n / SR, f0)]
        vow = [(0, "o"), (1.5, "a"), (3, "e"), (4.5, "u"), (n / SR, "o")]
        s = glottal_voice(n / SR, keys, vow, rv, 0.06, (4.5, 0.06), 0.5, 2.0, np.clip(amp, 0, 1), 1.0, 0)
        mix += s * rv.uniform(0.4, 0.9)
    # distant wails
    for k in range(3):
        rv = rngs(270 + k)
        c = rv.uniform(0.5, 5.0); w = rv.uniform(0.7, 1.2)
        a = np.clip(1 - np.abs(t - c) / w, 0, 1) ** 1.5
        s = glottal_voice(n / SR, [(0, 500), (c, 650 + 100 * k), (n / SR, 500)], [(0, "a"), (n / SR, "i")], rv,
                          0.04, (5.5, 0.05), 0.6, 3, a, 1.1, 0)
        mix += 0.55 * s
    mix = lp(mix, 3000, 2)
    mix = reverb(mix, 1.2, 0.5, 2500, 33)
    return loop_xfade(mix, L, xf)

def _cough(r, d=0.14, f0=190, g=1.0):
    """Short wet cough / throat clear: voiced rasp thump + noisy burst."""
    n = N(d); t = T(n)
    env = np.exp(-t / (d * 0.4)) * np.minimum(1, t / 0.004)
    v = glottal_voice(d, [(0, f0 * 1.3), (d, f0)], [(0, "a"), (d, "o")], r, 0.1, (0, 0), 1.3, 3.0, env, 0.9, 0)
    nz = bp(white(n, r), 500, 3500) * env * 0.6
    return (v * 0.8 + nz) * g

def _spit(r, d=0.07, g=1.0):
    """Spluttering 'ptfu' - lip burst + fricative puff."""
    n = N(d); t = T(n)
    y = bp(white(n, r), 1200, 7000) * np.exp(-t / 0.022) * np.minimum(1, t / 0.003)
    y += 0.5 * lp(white(n, r), 700) * np.exp(-t / 0.01) * np.minimum(1, t / 0.002) * 2
    return y * g

def granny_blind(i):
    """Granny hit in the eyes by a spray: disgusted 'fuu', whiny 'ai-ai-ai', sobbing wail, coughing/spitting."""
    r = rngs(260 + i)
    d = (1.35, 1.5, 1.6)[i - 1]
    n = N(d); t = T(n)
    buf = np.zeros(n)
    if i == 1:
        # "фу-у-у": fricative, then a falling, nasal-ish disgusted groan, then cough + spit
        add(buf, bp(white(N(0.14), r), 1500, 7000) * np.hanning(N(0.14)) * 0.25, 0.0)
        dv = 0.62; nv = N(dv); tv = T(nv)
        amp = np.minimum(1, tv / 0.05) * np.minimum(1, (dv - tv) / 0.1) * (1 + 0.25 * np.sin(2 * np.pi * 6.5 * tv))
        y = glottal_voice(dv, [(0, 330), (0.12, 440), (dv * 0.6, 390), (dv, 250)],
                          [(0, "u"), (0.25, "o"), (dv, "u")], r, 0.05, (5.5, 0.06), 0.5, 3.5,
                          np.clip(amp, 0, 1.3), 1.1, 0)
        add(buf, y, 0.1, 0.9)
        add(buf, _cough(r, 0.15, 200, 0.8), 0.82)
        add(buf, _spit(r, 0.07, 0.35), 0.99)
        add(buf, _cough(r, 0.13, 230, 0.6), 1.08)
    elif i == 2:
        # "ай-ай-ай": three pained yelps, each shorter and higher, then a sniffle-sob
        starts = (0.0, 0.36, 0.68)
        lens = (0.34, 0.3, 0.3)
        peaks = (540, 600, 660)
        for k in range(3):
            dk = lens[k]; nk = N(dk); tk = T(nk)
            amp = np.minimum(1, tk / 0.015) * np.minimum(1, (dk - tk) / 0.07) * (1 + 0.3 * np.sin(2 * np.pi * 9 * tk))
            y = glottal_voice(dk, [(0, peaks[k] * 0.8), (dk * 0.3, peaks[k]), (dk, peaks[k] * 0.62)],
                              [(0, "a"), (dk * 0.55, "e"), (dk, "i")], rngs(2620 + k), 0.05, (6.5, 0.06), 0.45, 4.0,
                              np.clip(amp, 0, 1.3), 1.12, 0)
            add(buf, y, starts[k] + 0.02, 0.9 + 0.08 * k)
        # sob/whimper
        ds = 0.34; ns = N(ds); ts = T(ns)
        amp = np.minimum(1, ts / 0.03) * np.minimum(1, (ds - ts) / 0.1) * (0.6 + 0.4 * np.sin(2 * np.pi * 12 * ts))
        y = glottal_voice(ds, [(0, 480), (ds * 0.5, 520), (ds, 360)], [(0, "i"), (ds, "u")], r, 0.07, (11, 0.08),
                          0.6, 3.0, np.clip(amp, 0, 1.2), 1.1, 1)
        add(buf, y, 1.05, 0.6)
        add(buf, bp(white(N(0.1), r), 900, 4500) * np.hanning(N(0.1)) * 0.15, 1.0)   # sniff
    else:
        # plaintive rising wail "и-и-и-а-а" with heavy vibrato and a choking cough at the end
        dw = 1.15; nw = N(dw); tw = T(nw)
        amp = np.minimum(1, tw / 0.06) * np.minimum(1, (dw - tw) / 0.12)
        amp = amp * (1 + 0.35 * np.sin(2 * np.pi * 7.5 * tw)) * (0.85 + 0.15 * lp(white(nw, r), 20) * 8)
        y = glottal_voice(dw, [(0, 360), (0.3, 520), (0.7, 600), (dw, 400)],
                          [(0, "e"), (0.35, "i"), (0.8, "a"), (dw, "u")], r, 0.05, (6.0, 0.09), 0.5, 3.5,
                          np.clip(amp, 0, 1.4), 1.14, 1)
        y2 = glottal_voice(dw, [(0, 540), (0.3, 780), (0.7, 900), (dw, 600)],
                           [(0, "e"), (0.35, "i"), (0.8, "a"), (dw, "u")], rngs(2630), 0.07, (6.5, 0.1), 0.4, 3.5,
                           np.clip(amp * 0.7, 0, 1.4), 1.2, 0)
        add(buf, y + 0.25 * y2, 0.0, 0.85)
        add(buf, _cough(r, 0.16, 210, 0.85), 1.2)
        add(buf, _spit(r, 0.07, 0.35), 1.38)
    buf = reverb(buf, 0.4, 0.1, 5000, 270 + i)
    return buf

# Keep explosion_finale.wav and other offline mixes out of registry().
# See game/assets/audio/SOURCES.md for their sources.

# ------------------------------------------------------------------- player
def footstep_snow(i):
    r = rngs(300 + i); n = N(0.28); t = T(n)
    y = np.zeros(n)
    nb = 26 + 3 * i
    for _ in range(nb):
        tt = abs(r.normal(0.045, 0.045)) + 0.003
        m = N(r.uniform(0.003, 0.012))
        g = bp(white(m, r), r.uniform(2500, 5000), r.uniform(8000, 12000)) * np.hanning(m)
        j = N(tt)
        if j + m < n:
            y[j:j + m] += g * r.uniform(0.3, 1.0) * np.exp(-tt / 0.07)
    body = lp(white(n, r), 380 + 40 * i) * np.exp(-t / 0.05) * np.minimum(1, t / 0.004) * 1.6
    sq = bp(white(n, r), 1500, 3500) * np.exp(-t / 0.08) * np.minimum(1, t / 0.01) * 0.25
    return y * 2.2 + body + sq

def jump():
    r = rngs(310); n = N(0.32); t = T(n)
    y = sweep(white(n, r), "bp", 400, 2500, 8) * np.sin(np.pi * t / 0.32) ** 1.5 * 0.9
    y += thud(n, 160, 70, 0.04, 0.08, 0.3, r) * 0.5
    return y

def land():
    r = rngs(311); n = N(0.4); t = T(n)
    y = thud(n, 110, 45, 0.04, 0.09, 0.8, r, 500) * 1.4
    y += hp(white(n, r), 2500) * np.exp(-t / 0.04) * 0.5 * np.minimum(1, t / 0.003)
    for _ in range(10):
        m = N(0.006); j = N(abs(r.normal(0.05, 0.06)))
        if j + m < n:
            y[j:j + m] += bp(white(m, r), 3000, 9000) * np.hanning(m) * 0.7
    return y

def dash():
    r = rngs(312); n = N(0.5); t = T(n)
    w = sweep(white(n, r), "bp", 350, 5500, 14, 1.6, curve=lambda u: u ** 0.8)
    env = np.minimum(1, t / 0.06) * np.exp(-np.maximum(t - 0.1, 0) / 0.16)
    return w * env * 1.5 + 0.2 * lp(white(n, r), 300) * env

def slam_snow():
    """Hard slam into snow: low body + mid thump (audible on laptop speakers) + ice crunch + powder cloud."""
    r = rngs(314); n = N(0.6); t = T(n)
    # body: pitch-dropping sub plus a mid "knock" that survives small speakers
    body = sine_f(penv(95, 38, 0.05, n)) * np.exp(-t / 0.13) * 1.5
    knock = sine_f(penv(260, 120, 0.03, n)) * np.exp(-t / 0.08) * 1.3
    low_nz = lp(white(n, r), 650) * np.exp(-t / 0.08) * np.minimum(1, t / 0.002) * 2.6
    body = sat(body + knock + low_nz, 1.6)
    # impact transient
    click = hp(white(n, r), 1800) * np.exp(-t / 0.012) * 1.1
    # crunch: dense ice-crystal grains, strongest right after impact
    crunch = np.zeros(n)
    for _ in range(70):
        tt = abs(r.normal(0.0, 0.085)) + 0.004
        m = N(r.uniform(0.004, 0.016))
        g = bp(white(m, r), r.uniform(1400, 3500), r.uniform(6000, 11000)) * np.hanning(m)
        j = N(tt)
        if j + m < n:
            crunch[j:j + m] += g * r.uniform(0.35, 1.0) * np.exp(-tt / 0.11)
    # powder cloud: soft fine-snow puff, blooms slightly after the hit and sinks in brightness
    puff = sweep(white(n, r), "bp", 5500, 1400, 8, 1.8, curve=lambda u: np.minimum(1, u * 1.4) ** 0.8)
    puff *= np.minimum(1, t / 0.02) * np.exp(-t / 0.2) * 0.9
    y = body + click * 0.7 + crunch * 1.5 + puff * 0.85
    return sat(y, 1.15)

def slide_snow_loop():
    """Seamless (circular) slide over snow: soft hush, ice granules, small bumps. No whistle, no steady rumble."""
    r = rngs(315); L = N(2.4)
    def slow(fc, depth, seed):
        m = lp(pnoise(L, rngs(seed)), fc, 2, True)
        m = m / (np.max(np.abs(m)) + 1e-9)
        return 1 + depth * m
    # hush: band-limited, no sharp resonance, amplitude wanders irregularly
    hush = bp(pnoise(L, r), 500, 4200, 2, True)
    hush = hush * np.clip(slow(7, 0.5, 3151) * slow(2.5, 0.25, 3152), 0.15, 2.0)
    air = hp(pnoise(L, r), 4200, 2, True) * np.clip(slow(11, 0.6, 3153), 0.1, 2.0) * 0.14
    soft = bp(pnoise(L, r), 220, 700, 2, True) * np.clip(slow(3, 0.4, 3154), 0.2, 2.0) * 0.35
    # ice granules (wrap-around placement -> exact loop)
    gr = np.zeros(L)
    for _ in range(int(L / SR * 48)):
        m = N(r.uniform(0.0015, 0.006))
        g = bp(white(m, r), r.uniform(2200, 4500), r.uniform(7000, 11000)) * np.hanning(m)
        j = r.integers(0, L)
        idx = (j + np.arange(m)) % L
        gr[idx] += g * r.uniform(0.25, 1.0) * 1.4
    # unevenness: occasional dull bumps / snow lumps
    bump = np.zeros(L)
    for _ in range(int(L / SR * 2.6)):
        m = N(r.uniform(0.025, 0.05)); tm = T(m)
        b = lp(white(m, r), r.uniform(350, 650)) * np.exp(-tm / 0.012) * np.minimum(1, tm / 0.003)
        j = r.integers(0, L)
        bump[(j + np.arange(m)) % L] += b * r.uniform(0.4, 1.0) * 2.2
    y = hush + air + soft + gr + bump
    y = hp(y, 180, 2, True)
    return sat(y / (np.std(y) * 4.0), 1.2)

def player_death():
    r = rngs(313); n = N(2.4); buf = np.zeros(n)
    sw = sweep(white(N(0.3), r), "bp", 600, 6000, 10) * np.sin(np.pi * np.linspace(0, 1, N(0.3))) ** 2
    add(buf, sw * 1.2, 0.0)
    m = N(0.5); tm = T(m)
    chop = hp(white(m, r), 1500) * np.exp(-tm / 0.008) * 1.5
    chop += bp(white(m, r), 200, 3000) * np.exp(-tm / 0.05) * 1.2
    chop += thud(m, 180, 60, 0.02, 0.1, 0.5, r) * 1.4
    chop += metal_hit((2600, 4100), (0.03, 0.02), m, r, 0.2) * 0.4
    add(buf, chop, 0.3)
    add(buf, squelch(N(0.6), r, 1.5, 900) * 0.8, 0.33)
    # crunch (bone)
    for k in range(6):
        mm = N(0.012)
        add(buf, bp(white(mm, r), 700, 4000) * np.hanning(mm) * 1.2, 0.34 + 0.012 * k + r.uniform(0, .01))
    # body thud
    add(buf, thud(N(0.7), 75, 32, 0.08, 0.3, 0.9, r, 300) * 2.0, 1.15)
    add(buf, bp(white(N(0.3), r), 300, 2500) * np.exp(-T(N(0.3)) / 0.06) * 0.5, 1.15)
    add(buf, thud(N(0.5), 60, 30, 0.06, 0.2, 0.5, r, 250) * 1.2, 1.55)
    return sat(buf, 1.4)

def heartbeat():
    r = rngs(314); n = N(0.95); buf = np.zeros(n)
    def beat(g):
        m = N(0.25); t = T(m)
        return (sine_f(penv(75, 38, 0.05, m)) * np.exp(-t / 0.07) + 0.4 * lp(white(m, r), 200) * np.exp(-t / 0.03) * 3) * g
    add(buf, beat(1.0), 0.0)
    add(buf, beat(0.7), 0.27)
    return buf

# ------------------------------------------------------------ story / UI
NOTE = {"C#4": 277.18, "D4": 293.66, "E4": 329.63, "F#4": 369.99, "G#4": 415.30,
        "A4": 440.0, "B4": 493.88, "C#5": 554.37, "D5": 587.33, "E5": 659.25}

def _nokia_note(f, d, g=0.6):
    n = N(d); t = T(n)
    y = 0.6 * square(f, n, 0.5) + 0.5 * tri(f, n) + 0.25 * square(2 * f, n, 0.25)
    y = lp(y, 5000, 1)
    env = np.minimum(1, t / 0.004) * np.minimum(1, (d - t) / 0.01)
    return y * env * g

def phone_ring():
    e = 0.13
    seq = [("E5", e), ("D5", e), ("F#4", 2 * e), ("G#4", 2 * e), ("C#5", e), ("B4", e), ("D4", 2 * e), ("E4", 2 * e),
           ("B4", e), ("A4", e), ("C#4", 2 * e), ("E4", 2 * e), ("A4", 4 * e)]
    buf = np.zeros(N(3.0)); t0 = 0.0
    for nm, d in seq:
        add(buf, _nokia_note(NOTE[nm], d * 0.92), t0)
        t0 += d
    return hp(buf, 250, 1)

def phone_pickup():
    r = rngs(320); n = N(0.25); buf = np.zeros(n)
    add(buf, _clack(r, 0.08, (1500, 2600), 0.5), 0.0)
    add(buf, _nokia_note(1200, 0.06, 0.3), 0.07)
    add(buf, lp(white(N(0.15), r), 2000) * 0.03, 0.1)
    return buf

def phone_hangup():
    buf = np.zeros(N(0.75))
    for k in range(3):
        n = N(0.13); t = T(n)
        y = (np.sin(2 * np.pi * 425 * t) + 0.3 * np.sin(2 * np.pi * 850 * t)) * np.minimum(1, t / 0.005) * np.minimum(1, (0.13 - t) / 0.008)
        add(buf, y * 0.7, k * 0.22)
    return buf

def hint():
    n = N(0.7); t = T(n)
    y = np.zeros(n)
    for f, g, ta in ((880, 1, 0.25), (1320, 0.6, 0.18), (2640, 0.2, 0.08), (1760, 0.3, 0.12)):
        y += g * np.sin(2 * np.pi * f * t) * np.exp(-t / ta)
    y2 = np.zeros(n)
    add(y2, (np.sin(2 * np.pi * 1320 * T(N(0.5))) + 0.4 * np.sin(2 * np.pi * 1980 * T(N(0.5)))) * np.exp(-T(N(0.5)) / 0.2), 0.09)
    y = (y + y2 * 0.8) * np.minimum(1, t / 0.003)
    return reverb(y, 0.5, 0.1, 6000, 41) * 0.6

def button_press():
    r = rngs(321); n = N(1.6); buf = np.zeros(n)
    c = thud(N(0.3), 130, 45, 0.03, 0.09, 0.5, r, 800) * 1.8
    c += metal_hit((420, 780, 1500), (0.06, 0.04, 0.03), N(0.3), r, 0.5, (1000, 5000), 0.01) * 0.7
    add(buf, c, 0.0)
    # arming tone: three rising pulses + steady alarm
    for k, f in enumerate((660, 880, 1175)):
        m = N(0.12); t = T(m)
        y = (square(f, m) * 0.3 + np.sin(2 * np.pi * f * t)) * np.minimum(1, t / 0.004) * np.minimum(1, (0.12 - t) / 0.01)
        add(buf, lp(y, 4000, 1) * 0.5, 0.35 + 0.17 * k)
    m = N(0.55); t = T(m)
    y = (square(1175, m, 0.4) * 0.35 + np.sin(2 * np.pi * 1175 * t)) * (0.55 + 0.45 * (np.sin(2 * np.pi * 8 * t) > 0))
    y *= np.minimum(1, t / 0.01) * np.minimum(1, (0.55 - t) / 0.08)
    add(buf, lp(y, 4500, 1) * 0.45, 0.95)
    return reverb(buf, 0.4, 0.08, 5000, 42)

def timer_beep():
    n = N(0.13); t = T(n)
    y = (np.sin(2 * np.pi * 1000 * t) + 0.35 * square(1000, n)) * np.minimum(1, t / 0.003) * np.minimum(1, (0.13 - t) / 0.008)
    return lp(y, 5000, 1)

def siren_loop():
    L = N(6.0); t = T(L); r = rngs(322)
    # period 6 s, mean freq 650 Hz -> integer cycles, perfectly seamless
    f = 650 + 260 * np.sin(2 * np.pi * t / 6.0 - np.pi / 2)
    ph = np.cumsum(f) / SR
    # make exact cycle: correct accumulated phase to integer
    ph = ph - ph[-1] * (t / (t[-1] + 1 / SR)) + np.round(ph[-1]) * (t / (t[-1] + 1 / SR))
    y = np.sin(2 * np.pi * ph) + 0.5 * np.sin(4 * np.pi * ph + 0.3) + 0.3 * np.sin(6 * np.pi * ph) + 0.15 * np.sin(8 * np.pi * ph)
    y = sat(y, 2.0)
    # slight brassy motor wobble (integer cycles)
    y *= 1 + 0.05 * np.sin(2 * np.pi * 12 * t / 6.0 * 6)
    # distant reverb (circular)
    y = reverb(y, 1.5, 0.35, 3500, 43, circ=True)
    return y

# ---------------------------------------------------------------------- car
def _engine_pulses(r, kernel_n):
    t = T(kernel_n)
    k = (np.sin(2 * np.pi * 85 * t) * np.exp(-t / 0.018) + 0.6 * np.sin(2 * np.pi * 170 * t + .5) * np.exp(-t / 0.012)
         + 0.25 * np.sin(2 * np.pi * 255 * t + 1) * np.exp(-t / 0.008))
    return k + 0.4 * lp(white(kernel_n, r), 900) * np.exp(-t / 0.01)

def car_engine_loop():
    r = rngs(330); L = N(2.0); fire = 32  # Hz -> 64 pulses in 2 s (4-cyl idle ~ 960 rpm)
    imp = np.zeros(L)
    amps = [1.0, 0.8, 0.95, 0.7, 0.9, 0.85, 1.0, 0.75]  # periodic firing irregularity
    for k in range(int(fire * 2)):
        pos = int(round(k / fire * SR)) % L
        imp[pos] += amps[k % 8]
    kern = np.zeros(L); kk = _engine_pulses(r, N(0.1)); kern[:len(kk)] = kk
    y = np.fft.irfft(np.fft.rfft(imp) * np.fft.rfft(kern), L)
    y /= np.max(np.abs(y))
    # rumble / mechanical noise (periodic)
    nz = lp(pnoise(L, r), 400, 2, True) * 0.5 + bp(pnoise(L, r), 1500, 4000, 2, True) * 0.05
    # alternator-like harmonic hum (integer cycles)
    t = T(L)
    hum = 0.08 * np.sin(2 * np.pi * 128 * t) + 0.05 * np.sin(2 * np.pi * 256 * t)
    y = y + nz + hum
    return lp(sat(y, 1.3), 2500, 2, True)

def car_start():
    r = rngs(331); n = N(2.0); t = T(n); buf = np.zeros(n)
    # starter cranking, ~7 compressions/sec with whine
    cr = N(0.85); tc = T(cr)
    crank = (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 7.5 * tc))) * lp(white(cr, r), 700) * 3
    crank += 0.5 * np.sin(2 * np.pi * np.cumsum(penv(90, 210, 0.5, cr) * (1 - np.exp(-tc / 0.5) * 0.3)) / SR) * 0.6
    crank *= np.minimum(1, tc / 0.04) * (1 + 0.6 * np.sin(2 * np.pi * 7.5 * tc))
    add(buf, crank * 0.5, 0.0)
    # engine catches: firing freq rises 9 -> 40 -> settles 32
    en = N(1.3); te = T(en)
    ff = contour([(0, 10), (0.25, 22), (0.45, 52), (0.8, 40), (1.3, 32)], en)
    phase = np.cumsum(ff) / SR
    idx = np.where(np.diff(np.floor(phase)) > 0)[0]
    imp = np.zeros(en)
    for k, i in enumerate(idx):
        imp[i] = 0.7 + 0.3 * ((k * 7) % 5) / 4
    y = fftconv(imp, _engine_pulses(r, N(0.1)))[:en]
    y += lp(white(en, r), 500) * 0.15 * np.minimum(1, te / 0.3)
    y *= np.minimum(1, te / 0.15)
    add(buf, y * 0.9, 0.8)
    return lp(sat(buf, 1.4), 3500, 2)

def car_door():
    r = rngs(332); n = N(0.6); t = T(n)
    y = thud(n, 130, 55, 0.03, 0.1, 0.8, r, 500) * 1.7
    y += metal_hit((680, 1250, 2100, 3200), (0.05, 0.03, 0.02, 0.012), n, r, 0.5, (1500, 6000), 0.008) * 0.45
    add(y, metal_hit((1800, 2900), (0.02, 0.012), N(0.1), r, 0.5, (2000, 8000), 0.004), 0.12, 0.5)
    return sat(y, 1.3)

def car_hit():
    r = rngs(333); n = N(0.7); t = T(n)
    y = thud(n, 100, 38, 0.05, 0.16, 1.0, r, 450) * 2.0
    y += squelch(n, r, 1.5, 800) * 0.9
    y += bp(white(n, r), 800, 4000) * np.exp(-t / 0.015)
    return sat(y, 1.6)

def tire_screech():
    r = rngs(334); n = N(1.2); t = T(n)
    f1 = 1900 * (1 + 0.04 * lp(white(n, r), 12) * 6)
    f2 = 2750 * (1 + 0.05 * lp(white(n, r), 15) * 6)
    y = 0.45 * np.sin(2 * np.pi * np.cumsum(f1) / SR) + 0.3 * np.sin(2 * np.pi * np.cumsum(f2) / SR)
    y += bp(white(n, r), 1800, 6500) * 0.9
    y += 0.5 * square(950 + 60 * lp(white(n, r), 10), n) * 0.2
    y = sat(y, 1.6) * (0.75 + 0.25 * np.sin(2 * np.pi * 14 * t)) * (0.7 + 0.3 * lp(white(n, r), 25) * 8)
    env = np.minimum(1, t / 0.08) * np.minimum(1, (1.2 - t) / 0.25)
    return y * np.clip(env, 0, 1)

def car_crash():
    r = rngs(335); n = N(1.6); t = T(n); buf = np.zeros(n)
    add(buf, thud(N(0.8), 90, 34, 0.06, 0.25, 1.0, r, 500) * 2.3, 0.0)
    m = N(1.2); tm = T(m)
    cr = bp(white(m, r), 300, 6000) * np.exp(-tm / 0.09) * 1.5
    for _ in range(14):
        f = r.uniform(300, 4500)
        d = r.uniform(0.06, 0.3)
        g = np.sin(2 * np.pi * f * tm + r.uniform(0, 6)) * np.exp(-tm / d) * r.uniform(0.1, 0.4)
        add(cr, g, 0.0)
    add(buf, cr, 0.01)
    # glass tinkle
    for _ in range(40):
        mm = N(0.05); tt = T(mm)
        gl = np.sin(2 * np.pi * r.uniform(3000, 8000) * tt) * np.exp(-tt / 0.012) * r.uniform(0.05, 0.25)
        add(buf, gl, 0.08 + abs(r.normal(0, 0.3)))
    add(buf, squelch(N(0.3), r, 0.3), 0.5, 0.0)
    return sat(buf, 1.5)

# -------------------------------------------------------------- environment
def wind_loop():
    r = rngs(340); L = N(10.0); t = T(L)
    def lfo(cyc, ph, depth):
        return 1 + depth * np.sin(2 * np.pi * cyc * t / 10.0 + ph)
    low = lp(pnoise(L, r), 250, 2, True) * 3.0 * np.clip(lfo(2, 0.3, .5) * lfo(3, 1.7, .3), 0, 3)
    mid = bp(pnoise(L, r), 350, 1400, 2, True) * 2.0 * np.clip(lfo(3, 2.1, .7) * lfo(5, 0.4, .3), 0, 3)
    hi = bp(pnoise(L, r), 1800, 4500, 2, True) * 1.0 * np.clip(lfo(4, 0.9, .9) * lfo(1, 3.0, .5) - 0.3, 0, 3)
    whistle = resonator(pnoise(L, r), 900, 20, True) * 2.0 * np.clip(0.5 + 0.5 * np.sin(2 * np.pi * 2 * t / 10.0 + 4.4), 0, 1) ** 2
    return low + mid + hi + 0.5 * whistle

def crow_1():
    r = rngs(341); n = N(1.1); buf = np.zeros(n)
    for k, (t0, d, f) in enumerate(((0.0, 0.26, 560), (0.36, 0.3, 520), (0.78, 0.3, 480))):
        keys = [(0, f * 1.05), (d * 0.3, f * 1.15), (d, f * 0.7)]
        nn = N(d); t = T(nn)
        amp = np.minimum(1, t / 0.015) * np.minimum(1, (d - t) / 0.06)
        y = glottal_voice(d, keys, [(0, "a"), (d, "o")], rngs(350 + k), 0.06, (28, 0.05), 0.6, 3.5, amp, 0.75, 0)
        add(buf, y, t0, 0.9 - 0.15 * k)
    return reverb(buf, 1.0, 0.25, 4000, 44)

def explosion_big():
    r = rngs(342); n = N(7.5); t = T(n); buf = np.zeros(n)
    crack = hp(white(n, r), 1500) * np.exp(-t / 0.03) * 1.5 + bp(white(n, r), 300, 4000) * np.exp(-t / 0.12) * 1.3
    boom = sine_f(penv(90, 22, 0.8, n)) * np.exp(-t / 1.4) * 3.0
    boom2 = sine_f(penv(55, 28, 0.5, n)) * np.exp(-t / 2.0) * 1.6
    rum = sweep(white(n, r), "lp", 5000, 120, 14, curve=lambda u: np.minimum(1, u * 1.6) ** 0.6) * np.exp(-t / 1.8) * np.minimum(1, t / 0.01) * 3.0
    deb = np.zeros(n)
    for _ in range(220):
        tt = r.uniform(0.6, 6.5) ** 1.0
        m = N(r.uniform(0.004, 0.03))
        g = bp(white(m, r), r.uniform(300, 2500), r.uniform(3000, 9000)) * np.hanning(m)
        i = N(tt)
        if i + m < n:
            deb[i:i + m] += g * r.uniform(0.2, 1.0) * np.exp(-tt / 2.5)
    y = crack + boom + boom2 + rum + deb * 2.5
    y = sat(y, 1.8)
    y = reverb(y, 2.5, 0.3, 2500, 45)
    return y * np.clip((7.5 - t) / 0.8, 0, 1)

def explosion_far():
    r = rngs(343); n = N(4.0); t = T(n); buf = np.zeros(n)
    m = N(3.6); tm = T(m)
    y = sine_f(penv(70, 25, 0.5, m)) * np.exp(-tm / 0.9) * 2.0
    y += lp(white(m, r), 450) * np.exp(-tm / 0.8) * 3.0 * np.minimum(1, tm / 0.05)
    y += sweep(white(m, r), "lp", 900, 100, 8) * np.exp(-tm / 1.2) * 1.5
    add(buf, y, 0.25)
    return reverb(sat(buf, 1.4), 2.0, 0.35, 1500, 46)

# --------------------------------------------------------------------- music
def pan_add(buf, snd, t0, gain=1.0, pan=0.0):
    a = (pan + 1) * np.pi / 4
    i = N(t0)
    m = min(len(snd), len(buf) - i)
    if m <= 0:
        return
    buf[i:i + m, 0] += snd[:m] * gain * np.cos(a)
    buf[i:i + m, 1] += snd[:m] * gain * np.sin(a)

def _kick(r, g=1.0):
    n = N(0.32); t = T(n)
    y = sine_f(penv(170, 46, 0.03, n)) * np.exp(-t / 0.13) * 1.5
    y += hp(white(n, r), 2000) * np.exp(-t / 0.003) * 0.6
    y += bp(white(n, r), 800, 4000) * np.exp(-t / 0.008) * 0.5
    return sat(y, 1.6) * g

def _snare(r, g=1.0):
    n = N(0.3); t = T(n)
    y = bp(white(n, r), 1200, 9000) * np.exp(-t / 0.07) * 1.4
    y += sine_f(penv(260, 175, 0.02, n)) * np.exp(-t / 0.05) * 0.9
    y += hp(white(n, r), 3000) * np.exp(-t / 0.15) * 0.3
    return sat(y, 1.8) * g

def _hat(r, g=1.0, open_=False):
    n = N(0.28 if open_ else 0.06); t = T(n)
    y = hp(white(n, r), 7000) * np.exp(-t / (0.09 if open_ else 0.012))
    y += 0.4 * hp(white(n, r), 4500, 1) * np.exp(-t / (0.06 if open_ else 0.01))
    return y * g * 0.7

def _crash(r, g=1.0):
    n = N(1.6); t = T(n)
    y = hp(white(n, r), 3500) * np.exp(-t / 0.5) * np.minimum(1, t / 0.003)
    return y * g * 0.5

def _gtr(f, d, mute, det=1.0):
    n = N(d + 0.04); t = T(n)
    def saw(ff):
        return 2 * ((t * ff) % 1) - 1
    root = f * det
    y = saw(root) + saw(root * 1.004) + 0.8 * saw(root * 1.4983) + 0.7 * saw(root * 2.0) + 0.5 * saw(root * 2.9966)
    env = np.minimum(1, t / 0.003) * (np.exp(-t / 0.06) * 0.8 + 0.2 if mute else np.exp(-t / (d * 1.5)))
    env *= np.minimum(1, (d + 0.04 - t) / 0.025)
    return np.tanh(y * env * 1.2 * 3.0) * env ** 0.3

def _bass(f, d, g=1.0):
    n = N(d + 0.03); t = T(n)
    y = np.sin(2 * np.pi * f * t) + 0.35 * (2 * ((t * f) % 1) - 1)
    y = lp(y, 700, 2) if n > 64 else y
    env = np.minimum(1, t / 0.004) * np.exp(-t / (d * 1.2)) * np.minimum(1, (d + 0.03 - t) / 0.02)
    return sat(y * env, 1.5) * g

def _pluck(f, d, cut=3000):
    n = N(d); t = T(n)
    y = bl_saw(f, n, 24) + 0.6 * bl_saw(f * 1.006, n, 24)
    env = np.exp(-t / (d * 0.35)) * np.minimum(1, t / 0.002) * np.minimum(1, (d - t) / 0.01)
    return lp(y, cut, 2) * env

def _pad(f, d, g=1.0, cut=1400):
    n = N(d); t = T(n)
    y = bl_saw(f, n, 14) + bl_saw(f * 1.007, n, 14) + bl_saw(f * 0.994, n, 14)
    env = np.minimum(1, t / 0.4) * np.minimum(1, (d - t) / 0.4)
    return lp(y, cut, 2) * env * g

def music_combat_loop():
    bpm = 150; s16 = 60 / bpm / 4; bars = 16
    L = N(bars * 16 * s16); tail = N(2.0)
    r = rngs(400)
    buf = np.zeros((L + tail, 2))
    gl = np.zeros(L + tail); gr = np.zeros(L + tail)
    bs = np.zeros(L + tail); dr = np.zeros((L + tail, 2)); ld = np.zeros(L + tail)
    E = 82.41
    fq = lambda s: E * 2 ** (s / 12)
    roots = [0, 0, 3, -2,  0, 0, 1, 0,  5, 5, 3, -2,  0, 0, -2, 1]
    P_A = "XxxXxxX.xxXxxX.."
    P_B = "XxxxxxxxXxxxxxXx"
    P_C = "XxXxXxxXxXxXxxX."
    P_F = "XxxxxxxX........"
    secs = [[P_A, P_A, P_A, P_B], [P_C, P_C, P_B, P_F], [P_A, P_C, P_A, P_B], [P_C, P_C, P_B, P_F]]
    kicks = {0: [0, 3, 6, 8, 11, 14], 1: list(range(0, 16, 2)) + [3, 11], 2: [0, 2, 3, 6, 8, 10, 11, 14], 3: list(range(0, 16, 2)) + [7, 15]}
    for b in range(bars):
        sec, bi = b // 4, b % 4
        pat = secs[sec][bi]
        rt = roots[b]
        t0b = b * 16 * s16
        for s, ch in enumerate(pat):
            if ch == ".":
                continue
            st = t0b + s * s16
            semi = rt + (1 if (bi == 2 and ch == "X" and s >= 8 and sec in (1, 3)) else 0)
            f = fq(semi)
            mute = ch == "x"
            d = s16 * (1.0 if mute else 1.9)
            gl_n = _gtr(f, d, mute, 0.998)
            gr_n = _gtr(f, d, mute, 1.002)
            i = N(st)
            gl[i:i + len(gl_n)] += gl_n[:len(gl) - i]
            gr[i:i + len(gr_n)] += gr_n[:len(gr) - i]
        # bass: 8th notes
        for s in range(0, 16, 2):
            f = fq(rt) / 2
            if pat[s] == ".":
                continue
            add(bs, _bass(f, s16 * 1.8, 1.0), t0b + s * s16)
        # drums
        fill = bi == 3
        for s in kicks[sec]:
            if fill and s >= 8:
                continue
            pan_add(dr, _kick(r, 1.0 if s % 4 == 0 else 0.85), t0b + s * s16, 1.0)
        if fill:
            for s in range(8, 16):
                pan_add(dr, _snare(r, 0.5 + 0.06 * (s - 8)), t0b + s * s16, 0.9, (s - 12) * 0.05)
            pan_add(dr, _kick(r), t0b + 8 * s16)
            pan_add(dr, _snare(r, 0.9), t0b + 4 * s16, 0.9)
        else:
            for s in (4, 12):
                pan_add(dr, _snare(r), t0b + s * s16, 0.9)
        step = 2 if sec == 0 else 1
        for s in range(0, 16, step):
            if fill and s >= 8:
                break
            op = (s == 14 and sec > 0)
            pan_add(dr, _hat(r, 0.6 if s % 4 else 0.9, op), t0b + s * s16, 0.5, 0.25)
        if bi == 0:
            pan_add(dr, _crash(r, 1.0), t0b, 0.6, -0.2)
        # synth layers
        if sec == 2:  # screaming lead, half notes on E minor scale
            mel = [24, 22, 19, 22][bi] if bi < 3 else 17
            for hh, sh in enumerate((0, 8)):
                m = mel + (3 if hh else 0) * (bi % 2)
                n = N(s16 * 7.5); t = T(n)
                f = fq(m + 12)
                ff = f * (1 + 0.012 * np.sin(2 * np.pi * 5.5 * t) * np.minimum(1, t / 0.3))
                y = np.sin(2 * np.pi * np.cumsum(ff) / SR) + 0.5 * np.sin(4 * np.pi * np.cumsum(ff) / SR) + 0.3 * square(f, n)
                y = sat(y, 2.5) * np.minimum(1, t / 0.01) * np.minimum(1, (s16 * 7.5 - t) / 0.05) * 0.5
                add(ld, y, t0b + sh * s16)
        if sec == 3:  # industrial arp
            arp = [0, 7, 12, 7, 15, 12, 7, 12]
            for s in range(0, 16, 2):
                f = fq(rt + arp[(s // 2) % 8] + 24)
                add(ld, _pluck(f, s16 * 1.9, 3500), t0b + s * s16, 0.25)
    # fold tail
    def fold(x):
        x[:tail] += x[L:L + tail]
        return x[:L]
    gl, gr, bs, ld = fold(gl), fold(gr), fold(bs), fold(ld)
    dr[:tail] += dr[L:L + tail]; dr = dr[:L]
    def cab(x):
        x = hp(x, 90, 2, True)
        x = lp(x, 4200, 3, True)
        return peak(x, 1000, 1.0, 1.7, True)
    gl, gr = cab(gl) * 0.42, cab(gr) * 0.42
    out = np.zeros((L, 2))
    out[:, 0] += gl; out[:, 1] += gr
    # tiny Haas delay on right guitar for width
    out[:, 1] = np.roll(out[:, 1], N(0.0007))
    out += dr * 0.55
    out += np.stack([bs, bs], 1) * 0.5
    out += np.stack([ld * 0.7, ld * 0.7], 1) * 0.45
    out[:, 0] = reverb(out[:, 0], 0.7, 0.07, 4000, 51, circ=True)
    out[:, 1] = reverb(out[:, 1], 0.7, 0.07, 4000, 52, circ=True)
    out = np.tanh(out * 1.4) / 1.2
    return out

def music_drive_loop():
    bpm = 140; s16 = 60 / bpm / 4; bars = 16
    L = N(bars * 16 * s16); tail = N(1.5)
    r = rngs(410)
    ln = L + tail
    dr = np.zeros((ln, 2)); bs = np.zeros(ln); pad = np.zeros(ln); ld = np.zeros(ln)
    duck = np.ones(ln)
    D = 73.42
    fq = lambda s: D * 2 ** (s / 12)
    roots = [0, 0, -4, -2,  0, 0, -4, -5,  5, 5, 3, 3,  -4, -2, -5, -5]
    for b in range(bars):
        sec = b // 4; t0b = b * 16 * s16; rt = roots[b]
        # drums
        for s in (0, 4, 8, 12):
            pan_add(dr, _kick(r, 1.0), t0b + s * s16)
            i = N(t0b + s * s16)
            m = N(0.2)
            duck[i:i + m] *= (1 - 0.75 * np.exp(-T(min(m, ln - i)) / 0.07))
        if sec >= 2 and b % 2 == 1:
            pan_add(dr, _kick(r, 0.7), t0b + 14 * s16)
        for s in (4, 12):
            n = N(0.25); t = T(n)
            cl = (bp(white(n, r), 900, 6000) * np.exp(-t / 0.09) * 1.2) + 0.6 * bp(white(n, r), 1500, 4000) * np.exp(-t / 0.03)
            pan_add(dr, cl, t0b + s * s16, 0.7)
        for s in range(16):
            pan_add(dr, _hat(r, 0.9 if s % 4 == 2 else (0.45 if s % 2 else 0.6), s == 14 and sec > 0), t0b + s * s16, 0.45, 0.2 if s % 2 else -0.1)
        if b % 4 == 0:
            pan_add(dr, _crash(r, 0.9), t0b, 0.5)
        # rolling bass on off-16ths
        octs = [0, 0, 12, 0]
        for s in range(16):
            if s % 4 == 0:
                continue
            f = fq(rt) * 2 ** (octs[s % 4] / 12) / 2 * (2 if s % 8 >= 4 and sec > 0 else 1)
            n_ = N(s16 * 0.9); t = T(n_)
            y = (bl_saw(f, n_, 10) + 0.7 * np.sin(2 * np.pi * f * t)) * np.minimum(1, t / 0.003) * np.exp(-t / (s16 * 0.8)) * np.minimum(1, (s16 * .9 - t) / 0.01)
            add(bs, lp(sat(y, 1.8), 900, 2), t0b + s * s16, 0.55)
        # pad chord (minor / major by root)
        minor = rt in (0, 5, -5, -2 + 2)  # simple quality guess
        third = 3 if rt in (0, 5, -5) else 4
        for k, iv in enumerate((0, third, 7)):
            add(pad, _pad(fq(rt + iv + 12), 16 * s16, 0.3, 900 + 300 * sec), t0b)
        # arpeggio / lead
        if sec >= 1:
            ch = [0, third, 7, 12, 7, third, 12, 15 if third == 3 else 16]
            for s in range(16):
                if sec == 1 and s % 2:
                    continue
                f = fq(rt + ch[s % 8] + 24)
                add(ld, _pluck(f, s16 * 1.6, 2800 + 900 * sec), t0b + s * s16, 0.28)
        if sec == 2:
            n = N(s16 * 8); t = T(n)
            mel = fq(rt + (12 if b % 2 else 15) + 24)
            ff = mel * (1 + 0.01 * np.sin(2 * np.pi * 6 * t))
            y = np.sin(2 * np.pi * np.cumsum(ff) / SR) + 0.4 * square(mel, n, 0.35)
            y = lp(y, 3000, 2) * np.minimum(1, t / 0.02) * np.minimum(1, (s16 * 8 - t) / 0.06)
            add(ld, y, t0b, 0.3)
            add(ld, y * 0.9, t0b + 8 * s16, 0.3)
        # riser last 2 bars
        if b >= 14:
            n = N(16 * s16); t = T(n)
            rz = sweep(white(n, r), "bp", 300, 9000, 12, 1.5) * (t / t[-1]) ** 2
            add(ld, rz, t0b, 0.45)
            if b == 15:
                for s in range(8, 16):
                    pan_add(dr, _snare(r, 0.3 + 0.07 * (s - 8)), t0b + s * s16, 0.8)
    def fold(x):
        x[:tail] += x[L:L + tail]
        return x[:L]
    dr[:tail] += dr[L:L + tail]; dr = dr[:L]
    bs, pad, ld, duck = fold(bs), fold(pad), fold(ld), duck[:L]
    out = np.zeros((L, 2))
    ld_st = np.stack([ld, np.roll(ld, N(0.013))], 1)
    out += dr * 0.6
    out += np.stack([bs * duck, bs * duck], 1) * 0.6
    padd = pad * (0.5 + 0.5 * duck)
    out += np.stack([padd, np.roll(padd, N(0.009))], 1) * 0.35
    out += ld_st * 0.5
    out[:, 0] = reverb(out[:, 0], 0.9, 0.1, 5000, 53, circ=True)
    out[:, 1] = reverb(out[:, 1], 0.9, 0.1, 5000, 54, circ=True)
    return np.tanh(out * 1.3) / 1.15

def _brass(f, d, g=1.0, open_t=0.12):
    n = N(d); t = T(n)
    y = bl_saw(f, n, 28) + 0.8 * bl_saw(f * 1.004, n, 28) + 0.8 * bl_saw(f * 0.996, n, 28)
    lo, hi = lp(y, 600, 2), lp(y, 4200, 2)
    w = np.clip(1 - np.exp(-t / open_t), 0, 1)
    vib = 1 + 0.0 * t
    env = np.minimum(1, t / 0.03) * np.minimum(1, (d - t) / 0.15)
    return (lo * (1 - w) + hi * w) * env * g

def music_victory():
    r = rngs(420); n = N(6.5); buf = np.zeros((n, 2))
    C4 = 261.63
    fq = lambda s: C4 * 2 ** (s / 12)
    def chord(semis, t0, d, g):
        for k, s in enumerate(semis):
            pan_add(buf, _brass(fq(s), d, g / len(semis) * 3), t0, 1.0, (k - 2) * 0.12)
    # fanfare: G4 C5 E5 (triplet) then held G5
    for k, (s, tt, d) in enumerate(((7, 0.0, 0.22), (12, 0.25, 0.22), (16, 0.5, 0.22), (19, 0.75, 1.2))):
        pan_add(buf, _brass(fq(s), d, 0.8, 0.05), tt, 1.0, 0.0)
    chord([-24, -12, 0, 4, 7], 0.75, 1.4, 0.9)
    chord([-19, -7, 5, 9, 12], 2.15, 1.35, 0.9)
    chord([-17, -5, 7, 11, 14], 3.5, 1.35, 0.95)
    pan_add(buf, _brass(fq(24), 2.6, 0.7, 0.1), 3.5, 1.0)
    chord([-24, -12, 0, 4, 7, 12, 16], 4.85, 1.65, 1.2)
    pan_add(buf, _brass(fq(19), 1.65, 0.7, 0.08), 4.85)
    # timpani + crash
    for tt in (0.0, 0.75, 2.15, 3.5, 4.85):
        m = N(1.0); t = T(m)
        tp = sine_f(penv(140, 80, 0.1, m)) * np.exp(-t / 0.35) * 1.4 + 0.5 * lp(white(m, r), 300) * np.exp(-t / 0.05) * 3
        pan_add(buf, sat(tp, 1.5), tt, 0.9)
    pan_add(buf, _crash(r, 1.2), 0.75, 0.6, -0.3)
    pan_add(buf, _crash(r, 1.4), 4.85, 0.8, 0.3)
    buf[:, 0] = reverb(buf[:, 0], 1.8, 0.25, 6000, 55)
    buf[:, 1] = reverb(buf[:, 1], 1.8, 0.25, 6000, 56)
    return np.tanh(buf * 0.9)

def music_death():
    r = rngs(430); n = N(3.4); t = T(n); buf = np.zeros((n, 2))
    E = 41.2
    sub = sine_f(penv(60, 36, 0.8, n)) * np.exp(-t / 1.6) * 1.6
    boom = thud(n, 90, 32, 0.06, 0.5, 0.6, r, 300) * 1.6
    # dissonant cluster, slowly detuning downward
    cl = np.zeros(n)
    for k, ratio in enumerate((1.0, 1.0595, 1.4983, 1.5874, 2.0)):
        ff = E * 2 * ratio * (1 - 0.05 * t / 3.4)
        w = np.sin(2 * np.pi * np.cumsum(ff) / SR)
        cl += lp(2 * ((np.cumsum(ff) / SR) % 1) - 1 + w, 700, 2) * 0.2
    cl *= np.minimum(1, t / 0.1) * np.exp(-t / 1.6)
    rev_sh = sweep(white(n, r), "lp", 6000, 200, 10) * np.exp(-t / 1.0) * 0.35
    L_ = sub + boom + cl + rev_sh
    R_ = sub + boom + np.roll(cl, N(0.011)) + np.roll(rev_sh, N(0.007))
    buf[:, 0] = reverb(sat(L_, 1.4), 2.2, 0.35, 2500, 57)
    buf[:, 1] = reverb(sat(R_, 1.4), 2.2, 0.35, 2500, 58)
    return buf * np.clip((3.4 - t) / 0.7, 0, 1)[:, None]

# ----------------------------------------------------------- judgment (drone / hero)
def drone_buzz_loop():
    """Angry FPV-drone whine: 4 detuned motors (saw-like partials, RPM wobble), noise, ESC tone.
    Seamless: every frequency is a multiple of 0.5 Hz and all wobble LFOs have integer cycles in 2 s."""
    r = rngs(360); L = N(2.0); t = T(L); D = 2.0
    y = np.zeros(L)
    motors = ((212.0, 3, 6.0, 0.0), (219.5, 5, 5.0, 1.3), (226.5, 4, 7.0, 2.1), (234.0, 7, 4.0, 4.0))
    for f0, k, dev, ph0 in motors:
        w = 2 * np.pi * k / D
        # analytic phase of f(t) = f0 + dev*sin(w t + ph0) -> integer cycles over the loop
        phase = f0 * t - dev / w * (np.cos(w * t + ph0) - np.cos(ph0))
        m = np.zeros(L)
        for h in range(1, 22):
            m += np.sin(2 * np.pi * h * phase + 0.7 * h) / h ** 0.85
        y += m
    # 2nd-order blade-pass flutter (amplitude modulation, integer cycles)
    y *= 1 + 0.16 * np.sin(2 * np.pi * 52 * t / D * 2) + 0.08 * np.sin(2 * np.pi * 9 * t / D)
    # airy rasp and ESC whine
    rasp = bp(pnoise(L, r), 1800, 7500, 2, True) * 0.55
    esc = np.sin(2 * np.pi * 2610 * t) * 0.07 + np.sin(2 * np.pi * 3480 * t) * 0.035 * (1 + 0.5 * np.sin(2 * np.pi * 3 * t / D))
    y = y / 8.0 + rasp * 0.5 + esc
    y = sat(y, 2.4)
    y = hp(y, 90, 2, True)
    y = lp(y, 9000, 2, True)
    return y


def _chime(f, d, g=1.0):
    n = N(d); t = T(n)
    y = (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 2 * t) * np.exp(-t / 0.25)
         + 0.35 * np.sin(2 * np.pi * f * 3.01 * t) * np.exp(-t / 0.12) + 0.2 * square(f, n, 0.3) * np.exp(-t / 0.15))
    return y * np.minimum(1, t / 0.004) * np.exp(-t / (d * 0.45)) * g


def hero_whoosh():
    """Air whoosh (rising/falling filtered noise) + short bright fanfare, ~1.3 s."""
    r = rngs(361); n = N(1.3); t = T(n); buf = np.zeros(n)
    nz = sweep(white(n, r), "bp", 250, 3200, 14, 1.4, curve=lambda u: np.sin(u * np.pi * 0.5) ** 1.3)
    env = np.sin(np.clip(t / 0.75, 0, 1) * np.pi) ** 2 * np.clip((1.3 - t) / 0.4, 0, 1)
    wh = nz * env * 2.2
    # airy whistle riding on the sweep
    fw = 500 + 1500 * np.clip(t / 0.7, 0, 1) ** 1.5
    wh += np.sin(2 * np.pi * np.cumsum(fw) / SR) * env * 0.12
    wh += lp(white(n, r), 160) * env * 1.2
    add(buf, wh, 0.0, 0.8)
    # cheerful fanfare: G5 C6 E6, then high G6 sparkle
    for f, t0, d, g in ((784.0, 0.62, 0.3, 0.45), (1046.5, 0.70, 0.3, 0.45), (1318.5, 0.78, 0.32, 0.5), (1568.0, 0.88, 0.42, 0.7)):
        add(buf, _chime(f, d, g), t0)
    add(buf, _chime(3136.0, 0.3, 0.2), 0.9)
    return reverb(buf, 0.6, 0.12, 6000, 62)


# ---------------------------------------------------------------- registry
LOOPS = {"granny_mutter_loop", "siren_loop", "car_engine_loop", "wind_loop", "slide_snow_loop", "music_combat_loop", "music_drive_loop", "drone_buzz_loop", "rage_breath_loop"}

def registry():
    reg = {
        "sword_slash": sword_slash,
        "knife_swing_1": lambda: _knife_swing(1), "knife_swing_2": lambda: _knife_swing(2),
        "knife_draw": knife_draw, "knife_flip": knife_flip, "knife_wall": knife_wall, "ice_freeze": ice_freeze,
        "bone_crack": bone_crack, "rage_breath_loop": rage_breath_loop,
        "ak_shot": ak_shot, "shotgun_shot": shotgun_shot, "shotgun_pump": shotgun_pump,
        "ak_reload": ak_reload, "shotgun_reload": shotgun_reload, "dry_fire": dry_fire,
        "shell_insert": shell_insert, "ak_mag_out": ak_mag_out, "ak_mag_in": ak_mag_in,
        "weapon_switch": weapon_switch, "limb_rip": limb_rip, "head_pop": head_pop, "blood_drip": blood_drip,
        "granny_jump": granny_jump, "granny_mutter_loop": granny_mutter_loop,
        "jump": jump, "land": land, "dash": dash, "slam_snow": slam_snow,
        "slide_snow_loop": slide_snow_loop, "player_death": player_death, "heartbeat": heartbeat,
        "phone_ring": phone_ring, "phone_pickup": phone_pickup, "phone_hangup": phone_hangup,
        "hint": hint, "button_press": button_press, "timer_beep": timer_beep, "siren_loop": siren_loop,
        "car_engine_loop": car_engine_loop, "car_start": car_start, "car_door": car_door,
        "car_hit": car_hit, "tire_screech": tire_screech, "car_crash": car_crash,
        "wind_loop": wind_loop, "crow_1": crow_1, "explosion_big": explosion_big, "explosion_far": explosion_far,
        "music_combat_loop": music_combat_loop, "music_drive_loop": music_drive_loop,
        "music_victory": music_victory, "music_death": music_death,
        "drone_buzz_loop": drone_buzz_loop, "hero_whoosh": hero_whoosh,
    }
    for i in (1, 2, 3):
        reg[f"hit_flesh_{i}"] = (lambda i=i: hit_flesh(i))
        reg[f"gore_splat_{i}"] = (lambda i=i: gore_splat(i))
    for i in (1, 2, 3, 4):
        reg[f"granny_scream_{i}"] = (lambda i=i: granny_scream(i))
        reg[f"footstep_snow_{i}"] = (lambda i=i: footstep_snow(i))
    for i in (1, 2, 3):
        reg[f"granny_blind_{i}"] = (lambda i=i: granny_blind(i))
    for i in (1, 2):
        reg[f"granny_death_{i}"] = (lambda i=i: granny_death(i))
        reg[f"granny_cackle_{i}"] = (lambda i=i: granny_cackle(i))
    return reg

def render(name, fn):
    x = np.nan_to_num(fn())
    x = x - np.mean(x, axis=0) * (0 if name in LOOPS else 0)   # keep as is
    if name in LOOPS:
        x = norm(x, -1.0)
    else:
        x = hp(x, 15, 1) if x.ndim == 1 else x
        x = fade(x, 0.002, 0.02 if len(x) < N(1.0) else 0.05)
        x = norm(x, -1.0)
    write_wav(os.path.join(OUT, name + ".wav"), x)
    return x

# ---------------------------------------------------------------- voice post
def phone_fx(x, seed):
    r = rngs(seed)
    x = bp(x, 165, 5500, 3)
    x = sat(x / (np.max(np.abs(x)) + 1e-9), 1.65)
    n = len(x); t = T(n)
    noise = lp(white(n, r), 4000) * 0.012 + 0.004 * np.sin(2 * np.pi * 50 * t) + 0.002 * np.sin(2 * np.pi * 100 * t)
    for _ in range(int(n / SR * 2)):          # faint crackle
        i = r.integers(0, n - 40)
        noise[i:i + 20] += r.normal(0, 0.03, 20) * np.hanning(20)
    return x + bp(noise, 200, 3800)

def anton_reply(x):
    # "Понял!" — lift the stressed vowel and soften the steep fall on the last syllable.
    t = np.arange(len(x)) / SR
    rate = np.interp(t, [0, 0.06, 0.14, 0.21, 0.32, 0.39], [1.04, 1.07, 1.13, 1.12, 1.22, 1.25])
    out_time = np.cumsum(1 / rate)
    y = np.interp(np.arange(1, out_time[-1]), out_time, x)
    return sat(y - 0.38 * lp(y, 330, 2), 1.1)


def process_voice():
    os.makedirs(VOICE_OUT, exist_ok=True)
    entries = []
    used = "?"
    p = os.path.join(TTS_DIR, "voice_used.txt")
    if os.path.exists(p):
        used = open(p, encoding="utf-8-sig").read().strip()
    fallback = False
    for i, (speaker, text, pause) in enumerate(INTRO_LINES, 1):
        src = os.path.join(TTS_DIR, f"agent_{i:02d}.wav")
        if os.path.exists(src):
            x, sr = read_wav(src)
            n_out = round(len(x) * SR / sr)
            x = np.interp(np.linspace(0, len(x) - 1, n_out), np.arange(len(x)), x)
            x = lp(x, 8000, 2)
        else:
            fallback = True
            r = rngs(500 + i)
            d = 0.075 * len(text); n = N(d); t = T(n)
            syl = np.zeros(n)
            c = 0.0
            while c < d:
                w = r.uniform(0.08, 0.2)
                syl += np.clip(1 - np.abs(t - c - w / 2) / (w / 2), 0, 1) * r.uniform(0.4, 1)
                c += w + r.uniform(0.0, 0.05)
            x = glottal_voice(d, [(0, 110), (d / 2, 130), (d, 100)], [(0, "a"), (d / 3, "o"), (2 * d / 3, "e"), (d, "u")],
                              r, 0.05, (4, 0.02), 0.5, 1.5, np.clip(syl, 0, 1), 0.85, 0)
        x = x / (np.max(np.abs(x)) + 1e-9)
        if speaker == "АНТОН":
            x = anton_reply(x)
        x = np.concatenate([np.zeros(N(0.14 if i == 1 else 0.025)), x, np.zeros(N(0.06))])
        y = phone_fx(x, 600 + i) if speaker == "СПЕЦАГЕНТ" else x
        y = fade(y, 0.01, 0.06)
        y = norm(y, -1.5)
        y *= min(1.0, 10 ** (-17 / 20) / max(np.sqrt(np.mean(y ** 2)), 1e-9))
        write_wav(os.path.join(VOICE_OUT, f"agent_{i:02d}.wav"), y)
        entries.append({"file": f"res://assets/audio/voice/agent_{i:02d}.wav", "text": text,
                        "speaker": speaker, "pause": pause, "duration": round(len(y) / SR, 3)})
    os.makedirs(os.path.dirname(JSON_OUT), exist_ok=True)
    with open(JSON_OUT, "w", encoding="utf-8") as f:
        json.dump(entries, f, ensure_ascii=False, indent=2)
    print("voice:", "FALLBACK babble (no TTS wavs)" if fallback else used)
    return entries

# ---------------------------------------------------------------- verify
def band_frac(x, lo, hi):
    if x.ndim == 2:
        x = x.mean(axis=1)
    s = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return s[(f >= lo) & (f < hi)].sum() / (s.sum() + 1e-12)

def verify(names):
    print(f"{'file':28s} {'dur(s)':>7s} {'peak':>7s}  ch  notes")
    bad = 0
    for nm in names:
        p = os.path.join(OUT, nm + ".wav")
        if not os.path.exists(p):
            print(f"{nm:28s} MISSING"); bad += 1; continue
        with wave.open(p, "rb") as w:
            ch = w.getnchannels(); n = w.getnframes()
        x, _ = read_wav(p)
        if ch == 2:
            with wave.open(p, "rb") as w:
                x = np.frombuffer(w.readframes(n), "<i2").astype(float).reshape(-1, 2) / 32768
        pk = np.max(np.abs(x)); note = ""
        if not np.all(np.isfinite(x)) or pk < 0.05:
            note = "BAD"; bad += 1
        if nm in ("ak_shot", "shotgun_shot"):
            note += f" <200Hz={band_frac(x, 20, 200):.2f}"
        if nm.startswith("granny_scream") or nm.startswith("granny_cackle"):
            note += f" 1-4k={band_frac(x, 1000, 4000):.2f}"
        if nm.startswith("explosion"):
            note += f" <150Hz={band_frac(x, 20, 150):.2f}"
        if nm in LOOPS:
            xx = x if x.ndim == 1 else x[:, 0]
            note += f" seam={abs(xx[0] - xx[-1]):.3f}"
        print(f"{nm:28s} {n / SR:7.2f} {pk:7.3f}  {ch}  {note}")
    return bad

def main():
    reg = registry()
    names = sys.argv[1:] or list(reg.keys())
    for nm in names:
        if nm == "voice":
            continue
        render(nm, reg[nm]); print("ok", nm, flush=True)
    if not sys.argv[1:] or "voice" in sys.argv[1:]:
        ent = process_voice()
    all_names = list(reg.keys()) if not sys.argv[1:] else names
    bad = verify([n for n in all_names if n != "voice"])
    if not sys.argv[1:]:
        for e in ent:
            print(e["file"], e["duration"])
    print("problems:", bad)

if __name__ == "__main__":
    main()
