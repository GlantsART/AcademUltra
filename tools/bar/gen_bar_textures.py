"""Textures for the Co.Mein bar set (stage 5): the pop-art mural, the round pizza art, posters, the photo
collage, the graffiti on the bar front, the hexagon floor tiles and the menu board.
Flat colours and thick outlines, drawn with PIL; fonts from Windows (arial / impact / comic).

    python tools/bar/gen_bar_textures.py

Writes game/assets/textures/bar/*.png (then run Godot --import once).
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, 'game', 'assets', 'textures', 'bar')
FONTS = os.path.join(os.environ.get('WINDIR', 'C:/Windows'), 'Fonts')

INK = (22, 20, 26)
YEL = (247, 205, 40)
PINK = (236, 70, 130)
CYAN = (60, 200, 230)
WHITE = (250, 250, 246)
RED = (226, 44, 52)
BLUE = (52, 120, 210)
TEAL = (38, 160, 156)
ORANGE = (244, 140, 40)


def font(name, size):
    try:
        return ImageFont.truetype(os.path.join(FONTS, name), size)
    except OSError:
        return ImageFont.load_default()


def outlined_text(d, xy, text, f, fill, outline=INK, width=6, anchor='mm'):
    d.text(xy, text, font=f, fill=fill, anchor=anchor, stroke_width=width, stroke_fill=outline)


def halftone(d, box, col, step=22, rmax=8, grow='x'):
    x0, y0, x1, y1 = box
    for j, y in enumerate(range(y0, y1, step)):
        for x in range(x0 + (step // 2 if j % 2 else 0), x1, step):
            t = (x - x0) / max(1, x1 - x0) if grow == 'x' else (y - y0) / max(1, y1 - y0)
            r = rmax * (0.25 + 0.75 * t)
            d.ellipse([x - r, y - r, x + r, y + r], fill=col)


def cloud(d, cx, cy, w, h, fill=WHITE, line=INK, lw=7):
    puffs = []
    n = 7
    for i in range(n):
        a = math.pi * 2 * i / n
        puffs.append((cx + math.cos(a) * w * 0.36, cy + math.sin(a) * h * 0.3, w * 0.24, h * 0.32))
    for x, y, rx, ry in puffs:
        d.ellipse([x - rx - lw, y - ry - lw, x + rx + lw, y + ry + lw], fill=line)
    for x, y, rx, ry in puffs:
        d.ellipse([x - rx, y - ry, x + rx, y + ry], fill=fill)
    d.ellipse([cx - w * 0.38, cy - h * 0.34, cx + w * 0.38, cy + h * 0.34], fill=fill)


def burst(d, cx, cy, r0, r1, n, fill, line=INK, lw=6, rot=0.0):
    pts = []
    for i in range(n * 2):
        a = rot + math.pi * i / n
        r = r1 if i % 2 == 0 else r0
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    d.polygon(pts, fill=fill, outline=line, width=lw)


def mural():
    """Pop-art comic wall: yellow halftone, a cocktail glass, a hand with a glass, POP!, clouds."""
    W, H = 2048, 512
    im = Image.new('RGB', (W, H), YEL)
    d = ImageDraw.Draw(im)
    # panels, comic-strip style, with thick black gutters
    panels = [(0, 0, 520, H), (520, 0, 1010, H), (1010, 0, 1530, H), (1530, 0, W, H)]
    bgs = [YEL, CYAN, PINK, YEL]
    for (x0, y0, x1, y1), bg in zip(panels, bgs):
        d.rectangle([x0, y0, x1, y1], fill=bg)
    halftone(d, (0, 0, 520, H), ORANGE, 26, 10, 'x')
    halftone(d, (520, 0, 1010, H), (30, 150, 200), 24, 7, 'y')
    halftone(d, (1010, 0, 1530, H), (200, 40, 100), 24, 9, 'x')
    halftone(d, (1530, 0, W, H), RED, 28, 9, 'y')
    # 1: the cocktail glass with a pink drink, a lemon and a straw
    cx, top = 260, 120
    d.polygon([(cx - 150, top), (cx + 150, top), (cx, top + 190)], fill=WHITE, outline=INK, width=8)
    d.polygon([(cx - 118, top + 24), (cx + 118, top + 24), (cx, top + 160)], fill=PINK)
    d.line([(cx, top + 190), (cx, top + 330)], fill=INK, width=18)
    d.line([(cx, top + 190), (cx, top + 330)], fill=WHITE, width=8)
    d.ellipse([cx - 90, top + 318, cx + 90, top + 352], fill=WHITE, outline=INK, width=7)
    d.line([(cx + 40, top + 90), (cx + 150, top - 80)], fill=INK, width=16)
    d.line([(cx + 40, top + 90), (cx + 150, top - 80)], fill=RED, width=8)
    d.ellipse([cx - 175, top - 50, cx - 75, top + 50], fill=YEL, outline=INK, width=7)
    d.line([(cx - 125, top - 40), (cx - 125, top + 40)], fill=INK, width=4)
    d.line([(cx - 165, top), (cx - 85, top)], fill=INK, width=4)
    for i in range(5):   # bubbles
        bx, by, br = cx - 40 + i * 22, top + 70 - i * 18, 7 + i % 3 * 3
        d.ellipse([bx - br, by - br, bx + br, by + br], outline=WHITE, width=4)
    # 2: clouds and the speech bubble with POP!
    cloud(d, 760, 140, 300, 170)
    cloud(d, 640, 390, 210, 120)
    cloud(d, 900, 410, 170, 100)
    burst(d, 770, 160, 70, 130, 12, YEL, rot=0.2)
    outlined_text(d, (770, 160), 'POP!', font('impact.ttf', 96), RED, width=7)
    # 3: a hand holding a glass of cider, raised
    hx, hy = 1270, 300
    d.rounded_rectangle([hx - 70, hy - 20, hx + 70, hy + 200], 40, fill=(250, 214, 180), outline=INK, width=8)   # fist
    for k in range(4):
        d.line([(hx - 60, hy + 20 + k * 38), (hx + 40, hy + 20 + k * 38)], fill=INK, width=5)
    d.rounded_rectangle([hx - 105, hy + 25, hx - 50, hy + 105], 22, fill=(250, 214, 180), outline=INK, width=7)   # thumb
    d.rectangle([hx - 60, hy + 190, hx + 60, H], fill=BLUE, outline=INK, width=8)   # sleeve
    d.polygon([(hx - 80, hy - 230), (hx + 80, hy - 230), (hx + 62, hy + 10), (hx - 62, hy + 10)], fill=(255, 236, 150), outline=INK, width=8)
    d.polygon([(hx - 72, hy - 170), (hx + 72, hy - 170), (hx + 62, hy + 2), (hx - 62, hy + 2)], fill=(240, 176, 40))
    d.rectangle([hx - 76, hy - 230, hx + 76, hy - 172], fill=WHITE)   # foam
    for k in range(6):
        d.ellipse([hx - 84 + k * 28, hy - 250, hx - 44 + k * 28, hy - 212], fill=WHITE, outline=INK, width=4)
    for k in range(3):   # shine lines
        d.line([(hx + 120 + k * 22, hy - 200 + k * 50), (hx + 170 + k * 22, hy - 230 + k * 50)], fill=INK, width=7)
    # 4: CO.MEIN in comic letters, a star and a speech bubble
    burst(d, 1790, 250, 150, 235, 14, WHITE, lw=8, rot=0.1)
    outlined_text(d, (1790, 220), 'CO.MEIN', font('impact.ttf', 104), PINK, width=8)
    outlined_text(d, (1790, 320), 'БАР', font('impact.ttf', 70), CYAN, width=6)
    d.ellipse([1580, 40, 1700, 120], fill=WHITE, outline=INK, width=6)
    d.polygon([(1610, 112), (1640, 112), (1600, 150)], fill=WHITE, outline=INK)
    outlined_text(d, (1640, 80), 'WOW', font('comicbd.ttf', 40), INK, width=0)
    for x0, y0, x1, y1 in panels:
        d.rectangle([x0, y0, x1 - 1, y1 - 1], outline=INK, width=12)
    im.save(os.path.join(OUT, 'mural.png'), optimize=True)


def pizza():
    """The round CO.MEIN art: a pizza with a white banner across it."""
    S = 512
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = S / 2
    d.ellipse([8, 8, S - 8, S - 8], fill=(196, 120, 52), outline=INK, width=8)
    d.ellipse([46, 46, S - 46, S - 46], fill=(214, 58, 40))
    rnd = random.Random(5)
    for _ in range(26):   # cheese
        a, r = rnd.random() * math.tau, rnd.random() * 170
        x, y, s = c + math.cos(a) * r, c + math.sin(a) * r, rnd.uniform(18, 36)
        d.ellipse([x - s, y - s * 0.7, x + s, y + s * 0.7], fill=(250, 214, 90))
    for _ in range(12):   # pepperoni
        a, r = rnd.random() * math.tau, rnd.uniform(40, 175)
        x, y = c + math.cos(a) * r, c + math.sin(a) * r
        d.ellipse([x - 26, y - 26, x + 26, y + 26], fill=(160, 30, 36), outline=INK, width=3)
    for _ in range(14):   # basil
        a, r = rnd.random() * math.tau, rnd.uniform(30, 180)
        x, y = c + math.cos(a) * r, c + math.sin(a) * r
        d.ellipse([x - 12, y - 7, x + 12, y + 7], fill=(60, 140, 60))
    for k in range(8):   # slices
        a = math.tau * k / 8
        d.line([(c, c), (c + math.cos(a) * 214, c + math.sin(a) * 214)], fill=(150, 80, 30), width=4)
    d.rounded_rectangle([20, c - 62, S - 20, c + 62], 26, fill=WHITE, outline=INK, width=8)
    outlined_text(d, (c, c + 2), 'CO.MEIN', font('impact.ttf', 104), INK, width=0)
    im.save(os.path.join(OUT, 'pizza.png'), optimize=True)


def posters():
    """4 x 2 atlas of posters (256 x 256 each, the art 256 wide x 256 high)."""
    W, H = 1024, 512
    im = Image.new('RGB', (W, H), WHITE)
    d = ImageDraw.Draw(im)
    big = font('impact.ttf', 64)
    mid = font('impact.ttf', 40)
    small = font('arialbd.ttf', 22)
    items = [
        (PINK, 'КВИЗ', 'по средам', YEL, 'dots'),
        (INK, 'LIVE', 'jazz · пт 21:00', CYAN, 'rings'),
        (YEL, 'СИДР', 'яблочный · 0,5', RED, 'apple'),
        (TEAL, 'STAND UP', 'открытый микрофон', WHITE, 'mic'),
        (ORANGE, 'КИНО', 'вс 19:00', INK, 'stripes'),
        ((130, 60, 170), 'PARTY', 'до утра', YEL, 'stars'),
        (WHITE, 'CO.MEIN', 'Ильича, 21', PINK, 'cup'),
        (BLUE, 'НАСТОЛКИ', 'каждый четверг', YEL, 'dice'),
    ]
    rnd = random.Random(11)
    for i, (bg, title, sub, ink, art) in enumerate(items):
        x0, y0 = (i % 4) * 256, (i // 4) * 256
        d.rectangle([x0, y0, x0 + 255, y0 + 255], fill=bg)
        cx, cy = x0 + 128, y0 + 100
        if art == 'dots':
            halftone(d, (x0, y0, x0 + 256, y0 + 180), YEL, 20, 6, 'y')
        elif art == 'rings':
            for r in range(90, 10, -18):
                d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=ink, width=6)
        elif art == 'apple':
            d.ellipse([cx - 60, cy - 50, cx + 60, cy + 60], fill=RED, outline=INK, width=5)
            d.line([(cx, cy - 50), (cx + 10, cy - 80)], fill=INK, width=7)
            d.ellipse([cx + 8, cy - 86, cx + 46, cy - 64], fill=(70, 160, 60))
        elif art == 'mic':
            d.ellipse([cx - 34, cy - 70, cx + 34, cy - 2], fill=(200, 200, 200), outline=INK, width=5)
            d.rectangle([cx - 10, cy - 2, cx + 10, cy + 70], fill=INK)
        elif art == 'stripes':
            for k in range(-4, 8):
                d.polygon([(x0 + k * 40, y0 + 180), (x0 + k * 40 + 20, y0 + 180), (x0 + k * 40 + 120, y0),
                           (x0 + k * 40 + 100, y0)], fill=(250, 190, 90))
        elif art == 'stars':
            for _ in range(6):
                burst(d, x0 + rnd.uniform(30, 226), y0 + rnd.uniform(20, 160), 10, 26, 5, YEL, lw=2, rot=rnd.random())
        elif art == 'cup':
            d.ellipse([cx - 70, cy - 70, cx + 70, cy + 70], fill=YEL, outline=INK, width=5)
            d.rounded_rectangle([cx - 30, cy - 30, cx + 26, cy + 40], 8, fill=WHITE, outline=INK, width=4)
            d.arc([cx + 10, cy - 14, cx + 46, cy + 22], -90, 90, fill=INK, width=6)
        elif art == 'dice':
            for k, (dx, dy) in enumerate([(-50, -20), (40, 10)]):
                d.rounded_rectangle([cx + dx - 34, cy + dy - 34, cx + dx + 34, cy + dy + 34], 10, fill=WHITE, outline=INK, width=4)
                for px, py in [(-14, -14), (14, 14), (0, 0)][: 2 + k]:
                    d.ellipse([cx + dx + px - 6, cy + dy + py - 6, cx + dx + px + 6, cy + dy + py + 6], fill=INK)
        f = big if len(title) <= 5 else mid
        outlined_text(d, (cx, y0 + 196), title, f, ink, outline=INK if ink != INK else WHITE, width=3)
        d.text((cx, y0 + 236), sub, font=small, fill=INK if bg not in (INK, BLUE, (130, 60, 170)) else WHITE, anchor='mm')
        d.rectangle([x0 + 2, y0 + 2, x0 + 253, y0 + 253], outline=(40, 40, 40), width=3)
    im.save(os.path.join(OUT, 'posters.png'), optimize=True)


def collage():
    """A wall of photos (the guests' pictures): little scenes in white frames, overlapping."""
    S = 512
    im = Image.new('RGB', (S, S), (60, 62, 66))
    rnd = random.Random(3)
    for k in range(46):
        w, h = rnd.randint(70, 120), rnd.randint(60, 100)
        ph = Image.new('RGB', (w, h), WHITE)
        pd = ImageDraw.Draw(ph)
        sky = rnd.choice([(120, 170, 230), (240, 170, 120), (40, 40, 70), (200, 210, 220), (250, 200, 210)])
        ground = rnd.choice([(230, 235, 240), (80, 120, 70), (90, 70, 60), (60, 60, 80)])
        pd.rectangle([5, 5, w - 6, h - 6], fill=sky)
        pd.rectangle([5, h // 2 + rnd.randint(-8, 10), w - 6, h - 6], fill=ground)
        for _ in range(rnd.randint(1, 4)):   # people
            px, py = rnd.randint(12, w - 14), rnd.randint(h // 2 - 6, h - 20)
            col = rnd.choice([PINK, BLUE, YEL, TEAL, RED, (40, 40, 40), WHITE])
            pd.ellipse([px - 5, py - 18, px + 5, py - 8], fill=(240, 200, 170))
            pd.rectangle([px - 7, py - 8, px + 7, py + 12], fill=col)
        ang = rnd.uniform(-9, 9)
        mask = Image.new('L', (w, h), 255).rotate(ang, expand=True)   # the corners stay wall-coloured
        ph = ph.rotate(ang, expand=True)
        x, y = (k % 7) * 74 - 14 + rnd.randint(-10, 10), (k // 7) * 80 - 18 + rnd.randint(-10, 10)
        im.paste(ph, (x, y), mask)
    im = im.filter(ImageFilter.SMOOTH)
    im.save(os.path.join(OUT, 'collage.png'), optimize=True)


def graffiti():
    """The front of the bar counter: tags and throw-ups on dark grey, with drips."""
    W, H = 2048, 256
    im = Image.new('RGB', (W, H), (52, 56, 60))
    d = ImageDraw.Draw(im)
    rnd = random.Random(8)
    cols = [PINK, CYAN, YEL, WHITE, (140, 230, 90), ORANGE, (170, 110, 240)]
    # background scribbles
    for _ in range(60):
        x, y = rnd.randint(0, W), rnd.randint(0, H)
        pts = [(x, y)]
        for _ in range(rnd.randint(3, 7)):
            x += rnd.randint(-60, 60)
            y += rnd.randint(-40, 40)
            pts.append((x, y))
        d.line(pts, fill=rnd.choice(cols), width=rnd.randint(3, 7), joint='curve')
    words = ['CO.MEIN', 'АКАДЕМ', 'CIDER', 'NSK', 'POP', 'ЖИВИ', '54']
    fonts = [font('impact.ttf', 120), font('comicbd.ttf', 110), font('segoeprb.ttf', 100)]
    x = 30
    while x < W - 100:
        wd = rnd.choice(words)
        f = rnd.choice(fonts)
        c = rnd.choice(cols)
        oc = rnd.choice([INK, WHITE if c != WHITE else INK])
        tmp = Image.new('RGBA', (700, 256), (0, 0, 0, 0))
        td = ImageDraw.Draw(tmp)
        td.text((20, 128), wd, font=f, fill=c, anchor='lm', stroke_width=7, stroke_fill=oc)
        bb = tmp.getbbox()
        if bb is None:
            break
        tmp = tmp.crop(bb).rotate(rnd.uniform(-8, 8), expand=True)
        y = rnd.randint(0, max(1, H - tmp.size[1]))
        im.paste(tmp, (x, y), tmp)
        for _ in range(3):   # drips
            dx = x + rnd.randint(10, max(11, tmp.size[0] - 10))
            dy = y + tmp.size[1] - 20
            d.line([(dx, dy), (dx, dy + rnd.randint(20, 70))], fill=c, width=5)
        x += tmp.size[0] - rnd.randint(10, 40)
    im.save(os.path.join(OUT, 'graffiti.png'), optimize=True)


def hex_tiles():
    """White hexagon tiles with dark grout, tileable (2 x 2 hexes of 64 px across corners... repeated)."""
    r = 40.0
    w = math.sqrt(3) * r
    W, H = int(round(w * 4)), int(round(r * 6))
    im = Image.new('RGB', (W, H), (58, 60, 62))
    d = ImageDraw.Draw(im)
    rnd = random.Random(2)
    for row in range(-1, 5):
        for col in range(-1, 6):
            cx = col * w + (w / 2 if row % 2 else 0)
            cy = row * r * 1.5
            pts = [(cx + (r - 3) * math.cos(math.radians(60 * k + 30)), cy + (r - 3) * math.sin(math.radians(60 * k + 30))) for k in range(6)]
            g = rnd.randint(-8, 4)
            d.polygon(pts, fill=(236 + g, 236 + g, 232 + g))
    im.save(os.path.join(OUT, 'hex.png'), optimize=True)


def menu():
    """The chalk menu board above the back bar."""
    W, H = 1024, 384
    im = Image.new('RGB', (W, H), (30, 34, 32))
    d = ImageDraw.Draw(im)
    chalk = (236, 236, 226)
    d.rectangle([6, 6, W - 7, H - 7], outline=(150, 110, 70), width=10)
    d.text((W // 2, 50), 'CO.MEIN  ·  МЕНЮ', font=font('impact.ttf', 56), fill=YEL, anchor='mm')
    left = [('Сидр яблочный', '250'), ('Сидр грушевый', '270'), ('Пиво светлое', '220'), ('Глинтвейн', '300')]
    right = [('Пицца «Академ»', '490'), ('Пицца маргарита', '420'), ('Кофе / какао', '150'), ('Чай с облепихой', '180')]
    f = font('comicbd.ttf', 34)
    for col, items in enumerate([left, right]):
        x0 = 60 + col * 490
        for i, (name, price) in enumerate(items):
            y = 120 + i * 62
            d.text((x0, y), name, font=f, fill=chalk, anchor='lm')
            d.text((x0 + 420, y), price, font=f, fill=(255, 140, 190), anchor='rm')
    im.save(os.path.join(OUT, 'menu.png'), optimize=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    mural()
    pizza()
    posters()
    collage()
    graffiti()
    hex_tiles()
    menu()
    print('BAR_TEXTURES_OK', sorted(os.listdir(OUT)))


if __name__ == '__main__':
    main()
