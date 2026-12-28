"""Собирает knife_* звуки из CC0-записей Freesound (см. game/assets/audio/SOURCES.md).

Запуск:
    python tools/audio/make_knife_audio.py SRC_DIR OUT_DIR

SRC_DIR  папка с превью <id>.mp3 (id - номер звука на freesound.org). Скрипт ничего не скачивает:
         файлы берутся по ссылкам из SOURCES.md и кладутся в пустую папку вручную.
OUT_DIR  куда писать .wav (обычно game/assets/audio).

Обработка одного звука: для каждого слоя ищется атака в окне [t0, t0+win] (порог 10 % от пика окна),
вырезается `length` секунд от атаки (2 мс до неё), ФВЧ 80-100 Гц, опциональная подрезка гула
(peaking EQ), сдвиг слоя, сумма слоёв, fade-in 1 мс и fade-out 20 мс, нормировка RMS первых 150 мс
к `target`, мягкий лимитер tanh с порогом -1 dBFS, 16 бит моно 44.1 кГц.
"""
import os
import subprocess
import sys
import wave

import numpy as np

SR = 44100


def load(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").astype(np.float64)


def _biquad(x, b0, b1, b2, a1, a2):
    y = np.empty_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, xi in enumerate(x):
        yi = b0 * xi + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        y[i] = yi
        x2, x1 = x1, xi
        y2, y1 = y1, yi
    return y


def hp(x, fc, q=0.707):
    w0 = 2 * np.pi * fc / SR
    al = np.sin(w0) / (2 * q)
    cw = np.cos(w0)
    a0 = 1 + al
    return _biquad(x, (1 + cw) / 2 / a0, -(1 + cw) / a0, (1 + cw) / 2 / a0, -2 * cw / a0, (1 - al) / a0)


def cut(x, f0, gain_db, q=2.0):
    """Peaking EQ (RBJ): подрезка узкой полосы, например гула на 250 Гц."""
    A = 10 ** (gain_db / 40)
    w0 = 2 * np.pi * f0 / SR
    al = np.sin(w0) / (2 * q)
    cw = np.cos(w0)
    a0 = 1 + al / A
    return _biquad(x, (1 + al * A) / a0, -2 * cw / a0, (1 - al * A) / a0, -2 * cw / a0, (1 - al / A) / a0)


def onset(x, frac=0.10):
    """Индекс первого сэмпла, где |x| достигает frac от пика окна."""
    thr = frac * np.abs(x).max()
    idx = np.where(np.abs(x) >= thr)[0]
    return int(idx[0]) if len(idx) else 0


def layer(src_dir, s, length):
    x = load(os.path.join(src_dir, s["src"] + ".mp3"))
    t0 = int(s["t0"] * SR)
    win = x[t0:t0 + int(s["win"] * SR)]
    a = t0 + onset(win) - int(0.002 * SR)
    y = x[max(0, a):max(0, a) + int(length * SR)].copy()
    y = y - y.mean()
    y = hp(y, s.get("hp", 80))
    if "cut" in s:
        y = cut(y, *s["cut"])
    return y * 10 ** (s.get("gain", 0.0) / 20)


def compress(x, thr_db=-20.0, ratio=3.0, att=0.002, rel=0.06):
    """Мягкая компрессия по огибающей пика (2 мс атака, 60 мс отпускание)."""
    ca, cr = np.exp(-1 / (att * SR)), np.exp(-1 / (rel * SR))
    env, e = np.empty_like(x), 0.0
    for i, v in enumerate(np.abs(x)):
        e = ca * e + (1 - ca) * v if v > e else cr * e + (1 - cr) * v
        env[i] = e
    lev = 20 * np.log10(env + 1e-9)
    gr = np.maximum(0, lev - thr_db) * (1 - 1 / ratio)
    return x * 10 ** (-gr / 20)


def limit(x):
    """Мягкий лимитер tanh: пик не выше -1 dBFS."""
    thr = 10 ** (-1.0 / 20)
    return thr * np.tanh(x / thr)


def rms_db(x):
    head = x[:int(0.15 * SR)]
    return 20 * np.log10(np.sqrt((head ** 2).mean()) + 1e-12)


def build(name, spec, src_dir):
    n = int(spec["length"] * SR)
    out = np.zeros(n)
    for s in spec["layers"]:
        y = layer(src_dir, s, spec["length"])
        d = int(s.get("delay", 0.0) * SR)
        m = min(len(y), n - d)
        out[d:d + m] += y[:m]
    # fade-in 1 мс (атака уже на 2 мс позже начала), fade-out 20 мс
    fi, fo = int(0.001 * SR), int(0.02 * SR)
    out[:fi] *= np.sin(np.linspace(0, np.pi / 2, fi)) ** 2
    out[-fo:] *= np.cos(np.linspace(0, np.pi / 2, fo)) ** 2
    out = compress(out)
    # подгоняем RMS первых 150 мс к target уже после лимитера; пик при этом не выше -1 dBFS
    g = 1.0
    for _ in range(12):
        y = limit(out * g)
        err = spec["target"] - rms_db(y)
        if abs(err) < 0.05:
            break
        g *= 10 ** (err / 20)
    return limit(out * g)


def write_wav(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).round().astype("<i2").tobytes())


def stats(x):
    head = x[:int(0.15 * SR)]
    pk = 20 * np.log10(np.abs(x).max() + 1e-12)
    r = 20 * np.log10(np.sqrt((head ** 2).mean()) + 1e-12)
    return pk, r


# Окна (t0, win) заданы по анализу превью: атака лежит внутри окна.
SPECS = {
    "knife_swing_1": dict(length=0.32, target=-10.0, layers=[dict(src="389690", t0=0.40, win=0.25, hp=100)]),
    "knife_swing_2": dict(length=0.32, target=-10.5, layers=[dict(src="475136", t0=0.14, win=0.20, hp=100)]),
    "knife_swing_3": dict(length=0.34, target=-9.5, layers=[dict(src="471097", t0=1.70, win=0.30, hp=100)]),
    "knife_hit_1": dict(length=0.42, target=-7.0, layers=[dict(src="870739", t0=3.10, win=0.20, hp=80)]),
    "knife_hit_2": dict(length=0.42, target=-7.0, layers=[dict(src="752346", t0=2.00, win=0.20, hp=80)]),
    "knife_hit_3": dict(length=0.42, target=-7.0, layers=[dict(src="403532", t0=1.70, win=0.20, hp=80)]),
    "knife_stab": dict(length=0.48, target=-7.0, layers=[
        dict(src="179222", t0=0.10, win=0.20, hp=70),
        dict(src="385966", t0=0.20, win=0.20, hp=60, gain=-6.0)]),
    "knife_wall_1": dict(length=0.42, target=-8.5, layers=[dict(src="504618", t0=0.25, win=0.20, hp=90)]),
    "knife_wall_2": dict(length=0.42, target=-8.5, layers=[
        dict(src="244258", t0=0.50, win=0.20, hp=90, gain=-3.0),
        dict(src="613466", t0=3.95, win=0.20, hp=90, delay=0.16)]),
    "knife_draw": dict(length=0.50, target=-10.0, layers=[dict(src="666581", t0=0.55, win=0.15, hp=90)]),
    "knife_flip": dict(length=0.25, target=-12.0, layers=[dict(src="455437", t0=0.06, win=0.10, hp=120)]),
}


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(2)
    src_dir, out_dir = sys.argv[1], sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    print(f"{'name':14s} {'len_s':>6s} {'peak_dBFS':>10s} {'rms150_dBFS':>12s}")
    for name, spec in SPECS.items():
        x = build(name, spec, src_dir)
        write_wav(os.path.join(out_dir, name + ".wav"), x)
        pk, r = stats(x)
        print(f"{name:14s} {len(x) / SR:6.3f} {pk:10.2f} {r:12.2f}")


if __name__ == "__main__":
    main()
