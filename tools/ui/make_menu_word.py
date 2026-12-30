"""The word ДОСТИЖЕНИЯ for the main menu, in the cut lettering of the poster (menu.png has no such word).

    python tools/ui/make_menu_word.py    -> game/assets/ui/menu_achievements.png, then godot --headless --path game --import

White on black, one menu row: 440x88 poster pixels, the middle line of the row at y = 44. menu.gdshader reads it as a mask.
"""
from pathlib import Path

from PIL import Image, ImageDraw

K = 8                 # supersampling
SCALE = 2             # the texture is twice the poster's resolution: the menu is shown larger than the poster
SIZE = (440, 88)
TOP, H = 28.0, 30.0   # cap height, as in НАСТРОЙКИ
S, T, C = 6.4, 5.4, 4.0   # stem, bar, cut corner
SHEAR = 0.25
START, GAP = 95.0, 3.4

mask = Image.new("L", (SIZE[0] * SCALE * K, SIZE[1] * SCALE * K))
pen = ImageDraw.Draw(mask)


def poly(x, points, ink=255):
    out = []
    for px, py in points:
        out.append(((x + px + (H - py) * SHEAR) * SCALE * K, (TOP + py) * SCALE * K))
    pen.polygon(out, fill=ink)


def box(x, a, b, c, d, ink=255):
    poly(x, [(a, b), (c, b), (c, d), (a, d)], ink)


def octagon(x, a, b, c, d, cut, ink=255):
    poly(x, [(a + cut, b), (c - cut, b), (c, b + cut), (c, d - cut), (c - cut, d), (a + cut, d), (a, d - cut), (a, b + cut)], ink)


def ring(x, w):
    octagon(x, 0, 0, w, H, C)
    octagon(x, S, T, w - S, H - T, 1.6, 0)


def letter_d(x):
    w = 22.0
    poly(x, [(5.5, 0), (w - 1.5, 0), (w - 1.5, H), (1.5, H), (5.5, H - 9)])
    poly(x, [(11.4, T), (w - 1.5 - S, T), (w - 1.5 - S, H - T), (8.4, H - T), (11.4, H - 11)], 0)
    box(x, -1.5, H - T, w + 1, H)
    box(x, -1.5, H - 1, 5, H + 5)
    box(x, w - 5.5, H - 1, w + 1, H + 5)
    return w


def letter_o(x):
    ring(x, 20.5)
    return 20.5


def letter_s(x):
    ring(x, 20)
    box(x, 20 - S - 0.5, 10.8, 21, H - 10.8, 0)
    return 20


def letter_t(x):
    box(x, 0, 0, 20, T)
    box(x, 10 - S / 2, 0, 10 + S / 2, H)
    return 18.5


def letter_i(x):
    w = 21.5
    box(x, 0, 0, S, H)
    box(x, w - S, 0, w, H)
    poly(x, [(S - 0.5, H - 1), (S - 0.5, H - 11), (w - S + 0.5, 1), (w - S + 0.5, 11)])
    return w


def letter_zh(x):
    w = 31.0
    m = w / 2
    box(x, m - S / 2 + 0.3, 0, m + S / 2 - 0.3, H)
    for k in (-1, 1):
        poly(x, [(m + k * 2, 12.5), (m + k * 8.6, 0), (m + k * 15.6, 0), (m + k * 9, 14.6), (m + k * 15.8, H), (m + k * 8.8, H), (m + k * 2, 17)])
    return w


def letter_e(x):
    box(x, 0, 0, S, H)
    box(x, 0, 0, 17.5, T)
    box(x, 0, 11.7, 16, 11.7 + T)
    box(x, 0, H - T, 17.5, H)
    return 17.5


def letter_n(x):
    w = 21.0
    box(x, 0, 0, S, H)
    box(x, w - S, 0, w, H)
    box(x, 0, 11.7, w, 11.7 + T)
    return w


def letter_ya(x):
    w = 21.0
    poly(x, [(C, 0), (w, 0), (w, 19.5), (C, 19.5), (0, 19.5 - C), (0, C)])
    poly(x, [(S + 1.2, T), (w - S, T), (w - S, 13), (S + 1.2, 13), (S, 11.8), (S, T + 1.2)], 0)
    box(x, w - S, 0, w, H)
    poly(x, [(5.6, 18), (12.2, 18), (6.8, H), (-0.8, H)])
    return w


x = START
for draw in (letter_d, letter_o, letter_s, letter_t, letter_i, letter_zh, letter_e, letter_n, letter_i, letter_ya):
    x += draw(x) + GAP
print("the word ends at x =", round(x))
out = Path(__file__).resolve().parents[2] / "game/assets/ui/menu_achievements.png"
mask.resize((SIZE[0] * SCALE, SIZE[1] * SCALE), Image.LANCZOS).save(out)
