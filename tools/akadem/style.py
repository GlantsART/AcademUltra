"""Building looks for the Akademgorodok map: archetype, colours, facade parameters, roofs, facade details.

Everything here works in squeezed map metres (X east, Z south). A building's outer ring is CCW in (x, z)
numbers, so the outward normal of edge a->b is (dz, -dx).

Facade styles are drawn by game/scripts/akadem/facade.gdshader; the numbers must match its constants.
Reference photos used for the landmarks are listed in tools/akadem/REFERENCES.md.
"""
import hashlib
import math
import random

import geom

# ---------------------------------------------------------------- shader codes (facade.gdshader)
S_PLAIN, S_PANEL, S_BLANK_PANEL, S_RIBBON, S_CURTAIN, S_GARAGE, S_TILES, S_STRIPS, S_PYLON, \
    S_STAINED, S_BLANK, S_SHOP, S_MODERN, S_BRICK = range(14)
S_MASONRY = 14  # plain brick masonry with mortar seams (drawn by the shader, see facade.gdshader)
S_TILED = 15    # plain windows on a 0.3 m tile grid (drawn by the shader)
ROW_STYLES = (S_PLAIN, S_PANEL, S_BLANK_PANEL, S_RIBBON, S_STRIPS, S_STAINED, S_MASONRY, S_TILED)  # floor rows
GF_NORMAL, GF_SHOP, GF_DARK, GF_BLANK = range(4)

# archetype -> floor height, bay width, window width, window height, plinth height
ARCH = {
    'khrush': (2.8, 3.2, 1.45, 1.45, 0.9),
    'stalin': (3.2, 3.3, 1.5, 1.85, 1.0),
    'panel9': (2.8, 3.0, 1.45, 1.45, 1.0),
    'modern': (3.0, 3.2, 1.6, 1.7, 1.0),
    'dorm': (2.9, 2.6, 1.3, 1.45, 0.9),
    'institute': (3.5, 3.3, 2.1, 2.0, 0.8),
    'school': (3.5, 3.6, 2.4, 2.0, 0.8),
    'shop': (3.6, 3.0, 2.4, 2.3, 0.3),
    'kiosk': (2.8, 2.2, 1.6, 1.4, 0.3),
    'utility': (3.0, 7.0, 1.1, 0.9, 0.4),
    'garage': (2.6, 3.2, 2.5, 2.1, 0.0),
    'cottage': (3.0, 3.4, 1.3, 1.5, 0.6),
}

# fallback colours per archetype (OSM building:colour wins when present)
PALETTE = {
    'khrush': ['#F1E2B6', '#EEE9DF', '#EFCDB2', '#D6E0E6', '#F3DDA0', '#E8E4DA'],
    'stalin': ['#E9B48F', '#EAD8B4', '#F1C79C', '#E3AD8F', '#EDE0C8'],
    'panel9': ['#E6E6E1', '#DCDCD7', '#EAE5DA'],
    'modern': ['#E3A672', '#D98F5F', '#EBC59A', '#C9876B'],
    'dorm': ['#E3E2DD'],
    'institute': ['#E6E0D0', '#DCD8CF', '#EDE8DC', '#D8D3C4', '#E9E1CB'],
    'school': ['#F0D9A0', '#EBC6A6', '#E8E0C8'],
    'shop': ['#E6E4DF', '#DED9CF', '#E9E1D3'],
    'kiosk': ['#4C7FB0', '#E2E0DA', '#5A9A6E', '#C9573F'],
    'utility': ['#A9604A', '#B9B4AA', '#9C9890', '#B86F52'],
    'garage': ['#8F9498', '#9A8F84', '#8C9590', '#A0A3A6'],
    'cottage': ['#C99B6A', '#E3D3B5', '#B9805C'],
}
# Coloured end walls of Akademgorodok five-storeys (red and blue on Цветной проезд, see photos)
TORETS = ['#BC5D3E', '#7795B9', '#BC5D3E', '#E9E7E1', '#C9A24A']
GLASS_DARK = '#30465A'


def h2rgb(h):
    h = h.strip().lstrip('#')
    if len(h) == 3:
        h = ''.join(c * 2 for c in h)
    try:
        return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
    except ValueError:
        return None


def rgb2h(c):
    return '#%02X%02X%02X' % tuple(max(0, min(255, int(round(v)))) for v in c)


def shade(h, k):
    c = h2rgb(h)
    return rgb2h([v * k for v in c])


def mix(h1, h2, t):
    a, b = h2rgb(h1), h2rgb(h2)
    return rgb2h([x + (y - x) * t for x, y in zip(a, b)])


NAMED = {'white': '#EEEEEA', 'yellow': '#F2DE9A', 'beige': '#E6D7B8', 'grey': '#C8C8C4', 'gray': '#C8C8C4',
         'brown': '#9B6A4E', 'red': '#BC5D3E', 'orange': '#E8A06A', 'pink': '#EBC2B5', 'blue': '#9DB6D2',
         'green': '#9DC09A', 'cream': '#F1E6C8'}


def osm_colour(t):
    v = (t.get('building:colour') or t.get('colour') or '').strip().lower()
    if not v:
        return None
    if v.startswith('#'):
        return rgb2h(h2rgb(v)) if h2rgb(v) else None
    return NAMED.get(v)


def stable_rng(key):
    return random.Random(int(hashlib.md5(key.encode()).hexdigest()[:8], 16))


# ---------------------------------------------------------------- archetype

def archetype(t, levels, area, top):
    kind = t.get('building') or t.get('building:part') or 'yes'
    name = (t.get('name') or '').lower()
    if kind in ('garage', 'garages', 'carport'):
        return 'garage'
    if kind == 'kiosk' or (t.get('shop') == 'kiosk' and area < 80):
        return 'kiosk'
    if kind in ('service', 'industrial', 'warehouse', 'shed', 'transformer_tower', 'hut', 'boiler_house', 'bunker',
                'greenhouse', 'construction', 'storage_tank', 'roof', 'toilets'):
        return 'utility'
    if kind in ('house', 'detached', 'semidetached_house', 'terrace', 'bungalow'):
        return 'cottage'
    if kind in ('school', 'kindergarten'):
        return 'school'
    if kind == 'dormitory':
        return 'dorm' if levels <= 6 else 'panel9'
    if kind in ('retail', 'supermarket', 'commercial') and levels <= 2:
        return 'shop' if area > 60 else 'kiosk'
    if kind in ('apartments', 'residential'):
        if levels >= 9:
            start = t.get('start_date', '')
            mat = t.get('building:material', '')
            if mat == 'brick' or (start[:4].isdigit() and int(start[:4]) >= 1995) or \
                    (osm_colour(t) or '#FFFFFF')[1:3] in ('D9', 'E3', 'C9', 'BC', 'E8'):
                return 'modern'
            return 'panel9'
        if t.get('roof:shape') in ('hipped', 'gabled', 'pyramidal', 'half-hipped') and levels <= 4:
            return 'stalin'
        return 'khrush'
    if kind in ('university', 'office', 'public', 'civic', 'college', 'hospital', 'government', 'hotel') or \
            t.get('office') or 'институт' in name:
        return 'institute'
    # building=yes: guess from size
    if levels <= 1 and area < 120:
        return 'utility' if not (t.get('shop') or t.get('amenity')) else 'kiosk'
    if levels <= 2 and (t.get('shop') or t.get('amenity')):
        return 'shop'
    if levels >= 3 and area > 250:
        return 'institute'
    return 'utility' if top < 4.5 else 'institute'


# ---------------------------------------------------------------- buildings newer than their OSM tags

def _pirogova(*numbers):
    return lambda t: t.get('addr:street') == 'улица Пирогова' and t.get('addr:housenumber') in numbers


# The first stage of the new NSU campus opened in 2024 (see REFERENCES.md). OSM has the outlines but tags
# them as plain "school"/"commercial" boxes. levels = storeys above ground.
def _tagged(key, value):
    return lambda t: t.get(key) == value


# The committed look (HEAD). The random layout (trees, props, balconies, bushes) reads only this, so build_akadem
# runs it with LATE_PASS False; the new look (OVERRIDES) is built afterwards by the late pass.
OVERRIDES_BASE = [
    (_pirogova('4'), {'look': 'sunc', 'levels': 4, 'floor': 3.6, 'base': True}),
    (_pirogova('4/3'), {'look': 'sunc', 'levels': 3, 'floor': 3.6, 'base': True}),
    (_pirogova('4/1'), {'look': 'campus_brick', 'levels': 7, 'floor': 3.0, 'base': True}),
    (_pirogova('4/2'), {'look': 'campus_brick', 'levels': 6, 'floor': 3.0, 'base': True}),
]
LATE_PASS = False   # True while build_akadem builds the late geometry, after the random layout


def set_late_pass(on):
    global LATE_PASS
    LATE_PASS = on


OVERRIDES = [
    # SESC NSU academic building (No. 4): white panels with vertical ribs, windows from bit masks of 0.82 m
    # modules, dark stone base 3.05 m. The north block is 18.6 m, the wing 15.2 m: build_akadem.py cuts it.
    # shifts: the window pattern's start per facade, in modules (east, west, north, south), see build_akadem.
    # fh 3.4: the shader draws no window above the last whole floor (facade.gdshader, beyond), so the band under
    # the roof stays blank instead of a cut row of slits
    (_pirogova('4'), {'look': 'sunc', 'levels': 4, 'floor': 3.6, 'f': (3.4, 0.82, 1.55, 2.2, 3.05),
                      'plinth': '#41464B', 'shifts': (0, 17, 31, 7)}),
    # SESC NSU leisure centre (No. 4/3): the same facade, dark base 3.0 m and two white rows of windows, then the
    # blank band under the roof (photos 29.12.2026: "two white rows and a tall blank band above")
    (_pirogova('4/3'), {'look': 'sunc', 'levels': 3, 'floor': 3.6, 'f': (3.4, 0.82, 0.65, 2.0, 3.0),
                        'plinth': '#41464B', 'shifts': (51, 23, 11, 37)}),
    # NSU dorms No. 3 and No. 2: four-tone brick with dark seams, black frames, six rows of windows
    (_pirogova('4/1'), {'look': 'campus_brick41', 'levels': 6, 'floor': 3.4}),
    (_pirogova('4/2'), {'look': 'campus_brick', 'levels': 6, 'floor': 3.4}),
    # Dormitory on the site next to 4/3 (OSM w1490936878 has no tags; build_akadem adds nsu:block)
    (_tagged('nsu:block', 'dorm_brick'), {'look': 'campus_brick_sunc', 'levels': 6, 'floor': 3.4}),
]


def override(tags):
    for test, ov in (OVERRIDES if LATE_PASS else OVERRIDES_BASE):
        if test(tags):
            return ov
    return None


def override_look(ov, part, look):
    if ov.get('base'):   # the committed look, for the random layout
        if ov['look'] == 'sunc':
            look.update(arch='school', main='#E6E7E4', acc='#34393E', plinth='#4A4D50', style=S_MODERN,
                        end=S_MODERN, gf=GF_NORMAL, roof='flat', f=(3.6, 1.25, 1.25, 2.1, 0.6))
        else:
            look.update(arch='dorm', main='#6C3327', acc='#2A2A2C', plinth='#3E3634', style=S_BRICK,
                        end=S_BRICK, gf=GF_NORMAL, roof='flat', f=(3.0, 2.8, 1.45, 1.65, 0.45))
        return
    if ov['look'] == 'sunc':
        look.update(arch='school', main='#E4E6E4', acc='#B9BFC2', plinth=ov['plinth'], style=S_MODERN, end=S_MODERN,
                    gf=GF_NORMAL, roof='flat', f=ov['f'], shifts=ov['shifts'])
    elif ov['look'] in ('campus_brick', 'campus_brick41', 'campus_brick_sunc'):
        # bands -4: the dormitory variant of the brick style (facade.gdshader, dorm == 4); bands is free here
        # bands -5 (dorm == 5): No. 4/1 alone, own window order; bands -6 (dorm == 6): the new dormitory,
        # windows in pairs and no French rails (review circle 1, 29.12.2026). 4/2 keeps -4.
        bands = {'campus_brick': -4, 'campus_brick41': -5, 'campus_brick_sunc': -6}[ov['look']]
        look.update(arch='dorm', main='#8A564A', acc='#24282A', plinth='#5C3B36', style=S_BRICK, end=S_BRICK,
                    gf=GF_NORMAL, roof='flat', f=(3.05, 2.8, 0.78, 1.65, 0.45), bands=bands)


# ---------------------------------------------------------------- landmark overrides

def key_look(key, part, look):
    """Adjust the look of landmark parts in place. `part` has base/top/area/n/round/levels."""
    if key == 'ngu_new':
        # new NSU building: beige stone tower with dark glass, golden dome, white wings, glass boxes
        if part['round']:
            look.update(main=GLASS_DARK, acc='#D8C59A', style=S_CURTAIN, end=S_CURTAIN, roof='dome',
                        dome='#C9B25A' if part['top'] > 35 else '#B8C4C8')
        elif part['top'] >= 30:
            look.update(main='#DCCFB5', acc=GLASS_DARK, style=S_PYLON, end=S_PYLON, roof='flat')
        elif part['top'] <= 5 or (part['base'] >= 18 and part['area'] < 140):
            look.update(main=GLASS_DARK, acc='#C9CED2', style=S_CURTAIN, end=S_CURTAIN, roof='flat')
        else:
            look.update(main='#ECE9E3', acc='#C9C3BA', style=S_PLAIN, end=S_PLAIN, roof='flat',
                        f=(3.3, 2.3, 1.15, 1.45, 0.9))
            if part['base'] >= 2.5:
                look['f'] = (3.3, 2.3, 1.15, 1.45, 0.0)
        look['plinth'] = '#8E8A84'
    elif key == 'ngu_main':
        # old main building: cream brick, big windows, stained glass stairwells at the wing ends
        look.update(main='#E8DCBC', acc='#F4F1E8', style=S_PLAIN, end=S_STAINED, roof='flat',
                    f=(3.6, 3.1, 1.9, 2.15, 1.0), plinth='#9C9284')
    elif key in ('dorm4', 'dorm5'):
        if part['top'] < 5 and key == 'dorm4':
            # The street end uses the accent colour; the other walls are brick.
            look.update(main='#A4583F', acc='#D8D4CA', plinth='#845642', style=S_MASONRY, end=S_MASONRY,
                        gf=GF_NORMAL, roof='flat', f=(2.6, 2.6, 1.3, 1.25, 0.45))
        elif part['top'] < 5:   # No. 5 annex: green-teal profiled sheet (photo 29.12.2026), was blue
            look.update(main='#0E807C', acc='#0B6A66', style=S_BLANK, end=S_BLANK, gf=GF_BLANK, roof='flat')
        else:
            look.update(main='#E4E3DE', acc='#C8705A', style=S_PANEL, end=S_BLANK_PANEL, roof='flat',
                        f=(2.9, 2.7, 1.35, 1.45, 0.9), plinth='#7C746C')
    elif key == 'dom_uchenyh':
        # House of Scientists: blank tiled concert-hall cube + long wing with vertical window strips
        if part['top'] > 10:
            look.update(main='#D9D3C7', acc='#BDB6A9', style=S_TILES, end=S_TILES, gf=GF_DARK, roof='flat')
        else:
            look.update(main='#E2DED4', acc='#BDB6A9', style=S_STRIPS, end=S_STRIPS, gf=GF_DARK, roof='flat',
                        f=(3.3, 2.5, 1.0, 2.0, 0.6))
        look['plinth'] = '#5E5A55'
    elif key == 'yarche':
        look.update(main='#ECEBE6', acc='#F5C400', style=S_SHOP, end=S_BLANK, gf=GF_SHOP, roof='flat',
                    plinth='#8F8B84')


# ---------------------------------------------------------------- per-building look

def building_look(tags, ptags, key, part):
    """Returns dict: arch, main, acc, plinth, style (long walls), end (short walls), gf, roof, f."""
    levels = part['levels']
    arch = archetype(ptags if not tags.get('building:part') else {**ptags, **tags}, levels, part['area'], part['top'])
    rng = stable_rng(part['osm'] + str(round(part['area'])))
    col = osm_colour(tags) or osm_colour(ptags) or rng.choice(PALETTE[arch])
    f = ARCH[arch]
    look = {'arch': arch, 'main': col, 'acc': shade(col, 0.88), 'plinth': shade(col, 0.6), 'style': S_PLAIN,
            'end': S_PLAIN, 'gf': GF_NORMAL, 'roof': 'flat', 'f': f, 'dome': ''}
    if arch == 'khrush':
        tor = rng.choice(TORETS) if rng.random() < 0.65 else shade(col, 0.95)
        look.update(style=S_PANEL, end=S_BLANK_PANEL, acc=tor, plinth='#8A4436' if rng.random() < 0.6 else '#8C857C')
    elif arch == 'panel9':
        look.update(style=S_PANEL, end=S_BLANK_PANEL, acc=rng.choice(['#C9705A', '#7795B9', '#D9B46A', '#E0DED8']),
                    plinth='#7E7A74')
    elif arch == 'modern':
        look.update(style=S_PLAIN, end=S_PLAIN, acc=shade(col, 0.8), plinth='#7A6A60')
    elif arch == 'dorm':
        look.update(style=S_PANEL, end=S_BLANK_PANEL, acc=rng.choice(['#C8705A', '#8FA8C4']), plinth='#7C746C')
    elif arch == 'stalin':
        look.update(style=S_PLAIN, end=S_PLAIN, acc='#F4EEE2', plinth='#8E6E5E')
    elif arch == 'institute':
        look.update(style=S_RIBBON if rng.random() < 0.45 else S_PLAIN, end=S_PLAIN, acc='#F2EFE8',
                    plinth='#8A867E')
    elif arch == 'school':
        look.update(style=S_PLAIN, end=S_PLAIN, acc='#F4F0E6', plinth='#8E7A6A')
    elif arch == 'shop' and levels >= 2 and not key:
        # several storeys: plain walls over a shop ground floor, not one showcase over the height
        look.update(style=S_PLAIN, end=S_PLAIN, gf=GF_SHOP, acc=shade(col, 0.85), plinth='#7E7A74')
    elif arch == 'shop':
        look.update(style=S_SHOP, end=S_BLANK, gf=GF_SHOP, acc=shade(col, 0.85), plinth='#7E7A74')
    elif arch == 'kiosk':
        look.update(style=S_SHOP, end=S_SHOP, gf=GF_SHOP, acc='#F2F0EA', plinth='#6E6A64')
    elif arch == 'utility':
        look.update(style=S_PLAIN, end=S_BLANK, acc=shade(col, 0.85), plinth=shade(col, 0.7))
    elif arch == 'garage':
        look.update(style=S_GARAGE, end=S_BLANK, acc=rng.choice(['#5E6E7C', '#7A5A44', '#4E6A58', '#6C6F73']),
                    plinth=shade(col, 0.7))
    elif arch == 'cottage':
        look.update(style=S_PLAIN, end=S_PLAIN, acc='#F2EEE6', plinth='#7E6A5C')
    shape = (ptags.get('roof:shape') or tags.get('roof:shape') or '').lower()
    if shape in ('hipped', 'gabled', 'pyramidal', 'half-hipped', 'gambrel', 'mansard'):
        look['roof'] = 'hip'
    elif not shape and arch in ('stalin', 'cottage', 'school') and part['levels'] <= 4:
        look['roof'] = 'hip'
    if key:
        key_look(key, part, look)
    ov = override(ptags)
    if ov:
        override_look(ov, part, look)
    return look


# ---------------------------------------------------------------- per-address spec

HOTEL_BANDS = 3
ILYICHA_TOWER_BANDS = 4


def shader_band(look, base):
    """(y0, para) as facade.gdshader: floors start at y0, the roof band takes para under the top."""
    if look.get('bands') == HOTEL_BANDS:
        return 4.65, 1.95
    if look.get('bands') == ILYICHA_TOWER_BANDS:
        return look['f'][4], 2.95
    return (look['f'][4] if base < 0.2 else base), (0.3 if look['roof'] == 'hip' else 0.55)


def floors_fit(look, part, n, lo=2.4, hi=4.8):
    """Is the raw floor height for n storeys, from the real top, within lo..hi metres?"""
    y0, para = shader_band(look, part['base'])
    return lo <= (part['top'] - y0 - para) / n <= hi


# keys a front profile may set (front_*.py); anything else is an error, not a silent no-op
FRONT_KEYS = {'main', 'acc', 'plinth', 'roof', 'arch', 'f', 'style', 'end', 'gf', 'levels', 'balcony_step',
              'bands', 'gabled', 'pitch', 'gable', 'edge_codes', 'ent_edges', 'ent_kind', 'stair_edges', 'bal', 'bal_alt',
              'pipes', 'gf_edges'}

# Dormitories: bands < 0 picks the variant (1 No. 5, 2 No. 4, 3 No. 6). Their windows come in pairs, a wide one
# (DORM_WIDE x the narrow width) on bays 0 and 1 of every four, except bay 1 for No. 5 and No. 6. facade.gdshader
# does the same by bay index, so keep both in step.
DORM_WIDE = 1.7


def dorm_wide(bands, i):
    """True if bay i (counted from the edge start) has a wide window in a dormitory with this bands value."""
    if bands >= 0 or i % 4 >= 2:
        return False
    return not (i == 1 and bands != -2)


def apply_front(look, spec, part):
    """Apply a per-address spec after building_look, before wall_styles and facade_details.

    spec: any subset of main, acc, plinth (colours), style, end, gf (shader codes), roof, arch,
    f (bay, ww, wh, plinth as in ARCH; its floor height is replaced when levels is set), levels
    (above-ground floors), balcony_step (bay step, 0 = no balconies). Other keys keep building_look's
    values. No spec: unchanged. With levels the floor height comes from the real top, base and parapet,
    as facade.gdshader counts them; part['top'] is never changed here.
    """
    if not spec:
        return look
    bad = set(spec) - FRONT_KEYS
    if bad:
        raise ValueError('unknown front keys %s' % sorted(bad))
    for k in ('main', 'acc', 'plinth', 'roof', 'arch'):
        if k in spec:
            look[k] = spec[k]
    if 'arch' in spec and 'f' not in spec:
        look['f'] = ARCH[spec['arch']]
    if 'f' in spec:
        look['f'] = tuple(spec['f'])
    for k, hi in (('style', S_TILED), ('end', S_TILED), ('gf', GF_BLANK)):
        if k in spec:
            look[k] = int(spec[k])
            if not 0 <= look[k] <= hi:
                raise ValueError('%s code %s out of range' % (k, look[k]))
    if 'balcony_step' in spec:
        look['balcony_step'] = int(spec['balcony_step'])
        if look['balcony_step'] < 0:
            raise ValueError('balcony_step must be >= 0')
    if 'bands' in spec:  # 0 none, 1 pale bands, 2 first floor in acc, 3 hotel, 4 tower; -1..-3 dormitory variants;
        # -7 the SUNC canteen's inset storey (dark glass, facade.gdshader dorm == 7)
        look['bands'] = int(spec['bands'])
        if not -7 <= look['bands'] <= 4:
            raise ValueError('bands must be -7..4')
    if 'ent_kind' in spec:  # kit kind of the entrances that ent_edges gives (default 0)
        look['ent_kind'] = int(spec['ent_kind'])
    if 'levels' in spec:
        n = int(spec['levels'])
        _, bay, ww, wh, plinth_h = look['f']
        y0, para = shader_band(look, part['base'])
        fh = max(2.0, round((part['top'] - y0 - para) / n, 2))  # the shader never draws floors under 2 m
        nf = max(1, math.floor((part['top'] - para - y0) / fh + 0.2))  # facade.gdshader: nf
        if nf != n:
            raise ValueError('levels %d do not fit top %s (shader shows %d)' % (n, part['top'], nf))
        wh = min(wh, fh - 0.6)  # windows keep their sill and head inside the floor
        if wh < 0.8:
            raise ValueError('no room for windows: floor %.2f m' % fh)
        look['f'] = (fh, bay, ww, round(wh, 2), plinth_h)
        look['nf'] = nf  # facade_details takes the balcony floors from this
    # roof and wall options, read by build_akadem and wall_styles / facade_details
    if 'gabled' in spec:
        look['gabled'] = bool(spec['gabled'])
    if 'pitch' in spec:
        look['pitch'] = float(spec['pitch'])
    if 'gable' in spec:
        look['gable'] = spec['gable']                       # colour of the gable ends (_gables)
    if 'edge_codes' in spec:                                # {edge: (style, acc, ends4)}, outer ring
        look['edge_codes'] = {int(i): (int(v[0]), int(v[1]), int(v[2])) for i, v in spec['edge_codes'].items()}
    if 'ent_edges' in spec:                                 # {edge: (t, ...)}: entrances at fractions of the edge
        look['ent_edges'] = {int(i): tuple(float(t) for t in ts) for i, ts in spec['ent_edges'].items()}
    if 'stair_edges' in spec:                               # {edge: t}: a side stair (entrance kind 6) at t of the edge
        look['stair_edges'] = {int(i): float(t) for i, t in spec['stair_edges'].items()}
    if 'bal_alt' in spec:                                   # variant for every third balcony (see the end of balcony code)
        look['bal_alt'] = int(spec['bal_alt'])
    if 'bal' in spec:                                       # {edge: [(u, (floor 2, floor 3, ...)), ...]}
        look['bal'] = {int(i): [(float(u), tuple(int(v) for v in vs)) for u, vs in cols]
                       for i, cols in spec['bal'].items()}
    if 'gf_edges' in spec:                                  # {edge: gf}: ground mode of single walls (SUNC door, 4/1 curtain)
        look['gf_edges'] = {int(i): int(g) for i, g in spec['gf_edges'].items()}
        if any(not 0 <= g <= 15 for g in look['gf_edges'].values()):
            raise ValueError('gf_edges out of range')
    return look


# ---------------------------------------------------------------- walls

def edge_list(ring):
    return [(ring[i], ring[(i + 1) % len(ring)]) for i in range(len(ring))]


def wall_styles(outer, holes, look):
    """Per-edge codes for every ring: style + 16 * ground-floor mode + 256 * colour (0 main, 1 accent)."""
    arch = look['arch']
    lens = [math.dist(a, b) for a, b in edge_list(outer)]
    longest = max(lens) if lens else 0
    out = []
    for ring in [outer] + holes:
        codes = []
        for a, b in edge_list(ring):
            L = math.dist(a, b)
            is_end = arch in ('khrush', 'panel9', 'dorm', 'stalin', 'modern') and 5.5 <= L <= 15.5 and longest > 24
            if look['style'] in (S_PYLON, S_TILES, S_STRIPS, S_CURTAIN, S_SHOP) or arch in ('kiosk',):
                is_end = L < 9 and look['end'] != look['style']
            if look['end'] == S_STAINED:
                is_end = 9 <= L <= 21
            style = look['end'] if is_end else look['style']
            col = 1 if is_end and style in (S_BLANK_PANEL,) else 0
            codes.append(style + 16 * look['gf'] + 256 * col)
        out.append(codes)
    # profile overrides for the outer ring: 512 = four panels, windows at 0.39 L (blank-panel ends only)
    for i, (st, acc, ends4) in (look.get('edge_codes') or {}).items():
        if ends4 and st != S_BLANK_PANEL:
            raise ValueError('ends4 needs S_BLANK_PANEL, edge %d' % i)
        out[0][i] = st + 16 * look['gf'] + 256 * acc + 512 * ends4
    # per-wall codes (build_akadem sets them for the SUNC walls): a ground mode, and the window pattern's start
    # offset in centimetres above 1024 (akadem_world.gd reads it back as c3.a for S_MODERN)
    for i, g in (look.get('gf_edges') or {}).items():
        out[0][i] += 16 * (g - look['gf'])
    for i, d in (look.get('wall_d') or {}).items():
        out[0][i] += 1024 * int(round(d * 100))
    return out


def facade_rows(b):
    """Window datums as drawn by facade.gdshader, using the exported (rounded) data."""
    fh, bay, ww, wh, plinth = b['f']
    y0, para = shader_band(b, b['base'])
    ytop = b['top'] - para
    fh = max(fh, 2.0)
    nf = max(1, math.floor((ytop - y0) / fh + 0.2))
    return y0, ytop, fh, nf, (fh - wh) * 0.55, max(bay, 0.8), ww, wh


def wall_glazing(b, L, code):
    """Window/door glass rectangles (u0, u1, y0, y1, floor, showcase)."""
    s, gf = code % 16, code // 16 % 16
    y0, ytop, fh, nf, sill, bay, ww, wh = facade_rows(b)
    street = b['base'] < 0.2
    hotel = s == S_MASONRY and b.get('bands') == HOTEL_BANDS
    hotel_end = hotel and L < 14.0
    tower = b.get('bands') == ILYICHA_TOWER_BANDS
    g0 = int(street and gf != GF_NORMAL and not hotel)
    if hotel and not hotel_end:
        bay = L / 9
    nb = 9 if hotel and not hotel_end else math.floor(L / bay)
    margin = (L - nb * bay) * 0.5
    spans = []
    for i in range(nb):
        c = margin + (i + 0.5) * bay
        half = ww * (DORM_WIDE if dorm_wide(b.get('bands', 0), i) and s == S_PANEL else 1.0) / 2
        spans.append((c - half, c + half))
    if s == S_SHOP:
        yield 0.5, L - 0.5, 0.45, min(b['top'] - 1.3, 3.1), 0, True
    elif street and gf == GF_SHOP:
        yield 0.6, L - 0.6, 0.4, y0 + fh - 0.35, 0, True
    elif street and gf == GF_DARK:
        yield 0.0, L, 0.0, y0 + fh * 0.95, 0, False
    if s in (S_CURTAIN, S_PYLON, S_STRIPS, S_STAINED):
        start = y0 + fh if street and gf == GF_BLANK else None
        if s == S_CURTAIN:
            yield 0.0, L, start or 0.25, b['top'] - 0.15, None, False
        elif s == S_PYLON:
            yield L * 0.29, L * 0.71, start or 0.25, b['top'] - 0.15, None, False
        elif s == S_STRIPS:
            for left, right in spans:
                yield left, right, start or y0 + 0.5, ytop - 0.9, None, False
        else:
            half = min(L * 0.3, 3.6)
            yield L / 2 - half, L / 2 + half, start or y0 + 0.6, ytop - 0.8, None, False
    if s == S_GARAGE:
        for left, right in spans:
            yield left, right, 0.05, wh, 0, False
    if s not in (*ROW_STYLES, S_BLANK_PANEL, S_MODERN, S_BRICK) or s == S_STRIPS:
        return
    if tower and s != S_MASONRY:
        if s in (S_PANEL, S_TILED):  # glass wraps around the short bevel
            loggias, spans = [(0.0, L)], []
        else:
            loggias = [(0.0, 2.9), (L - 2.9, L)]
            spans = [(L * t - ww / 2, L * t + ww / 2) for t in (0.355, 0.645)]
        for i in range(g0, nf):
            for left, right in loggias:
                yield left, right, y0 + i * fh + 0.66, y0 + i * fh + 2.38, i, False
    elif hotel_end:
        spans = [(L * 0.5 - 0.52, L * 0.5 + 0.52)]
    elif s == S_RIBBON:
        spans = [(0.6, L - 0.6)]
    elif s == S_BLANK_PANEL:
        ends4 = bool(code & 512)   # four-panel ends: windows at 0.41 L, 0.72 of the window width (facade.gdshader)
        off = L * 0.41 if ends4 else L * 0.5 - min(L * 0.22, 2.6)
        half = ww * (0.72 if ends4 else 0.85) * 0.5
        spans = [(c - half, c + half) for c in (off, L - off)] if L > 7.5 else []
    elif s in (S_MODERN, S_BRICK):
        # Windows are randomized in the shader. Reserve the whole row.
        spans = [(0.0, L)]
    for i in range(g0, nf):
        bottom, top = sill, sill + wh
        if hotel_end:
            bottom, top = bottom - 0.14, top + 0.14
        if s == S_BRICK:
            bottom, top = min(bottom, 0.12), max(top, fh - 0.43)
        for left, right in spans:
            yield left, right, y0 + i * fh + bottom, y0 + i * fh + top, i, False


def sign_band(b, code):
    """Preferred range for a sign; the glazing check also covers irregular walls."""
    s, gf = code % 16, code // 16 % 16
    y0, ytop, fh, nf, sill, _, _, wh = facade_rows(b)
    if s == S_SHOP:
        return min(b['top'] - 1.3, 3.1) + 0.2, b['top'] - 0.05
    low = y0 + sill + wh
    if b['base'] < 0.2 and gf == GF_SHOP:
        low = y0 + fh - 0.35
    elif b['base'] < 0.2 and gf == GF_DARK:
        low = y0 + fh * 0.95
    elif (b['base'] < 0.2 and gf == GF_BLANK) or s in (S_BLANK, S_TILES, S_CURTAIN, S_PYLON, S_STRIPS):
        low = y0
    elif s == S_BRICK:
        low = y0 + max(sill + wh, fh - 0.43)
    high = min(ytop, y0 + fh + sill) if nf > 1 else ytop
    if nf > 1 and s == S_BRICK:
        high = min(high, y0 + fh + 0.12)
    return low, high


# ---------------------------------------------------------------- roofs

def _rect4(ring):
    """Is the ring a near-rectangle? -> (centre, axis_u, half_u, axis_v, half_v) or None."""
    if len(ring) != 4:
        return None
    for i in range(4):
        a, b, c = ring[i - 1], ring[i], ring[(i + 1) % 4]
        u = (a[0] - b[0], a[1] - b[1])
        v = (c[0] - b[0], c[1] - b[1])
        lu, lv = math.hypot(*u), math.hypot(*v)
        if lu < 1 or lv < 1 or abs((u[0] * v[0] + u[1] * v[1]) / (lu * lv)) > 0.12:
            return None
    e0 = (ring[1][0] - ring[0][0], ring[1][1] - ring[0][1])
    e1 = (ring[2][0] - ring[1][0], ring[2][1] - ring[1][1])
    l0, l1 = math.hypot(*e0), math.hypot(*e1)
    cx = sum(p[0] for p in ring) / 4
    cz = sum(p[1] for p in ring) / 4
    if l0 >= l1:
        return (cx, cz), (e0[0] / l0, e0[1] / l0), l0 / 2, (e1[0] / l1, e1[1] / l1), l1 / 2
    return (cx, cz), (e1[0] / l1, e1[1] / l1), l1 / 2, (e0[0] / l0, e0[1] / l0), l0 / 2


def hip_roof(ring, top, pitch_deg=24.0, eave=0.45):
    """Hipped roof over a rectangle: (verts [[x,y,z]], tris) or None. Faces are front-facing upwards."""
    r = _rect4(ring)
    if r is None:
        return None
    (cx, cz), u, hu, v, hv = r
    hu += eave
    hv += eave
    rise = hv * math.tan(math.radians(pitch_deg))
    ridge = max(0.0, hu - hv)

    def P(a, b, y):
        return [round(cx + u[0] * a + v[0] * b, 2), round(top + y - eave * math.tan(math.radians(pitch_deg)), 2),
                round(cz + u[1] * a + v[1] * b, 2)]
    verts = [P(-hu, -hv, 0), P(hu, -hv, 0), P(hu, hv, 0), P(-hu, hv, 0), P(-ridge, 0, rise), P(ridge, 0, rise)]
    # winding: CCW in (x, z) numbers seen from above = front face up (same as flat roofs)
    tris = [0, 1, 5, 0, 5, 4, 1, 2, 5, 2, 3, 4, 2, 4, 5, 3, 0, 4]
    # make sure each triangle is CCW in (x,z)
    fixed = []
    for i in range(0, len(tris), 3):
        a, b, c = verts[tris[i]], verts[tris[i + 1]], verts[tris[i + 2]]
        cr = (b[0] - a[0]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[0] - a[0])
        fixed += [tris[i], tris[i + 1], tris[i + 2]] if cr > 0 else [tris[i], tris[i + 2], tris[i + 1]]
    return verts, fixed, round(rise, 2)


def round_part(ring, area):
    if len(ring) < 10:
        return False
    x0, z0, x1, z1 = geom.bbox(ring)
    w, d = x1 - x0, z1 - z0
    if min(w, d) < 3 or max(w, d) / min(w, d) > 1.25:
        return False
    r = (w + d) / 4
    return area / (math.pi * r * r) > 0.85


# ---------------------------------------------------------------- facade details

def _probe_road_dist(p, dist_fn):
    return dist_fn(p)


def facade_details(b, look, ring, dist_main, rng):
    """Entrances, balconies and roof furniture for one building part (squeezed coordinates).

    dist_main(p) -> metres to the nearest street (not a driveway); used to put entrances on the yard side
    of houses and on the street side of public buildings.
    Returns (entrances, balconies, roofprops, gf_walls) where gf_walls is unused for now.
    """
    arch = look['arch']
    fh, bay, ww, wh, plinth = look['f']
    base, top = b['base'], b['top']
    ents, balcs, roofp = [], [], []
    if base > 0.5:
        return ents, balcs, roofp
    edges = edge_list(ring)
    lens = [math.dist(a, c) for a, c in edges]
    if not lens:
        return ents, balcs, roofp
    longest = max(lens)
    nfl = look.get('nf') or max(1, int((top - plinth - 0.6) // fh))  # 'nf' only from apply_front

    def normal(a, c):
        dx, dz = c[0] - a[0], c[1] - a[1]
        ln = math.hypot(dx, dz) or 1
        return dz / ln, -dx / ln

    def probe(i, out=12.0):
        a, c = edges[i]
        n = normal(a, c)
        m = ((a[0] + c[0]) / 2 + n[0] * out, (a[1] + c[1]) / 2 + n[1] * out)
        if geom.inside(m, ring):
            return None
        return dist_main(m)

    residential = arch in ('khrush', 'panel9', 'modern', 'stalin', 'dorm')
    if residential and longest >= 18:
        long_edges = [i for i, L in enumerate(lens) if L >= 14 and not (5.5 <= L <= 15.5 and longest > 24)]
        scored = [(probe(i), i) for i in long_edges]
        scored = [(s, i) for s, i in scored if s is not None]
        if not scored:
            return ents, balcs, roofp
        best = max(scored)[1]
        bn = normal(*edges[best])
        ent_edges = [i for _, i in scored if i == best or (normal(*edges[i])[0] * bn[0] + normal(*edges[i])[1] * bn[1] > 0.8
                                                           and lens[i] >= 14)]
        sec = 15.5 if arch in ('khrush', 'stalin') else (18.0 if arch in ('panel9', 'modern') else 40.0)
        ent_cols = {}
        for i in ent_edges:
            a, c = edges[i]
            L = lens[i]
            n = normal(a, c)
            k = max(1, round(L / sec)) if arch != 'dorm' else 1
            for j in range(k):
                t = (j + 0.5) / k
                p = (a[0] + (c[0] - a[0]) * t + n[0] * 0.05, a[1] + (c[1] - a[1]) * t + n[1] * 0.05)
                ents.append([round(p[0], 2), round(p[1], 2), round(math.degrees(math.atan2(n[0], n[1])), 1),
                             round(base, 2), 0 if arch != 'dorm' else 1])
                ent_cols.setdefault(i, []).append(t * L)
                # vent / machine room above each stairwell
                rp = (a[0] + (c[0] - a[0]) * t - n[0] * 3.0, a[1] + (c[1] - a[1]) * t - n[1] * 3.0)
                if look['roof'] == 'flat':
                    roofp.append([round(rp[0], 2), round(top, 2), round(rp[1], 2),
                                  round(math.degrees(math.atan2(n[0], n[1])), 1), 2 if arch in ('panel9', 'modern') else 0])
        # TV antennas
        if look['roof'] == 'flat' and arch in ('khrush', 'stalin', 'dorm'):
            for _ in range(rng.randint(1, 3)):
                i = rng.randrange(len(edges))
                a, c = edges[i]
                t = rng.uniform(0.2, 0.8)
                n = normal(a, c)
                p = (a[0] + (c[0] - a[0]) * t - n[0] * rng.uniform(2, 5), a[1] + (c[1] - a[1]) * t - n[1] * rng.uniform(2, 5))
                if geom.inside(p, ring):
                    roofp.append([round(p[0], 2), round(top, 2), round(p[1], 2), round(rng.uniform(0, 360), 0), 1])
        # balconies: columns follow the window bays used by the shader. Dorms only when a profile sets a step.
        dorm = arch == 'dorm' and bool(look.get('balcony_step'))
        if (arch in ('khrush', 'panel9', 'modern', 'stalin') or dorm) and nfl >= 2 and look.get('balcony_step') != 0:
            pattern = rng.choice([2, 2, 3, 1])  # drawn even when overridden, so the other draws stay put
            if look.get('balcony_step'):
                pattern = look['balcony_step']
            for i, (a, c) in enumerate(edges):
                L = lens[i]
                if L < 12 or (5.5 <= L <= 15.5 and longest > 24):
                    continue
                n = normal(a, c)
                nb = int(L // bay)
                if nb < 2:
                    continue
                margin = (L - nb * bay) / 2
                on_ent = i in ent_cols
                for col in range(nb):
                    u = margin + (col + 0.5) * bay
                    if on_ent:
                        if any(abs(u - e) < bay * 0.9 for e in ent_cols[i]):
                            continue
                        if (col % (pattern + 1)) != 1:
                            continue
                    elif (col % pattern) != 0:
                        continue
                    if rng.random() < 0.15:
                        continue
                    variant = rng.choice([0, 0, 1, 1, 2, 3]) if arch != 'modern' else rng.choice([1, 1, 2])
                    p = (a[0] + (c[0] - a[0]) * u / L, a[1] + (c[1] - a[1]) * u / L)
                    yaw = round(math.degrees(math.atan2(n[0], n[1])), 1)
                    for fl in range(1, nfl):
                        v = variant if rng.random() > 0.2 else rng.choice([0, 1, 2, 3])
                        if dorm:
                            v = 3  # balcony_3: open, with railings (akadem_kit.gd); floors from the 2nd storey up
                        balcs += [round(p[0], 2), round(base + plinth + fl * fh, 2), round(p[1], 2), yaw, v]
    elif arch in ('institute', 'school', 'shop') or b.get('key') in ('ngu_new', 'ngu_main', 'dom_uchenyh', 'yarche'):
        # one main entrance on the street side of the longest street-facing wall
        cand = [(probe(i, 8.0), -lens[i], i) for i in range(len(edges)) if lens[i] >= 6]
        cand = [c for c in cand if c[0] is not None]
        if cand:
            cand.sort()
            i = cand[0][2]
            a, c = edges[i]
            n = normal(a, c)
            p = ((a[0] + c[0]) / 2 + n[0] * 0.05, (a[1] + c[1]) / 2 + n[1] * 0.05)
            ents.append([round(p[0], 2), round(p[1], 2), round(math.degrees(math.atan2(n[0], n[1])), 1),
                         round(base, 2), 1 if arch != 'shop' else 2])
        if look['roof'] == 'flat' and arch in ('institute', 'school') and top > 6:
            c = geom.centroid(ring)
            for _ in range(rng.randint(1, 3)):
                p = (c[0] + rng.uniform(-6, 6), c[1] + rng.uniform(-6, 6))
                if geom.inside(p, ring):
                    roofp.append([round(p[0], 2), round(top, 2), round(p[1], 2), round(rng.uniform(0, 90), 0), 0])
    # profile positions replace the generated ones (only houses whose front profile sets them)
    if look.get('ent_edges') is not None:
        ents = []
        for i, ts in sorted(look['ent_edges'].items()):
            a, c = edges[i]
            n = normal(a, c)
            for t in ts:
                p = (a[0] + (c[0] - a[0]) * t + n[0] * 0.05, a[1] + (c[1] - a[1]) * t + n[1] * 0.05)
                ents.append([round(p[0], 2), round(p[1], 2), round(math.degrees(math.atan2(n[0], n[1])), 1),
                             round(base, 2), look.get('ent_kind', 0)])
    for i, t in sorted((look.get('stair_edges') or {}).items()):   # side stair, kind 6: steps only, see akadem_kit
        a, c = edges[i]
        n = normal(a, c)
        p = (a[0] + (c[0] - a[0]) * t + n[0] * 0.05, a[1] + (c[1] - a[1]) * t + n[1] * 0.05)
        ents.append([round(p[0], 2), round(p[1], 2), round(math.degrees(math.atan2(n[0], n[1])), 1),
                     round(base, 2), 6])
    if look.get('bal') is not None and nfl >= 2:
        balcs = []
        for i, cols in sorted(look['bal'].items()):
            a, c = edges[i]
            L = lens[i]
            n = normal(a, c)
            nb = int(L // bay)
            margin = (L - nb * bay) / 2
            yaw = round(math.degrees(math.atan2(n[0], n[1])), 1)
            for u, vs in cols:
                k = min(max(round((u - margin) / bay - 0.5), 0), nb - 1)   # column centre on the bay grid
                uc = margin + (k + 0.5) * bay
                p = (a[0] + (c[0] - a[0]) * uc / L, a[1] + (c[1] - a[1]) * uc / L)
                for fl in range(1, nfl):
                    v = vs[fl - 1] if fl - 1 < len(vs) else -1
                    if v >= 0:   # -1: no balcony on this floor
                        balcs += [round(p[0], 2), round(base + plinth + fl * fh, 2), round(p[1], 2), yaw, v]
    # bal_alt (LATE profiles only, no rng): about every third balcony of the house takes that variant. The list runs
    # floor by floor within a column, so a plain k % 3 with three floors took the lowest floor only; the shift k // 3
    # moves the pick to the other floors too. Variants 4 (green rails) and 5 (dark brown screen): akadem_kit.gd.
    if look.get('bal_alt') is not None:
        k = 0
        for i in range(4, len(balcs), 5):
            if balcs[i] >= 0:
                if (k + k // 3) % 3 == 0:
                    balcs[i] = look['bal_alt']
                k += 1
    return ents, balcs, roofp
