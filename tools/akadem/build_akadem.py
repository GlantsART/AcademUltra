"""Build the Akademgorodok grey-box map from cached OSM data.

Usage:
    python tools/akadem/fetch_osm.py     # once, or to refresh the data
    python tools/akadem/build_akadem.py

Writes game/data/akadem/akadem_proto.json, game/data/akadem/ground.png and tools/akadem/preview.png.

World axes: X = east, Z = south (Godot, north is -Z), metres. Real distances are squeezed:
positions shrink by K_POS while each building (or cluster of touching buildings) shrinks only
by K_SHAPE around its own centre, so walks get shorter but houses keep their size and shape.
Map data (c) OpenStreetMap contributors, ODbL.
"""
import heapq
import json
import math
import random
import sys
import time
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
import dress  # noqa: E402
import front_campus  # noqa: E402
import front_escape  # noqa: E402
import front_ilyich  # noqa: E402
import front_morskoy  # noqa: E402
import front_tsvetnoy  # noqa: E402
import geom  # noqa: E402
import pitched  # noqa: E402
import style  # noqa: E402

# address profiles by parent OSM id (b['osm']); one id may come from one module only
FRONTS = {}
# late profiles (optional, same ids): applied after the random layout, see assign_fronts and the swap in main()
LATE = {}
for _mod in (front_tsvetnoy, front_campus, front_ilyich, front_morskoy, front_escape):
    for _osm, _spec in _mod.FRONTS.items():
        if _osm in FRONTS:
            raise ValueError(f'FRONT_DUP {_osm} in {_mod.__name__}')
        FRONTS[_osm] = _spec
    for _osm, _spec in getattr(_mod, 'LATE', {}).items():
        if _osm in LATE:
            raise ValueError(f'FRONT_DUP late {_osm} in {_mod.__name__}')
        LATE[_osm] = _spec

K_POS = 0.80                    # distance squeeze
K_SHAPE_STEPS = (0.90, 0.85, 0.80)  # building scale, relaxed on conflicts
DORM_OSM = 'w1490936878'            # the new dormitory by 4/3: no tags in OSM, added by the late pass
BACKDROP = 420.0                # real metres of scenery (town and forest) around the play area
GROUND_PX = 2.0                 # ground texture pixels per metre
OUT_DIR = ROOT / 'game/data/akadem'

# ---------------------------------------------------------------- OSM loading


class OSM:
    def __init__(self, files):
        self.nodes, self.ntags, self.ways, self.rels = {}, {}, {}, {}
        for f in files:
            root = ET.parse(f).getroot()
            for n in root.iter('node'):
                self.nodes[n.get('id')] = (float(n.get('lat')), float(n.get('lon')))
                t = {x.get('k'): x.get('v') for x in n.findall('tag')}
                if t:
                    self.ntags[n.get('id')] = t
            for w in root.iter('way'):
                self.ways[w.get('id')] = ({x.get('k'): x.get('v') for x in w.findall('tag')},
                                          [r.get('ref') for r in w.findall('nd')])
            for r in root.iter('relation'):
                self.rels[r.get('id')] = ({x.get('k'): x.get('v') for x in r.findall('tag')},
                                          [(m.get('type'), m.get('ref'), m.get('role')) for m in r.findall('member')])

    def way_nodes(self, wid):
        return [r for r in self.ways[wid][1] if r in self.nodes]

    def rings(self, rid):
        """Assemble multipolygon member ways into closed (outer, inner) node-id rings."""
        out = {'outer': [], 'inner': []}
        for role in out:
            segs = [self.way_nodes(m[1]) for m in self.rels[rid][1]
                    if m[0] == 'way' and m[2] == role and m[1] in self.ways]
            segs = [s for s in segs if len(s) > 1]
            while segs:
                ring = segs.pop(0)
                while ring[0] != ring[-1]:
                    for i, s in enumerate(segs):
                        if s[0] == ring[-1]:
                            ring += s[1:]
                        elif s[-1] == ring[-1]:
                            ring += s[::-1][1:]
                        elif s[-1] == ring[0]:
                            ring = s[:-1] + ring
                        elif s[0] == ring[0]:
                            ring = s[::-1][:-1] + ring
                        else:
                            continue
                        segs.pop(i)
                        break
                    else:
                        break  # incomplete ring
                if ring[0] == ring[-1] and len(ring) > 3:
                    out[role].append(ring)
        return out['outer'], out['inner']


# ---------------------------------------------------------------- projection

class Proj:
    def __init__(self, lat0, lon0):
        self.lat0, self.lon0 = lat0, lon0
        f = math.radians(lat0)
        self.mlat = 111132.954 - 559.822 * math.cos(2 * f) + 1.175 * math.cos(4 * f)
        self.mlon = 111412.84 * math.cos(f) - 93.5 * math.cos(3 * f)

    def __call__(self, ll):
        return ((ll[1] - self.lon0) * self.mlon, -(ll[0] - self.lat0) * self.mlat)


def sq(p):  # squeeze a free point (roads, areas, trees)
    return (p[0] * K_POS, p[1] * K_POS)


def r2(p):
    return [round(p[0], 2), round(p[1], 2)]


# ---------------------------------------------------------------- classification

RESIDENTIAL = {'apartments', 'residential', 'house', 'detached', 'semidetached_house', 'terrace', 'dormitory'}
PUBLIC = {'university', 'school', 'kindergarten', 'college', 'hospital', 'public', 'civic', 'government',
          'church', 'sports_hall', 'sports_centre', 'clinic', 'library', 'museum', 'theatre'}
COMMERCIAL = {'retail', 'commercial', 'shop', 'supermarket', 'office', 'hotel', 'kiosk', 'mall'}
UTILITY = {'garage', 'garages', 'shed', 'service', 'industrial', 'warehouse', 'roof', 'transformer_tower',
           'bunker', 'hut', 'greenhouse', 'construction', 'carport', 'storage_tank', 'boiler_house'}
DEFAULT_LEVELS = {'apartments': 5, 'residential': 5, 'dormitory': 5, 'house': 2, 'detached': 2,
                  'semidetached_house': 2, 'university': 4, 'school': 3, 'kindergarten': 2, 'hospital': 4,
                  'retail': 1, 'commercial': 2, 'office': 3, 'hotel': 5, 'public': 2, 'civic': 2}
LOW_HEIGHT = {'garage': 2.7, 'garages': 2.7, 'shed': 2.4, 'kiosk': 2.8, 'transformer_tower': 3.5,
              'bunker': 1.6, 'carport': 2.6, 'hut': 2.6, 'greenhouse': 2.6, 'service': 3.0}

ROAD_W = {'trunk': 14, 'primary': 12, 'secondary': 11, 'tertiary': 8, 'unclassified': 6.5,
          'residential': 6.5, 'living_street': 5.5, 'service': 4.0, 'pedestrian': 4.0, 'footway': 2.2,
          'cycleway': 2.0, 'path': 1.6, 'track': 2.6, 'steps': 2.0, 'bridleway': 1.6}
CAR_ROADS = {'trunk', 'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street', 'service'}
MARKED = {'trunk', 'primary', 'secondary', 'tertiary'}

STREET_SHORT = [('проспект Академика ', 'пр. ак. '), ('улица Академика ', 'ул. ак. '), (' проспект', ' пр.'),
                ('проспект ', 'пр. '), (' улица', ''), ('улица ', ''), (' проезд', ' пр-д'), ('проезд ', 'пр-д ')]

# Ground palette (winter): base snow, then areas painted in AREA_ORDER, then dressing extras.
GROUND = {'base': (236, 240, 246), 'school': (233, 236, 241), 'grass': (240, 243, 248),
          'forest': (224, 231, 239), 'paved': (203, 206, 212), 'parking': (190, 193, 200),
          'pitch': (226, 232, 240), 'playground': (240, 235, 228), 'construction': (206, 197, 186),
          'water': (216, 228, 239), 'ice': (206, 224, 241), 'plaza': (186, 184, 182)}
AREA_ORDER = ['school', 'grass', 'forest', 'paved', 'parking', 'pitch', 'playground', 'construction', 'water']


def area_class(t):
    if t.get('natural') == 'wood' or t.get('landuse') == 'forest':
        return 'forest'
    if t.get('natural') == 'water' or t.get('landuse') in ('reservoir', 'basin'):
        return 'water'
    if t.get('landuse') == 'construction':
        return 'construction'
    if t.get('amenity') == 'parking' and t.get('parking', 'surface') == 'surface':
        return 'parking'
    if t.get('leisure') in ('pitch', 'track', 'stadium', 'ice_rink'):
        return 'pitch'
    if t.get('leisure') == 'playground':
        return 'playground'
    if t.get('highway') in ('pedestrian', 'footway', 'service') and t.get('area') == 'yes' or 'area:highway' in t:
        return 'paved'
    if t.get('landuse') in ('grass', 'meadow', 'recreation_ground', 'village_green') or \
            t.get('leisure') in ('park', 'garden') or t.get('natural') in ('grassland', 'scrub', 'heath'):
        return 'grass'
    if t.get('amenity') in ('school', 'kindergarten', 'university', 'college') or t.get('landuse') == 'education':
        return 'school'
    return None


def num(v):
    if not v:
        return None
    best = None
    for part in v.replace(',', '.').replace('-', ';').split(';'):
        try:
            x = float(part.strip().split()[0])
            best = x if best is None else max(best, x)
        except (ValueError, IndexError):
            pass
    return best


def heights(t, area):
    """(base, top) in metres."""
    kind = t.get('building') or t.get('building:part') or 'yes'
    top = num(t.get('height'))
    lv = num(t.get('building:levels'))
    if top is None:
        if lv is not None:
            top = lv * 3.0 + 0.8 + (num(t.get('roof:levels')) or 0) * 2.0
        elif kind in LOW_HEIGHT:
            top = LOW_HEIGHT[kind]
        elif kind == 'roof':
            top = 3.6
        else:
            levels = DEFAULT_LEVELS.get(kind, 2 if area > 150 else 1)
            top = levels * 3.0 + 0.8
    base = num(t.get('min_height'))
    if base is None:
        ml = num(t.get('building:min_level'))
        base = ml * 3.0 if ml else 0.0
    if kind == 'roof' and base == 0:
        base = max(0.0, top - 0.5)
    return round(base, 2), round(max(top, base + 0.5), 2)


def category(t):
    kind = t.get('building') or t.get('building:part') or 'yes'
    if kind in RESIDENTIAL:
        return 'residential'
    if kind in PUBLIC:
        return 'public'
    if kind in COMMERCIAL:
        return 'commercial'
    if kind in UTILITY:
        return 'utility'
    if t.get('amenity') or t.get('shop') or t.get('name'):
        return 'public'
    return 'other'


def short_street(s):
    for a, b in STREET_SHORT:
        s = s.replace(a, b)
    return s.strip()


# Landmarks the story needs. Matched by tags (ids change when someone remaps a building).
KEY_BUILDINGS = [
    ('ngu_new', 'Новый корпус НГУ', lambda t: t.get('addr:street') == 'улица Пирогова' and t.get('addr:housenumber') == '1'),
    ('ngu_main', 'Главный корпус НГУ', lambda t: t.get('addr:street') == 'улица Пирогова' and t.get('addr:housenumber') == '2'),
    ('dorm4', 'Общага №4', lambda t: t.get('addr:street') == 'улица Пирогова' and t.get('addr:housenumber') == '8'),
    ('dorm5', 'Общага №5', lambda t: t.get('addr:street') == 'улица Пирогова' and t.get('addr:housenumber') == '14'),
    ('dom_uchenyh', 'Дом учёных', lambda t: t.get('addr:street') == 'Морской проспект' and t.get('addr:housenumber') == '23'),
    ('yarche', 'Ярче!', lambda t: 'Ярче' in t.get('name', '') and 'building' in t),
    ('tsvetnoy', 'Цветной проезд', lambda t: t.get('addr:street') == 'Цветной проезд'),
]
KEY_STOP = 'Цветной проезд'


class RoadLayout:
    """Work on the exported centimetre grid, so the build and the JSON check see identical geometry."""
    def __init__(self, roads):
        self.roads = roads
        self.index = dress.SegIndex(20)
        self.nodes = defaultdict(list)
        self.edges = {}
        self.junctions = defaultdict(list)
        for i, r in enumerate(roads):
            pts = r['pts']
            for j, (a, b) in enumerate(zip(pts, pts[1:])):
                self.index.add(a, b, (i, j))
                if r['cls'] in CAR_ROADS and a != b:
                    for p, q in ((a, b), (b, a)):
                        self.junctions[tuple(p)].append((i, q))
            if r['cls'] in MARKED | {'residential', 'unclassified'}:
                for j, p in enumerate(pts):
                    self.nodes[tuple(p)].append((i, j))
                self.edges[i] = [geom.ribbon_edge(pts, s * r['w'] / 2) for s in (-1, 1)]
        self.patches = []
        self.aprons = dress.SegIndex(20)
        self.junction_patches()

    def faults(self, c, previous, gap=0):
        """Check actual 3.2 m stripe ends against the local road tangent, pavement and other ribbons."""
        p, d = c['p'], geom.direction((0, 0), c['d'])
        near = self.index.near(p, c['w'] / 2 + 15)
        if 'road' in c:
            i = c['road']
        else:  # pre-layout JSON: recover the way from the original crossing node
            i = max(self.nodes[tuple(p)], key=lambda ij: self.roads[ij[0]]['w'])[0]
        half = c['w'] / 2 - 0.4
        lo, hi = -half - .25, math.floor(2 * half + 1e-6) - half + .25
        corners = [geom.along(p, d, t, s) for t in (-1.6, 1.6) for s in (lo, hi)]
        faults = set()
        left, right = self.edges[i]
        strips = []
        for dist, a, b, (k, j) in near:
            r = self.roads[k]
            if k == i:
                strips.append([left[j], right[j], right[j + 1], left[j + 1]])
                if dist < 1.59 and abs(geom.local(geom.direction(a, b), (0, 0), d)[1]) > math.sin(math.radians(5)):
                    faults.add('angle')
            elif r['cls'] in CAR_ROADS:
                if r['name'] == self.roads[i]['name'] and any(
                        len(self.junctions[tuple(q)]) == 2 and any(owner == i for owner, _ in self.nodes[tuple(q)])
                        for q in (a, b)):
                    continue  # OSM split a continuous street into two ways
                # Rectangle vs swept segment (including the rounded end caps).
                u, v = geom.local(a, p, d), geom.local(b, p, d)
                rect = (-1.6, lo, 1.6, hi)
                if geom.clip_segment_rect(u, v, rect) or min(
                        [geom.seg_dist(q, a, b) for q in corners] +
                        [math.hypot(max(0, abs(x) - 1.6), max(0, lo - y, y - hi)) for x, y in (u, v)]
                ) < r['w'] / 2 + gap:
                    faults.add('overlap')
        if any(not any(geom.inside(q, strip) for strip in strips) for q in corners):
            faults.add('edge')
        for other in previous:
            if math.dist(p, other['p']) < 6:
                faults.add('duplicate')
        return faults

    def crossings(self, points):
        out = []
        used = []
        for p in points:
            # The tagged OSM vertex identifies the branch even at a fork or on divided roads.
            branches = self.nodes.get(tuple(p), [])
            if not branches:
                continue
            # A footway crossing two nearly coincident arms of a fork gets one
            # crossing on the common, two-way approach.
            if any(math.dist(p, old) < 6 for old in used):
                continue
            if len(branches) == 1 and self.roads[branches[0][0]]['oneway']:
                r = self.roads[branches[0][0]]
                for end in (r['pts'][0], r['pts'][-1]):
                    if math.dist(p, end) < 5 and any(0 < math.dist(p, q) < 6 for q in points):
                        branches = self.nodes[tuple(end)]
            common = [(i, j) for i, j in branches if not self.roads[i]['oneway']]
            options = []
            for i, j in common or branches:
                r = self.roads[i]
                for step in (-1, 1):
                    walked, k = 0, j
                    while 0 <= k + step < len(r['pts']) and walked < 23:
                        a, b = r['pts'][k], r['pts'][k + step]
                        d = geom.direction(a, b)
                        length = math.dist(a, b)
                        for n in range(math.ceil(min(length, 23 - walked) * 2)):
                            t = n * .5
                            options.append((walked + t, i, geom.along(a, d, t), d))
                        walked += length
                        k += step
                        if len(self.nodes[tuple(b)]) > 1:  # never jump across the next junction
                            break
            for _, i, q, d in sorted(options):
                r = self.roads[i]
                c = {'p': r2(q), 'd': [round(v, 5) for v in d], 'w': r['w'], 'road': i,
                     'big': r['cls'] in MARKED}
                if not self.faults(c, out, 1.25):
                    out.append(c)
                    used.append(p)
                    break
        return out

    def junction_patches(self):
        """Corners of the mouths for a short convex apron between incident ribbons."""
        for p, arms in self.junctions.items():
            if len(arms) < 3 or all(self.roads[i]['cls'] == 'service' for i, _ in arms):
                continue
            mouth = []
            for i, q in arms:
                half = self.roads[i]['w'] / 2
                reach = max(self.roads[k]['w'] / 2 for k, _ in arms)
                t = min(math.dist(p, q), reach + .65)
                mouth.extend(r2(geom.along(p, geom.direction(p, q), t, s * half)) for s in (-1, 1))
            main = any(self.roads[i]['cls'] in MARKED for i, _ in arms)
            self.patches.append([main, mouth])
            self.aprons.add(p, p, max(math.dist(p, v) for v in mouth) + .25)

    def trim(self, crossings):
        """Store only modified spans, as fractions of a segment. Side 0 is the centre line."""
        for i, r in enumerate(self.roads):
            if r['cls'] not in CAR_ROADS or r['cls'] == 'service':
                continue
            cuts = {}
            for side in ([-1, 1, 0] if r['mark'] else [-1, 1]):
                pts = geom.ribbon_edge(r['pts'], side * (r['w'] / 2 + .1)) if side else r['pts']
                for j, (a, b) in enumerate(zip(pts, pts[1:])):
                    length, d = math.dist(a, b), geom.direction(a, b)
                    mid = geom.along(a, d, length / 2)
                    hidden = []
                    for _, p, _, radius in self.aprons.near(mid, length / 2 + 20):
                        cut = geom.capsule_cut(a, d, length, p, p, radius)
                        if cut:
                            hidden.append(cut)
                    for _, u, v, (k, _) in self.index.near(mid, length / 2 + 13):
                        other = self.roads[k]
                        if k == i or (not side and other['cls'] not in CAR_ROADS):
                            continue
                        if not side and r['name'] == other['name'] and not other['oneway']:
                            if abs(geom.local(geom.direction(u, v), (0, 0), d)[1]) < .2:
                                continue
                        pad = .25 if side else 1.4
                        cut = geom.capsule_cut(a, d, length, u, v, other['w'] / 2 + pad)
                        if cut:
                            hidden.append(cut)
                    for c in crossings:
                        if math.dist(c['p'], mid) > length / 2 + c['w'] / 2 + 5:
                            continue
                        ends = [geom.along(c['p'], c['d'], 0, s * (c['w'] / 2 + .5)) for s in (-1, 1)]
                        cut = geom.capsule_cut(a, d, length, *ends, 2.4 if side else 3.4)
                        if cut:
                            hidden.append(cut)
                    if hidden and length > .01:
                        spans, start = [], 0
                        for u, v in sorted(hidden) + [(length, length)]:
                            if u - start > (.6 if side else 1.2):
                                spans.append([round(start / length, 5), round(u / length, 5)])
                            start = max(start, v)
                        cuts[f'{side}:{j}'] = spans
            if cuts:
                r['spans'] = cuts


def check_crossings(data):
    layout = RoadLayout(data['roads'])
    crossings = data['crossings']
    faults = [layout.faults(c, crossings[:i]) for i, c in enumerate(crossings)]
    print('CROSSINGS', len(crossings), 'bad', sum(map(bool, faults)),
          *(f'{k}={sum(k in f for f in faults)}' for k in ('angle', 'overlap', 'edge', 'duplicate')))
    return not any(faults)


def nsu_stadium(osm, pts_of):
    """Pirogova 12: fit a regular oval to the mapped running track, with +Z towards the stands."""
    if '6412741' not in osm.rels:
        return {}
    outer, inner = osm.rings('6412741')
    if not outer or not inner:
        return {}
    ring = lambda refs: [sq(p) for p in pts_of(refs)]
    c, u, half, _, radius = dress.obb(ring(outer[0]))
    if u[1] < 0:
        u = (-u[0], -u[1])
    inner_radius = dress.obb(ring(inner[0]))[4]
    field, refs = osm.ways['431072768']
    _, _, x, _, z = dress.obb(ring(refs))
    stand, _, length, _, depth = dress.obb(ring(osm.ways['587703630'][1]))
    return {'p': r2(c), 'yaw': round(dress.yaw_along(*u), 3),
            'straight': round(half - radius, 2), 'outer': round(radius, 2), 'inner': round(inner_radius, 2),
            'field': r2((x - 2, z - 3)), 'lit': field.get('lit') == 'yes',
            'stand': r2((geom.local(stand, c, u)[0], length)), 'depth': round(depth * 2, 2)}


def stadium_ground(stadium, ground, px):
    c = stadium['p']
    a = math.radians(stadium['yaw'])
    d = math.cos(a), -math.sin(a)
    draw = ImageDraw.Draw(ground)
    point = lambda x, z: px(geom.along(c, d, x, z))
    for radius, fill in ((stadium['outer'], (181, 121, 115)), (stadium['inner'], (194, 211, 211))):
        draw.polygon([point(s * (stadium['straight'] + radius * math.cos(t * math.pi / 32)),
                            s * radius * math.sin(t * math.pi / 32))
                      for s in (-1, 1) for t in range(-16, 17)], fill=fill)
    hx, hz = stadium['field']
    for i in range(10):
        x0, x1 = hx * (i / 5 - 1), hx * ((i + 1) / 5 - 1)
        draw.polygon([point(x0, -hz), point(x0, hz), point(x1, hz), point(x1, -hz)],
                     fill=(149, 181, 167) if i % 2 else (156, 187, 174))


def open_stadium(data, stadium):
    # Extend the northern boundary after the seeded town layout: changing the projection origin or
    # rejecting trees during random sampling would move unrelated yards and mission spawn points.
    boundary = data['boundary']
    west = min(range(len(boundary)), key=lambda i: math.dist(boundary[i], (-170, -606)))
    east = min(range(len(boundary)), key=lambda i: math.dist(boundary[i], (101, -560)))
    boundary[west + 1:east] = [[-140, -665], [-110, -703], [-59, -710], [-10, -689], [45, -681], [79, -621]]
    data['stadium'] = stadium
    data['buildings'] = [b for b in data['buildings'] if b['osm'] != 'w587703630']
    data['labels'].append({'p': stadium['p'], 'y': 6, 'text': 'Стадион НГУ', 'kind': 'building'})
    a = math.radians(stadium['yaw'])
    axis = math.cos(a), -math.sin(a)
    tips = [geom.along(stadium['p'], axis, s * stadium['straight']) for s in (-1, 1)]
    kept = []
    trees = data['trees']
    for i in range(0, len(trees), 5):
        x, z = p = trees[i:i + 2]
        if -175 < x < 105 and z < -540:
            if geom.seg_dist(p, *tips) < stadium['outer'] + 5:
                continue
            if geom.inside(p, boundary):
                trees[i + 4] = 1
        kept.extend(trees[i:i + 5])
    data['trees'] = kept


# ---------------------------------------------------------------- main build

LINK_TOP = 3.8   # the one-storey glass link of No. 4/1 between the main block and the south wing, metres


def piece_edges(idx, n):
    """Edges of a piece of an outline, given its vertex indices: piece edge j is outline edge idx[j] when the next
    vertex follows it, else a chord between two pieces (None)."""
    return [idx[j] if idx[(j + 1) % len(idx)] == (idx[j] + 1) % n else None for j in range(len(idx))]


def piece_spec(spec, idx, n):
    """A late front spec for a piece: its edge keys (bal, gf_edges) move to the piece's own edge numbers."""
    where = {e: j for j, e in enumerate(piece_edges(idx, n)) if e is not None}
    out = {k: v for k, v in spec.items() if k not in ('bal', 'gf_edges')}
    if 'bal' in spec:
        out['bal'] = {where[e]: cols for e, cols in spec['bal'].items() if e in where}
    if 'gf_edges' in spec:
        out['gf_edges'] = {where[e]: g for e, g in spec['gf_edges'].items() if e in where}
    return out


def link_spec(idx, n):
    """The glass link: curtain walls on both outer sides, plain stone on the two chords to the blocks."""
    chords = {j: (0, 0, 0) for j, e in enumerate(piece_edges(idx, n)) if e is None}
    return {'levels': 1, 'main': style.GLASS_DARK, 'acc': '#C9CED2', 'style': style.S_CURTAIN,
            'end': style.S_CURTAIN, 'roof': 'flat', 'f': (3.3, 2.3, 1.15, 1.45, 0.0), 'edge_codes': chords}


def swap_entries(lst, old, new):
    """Replace the entries that are the objects in old (by identity) with new, at the place of the first one.

    Entrance lists are edited in place by landmark_signs, so their indices are not kept between steps.
    """
    ids = {id(e) for e in old}
    pos = next((i for i, e in enumerate(lst) if id(e) in ids), None)
    if pos is None:
        lst.extend(new)
        return
    before = sum(1 for e in lst[:pos] if id(e) not in ids)
    rest = [e for e in lst if id(e) not in ids]
    rest[before:before] = new
    lst[:] = rest


def prune_covered(trees, props, boxes, reach=0.5):
    """Take out the trees and props whose footprint comes within reach metres of a detail box (ring, bottom, top).

    Only removes items and draws no random numbers, so every other item stays where the random layout put it.
    trees and props are flat lists of 5 numbers per item (x, z, ...). Returns the counts taken out.
    """
    rings = [(geom.bbox(ring), ring) for ring, _, _ in boxes]

    def covered(x, z):
        for (x0, z0, x1, z1), ring in rings:
            if x < x0 - reach or x > x1 + reach or z < z0 - reach or z > z1 + reach:
                continue
            if geom.inside((x, z), ring) or min(geom.seg_dist((x, z), a, c) for a, c in style.edge_list(ring)) <= reach:
                return True
        return False

    kept, n_trees = [], 0
    for i in range(0, len(trees), 5):
        if covered(trees[i], trees[i + 1]):
            n_trees += 1
        else:
            kept += trees[i:i + 5]
    trees[:] = kept
    taken = {}
    for m in list(props):
        flat, keep, n = props[m], [], 0
        for i in range(0, len(flat), 5):
            if covered(flat[i], flat[i + 1]):
                n += 1
            else:
                keep += flat[i:i + 5]
        if n:
            taken[m] = n
            props[m] = keep
    return {'trees': n_trees, 'props': taken}


def assign_fronts(solids):
    """Give each solid its address spec (s['spec']) and apply a spec's levels to heights.

    A single outline takes its spec; a composite gives it to its tall ground part, without levels.
    """
    groups = defaultdict(list)
    for s in solids:
        s['spec'] = None
        groups[id(s['parent'])].append(s)
    used, composite = set(), []
    for group in groups.values():
        osm = group[0]['parent']['osm']
        spec = FRONTS.get(osm)
        if spec is None and osm not in LATE:
            continue
        used.add(osm)
        if len(group) == 1:
            s = group[0]
            s['spec'] = spec
            if osm in LATE:
                late = {**(spec or {}), **LATE[osm]}
                s['plate'] = late.pop('plate', None)
                s['late'] = late
            # the outline's height comes from the base profile only: the late step never moves geometry
            if spec and 'levels' in spec and num(s['tags'].get('height')) is None:
                s['hb'] = heights({**s['tags'], 'building:levels': str(spec['levels'])}, s['area'])
        elif spec is None:
            continue
        else:
            ground = [p for p in group if p['hb'][0] < 0.2]
            if ground:
                # The late profile goes to the tall ground part; an optional annex spec goes to the low part.
                tall = max(ground, key=lambda p: p['hb'][1])
                tall['spec'] = {k: v for k, v in spec.items() if k != 'levels'}
                if osm in LATE:
                    late = {**tall['spec'], **LATE[osm]}
                    annex = late.pop('annex', None)
                    if annex is not None:
                        low = min(ground, key=lambda p: p['hb'][1])
                        assert low is not tall, osm
                        low['annex_front'] = annex
                    tall['plate'] = late.pop('plate', None)
                    tall['late'] = late
                composite.append(osm)
    print(f'FRONTS used {len(used)} of {len(FRONTS)}; composite, levels dropped: {composite}')
    for osm in sorted(set(FRONTS) - used):
        print(f'FRONT_UNUSED {osm}')


# ---------------------------------------------------------- SUNC: two heights, window pattern offsets

SUNC_CUT_Z = -391.5                 # game metres: the north block (18.6 m) ends here on the west wing (photo ~-394)
SUNC_TOPS = {'high': 18.6, 'low': 15.2}   # heights of the two pieces (photo 29.12.2026, 4 and 3 rows)
SUNC_DOOR = (-299.6, -397.0)        # glass entrance on the east wall of the north block (facade.gdshader, gf 4)
MODULE = 0.82                       # facade.gdshader window modules
PERIOD = 60 * MODULE                # its bit-mask pattern repeats every 60 modules (49.2 m)


def clip_half(ring, z0, north):
    """The part of ring with z <= z0 (north) or z >= z0 (south): Sutherland-Hodgman against one line."""
    def inside(p):
        return p[1] <= z0 if north else p[1] >= z0

    def cut(p, q):
        t = (z0 - p[1]) / (q[1] - p[1])
        return (p[0] + (q[0] - p[0]) * t, z0)

    out = []
    for i in range(len(ring)):
        cur, prev = ring[i], ring[i - 1]
        if inside(cur):
            if not inside(prev):
                out.append(cut(prev, cur))
            out.append(cur)
        elif inside(prev):
            out.append(cut(prev, cur))
    return out


def on_segment(p, a, b):
    """Is p on the segment a-b, within 2 cm?"""
    ab = (b[0] - a[0], b[1] - a[1])
    n = math.hypot(*ab)
    if n < 1e-9:
        return False
    t = ((p[0] - a[0]) * ab[0] + (p[1] - a[1]) * ab[1]) / (n * n)
    if t < -1e-4 or t > 1 + 1e-4:
        return False
    return abs((p[0] - a[0]) * ab[1] - (p[1] - a[1]) * ab[0]) / n < 0.02


def sunc_walls(full, piece, shifts):
    """For each edge of piece: (window pattern offset in metres, ground mode overrides, plain edges).

    facade.gdshader counts the modules from the end of the wall it is given. A piece that ends at a cut point
    therefore starts its count at the gap to the end of the full outline edge, and each facade has its own shift
    (shifts: modules for east, west, north, south, from the photos). full is the outline in game metres.
    """
    sgn = 1.0 if geom.signed_area(full) > 0 else -1.0    # CCW: outward normal of (dx, dz) is (dz, -dx)
    offs, gfs, plain = {}, {}, []
    for i in range(len(piece)):
        a, b = piece[i], piece[(i + 1) % len(piece)]
        dx, dz = b[0] - a[0], b[1] - a[1]
        n = math.hypot(dx, dz)
        nx, nz = dz / n * sgn, -dx / n * sgn
        for j in range(len(full)):
            p, q = full[j], full[(j + 1) % len(full)]
            if on_segment(a, p, q) and on_segment(b, p, q):
                gap = math.dist(b, q)
                break
        else:
            plain.append(i)                              # the cut face: plain stone, no pattern
            continue
        if abs(nx) >= abs(nz):
            shift = shifts[0] if nx > 0 else shifts[1]
        else:
            shift = shifts[2] if nz < 0 else shifts[3]
        offs[i] = round((gap + shift * MODULE) % PERIOD, 4)
        # the door: the east wall of the north block, where the photo has the glass entrance
        dist = abs((SUNC_DOOR[0] - a[0]) * dz - (SUNC_DOOR[1] - a[1]) * dx) / n
        if nx > 0.7 and dist < 1.2:
            gfs[i] = 4
    return offs, gfs, plain


def main():
    t0 = time.time()
    cache = HERE / 'cache'
    files = [cache / 'area.osm'] + sorted((cache / 'relations').glob('*.osm'))
    osm = OSM(files)
    fetched = (cache / 'fetched.txt').read_text(encoding='utf-8').strip() if (cache / 'fetched.txt').exists() else '?'
    bll = json.loads((HERE / 'boundary.json').read_text(encoding='utf-8'))['latlon']
    lat0 = sum(p[0] for p in bll) / len(bll)
    lon0 = sum(p[1] for p in bll) / len(bll)
    proj = Proj(lat0, lon0)
    boundary = [proj(p) for p in bll]                      # real metres
    bx0, bz0, bx1, bz1 = geom.bbox(boundary)
    rect = (bx0 - BACKDROP, bz0 - BACKDROP, bx1 + BACKDROP, bz1 + BACKDROP)  # real metres

    def pts_of(refs):
        return [proj(osm.nodes[r]) for r in refs if r in osm.nodes]

    def in_rect(p, pad=0.0):
        return rect[0] - pad <= p[0] <= rect[2] + pad and rect[1] - pad <= p[1] <= rect[3] + pad

    def in_play(p):
        return geom.inside(p, boundary)

    # ---------------------------------------------------------- buildings (real metres)
    raw = []  # dict(tags, outer, holes, osm)
    for wid, (t, refs) in osm.ways.items():
        if 'building' in t and t.get('building') != 'no' and t.get('building:part', 'no') == 'no' or \
                ('building:part' in t and t['building:part'] != 'no'):
            ring = geom.clean_ring(pts_of(refs))
            if len(ring) >= 3:
                raw.append({'tags': t, 'outer': ring, 'holes': [], 'osm': f'w{wid}',
                            'part': 'building' not in t or t.get('building:part', 'no') != 'no'})
    for rid, (t, _) in osm.rels.items():
        if t.get('type') == 'multipolygon' and 'building' in t:
            outers, inners = osm.rings(rid)
            for o in outers:
                ring = geom.clean_ring(pts_of(o))
                if len(ring) < 3:
                    continue
                holes = [geom.clean_ring(pts_of(i)) for i in inners]
                holes = [h for h in holes if len(h) >= 3 and geom.inside(h[0], ring)]
                raw.append({'tags': t, 'outer': ring, 'holes': holes, 'osm': f'r{rid}', 'part': False})
    # outer ways of building relations carry no building tag themselves; skip duplicates by geometry
    seen = set()
    blds = []
    for b in raw:
        b['area'] = abs(geom.signed_area(b['outer'])) - sum(abs(geom.signed_area(h)) for h in b['holes'])
        b['c'] = geom.centroid(b['outer'])
        key = (round(b['c'][0], 1), round(b['c'][1], 1), b['part'])
        if b['area'] < 12 or not in_rect(b['c']) or key in seen:
            continue
        seen.add(key)
        blds.append(b)
    outlines = [b for b in blds if not b['part']]
    parts = [b for b in blds if b['part']]
    # attach parts to the outline that contains them; outlines with parts are drawn as parts
    for p in parts:
        host = None
        for o in outlines:
            if geom.inside(p['c'], o['outer']) and not any(geom.inside(p['c'], h) for h in o['holes']):
                if host is None or o['area'] < host['area']:
                    host = o
        p['host'] = host
        if host is not None:
            host.setdefault('parts', []).append(p)
    solids = []  # what gets extruded
    for o in outlines:
        if o.get('parts'):
            for p in o['parts']:
                p['parent'] = o
                solids.append(p)
        else:
            o['parent'] = o
            solids.append(o)
    for p in parts:
        if p['host'] is None:
            p['parent'] = p
            solids.append(p)
    # SUNC No. 4 is one solid in the random layout, as committed. The late pass cuts it at SUNC_CUT_Z into the
    # north block (18.6 m) and the west wing (15.2 m); see the late pass below.
    srcs = [s for s in solids if s['osm'] == 'w1023545310']
    if len(srcs) != 1:
        raise SystemExit(f'SUNC No. 4 is in the solids {len(srcs)} times, expected once')
    srcs[0]['split'] = 'cut'
    # No. 4/1 is one solid in the layout too; the late pass makes the main block, the south wing and the glass link
    srcs = [s for s in solids if s['osm'] == 'w1071823874']
    if len(srcs) != 1:
        raise SystemExit(f'No. 4/1 is in the solids {len(srcs)} times, expected once')
    srcs[0]['split'] = 'link'

    # landmarks: tag the outline (parent) and inherit to its parts
    for o in outlines + [p for p in parts if p['host'] is None]:
        for key, title, test in KEY_BUILDINGS:
            if test(o['tags']):
                o['key'] = key
                break
    for s in solids:
        s['key'] = s['parent'].get('key', '')
        s['play'] = in_play(s['parent']['c'])

    # ---------------------------------------------------------- heights; nothing may hang in the air
    for s in solids:
        s['hb'] = heights(s['tags'], s['area'])
        ov = style.override(s['parent']['tags'])   # the committed profile: the random layout reads it
        if ov and not s['part']:
            s['hb'] = (0.0, round(ov['levels'] * ov['floor'] + 0.8, 2))

    assign_fronts(solids)
    grounded = ground_floating(solids)
    print(f'grounded {len(grounded)} elevated pieces with nothing under them: {grounded[:12]}')

    # ---------------------------------------------------------- clusters for the squeeze
    groups = list(range(len(solids)))

    def find(i):
        while groups[i] != i:
            groups[i] = groups[groups[i]]
            i = groups[i]
        return i

    boxes = [geom.bbox(s['outer']) for s in solids]
    cell = defaultdict(list)
    for i, bb in enumerate(boxes):
        for gx in range(int((bb[0] - 4) // 40), int((bb[2] + 4) // 40) + 1):
            for gz in range(int((bb[1] - 4) // 40), int((bb[3] + 4) // 40) + 1):
                cell[gx, gz].append(i)
    for members in cell.values():
        for a in range(len(members)):
            for b in range(a + 1, len(members)):
                i, j = members[a], members[b]
                if find(i) == find(j):
                    continue
                if solids[i]['parent'] is solids[j]['parent']:
                    groups[find(i)] = find(j)
                    continue
                bi, bj = boxes[i], boxes[j]
                if bi[0] - 4 > bj[2] or bj[0] - 4 > bi[2] or bi[1] - 4 > bj[3] or bj[1] - 4 > bi[3]:
                    continue
                if geom.ring_dist(solids[i]['outer'], solids[j]['outer']) < 4.0:
                    groups[find(i)] = find(j)
    gmembers = defaultdict(list)
    for i in range(len(solids)):
        gmembers[find(i)].append(i)
    gcentre = {}
    for g, mem in gmembers.items():
        w = sum(max(solids[i]['area'], 1) for i in mem)
        gcentre[g] = (sum(solids[i]['c'][0] * max(solids[i]['area'], 1) for i in mem) / w,
                      sum(solids[i]['c'][1] * max(solids[i]['area'], 1) for i in mem) / w)

    # ---------------------------------------------------------- roads (squeezed)
    roads = []
    for wid, (t, refs) in osm.ways.items():
        hw = t.get('highway')
        if hw not in ROAD_W or t.get('area') == 'yes' or t.get('tunnel') in ('yes', 'building_passage'):
            continue
        if hw == 'footway' and t.get('footway') == 'crossing':
            pass  # keep: short zebra pieces
        width = ROAD_W[hw]
        if hw in CAR_ROADS and hw != 'service':
            lanes = num(t.get('lanes'))
            if lanes:
                width = max(width, lanes * 3.4 + 1.0)
        if hw == 'service':
            width = {'driveway': 3.5, 'parking_aisle': 5.0, 'alley': 3.5}.get(t.get('service'), width)
        for run in geom.clip_polyline_rect(pts_of(refs), rect):
            roads.append({'cls': hw, 'w': round(width, 1), 'pts': [sq(p) for p in run],
                          'name': t.get('name', ''), 'oneway': t.get('oneway') == 'yes',
                          'crossing': t.get('footway') == 'crossing', 'osm': f'w{wid}'})

    # ---------------------------------------------------------- raster helpers (squeezed space)
    srect = (rect[0] * K_POS, rect[1] * K_POS, rect[2] * K_POS, rect[3] * K_POS)
    W = int(math.ceil((srect[2] - srect[0]) * GROUND_PX))
    H = int(math.ceil((srect[3] - srect[1]) * GROUND_PX))

    def px(p):
        return ((p[0] - srect[0]) * GROUND_PX, (p[1] - srect[1]) * GROUND_PX)

    def road_mask(classes, extra=0.0):
        im = Image.new('L', (W, H), 0)
        d = ImageDraw.Draw(im)
        for r in roads:
            if r['cls'] in classes:
                w = max(1, int(round((r['w'] + extra) * GROUND_PX)))
                pts = [px(p) for p in r['pts']]
                d.line(pts, fill=255, width=w, joint='curve')
                rad = w / 2
                for q in (pts[0], pts[-1]):
                    d.ellipse([q[0] - rad, q[1] - rad, q[0] + rad, q[1] + rad], fill=255)
        return np.asarray(im) > 0

    car_mask = road_mask(CAR_ROADS, 0.6)

    def place(s, k):
        g = find(solids.index(s)) if 'gi' not in s else s['gi']
        c = gcentre[g]
        f = lambda p: (c[0] * K_POS + (p[0] - c[0]) * k, c[1] * K_POS + (p[1] - c[1]) * k)
        return [f(p) for p in s['outer']], [[f(p) for p in h] for h in s['holes']]

    for i, s in enumerate(solids):
        s['gi'] = find(i)
    def raster_group(g, k):
        """Local mask of a group's footprint: (x0, y0, bool array)."""
        polys = [place(solids[i], k) for i in gmembers[g]]
        allp = [px(p) for o, _ in polys for p in o]
        x0 = max(0, int(min(p[0] for p in allp)) - 1)
        y0 = max(0, int(min(p[1] for p in allp)) - 1)
        x1 = min(W, int(max(p[0] for p in allp)) + 2)
        y1 = min(H, int(max(p[1] for p in allp)) + 2)
        if x1 <= x0 or y1 <= y0:
            return x0, y0, np.zeros((0, 0), bool)
        im = Image.new('L', (x1 - x0, y1 - y0), 0)
        d = ImageDraw.Draw(im)
        for o, holes in polys:
            d.polygon([(p[0] - x0, p[1] - y0) for p in map(px, o)], fill=255)
            for h in holes:
                d.polygon([(p[0] - x0, p[1] - y0) for p in map(px, h)], fill=0)
        return x0, y0, np.asarray(im) > 0

    gk = {g: K_SHAPE_STEPS[0] for g in gmembers}
    for step in range(len(K_SHAPE_STEPS)):
        count = np.zeros((H, W), np.uint8)
        masks = {}
        for g in gmembers:
            x0, y0, m = raster_group(g, gk[g])
            masks[g] = (x0, y0, m)
            if m.size:
                count[y0:y0 + m.shape[0], x0:x0 + m.shape[1]] += m
        bad = []
        for g, (x0, y0, m) in masks.items():
            if not m.size:
                continue
            sub = count[y0:y0 + m.shape[0], x0:x0 + m.shape[1]]
            hits_bld = int(((sub > 1) & m).sum())
            hits_road = int((car_mask[y0:y0 + m.shape[0], x0:x0 + m.shape[1]] & m).sum())
            if hits_bld > 2 or hits_road > 6:
                bad.append(g)
        print(f'squeeze pass {step}: {len(bad)} of {len(gmembers)} clusters in conflict')
        if not bad or step == len(K_SHAPE_STEPS) - 1:
            break
        for g in bad:
            gk[g] = K_SHAPE_STEPS[min(K_SHAPE_STEPS.index(gk[g]) + 1, len(K_SHAPE_STEPS) - 1)]
    bld_mask = count > 0
    sboundary = [sq(p) for p in boundary]

    def poly_mask(rings, holes=()):
        im = Image.new('L', (W, H), 0)
        d = ImageDraw.Draw(im)
        for r in rings:
            d.polygon([px(p) for p in r], fill=255)
        for r in holes:
            d.polygon([px(p) for p in r], fill=0)
        return np.asarray(im) > 0

    def cell(q):
        return int((q[0] - srect[0]) * GROUND_PX), int((q[1] - srect[1]) * GROUND_PX)

    def look_up(mask, q):
        ix, iy = cell(q)
        return 0 <= ix < W and 0 <= iy < H and bool(mask[iy, ix])

    play_mask = poly_mask([sboundary])
    play_m10 = dilate(play_mask, int(10 * GROUND_PX))
    play_m40 = dilate(play_mask, int(40 * GROUND_PX))

    # ---------------------------------------------------------- area masks (ground classes)
    area_polys = defaultdict(list)  # cls -> list of (outer, holes) squeezed
    pitches = []
    stadium = nsu_stadium(osm, pts_of)
    for wid, (t, refs) in osm.ways.items():
        cls = area_class(t)
        if cls and refs and refs[0] == refs[-1]:
            ring = pts_of(refs)
            if len(ring) > 3:
                area_polys[cls].append(([sq(p) for p in ring], []))
                if t.get('leisure') == 'pitch':
                    pitches.append(([sq(p) for p in geom.clean_ring(ring)], t.get('sport', '')))
    for rid, (t, _) in osm.rels.items():
        cls = area_class(t)
        if cls and t.get('type') == 'multipolygon':
            outers, inners = osm.rings(rid)
            hs = [[sq(p) for p in pts_of(i)] for i in inners]
            for o in outers:
                area_polys[cls].append(([sq(p) for p in pts_of(o)], hs))
                if t.get('leisure') == 'pitch':
                    pitches.append(([sq(p) for p in geom.clean_ring(pts_of(o))], t.get('sport', '')))
    masks_area = {}
    for cls in AREA_ORDER:
        polys = area_polys.get(cls, [])
        masks_area[cls] = poly_mask([o for o, _ in polys], [h for _, hs in polys for h in hs])

    all_paths = road_mask(set(ROAD_W), 2.0)
    foot_mask = road_mask(set(ROAD_W) - CAR_ROADS, 0.4)
    pad = int(3 * GROUND_PX)
    bpad = dilate(bld_mask, pad)

    # ---------------------------------------------------------- streets index (for "which side faces the street")
    streets = dress.SegIndex(40.0)
    for r in roads:
        if r['cls'] in MARKED | {'unclassified', 'residential', 'living_street', 'pedestrian'}:
            for a, b in zip(r['pts'], r['pts'][1:]):
                streets.add(a, b, r['cls'])

    def street_dist(p):
        return streets.dist(p, 120.0)

    # ---------------------------------------------------------- export buildings with their looks
    out_b, bwalls, residential = [], [], []
    entrances, balconies, roofprops, domes = [], [], [], []
    rng_b = random.Random(1961)
    stat = dict.fromkeys(('auto', 'auto_skip', 'hip', 'pitched', 'gabled', 'lost'), 0)
    lost_play = []
    def build_part(s, spec, seed, count, placed_ring=None):
        """One solid's look, roof and details: (b, bw, ents, balcs, rps). spec: the front spec to use (base for
        the random layout, late after it); count: whether this call writes the stats and the residential list."""
        st = stat if count else defaultdict(int)
        k = gk[s['gi']]
        if placed_ring is not None:
            o, hs = placed_ring, []
            full_o = o
        elif s.get('cut'):   # SUNC piece: the whole outline is placed, then clipped, so both pieces meet exactly
            full_o = place(s['cut']['src'], k)[0]
            o, hs = clip_half(full_o, SUNC_CUT_Z, s['cut']['half'] == 'high'), []
        elif s.get('ring'):   # No. 4/1 piece: the vertices of the placed outline that it takes (swap_link)
            full_o = place(s['ring']['src'], k)[0]
            o, hs = [full_o[i] for i in s['ring']['idx']], []
        else:
            o, hs = place(s, k)
            full_o = o
        verts, tris = geom.triangulate(o, hs)
        n_outer = len(o)
        rings = [list(range(n_outer))]
        off = n_outer
        for h in hs:
            rings.append(list(range(off, off + len(h))))
            off += len(h)
        base, top = s['hb']
        pt = s['parent']['tags']
        ring_out = [verts[i] for i in rings[0]]
        holes_out = [[verts[i] for i in r] for r in rings[1:]]
        area_sq = abs(geom.signed_area(ring_out)) - sum(abs(geom.signed_area(h)) for h in holes_out)
        lv = spec['levels'] if spec and 'levels' in spec else num(s['tags'].get('building:levels'))
        lv = int(lv) if lv else max(1, int(round((top - base - 0.8) / 3.0)))
        part = {'base': base, 'top': top, 'area': area_sq, 'n': len(ring_out), 'levels': lv,
                'round': style.round_part(ring_out, area_sq), 'osm': s['parent']['osm'] + s['osm']}
        look = style.building_look(s['tags'], pt, s['key'], part)
        look = style.apply_front(look, spec, part)  # no spec: unchanged
        n_tag = num(s['tags'].get('building:levels'))
        no_levels = not (spec and 'levels' in spec)  # a spec with levels has set its own count
        # hand-made landmarks keep their own look; dorm annexes too unless they have a spec
        manual = s['key'] in ('ngu_new', 'ngu_main', 'dom_uchenyh', 'yarche') or (s['key'] in ('dorm4', 'dorm5') and not spec)
        if (no_levels and n_tag and not manual and base < 0.2 and style.override(pt) is None
                and look['style'] in style.ROW_STYLES):
            # the OSM storey count sets the window rows and balconies; out-of-band floors stay as they were
            if style.floors_fit(look, part, int(n_tag)):
                style.apply_front(look, {'levels': int(n_tag)}, part)
                st['auto'] += 1
            else:
                st['auto_skip'] += 1
        if s['key'] == 'yarche':
            top = max(top, 5.0)
        if look.get('shifts') is not None:   # SUNC: pattern offsets per wall, the door, plain cut faces
            offs, gfs, plain = sunc_walls(full_o, ring_out, look['shifts'])
            look['wall_d'] = offs
            look['gf_edges'] = {**look.get('gf_edges', {}), **gfs}
            look['edge_codes'] = {**look.get('edge_codes', {}), **{i: (0, 0, 0) for i in plain}}
        ws = style.wall_styles(ring_out, holes_out, look)
        roof, rv, rt = look['roof'], None, None
        if roof == 'hip':
            # the address profile may pick the shape (gabled) and the slope; OSM tags are the default
            gabled = look.get('gabled', (s['tags'].get('roof:shape') or pt.get('roof:shape')) == 'gabled')
            pitch = look.get('pitch', 24.0)
            if gabled:
                hr, kind = pitched.roof(ring_out, top, True, holes_out, pitch), 'gabled'
            else:
                hr, kind = style.hip_roof(ring_out, top, pitch), 'hip'
                if hr is None:
                    hr, kind = pitched.roof(ring_out, top, False, holes_out, pitch), 'pitched'
            if hr:
                rv, rt, _ = hr
                st[kind] += 1
            else:
                roof = 'flat'
                st['lost'] += 1
                if s['play'] and count:
                    lost_play.append(f"{s['parent']['osm']} {pt.get('addr:street', '')} {pt.get('addr:housenumber', '')}".strip())
        if roof == 'dome':
            c = geom.centroid(ring_out)
            r = math.sqrt(max(area_sq, 1) / math.pi)
            dh = r * 0.9
            wall_top = max(base + 1.5, top - dh)
            domes.append({'p': r2(c), 'y': round(wall_top, 2), 'r': round(r, 2), 'h': round(top - wall_top, 2),
                          'col': look['dome'], 'flag': top > 35})
            top = wall_top
            roof = 'flat'
        addr = ''
        if pt.get('addr:street') and pt.get('addr:housenumber'):
            addr = f"{short_street(pt['addr:street'])}, {pt['addr:housenumber']}"
        b = {'v': [r2(p) for p in verts], 'rings': rings, 'tris': tris, 'base': base, 'top': round(top, 2),
             'cat': category(pt), 'key': s['key'], 'play': s['play'], 'name': pt.get('name', ''), 'addr': addr,
             'osm': s['parent']['osm'], 'kind': pt.get('building', 'yes'), 'a': look['arch'],
             'c': look['main'], 'c2': look['acc'], 'c3': look['plinth'], 'ws': ws,
             'f': [round(x, 2) for x in look['f']], 'roof': roof, 'seed': seed}
        if rv:
            b['rv'], b['rt'] = rv, rt
        if 'gable' in look:   # gable ends in this colour (akadem_world._gables)
            b['gc'] = look['gable']
        if 'bands' in look:  # written only when a profile sets it; otherwise the game keeps the arch default
            b['bands'] = look['bands']
        bw = {'ring': ring_out, 'edges': style.edge_list(ring_out),
              'lens': [math.dist(a, c) for a, c in style.edge_list(ring_out)], 'look': look, 'b': b, 'solid': s}
        ents, balcs, rps = [], [], []
        if (s['play'] or s['key']) and not s.get('quiet'):   # the glass link has no doors, balconies or props
            ents, balcs, rps = style.facade_details(b, look, ring_out, street_dist,
                                                    style.stable_rng(part['osm'] + 'details'))
            if s.get('cut') and s['cut'].get('half') == 'low':
                ents = []   # the wing had no door before the cut: the random door of the whole wall stays on the north part
            bw['ents'] = ents
            if count and look['arch'] in dress.RESIDENTIAL_ARCH and base < 0.5:
                residential.append({'ring': ring_out, 'ents': ents, 'arch': look['arch']})
        return b, bw, ents, balcs, rps

    # Every solid is first built from its base spec: the random layout (yards, trees, props, plates) reads these
    # entrances, balconies and colours, as the committed build did. A late solid is built again after the layout.
    late_slots, annex_fronts = [], []
    for s in solids:
        seed = round(rng_b.random(), 3)           # one draw per committed solid, as in HEAD
        b, bw, ents, balcs, rps = build_part(s, s['spec'], seed, True)
        out_b.append(b)
        bwalls.append(bw)
        if 'annex_front' in s:
            annex_fronts.append((s, b))
        if s.get('late') is not None or s.get('split') or s['osm'] == DORM_OSM:
            late_slots.append({'s': s, 'b': b, 'bw': bw, 'old_e': ents, 'e0': len(entrances), 'ne': len(ents),
                               'b0': len(balconies), 'nb': len(balcs), 'r0': len(roofprops), 'nr': len(rps),
                               'dorm': s['osm'] == DORM_OSM})
        entrances += ents
        balconies += balcs
        roofprops += rps
    print(f"FRONT_AUTO levels={stat['auto']} skipped_band={stat['auto_skip']}")
    print(f"ROOFS hip={stat['hip']} pitched={stat['pitched']} gabled={stat['gabled']} lost={stat['lost']} "
          f"lost_play={lost_play}")

    # ---------------------------------------------------------- bus stops, crossings
    def nearest_road(p, classes=CAR_ROADS):
        best = (math.inf, None, None)
        for r in roads:
            if r['cls'] not in classes:
                continue
            for a, b in zip(r['pts'], r['pts'][1:]):
                d = geom.seg_dist(p, a, b)
                if d < best[0]:
                    best = (d, r, (a, b))
        return best

    stops = []
    seen_stops = []
    ilyicha_stop = None
    for nid, t in osm.ntags.items():
        if not (t.get('highway') == 'bus_stop' or t.get('public_transport') == 'platform'):
            continue
        p = sq(proj(osm.nodes[nid]))
        if not (srect[0] <= p[0] <= srect[2] and srect[1] <= p[1] <= srect[3]):
            continue
        name = t.get('name', 'Остановка')
        if any(math.dist(p, q) < 12 and n == name for q, n in seen_stops):
            continue
        seen_stops.append((p, name))
        d, r, seg = nearest_road(p)
        yaw = 0.0
        if r is not None:
            a, b = seg
            dx, dz = b[0] - a[0], b[1] - a[1]
            ln = math.hypot(dx, dz) or 1
            nx, nz = -dz / ln, dx / ln
            # which side of the road is the platform on?
            side = 1 if (p[0] - a[0]) * nx + (p[1] - a[1]) * nz >= 0 else -1
            need = r['w'] / 2 + 2.5
            if d < need:
                p = (p[0] + nx * side * (need - d), p[1] + nz * side * (need - d))
            # shelter faces the road: its local +Z points away from the road
            yaw = math.degrees(math.atan2(nx * side, nz * side))
        stops.append({'p': r2(p), 'yaw': round(yaw, 1), 'name': name, 'key': name.startswith(KEY_STOP),
                      'play': geom.inside(p, sboundary)})
        if nid == '582920634':  # the photographed platform, across the road from the hotel
            ilyicha_stop = stops[-1]

    road_data = [{'cls': r['cls'], 'w': r['w'], 'pts': [r2(p) for p in r['pts']], 'name': r['name'],
                  'oneway': r['oneway'], 'mark': r['cls'] in MARKED and not r['oneway']} for r in roads]
    layout = RoadLayout(road_data)
    crossing_nodes = []
    for nid, t in osm.ntags.items():
        if t.get('highway') != 'crossing' and t.get('crossing') is None:
            continue
        if t.get('crossing') in ('no', 'informal', 'unmarked'):
            continue
        crossing_nodes.append(r2(sq(proj(osm.nodes[nid]))))
    crossings = layout.crossings(crossing_nodes)
    layout.trim(crossings)

    # ---------------------------------------------------------- dressing: yards, streets, signs
    class Ctx:
        pass
    ctx = Ctx()
    ctx.rng = random.Random(20261219)
    ctx.W, ctx.H, ctx.PX, ctx.srect = W, H, GROUND_PX, srect
    ctx.cell = cell
    ctx.bld, ctx.bld_far, ctx.car = bld_mask, dilate(bld_mask, int(7 * GROUND_PX)), car_mask
    ctx.paths_tight, ctx.paths_wide, ctx.area = foot_mask, all_paths, masks_area
    ctx.in_play = lambda q: look_up(play_mask, q)
    ctx.in_play_margin = lambda q, m=40: look_up(play_m40, q)
    dr = dress.Dresser(ctx)
    # one record per OSM outline (its biggest piece) for plates and names
    parents = {}
    for bw in bwalls:
        par = id(bw['solid']['parent'])
        if par not in parents or abs(geom.signed_area(bw['ring'])) > abs(geom.signed_area(parents[par]['bw']['ring'])):
            pt = bw['solid']['parent']['tags']
            addr = None
            if pt.get('addr:street') and pt.get('addr:housenumber'):
                addr = (short_street(pt['addr:street']), pt['addr:housenumber'])
            parents[par] = {'bw': bw, 'addr': addr, 'arch': bw['look']['arch'], 'name': pt.get('name', ''),
                            'tags': pt}
    fronts = landmark_signs(dr, bwalls, parents.values(), entrances, street_dist)
    for s in stops:  # keep shelters clear
        dr.mark(tuple(s['p']), 3.0)
    for e in entrances:
        dr.mark((e[0], e[1]), 2.0)
    dr.courts(pitches)
    osm_play_nodes = [sq(proj(osm.nodes[nid])) for nid, t in osm.ntags.items() if t.get('leisure') == 'playground']
    dr.playgrounds([o for o, _ in area_polys.get('playground', [])], osm_play_nodes, residential)
    dr.parking([o for o, _ in area_polys.get('parking', [])],
               [r for r in roads if r['cls'] == 'service' and r['w'] <= 4.0])
    dr.lamps(roads, crossings)
    dr.yards(residential)
    dr.snowdrifts()

    # shop signs from OSM points and shop buildings
    edge_index = dress.SegIndex(30.0)
    for bi, bw in enumerate(bwalls):
        if bw['b']['play'] or bw['b']['key']:
            for ei, (a, b) in enumerate(bw['edges']):
                edge_index.add(a, b, (bi, ei))
    pois = []
    for nid, t in osm.ntags.items():
        if t.get('name') or t.get('shop') or t.get('amenity') == 'pharmacy':
            pois.append((sq(proj(osm.nodes[nid])), t))
    for wid, (t, refs) in osm.ways.items():
        if 'building' in t and (t.get('shop') or t.get('amenity')) and t.get('name'):
            ring = pts_of(refs)
            if len(ring) > 2:
                pois.append((sq(geom.centroid(ring)), t))
    dr.shop_signs(pois, bwalls, edge_index, street_dist)

    # address plates (one set per outline, on its biggest piece)
    dr.plates(parents.values(), street_dist)

    # ---------------------------------------------------------- ground texture
    ground = Image.new('RGB', (W, H), GROUND['base'])
    gd = ImageDraw.Draw(ground)
    outer_forest = ~play_m10 & ~ctx.bld_far & ~all_paths & ~masks_area['parking'] & ~masks_area['water'] & \
        ~masks_area['construction'] & ~masks_area['pitch'] & ~masks_area['paved']
    for cls in AREA_ORDER:
        m = masks_area[cls] | (outer_forest if cls == 'forest' else False)
        ground.paste(GROUND[cls], (0, 0, W, H), Image.fromarray((m * 255).astype(np.uint8)))
    extra = defaultdict(lambda: Image.new('L', (W, H), 0))
    for cls, ring in dr.extra_paint:
        ImageDraw.Draw(extra[cls]).polygon([px(p) for p in ring], fill=255)
    for cls, m in extra.items():
        ground.paste(GROUND[cls], (0, 0, W, H), m)
        masks_area[cls] = masks_area.get(cls, np.zeros((H, W), bool)) | (np.asarray(m) > 0)
    if 'plaza' in extra:  # stone slabs: a 2 m checker in front of the landmarks
        yy, xx = np.mgrid[0:H, 0:W]
        chk = (((xx // int(2 * GROUND_PX)) + (yy // int(2 * GROUND_PX))) % 2).astype(bool)
        sel = (np.asarray(extra['plaza']) > 0) & chk
        a = np.asarray(ground).copy()
        a[sel] = np.clip(a[sel].astype(np.int16) + 9, 0, 255).astype(np.uint8)
        ground = Image.fromarray(a)
    if stadium:
        stadium_ground(stadium, ground, px)
    # soft snow noise so large fields are not flat
    arr = np.asarray(ground).astype(np.int16)
    rs = np.random.default_rng(5)
    low = np.asarray(Image.fromarray((rs.random((H // 16 + 1, W // 16 + 1)) * 255).astype(np.uint8))
                     .resize((W, H), Image.BICUBIC)).astype(np.int16) - 128
    arr += (low // 22)[..., None] + rs.integers(-2, 3, (H, W, 1), dtype=np.int16)
    ground = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    ground.save(OUT_DIR / 'ground.png', optimize=True)

    # ---------------------------------------------------------- trees: forest, yards, alleys, bushes
    rng = random.Random(20261219)
    blocked = all_paths | car_mask | masks_area['parking'] | masks_area['pitch'] | masks_area['playground'] | \
        masks_area['paved'] | masks_area['construction'] | masks_area['water'] | bpad | dr.occ
    if 'ice' in masks_area:
        blocked |= masks_area['ice']
    forest = masks_area['forest'] | outer_forest
    trees = []

    def add_tree(p, kind, scale):
        trees.extend([round(p[0], 2), round(p[1], 2), kind, round(scale, 2), int(look_up(play_m10, p))])

    def forest_kind():
        r = rng.random()
        return 0 if r < 0.5 else 1 if r < 0.68 else 2 if r < 0.76 else 3

    def yard_kind():
        r = rng.random()
        return 3 if r < 0.42 else 1 if r < 0.62 else 0 if r < 0.76 else 2 if r < 0.9 else 4

    SCALE = {0: (0.8, 1.15), 1: (0.8, 1.2), 2: (0.75, 1.3), 3: (0.8, 1.3), 4: (0.8, 1.4)}
    for spacing, mask, chance, kind_fn in ((6.0, forest, 0.85, forest_kind),
                                           (8.5, ~forest & play_m40, 0.5, yard_kind)):
        z = srect[1] + spacing / 2
        while z < srect[3]:
            x = srect[0] + spacing / 2
            while x < srect[2]:
                p = (x + rng.uniform(-0.45, 0.45) * spacing, z + rng.uniform(-0.45, 0.45) * spacing)
                ix, iy = cell(p)
                if 0 <= ix < W and 0 <= iy < H and mask[iy, ix] and not blocked[iy, ix] and rng.random() < chance:
                    kd = kind_fn()
                    add_tree(p, kd, rng.uniform(*SCALE[kd]))
                x += spacing
            z += spacing
    # alleys along the streets of the play area
    for r in roads:
        if r['cls'] not in MARKED | {'unclassified', 'residential', 'living_street'}:
            continue
        acc = rng.uniform(0, 9)
        for a, b in zip(r['pts'], r['pts'][1:]):
            L = math.dist(a, b)
            if L < 0.1:
                continue
            d = ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
            n = (-d[1], d[0])
            t = acc
            while t < L:
                for side in (-1, 1):
                    off = r['w'] / 2 + rng.uniform(3.4, 5.0)
                    p = (a[0] + d[0] * t + n[0] * off * side, a[1] + d[1] * t + n[1] * off * side)
                    ix, iy = cell(p)
                    if 0 <= ix < W and 0 <= iy < H and play_m40[iy, ix] and not blocked[iy, ix] \
                            and rng.random() < 0.55:
                        kd = 3 if rng.random() < 0.55 else (1 if rng.random() < 0.55 else 2)
                        add_tree(p, kd, rng.uniform(*SCALE[kd]))
                t += 9.0
            acc = t - L
    # bushes under the windows: the committed walls (the late geometry comes after the layout)
    for bw in bwalls:
        if not bw['b']['play'] or bw['look']['arch'] in ('garage', 'utility', 'kiosk') or bw['b']['base'] > 0.5:
            continue
        for (a, b), L in zip(bw['edges'], bw['lens']):
            if L < 8:
                continue
            d = ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
            n = (d[1], -d[0])
            t = rng.uniform(1.5, 4)
            while t < L - 1.5:
                p = (a[0] + d[0] * t + n[0] * 2.0, a[1] + d[1] * t + n[1] * 2.0)
                ix, iy = cell(p)
                if 0 <= ix < W and 0 <= iy < H and not (all_paths[iy, ix] or car_mask[iy, ix] or dr.occ[iy, ix]
                                                         or bld_mask[iy, ix]) and rng.random() < 0.35:
                    trees.extend([round(p[0], 2), round(p[1], 2), 4, round(rng.uniform(0.7, 1.2), 2), 0])
                t += rng.uniform(4.5, 8)

    # ---------------------------------------------------------- late fronts (LATE profiles)
    # The random layout is done (it read the committed look, see style.OVERRIDES_BASE). Now the late pass builds the
    # new geometry: the new look and heights of the late solids, SUNC No. 4 cut into two pieces, and the new
    # dormitory as a solid of its own. Each record is swapped with its entrances, balconies and roof props, and the
    # plates are placed. Then the trees and props that the new porches, balconies and door approaches cover are
    # taken out. No random numbers here: the late seeds are the committed ones.
    style.set_late_pass(True)
    for L in late_slots:
        s = L['s']
        ov = style.override(s['parent']['tags'])
        if ov and not s['part'] and s.get('split') != 'cut':   # SUNC's pieces set their own tops
            s['hb'] = (0.0, round(ov['levels'] * ov['floor'] + 0.8, 2))

    late_new = set()   # osm ids of the records that the late pass adds or cuts

    def swap_dorm(L):
        """The dormitory next to 4/3 (OSM w1490936878, no tags). The committed block of the same outline (6.8 m) is
        replaced by it, not added beside it: one solid, one record, its own doors, balconies and roof props."""
        src = L['s']
        tags = {**src['tags'], 'nsu:block': 'dorm_brick'}   # no building tag in OSM: the look is style.OVERRIDES
        dorm = {**src, 'tags': tags, 'part': False, 'split': False, 'late': None}
        dorm['parent'] = dorm
        ov = style.override(tags)
        dorm['hb'] = (0.0, round(ov['levels'] * ov['floor'] + 0.8, 2))
        seed = round(random.Random(1490936878).random(), 3)
        _, _, ents, balcs, rps = build_part(dorm, None, seed, False)
        ring, holes = place(dorm, gk[dorm['gi']])
        assert len(ring) == 8 and not holes
        # The court face runs from v7 to v6. Insert the three new exterior walls in place of part of that face.
        a, d = ring[7], geom.direction(ring[7], ring[6])
        wing = [geom.along(a, d, 74), geom.along(a, d, 74, 7),
                geom.along(a, d, 52, 7), geom.along(a, d, 52)]
        b, bw, _, _, _ = build_part({**dorm, 'quiet': True}, None, seed, False,
                                    placed_ring=ring[:7] + wing + ring[7:])
        bw['ents'] = ents
        b['dorm_wing_edge'] = 8   # new entrance on this face; the old west wall remains at edge 10
        i = next(i for i, x in enumerate(out_b) if x is L['b'])   # the three lists are kept in step
        assert solids[i] is src and bwalls[i] is L['bw']
        solids[i] = dorm
        L['b'].clear()
        L['b'].update(b)
        L['bw'].clear()
        L['bw'].update(bw)
        swap_entries(entrances, L['old_e'], ents)
        balconies[L['b0']:L['b0'] + L['nb']] = balcs
        roofprops[L['r0']:L['r0'] + L['nr']] = rps
        late_new.add(DORM_OSM)
        print(f"LATE dorm {DORM_OSM} top={dorm['hb'][1]} ents={len(ents)} balconies={len(balcs)}")

    def swap_sunc(L):
        """SUNC No. 4: the committed solid becomes the north block and the west wing, both as in the late look."""
        src = L['s']
        pieces = [{**src, 'cut': {'half': h, 'src': src, 'lead': h == 'high'}, 'hb': (0.0, SUNC_TOPS[h]),
                   'split': False} for h in ('high', 'low')]
        res = [build_part(p, None, L['b']['seed'], False) for p in pieces]
        i = next(i for i, x in enumerate(out_b) if x is L['b'])   # the three lists are kept in step
        assert solids[i] is src and bwalls[i] is L['bw']
        solids[i:i + 1] = pieces
        out_b[i:i + 1] = [r[0] for r in res]
        bwalls[i:i + 1] = [r[1] for r in res]
        swap_entries(entrances, L['old_e'], [e for r in res for e in r[2]])
        balconies[L['b0']:L['b0'] + L['nb']] = [x for r in res for x in r[3]]
        roofprops[L['r0']:L['r0'] + L['nr']] = [x for r in res for x in r[4]]
        late_new.add(src['osm'])

    def swap_link(L):
        """No. 4/1: the main block, the south wing and the one-storey glass link between them. The main block keeps
        the record of the committed solid (L['b']) and the base wall (L['bw'], for the plate)."""
        src = L['s']
        n = len(src['outer'])
        assert n == 34, n   # the outline as the photos were read: the link is v11, v12, v19, v20
        main_i = list(range(20, n)) + list(range(0, 12))
        wing_i = list(range(12, 20))
        link_i = [11, 12, 19, 20]
        late = src['late']
        extras = [{'ring': {'src': src, 'idx': main_i}, 'hb': src['hb']},
                  {'ring': {'src': src, 'idx': wing_i}, 'hb': src['hb']},
                  {'ring': {'src': src, 'idx': link_i}, 'hb': (0.0, LINK_TOP), 'quiet': True}]
        specs = [piece_spec(late, main_i, n), piece_spec(late, wing_i, n), link_spec(link_i, n)]
        pieces = [{**src, **x, 'split': False} for x in extras]
        # the doors and balconies are drawn for the whole block, as accepted, and then handed to the piece whose wall
        # they stand on; the glass link takes none
        whole = build_part(src, late, L['b']['seed'], False)
        res = [build_part(p, sp, L['b']['seed'], False) for p, sp in zip(pieces, specs)]
        i = next(i for i, x in enumerate(out_b) if x is L['b'])   # the three lists are kept in step
        assert solids[i] is src and bwalls[i] is L['bw']

        def owner(q):
            return min(range(3), key=lambda k: min(geom.seg_dist(q, a, c) for a, c in res[k][1]['edges']))

        ents_by, balc_by = [[], [], []], [[], [], []]
        for e in whole[2]:
            ents_by[owner((e[0], e[1]))].append(e)
        flat = whole[3]
        for j in range(0, len(flat), 5):
            balc_by[owner((flat[j], flat[j + 2]))] += flat[j:j + 5]
        ents_by[2], balc_by[2] = [], []
        for k in range(3):
            res[k][1]['ents'] = ents_by[k]
        L['b'].clear()
        L['b'].update(res[0][0])
        solids[i:i + 1] = pieces
        out_b[i:i + 1] = [L['b'], res[1][0], res[2][0]]
        bwalls[i:i + 1] = [res[0][1], res[1][1], res[2][1]]
        # sign requests name their walls by the outline's edges: each one moves to the piece that owns its first
        # edge with the same edge number (the piece edge starts at the same vertex); requests on the link are dropped
        maps = [{e: j for j, e in enumerate(piece_edges(idx, n)) if e is not None} for idx in (main_i, wing_i, link_i)]
        recs = [L['b'], res[1][0], res[2][0]]
        kept = []
        for r in dr.sign_requests:
            if r[0] is not L['b']:
                kept.append(r)
                continue
            k = next((k for ei, _ in r[1] for k in range(3) if ei in maps[k]), None)
            if k is None or k == 2:
                continue
            kept.append((recs[k], [(maps[k][ei], u) for ei, u in r[1] if ei in maps[k]]) + tuple(r[2:]))
        dr.sign_requests = kept
        ents = [e for g in ents_by for e in g] + [e for e in L['old_e'] if fake_door(e)]
        swap_entries(entrances, L['old_e'], ents)
        balconies[L['b0']:L['b0'] + L['nb']] = [x for g in balc_by for x in g]
        pipes = [[x, pipe_y(L['b'], x, z), z, 0.0, 3] for x, z, _ in late.get('pipes', [])]
        roofprops[L['r0']:L['r0'] + L['nr']] = list(whole[4]) + pipes
        late_new.add(src['osm'])

    def place_plate(s, L):
        """The address plate of a late solid: it takes the place of the request on its edge (see below)."""
        if s.get('plate'):
            pl = s['plate']
            pt = s['parent']['tags']
            text = f"{pt['addr:housenumber']}\n{short_street(pt['addr:street'])}"
            # two address plates per house (one per street side). The late plate takes the place of the request
            # that starts on its edge (else the second one); the other plate keeps its place, off that edge.
            mine = [r for r in dr.sign_requests if r[0] is L['b'] and r[-1] == 'plate']
            gone = next((r for r in mine if r[1] and r[1][0][0] == pl['edge']), mine[-1] if mine else None)
            dr.sign_requests = [r for r in dr.sign_requests if r is not gone]
            dr.sign_requests = [(r[0], [c for c in r[1] if c[0] != pl['edge']]) + r[2:]
                                if (r[0] is L['b'] and r[-1] == 'plate') else r
                                for r in dr.sign_requests]
            # h: optional, a plate between two rows of a brick wall is shorter than the default 0.55 m
            dr.add_sign(L['bw']['edges'][pl['edge']], pl['u'], pl['y'], 0.95, pl.get('h', 0.55), text, '#1F4E8C', '#FFFFFF', 'plate')

    upper_parts = []
    for L in reversed(late_slots):   # last first: the earlier list indices stay valid
        s = L['s']
        if L['dorm']:
            swap_dorm(L)
            continue
        if s.get('split') == 'cut':
            swap_sunc(L)
            continue
        if s.get('split') == 'link':
            place_plate(s, L)   # first: it finds its request by the committed record, then swap_link moves the rest
            swap_link(L)
            continue
        late = s['late']
        keep = bool(late.pop('keep', False))   # the layout's doors, balconies and props stay
        top = late.pop('top', s['hb'][1])
        upper = late.pop('upper', None)
        drawn = {**s, 'hb': (s['hb'][0], top)}
        b2, bw2, ents2, balcs2, rps2 = build_part(drawn, late, L['b']['seed'], False)
        # the three fake doors of the random layout stay until dorm_annexes drops them: their granny spawn spots stay
        ents2 = list(ents2) + [e for e in L['old_e'] if fake_door(e)]
        if keep:
            ents2 = list(L['old_e'])
            balcs2 = balconies[L['b0']:L['b0'] + L['nb']]
            rps2 = roofprops[L['r0']:L['r0'] + L['nr']]
        L['b'].clear()
        L['b'].update(b2)
        L['bw']['look'] = bw2['look']
        L['bw']['ents'] = ents2
        swap_entries(entrances, L['old_e'], ents2)   # by identity: landmark_signs has moved the list since
        balconies[L['b0']:L['b0'] + L['nb']] = balcs2
        # roof pipes (kind 3, roof_3 in akadem_kit.gd): exact points from the photos, see front_campus.LATE
        rps2 = list(rps2) + [[x, pipe_y(b2, x, z), z, 0.0, 3] for x, z, _ in s['late'].get('pipes', [])]
        roofprops[L['r0']:L['r0'] + L['nr']] = rps2
        place_plate(s, L)
        if upper:
            # The canteen's rectangular roof storey is inset from the already squeezed footprint.
            inset, height = upper['inset'], upper['height']
            x0, z0, x1, z1 = geom.bbox(bw2['ring'])
            ring = [(x1 - inset, z0 + inset), (x1 - inset, z1 - inset),
                    (x0 + inset, z1 - inset), (x0 + inset, z0 + inset)]
            upper_solid = {**drawn, 'hb': (top, top + height), 'quiet': True}
            upper_spec = {k: v for k, v in upper.items() if k not in ('inset', 'height')}
            b_upper, _, _, _, _ = build_part(upper_solid, upper_spec, b2['seed'], False, placed_ring=ring)
            upper_parts.append(b_upper)
    # blue stars (kit roof_4, yaw = the wall's normal): on the east wall of the SUNC north block and on the north
    # wall of 4/3 (owner's photos, 29.12.2026)
    # centre 0.35 m out along the normal of each wall (yaw 86.7: +X; yaw -161.4: -Z): the star stands in front
    # same points as facade.gdshader STAR_1 and STAR_2 (the wall under a star has no windows)
    roofprops += [[-298.72, 16.3, -403.18, 86.7, 4], [-234.16, 8.5, -438.83, -161.4, 4]]
    # Short red vents along the street edge of the annex at Ильича, 21 (roof_5).
    roofprops += [[x, 3.8, z, -140.7, 5] for x, z in
                  [(-175.94, -169.87), (-174.93, -170.69), (-173.93, -171.52),
                   (-172.92, -172.34), (-171.91, -173.16), (-170.91, -173.99)]]
    walls_now = dress.DetailWalls(out_b)
    late_osm = {L['b']['osm'] for L in late_slots} | late_new
    cover = []
    for e in entrances:
        w = walls_now.wall_at(e[:2], e[2], e[3], e[3] + 0.09)
        if w and w[0]['osm'] in late_osm and not fake_door(e):
            cover.append(dress.canopy_box(e, include_porch=True))
    for j in range(0, len(balconies), 5):
        bal = balconies[j:j + 5]
        w = walls_now.wall_at((bal[0], bal[2]), bal[3], bal[1] - 0.14, bal[1] + 2.2)
        if w and w[0]['osm'] in late_osm:
            cover.append(dress.balcony_box(bal))
    taken = prune_covered(trees, dr.props, cover)
    print(f"LATE solids={len(late_slots)} boxes={len(cover)} trees_taken={taken['trees']} props_taken={taken['props']}")

    # ---------------------------------------------------------- labels (debug overlay, L key)
    labels = []
    key_labels = set()
    by_parent = defaultdict(list)
    for s, b in zip(solids, out_b):
        by_parent[id(s['parent'])].append((s, b))
    for items in by_parent.values():
        s, b = items[0]
        if not b['play'] and not b['key']:
            continue
        allv = [p for _, bb in items for p in bb['v']]
        c = (sum(p[0] for p in allv) / len(allv), sum(p[1] for p in allv) / len(allv))
        top = max(bb['top'] for _, bb in items)
        title = next((t for k, t, _ in KEY_BUILDINGS if k == b['key']), '')
        if b['key'] and b['key'] != 'tsvetnoy':
            if b['key'] in key_labels:  # landmark split into several outlines: one label for all
                continue
            kv = [p for bb in out_b if bb['key'] == b['key'] for p in bb['v']]
            kc = (sum(p[0] for p in kv) / len(kv), sum(p[1] for p in kv) / len(kv))
            ktop = max(bb['top'] for bb in out_b if bb['key'] == b['key'])
            key_labels.add(b['key'])
            text = title + (f"\n{b['addr']}" if b['addr'] else '')
            labels.append({'p': r2(kc), 'y': round(ktop + 6, 1), 'text': text, 'kind': 'key', 'key': b['key']})
        elif b['name'] or b['addr']:
            text = '\n'.join(x for x in (b['name'], b['addr']) if x)
            labels.append({'p': r2(c), 'y': round(top + 2.5, 1), 'text': text,
                           'kind': 'tsvetnoy' if b['key'] == 'tsvetnoy' else 'building'})

    street_labels = []
    by_name = defaultdict(list)
    for r in roads:
        if r['name'] and r['cls'] in CAR_ROADS | {'pedestrian'}:
            by_name[r['name']].append(r)
    for name, rs in by_name.items():
        placed = []
        for r in sorted(rs, key=lambda r: -sum(math.dist(a, b) for a, b in zip(r['pts'], r['pts'][1:]))):
            acc = 0.0
            for a, b in zip(r['pts'], r['pts'][1:]):
                seg = math.dist(a, b)
                t = 40.0 - acc
                while t < seg:
                    p = (a[0] + (b[0] - a[0]) * t / seg, a[1] + (b[1] - a[1]) * t / seg)
                    if geom.inside(p, sboundary) and all(math.dist(p, q) > 130 for q in placed):
                        placed.append(p)
                        street_labels.append({'p': r2(p), 'y': 3.2, 'text': short_street(name), 'kind': 'street'})
                    t += 40.0
                acc = (acc + seg) % 40.0 if seg < 40 else 0.0
    labels += street_labels
    # construction sites: OSM may lag behind (e.g. NSU campus buildings opened in 2026)
    built = [b for b in out_b if b['osm'] == 'w1490936878']   # the dormitory on the site is built: no label
    for o, _ in area_polys.get('construction', []):
        c = geom.centroid(o)
        if any(geom.inside(b['v'][i], o) for b in built for i in b['rings'][0][:3]):
            continue   # the site around a finished building: its label is a lie now
        if geom.inside(c, sboundary) and abs(geom.signed_area(o)) > 800:
            labels.append({'p': r2(c), 'y': 6.0, 'text': 'Стройплощадка по OSM\n(уточнить, что там сейчас)',
                           'kind': 'building'})

    # ---------------------------------------------------------- key points & spawn
    def centre_of(key):
        pts = [p for b in out_b if b['key'] == key for p in b['v']]
        return (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)) if pts else None

    def key_mask(key):
        im = Image.new('L', (W, H), 0)
        d = ImageDraw.Draw(im)
        for b in out_b:
            if b['key'] == key:
                d.polygon([px(b['v'][i]) for i in b['rings'][0]], fill=255)
        return np.asarray(im) > 0

    def street_view(name_part):
        """Stand on the pavement of a named street and look along it (for the Цветной проезд houses)."""
        rs = [r for r in roads if name_part in r['name']]
        if not rs:
            return None
        r = max(rs, key=lambda r: sum(math.dist(a, b) for a, b in zip(r['pts'], r['pts'][1:])))
        pts = r['pts']
        total = sum(math.dist(a, b) for a, b in zip(pts, pts[1:]))

        def at(f):
            want = total * f
            for a, b in zip(pts, pts[1:]):
                L = math.dist(a, b)
                if want <= L and L > 0:
                    t = want / L
                    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t), ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
                want -= L
            return pts[-1], (1.0, 0.0)
        for f in (0.3, 0.25, 0.35, 0.2, 0.4):
            (x, z), d = at(f)
            for side in (1, -1):
                off = r['w'] / 2 + 2.2
                q = (x - d[1] * off * side, z + d[0] * off * side)
                ix, iy = cell(q)
                if 0 <= ix < W and 0 <= iy < H and not bpad[iy, ix] and not dr.occ[iy, ix] \
                        and geom.inside(q, sboundary):
                    look, _ = at(min(1.0, f + 0.4))
                    return q, look
        return None

    def stand_point(key):
        """Open ground near the landmark with a clear line of sight to it; prefers footpaths."""
        c = centre_of(key)
        if c is None:
            return None
        if key == 'tsvetnoy':
            sv = street_view('Цветной')
            if sv:
                return sv
        km = key_mask(key)
        others = bld_mask & ~km
        tallest = max(b['top'] for b in out_b if b['key'] == key)
        ideal = min(40.0, max(14.0, tallest * 0.9))

        def clear_view(q, target):
            steps = int(math.dist(q, target) * GROUND_PX)
            for k in range(steps):
                t = k / max(steps, 1)
                jx, jy = cell((q[0] + (target[0] - q[0]) * t, q[1] + (target[1] - q[1]) * t))
                if km[jy, jx]:
                    return True
                if others[jy, jx]:
                    return False
            return True

        if key in fronts:
            # stand in front of the sign / main door so the landmark reads at once
            (fx, fz), n, L = fronts[key]
            t = (-n[1], n[0])
            fd = max(ideal, 22.0)
            for dist in (fd, fd * 0.8, fd * 1.25, fd * 0.6, fd * 1.5, 10.0):
                for side in (0.0, 4.0, -4.0, 8.0, -8.0):
                    q = (fx + n[0] * dist + t[0] * side, fz + n[1] * dist + t[1] * side)
                    ix, iy = cell(q)
                    if not (0 <= ix < W and 0 <= iy < H) or bpad[iy, ix] or dr.occ[iy, ix] or \
                            not geom.inside(q, sboundary):
                        continue
                    if clear_view(q, (fx, fz)):
                        return q, (fx, fz)
        best = None
        for b in out_b:
            if b['key'] != key:
                continue
            for i in b['rings'][0]:
                v = b['v'][i]
                out = (v[0] - c[0], v[1] - c[1])
                ln = math.hypot(*out) or 1
                for dist in (10, 16, 24, 32, 42):
                    q = (v[0] + out[0] / ln * dist, v[1] + out[1] / ln * dist)
                    ix, iy = cell(q)
                    if not (0 <= ix < W and 0 <= iy < H) or bpad[iy, ix] or dr.occ[iy, ix] or \
                            not geom.inside(q, sboundary):
                        continue
                    # walk towards the building centre until we touch it; any other house blocks the view
                    if not clear_view(q, c):
                        continue
                    on_path = all_paths[iy, ix] and not car_mask[iy, ix]
                    score = 3 * on_path + 2 * (not forest[iy, ix]) + car_mask[iy, ix] - 0.08 * abs(dist - ideal)
                    if best is None or score > best[0]:
                        best = (score, q)
        return (best[1] if best else (c[0], c[1] + 30)), c

    keypoints = []
    tsv_stops = [s for s in stops if s['key']]
    if tsv_stops:
        c = (sum(s['p'][0] for s in tsv_stops) / len(tsv_stops), sum(s['p'][1] for s in tsv_stops) / len(tsv_stops))
        keypoints.append({'id': 'tsvetnoy_stop', 'name': 'Остановка «Цветной проезд»', 'p': r2(c), 'look': r2(c),
                          'beacon': r2(c)})
    for key, title, _ in KEY_BUILDINGS:
        c = centre_of(key)
        if c is None:
            print(f'WARNING: landmark {key} not found')
            continue
        sp, look = stand_point(key)
        keypoints.append({'id': key, 'name': title if key != 'tsvetnoy' else 'Дома на Цветном проезде',
                          'p': r2(sp), 'look': r2(look), 'beacon': r2(c)})
    # stop markers stand slightly off the shelter
    for kp in keypoints:
        if kp['id'] == 'tsvetnoy_stop':
            s0 = tsv_stops[0]
            a = math.radians(s0['yaw'])
            kp['p'] = r2((s0['p'][0] - math.sin(a) * 7, s0['p'][1] - math.cos(a) * 7))
            kp['look'] = s0['p']
            kp['beacon'] = s0['p']

    # spawn: Жемчужная x Университетский (as in IDEAS.md), else the Цветной проезд stop
    spawn = None
    names = {}
    for r in roads:
        names.setdefault(r['name'], []).append(r)
    zh = [r for n, rs in names.items() if 'Жемчужная' in n for r in rs]
    un = [r for n, rs in names.items() if 'Университетский' in n for r in rs]
    best = (math.inf, None)
    for r1 in zh:
        for p in r1['pts']:
            for r2_ in un:
                for a, b in zip(r2_['pts'], r2_['pts'][1:]):
                    d = geom.seg_dist(p, a, b)
                    if d < best[0]:
                        best = (d, p)
    if best[1] is not None and best[0] < 5 and geom.inside(best[1], sboundary):
        spawn = best[1]
    if spawn is None:
        spawn = tuple(keypoints[0]['p'])
    target = next((k for k in keypoints if k['id'] == 'tsvetnoy_stop'), keypoints[0])
    yaw = math.degrees(math.atan2(-(target['p'][0] - spawn[0]), -(target['p'][1] - spawn[1])))
    keypoints.insert(0, {'id': 'spawn', 'name': 'Старт: Жемчужная × Университетский', 'p': r2(spawn),
                         'look': target['p'], 'beacon': r2(spawn)})
    # clear trees and props right around the teleport spots
    kept = []
    for i in range(0, len(trees), 5):
        if all(math.dist((trees[i], trees[i + 1]), k['p']) > 6.0 for k in keypoints):
            kept += trees[i:i + 5]
    trees = kept
    for model, arr in dr.props.items():
        keep = []
        for i in range(0, len(arr), 5):
            if all(math.dist((arr[i], arr[i + 1]), k['p']) > 3.0 for k in keypoints):
                keep += arr[i:i + 5]
        dr.props[model] = keep

    # ---------------------------------------------------------- game: route, spawn spots, store, car, escape road
    taken = bpad | dr.occ
    game = game_layout(keypoints, fronts, entrances, dr.props, trees, roads, out_b, sboundary,
                        srect, lambda q: not look_up(taken, q), lambda q: not look_up(bld_mask, q), centre_of)
    print(f"GAME route={[w['id'] for w in game['route']]} spots={len(game['spots']) // 4} "
          f"escape={len(game['escape'])} pts, {game['escape_len']:.0f} m, car={game['car']}")

    # The dormitory extension is built after layout. Only its footprint and 1.5 m from its three exposed walls
    # are cleared; this does not feed back into route/spot generation.
    for b in out_b:
        if 'dorm_wing_edge' not in b:
            continue
        edge = b['dorm_wing_edge']
        wing = b['v'][edge - 1:edge + 3]
        trees = clear_dorm_wing(trees, wing)

    # Replace the visuals of surviving lamps only. The original positions are used for all layout decisions.
    if dr.ilyicha_lamps:
        lamps, other, yellow = dr.props['street_lamp'], [], []
        for i in range(0, len(lamps), 5):
            target = yellow if tuple(lamps[i:i + 2]) in dr.ilyicha_lamps else other
            target.extend(lamps[i:i + 5])
        dr.props['street_lamp'] = other
        dr.props['kit:lamp_ilyicha'] = yellow
    if ilyicha_stop is not None:
        ilyicha_stop['shelter'] = 'ilyicha'
    out_b.extend(upper_parts)

    # ---------------------------------------------------------- write
    data = {
        'version': 2,
        'generated': time.strftime('%Y-%m-%d %H:%M'),
        'osm_fetched': fetched,
        'attribution': 'Map data © OpenStreetMap contributors, ODbL',
        'origin_latlon': [round(lat0, 7), round(lon0, 7)],
        'k_pos': K_POS, 'k_shape': list(K_SHAPE_STEPS),
        'ground': {'texture': 'res://data/akadem/ground.png', 'rect': [round(v, 2) for v in srect],
                   'color': list(GROUND['base'])},
        'boundary': [r2(p) for p in sboundary],
        'spawn': {'p': r2(spawn), 'yaw_deg': round(yaw, 1)},
        'keypoints': keypoints,
        'buildings': out_b,
        'domes': domes,
        'entrances': entrances,
        'balconies': balconies,
        'roofprops': roofprops,
        'roads': road_data,
        'junctions': layout.patches,
        'crossings': crossings,
        'stops': stops,
        'props': dict(dr.props),
        'rinks': dr.rinks,
        'signs': dr.signs,
        'labels': labels,
        'trees': trees,
        'game': game,
    }
    # Mission 6 was aligned against the saved (7 decimal places) projection.
    scientists_house(data, Proj(*data['origin_latlon']), cache)
    if stadium:
        open_stadium(data, stadium)
        out_b, trees, labels = data['buildings'], data['trees'], data['labels']
    dorm_annexes(data, dr)
    detail_walls = dress.DetailWalls(out_b)
    dress.filter_facade_details(data, detail_walls)
    dr.place_signs(data, detail_walls)
    # Annex facades change after sign placement, so existing address plates keep their exact size and position.
    for s, b in annex_fronts:
        tags = {k: v for k, v in s['tags'].items() if k != 'building:levels'}
        drawn, _, _, _, _ = build_part({**s, 'tags': tags, 'quiet': True}, s['annex_front'], b['seed'], False)
        b.update(drawn)
    drainage_details(data)
    # Ильича, 21: the pipes end inside the fascia, just below the snow line.
    # The tower's scaled outlet stays above the bar (y >= 6).
    # The middle pipe is centred in the 0.45 m pier between the annex windows (u = 10.20).
    data['downpipes'] += [-162.48, 6.11, -193.4, -140.7, 21.51,
                         -178.095, 0.0, -168.558, -140.7, 3.68,
                         -170.2, 0.0, -175.02, -140.7, 3.68]
    check_details(data)
    check_crossings(data)
    (OUT_DIR / 'akadem_proto.json').write_text(json.dumps(data, ensure_ascii=False, separators=(',', ':')),
                                               encoding='utf-8')
    render_preview(data, ground, srect, HERE / 'preview.png')
    play_b = [b for b in out_b if b['play']]
    ks = defaultdict(int)
    for g in gk.values():
        ks[g] += 1
    nprops = {m: len(a) // 5 for m, a in dr.props.items()}
    arch = defaultdict(int)
    for b in play_b:
        arch[b['a']] += 1
    print(f"AKADEM_OK buildings={len(out_b)} (play {len(play_b)}) roads={len(roads)} stops={len(stops)} "
          f"crossings={len(crossings)} trees={len(trees) // 5} labels={len(labels)} signs={len(dr.signs)} "
          f"entrances={len(data['entrances'])} balconies={len(data['balconies']) // 5} roofprops={len(roofprops)} "
          f"rinks={len(dr.rinks)} new_playgrounds={len(dr.new_playgrounds)} domes={len(domes)}\n"
          f"  props={nprops}\n  arch={dict(arch)}\n"
          f"  ground={W}x{H} squeeze={dict(ks)} keys={[k['id'] for k in keypoints]} t={time.time() - t0:.1f}s")


# Story sets, measured by hand on the map (metres, map space; they follow the OSM geometry of 2026-12).
NGU_YARD = (-421.0, -239.0)        # middle of the new NSU building's inner courtyard (open to the east)
DORM4_DOOR = (-308.2, -518.2)      # mission anchor on the side wall of the No. 4 entrance annex
DORM4_OUT = (-0.558, 0.829)        # out of that side wall; block A's long wall runs along its left side
DORM5_TREES = ((-312.94, -586.39), (-317.3, -591.82))   # trees in front of the No. 5 portal (dorm_annexes)


def dorm4_at(u, v):
    """Point u metres out of the dormitory's entrance and v metres to the right (seen from the door)."""
    f = DORM4_OUT
    r = (-f[1], f[0])   # right of "out" seen from above in Godot's x/z (looking along f, y up)
    return (round(DORM4_DOOR[0] + f[0] * u + r[0] * v, 2), round(DORM4_DOOR[1] + f[1] * u + r[1] * v, 2))


# Bar Co.Mein: the basement of the dormitory tower Ильича, 21. Its frame: x along the tower's north-west end wall
# (the one with the Co.Mein sign), towards its south corner, which is at x = 8.67; z out of that wall. The entrance
# porch stands on the end wall under the sign; the rooms lie underground (game/scripts/bar_set.gd).
COMEIN_CORNER = (-163.14, -192.89)
COMEIN_ALONG = (-0.7719, 0.6349)
ILYICH_CROSS = (-291.0, -161.5)    # улица Ильича just past its crossing with Университетский проспект


def comein_at(x, z):
    """Point x metres along the bar's wall from the corner and z metres out of it."""
    t = COMEIN_ALONG
    o = (-t[1], t[0])   # out of the wall (the tower is on the other side)
    return (round(COMEIN_CORNER[0] + t[0] * x + o[0] * z, 2), round(COMEIN_CORNER[1] + t[1] * x + o[1] * z, 2))


# The story route (IDEAS.md, "СЮЖЕТ"): granny clearing at each point, then the store. Extras go into the
# route point as they are: "meeting": N grannies stand in a circle at the point (the director's meeting);
# "mission": a story set the director hands the point to (game/scripts/mission_*.gd), with "face" (where its
# front looks), "door", "clear" ([x, z, r] circles kept free of trees and props) and "bus" (dormitory: the bus
# with the first grannies drives along the street from the first point and stops at the second). "at" replaces the point's
# position. arena_kills of a mission point: how many grannies its fight has.
ROUTE = [
    ('tsvetnoy_stop', 'Беги к остановке «Цветной проезд»', 16, {}),
    ('tsvetnoy', 'Иди во дворы Цветного проезда', 18, {'meeting': 12}),
    ('ngu_new', 'Иди во внутренний двор нового корпуса НГУ', 34,
     {'mission': 'altar', 'at': NGU_YARD, 'face': (1.0, 0.0), 'clear': [(*NGU_YARD, 12.0)]}),
    ('dorm4', 'Пробейся к общаге №4', 103,
     {'mission': 'dorm', 'at': dorm4_at(3.0, -1.0), 'door': DORM4_DOOR, 'face': DORM4_OUT,
      'bus': [dorm4_at(130.0, -49.0), dorm4_at(55.3, -1.5)],
      'clear': [(*dorm4_at(14.0, 1.0), 17.0), (*dorm4_at(30.0, 0.0), 10.0), (*dorm4_at(55.3, -1.5), 7.0)]}),
    # the bar: in at the door, a cider at the counter, the raid; then the yellow e-scooter outside the porch
    ('comein', 'Иди в бар Co.Mein', 22,
     {'mission': 'bar', 'at': comein_at(5.7, 3.4), 'corner': COMEIN_CORNER, 'along': COMEIN_ALONG,
      'clear': [(*comein_at(4.5, 1.6), 5.2), (*comein_at(2.0, 3.8), 2.2), (*comein_at(-1.2, 2.9), 1.8)]}),
    # "ride": the e-scooter's stretch (the director sends grannies leaping at him from the roadsides)
    ('ilyich', 'Езжай на самокате к улице Ильича', 0, {'at': ILYICH_CROSS, 'ride': True}),
    ('dom_uchenyh', 'Езжай по Ильича ко входу в Дом учёных', 0, {'ride': True}),
]


def scientists_house(data, proj, cache):
    """Keep shared OSM nodes coincident. The upper gallery is carried by the columns of HouseFront."""
    area = OSM([cache / 'area.osm'])
    door = r2(sq(proj(area.nodes['1041280250'])))
    face = [-0.609, -0.793]
    center = r2([v + 14.5 * f for v, f in zip(door, face)])
    for b in data['buildings']:
        if b['osm'] not in ('w48666159', 'w89831063', 'w89831064'):
            continue
        refs = area.ways[b['osm'][1:]][1]
        vs, tris = geom.triangulate(geom.clean_ring([sq(proj(area.nodes[n])) for n in refs]))
        gallery = b['osm'] == 'w89831063'
        b.update(v=list(map(r2, vs)), tris=tris, rings=[list(range(len(vs)))],
                 ws=[[10 if gallery or b['osm'] == 'w48666159' else 38] * len(vs)],
                 base=4.1 if gallery else 0.0, key='dom_uchenyh')
    data['entrances'] = [e for e in data['entrances'] if math.dist(e[:2], door) > 30]
    for s in data['signs']:
        if s['text'] == 'ДОМ УЧЁНЫХ СО РАН':
            s.update(p=r2([v + 5.12 * f for v, f in zip(door, face)]), y=5.45, yaw=-142.48, w=14.0)
    for k in data['keypoints']:
        if k['id'] == 'dom_uchenyh':
            k.update(p=center, look=door, beacon=door)
    wp = next(w for w in data['game']['route'] if w['id'] == 'dom_uchenyh')
    wp.update(pos=center, door=door, radius=4, clear=[center + [10], door + [18]])


def fake_door(e):
    """One of the generated doors on the dormitory walls that the photos do not show (front_campus.DORM_FAKE_DOORS)."""
    return any(math.dist(e[:2], p) < 0.15 for p in front_campus.DORM_FAKE_DOORS)


def dorm_annexes(data, dr):
    """Replace the generic entrances after the mission layout has used the original ones."""
    data['entrances'] = [e for e in data['entrances'] if not fake_door(e)]
    # Two trees stand right in front of the No. 5 portal (photo p11_1). Taken out by hand: no rng, no other tree.
    trees = data['trees']
    data['trees'] = [x for i in range(0, len(trees), 5) if not any(
        math.dist((trees[i], trees[i + 1]), p) < 0.5 for p in DORM5_TREES) for x in trees[i:i + 5]]
    for b in data['buildings']:
        if b['key'] not in ('dorm4', 'dorm5') or b['top'] >= 5:
            continue
        edges = style.edge_list([b['v'][i] for i in b['rings'][0]])
        directions = [geom.direction(*e) for e in edges]
        four = b['key'] == 'dorm4'
        if four:
            # West end toward Pirogova, solid painted masonry (accent colour).
            street_end = min(range(len(edges)), key=lambda i: directions[i][1])
            b['ws'][0][street_end] = style.S_BLANK + 16 * style.GF_BLANK + 256
        side = max(range(len(edges)), key=lambda i: directions[i][1] * DORM4_OUT[0]
                   - directions[i][0] * DORM4_OUT[1])
        a, end = edges[side]
        d = directions[side]
        u = geom.local(dorm4_at(0.0, -0.85), a, d)[0] if four else math.dist(a, end) / 2 - 0.85
        p = geom.along(a, d, u, -0.05)
        yaw = math.degrees(math.atan2(d[1], -d[0]))
        data['entrances'].append([*r2(p), round(yaw, 1), b['base'], 5])
        if four:   # No. 5 has no sign on its annex door (photo p11_1)
            dr.add_sign((a, end), u, b['base'] + 3.04, 3.0, 0.48, 'Общежитие №4', '#172B46', '#F5F5EA', 'dorm_canopy')


def roof_y(b, x, z):
    """Height of the roof surface under (x, z): the triangles of a pitched or hipped roof (rv, rt, world metres),
    or the top of a flat roof. None when (x, z) is off the roof."""
    rv, rt = b.get('rv'), b.get('rt')
    if not rv:
        return b['top']
    for i in range(0, len(rt), 3):
        (x0, y0, z0), (x1, y1, z1), (x2, y2, z2) = rv[rt[i]], rv[rt[i + 1]], rv[rt[i + 2]]
        den = (z1 - z2) * (x0 - x2) + (x2 - x1) * (z0 - z2)
        if abs(den) < 1e-9:
            continue
        l0 = ((z1 - z2) * (x - x2) + (x2 - x1) * (z - z2)) / den
        l1 = ((z2 - z0) * (x - x2) + (x0 - x2) * (z - z2)) / den
        l2 = 1 - l0 - l1
        if min(l0, l1, l2) >= -1e-6:
            return l0 * y0 + l1 * y1 + l2 * y2
    return None


def pipe_y(b, x, z):
    """Base height of a roof pipe: 5 cm into the roof surface under it (the pipe's box starts at its origin)."""
    h = roof_y(b, x, z)
    if h is None:
        raise ValueError(f"roof pipe at {x}, {z} is off the roof of {b.get('osm')}")
    return round(h - 0.05, 2)


def clear_dorm_wing(trees, wing):
    xmin, zmin, xmax, zmax = geom.bbox(wing)
    walls = list(zip(wing, wing[1:]))
    kept, removed = [], []
    for i in range(0, len(trees), 5):
        tree = trees[i:i + 5]
        x, z = p = tree[:2]
        if (xmin - 1.5 <= x <= xmax + 1.5 and zmin - 1.5 <= z <= zmax + 1.5
                and (geom.inside(p, wing) or any(geom.seg_dist(p, a, b) < 1.5 for a, b in walls))):
            removed.append(tree[:3])
        else:
            kept.extend(tree)
    print(f"DORM wing removed {len(removed)} trees (x, z, kind): {removed}")
    return kept


# Downpipes at the corners seen on the owner's photos (29.12.2026): osm -> [(outline edge, its ends: 'a' start, 'c' end)].
DRAINS = {
    'w44691761': [(1, 'ac')], 'w44691760': [(0, 'c'), (2, 'a')], 'w44691759': [(1, 'ac')], 'w44691758': [(1, 'ac')],
    'w44691757': [(1, 'a'), (6, 'ac')], 'w48666370': [(1, 'ac')],
}
CORNICES = {'w44691761': 1}   # osm -> outline edge


def drainage_details(data):
    """Downpipes and the Tsvetnoy 23 cornice as data (flat lists in the export), after the random layout.

    A pipe stands at the corner; it moves in along the wall until it clears balconies, sign plates and doors.
    Entries: downpipes [x, y_base, z, yaw, height], cornices [x, y, z, yaw, length] (yaw as in entrances)."""
    bal = data['balconies']
    bal_xz = [(bal[i], bal[i + 2]) for i in range(0, len(bal), 5)]

    def clear(p):
        return (all(math.dist(p, q) >= 1.45 for q in bal_xz)
                and all(math.dist(p, s['p'][:2]) >= s['w'] / 2 + 0.2 for s in data.get('signs', []))
                and all(math.dist(p, e[:2]) >= 2.0 for e in data['entrances']))

    data['downpipes'], data['cornices'] = [], []
    for b in data['buildings']:
        if b['osm'] not in DRAINS:
            continue
        ring = [b['v'][i] for i in b['rings'][0]]

        def wall(edge):
            a, c = ring[edge], ring[(edge + 1) % len(ring)]
            length = math.dist(a, c)
            u = ((c[0] - a[0]) / length, (c[1] - a[1]) / length)
            return a, c, u, length, round(math.degrees(math.atan2(u[1], -u[0])), 1)   # outward normal (uz, -ux)

        for edge, ends in DRAINS[b['osm']]:
            a, c, u, length, yaw = wall(edge)
            for end in ends:
                q, sign = (a, 1) if end == 'a' else (c, -1)
                spots = ((q[0] + sign * u[0] * k / 10, q[1] + sign * u[1] * k / 10) for k in range(1, 41))
                p = next((p for p in spots if clear(p)), None)
                if p is None:
                    print(f"DRAIN {b['addr']}: no clear place on edge {edge} at '{end}'")
                    continue
                data['downpipes'] += [round(p[0], 2), b['base'], round(p[1], 2), yaw, round(b['top'] - 0.45 - b['base'], 2)]
        if b['osm'] in CORNICES:
            a, c, u, length, yaw = wall(CORNICES[b['osm']])
            data['cornices'] += [round(c[0], 2), round(b['top'] - 0.3, 2), round(c[1], 2), yaw, round(length, 2)]   # from c to a: local +X


def check_details(data):
    """Audit the serialized facade geometry, without using sign requests or accepted slots."""
    walls = dress.DetailWalls(data['buildings'])
    canopies, over_doors, balconies, signs = (dress.DetailGrid() for _ in range(4))
    balconies_near = dress.DetailGrid()   # balconies grown by 0.5 m: a sign may not come that close
    bad = {key: [] for key in ('SIGNS', 'BALCONIES', 'ENTRANCES', 'BALCONY_OVERLAP', 'FOOTPRINT', 'ROOF_PROP')}

    def address(b):
        return (b['addr'] or b['name'] or b['osm']) if b else '?'

    for e in data['entrances']:
        box = dress.canopy_box(e)
        canopies.add(box[0], (e, box))
        over = dress.canopy_box(e, above=1.0)
        over_doors.add(over[0], over)
        wall = walls.wall_at(e[:2], e[2], e[3], e[3] + 0.09)
        owner = wall[0] if wall else None
        if owner and owner['osm'] in dress.ILYICH_MALL:
            continue
        other = walls.hit(dress.canopy_box(e, include_porch=True), owner)
        if other:
            bad['ENTRANCES'].append(f'{address(owner)} {e[:2]}: inside {address(other)}')

    flat = data['balconies']
    bal_pairs = dress.DetailGrid()   # every balcony with every other: two boxes of one floor may not share a plan
    for j in range(0, len(flat), 5):
        bal = flat[j:j + 5]
        x, y, z, yaw, _ = bal
        box = dress.balcony_box(bal)
        balconies.add(box[0], box)
        balconies_near.add(box[0], dress.balcony_box(bal, grow=0.5))
        wall = walls.wall_at((x, z), yaw, y - 0.14, y + 2.2)
        owner = wall[0] if wall else None
        for (obal, obox) in bal_pairs.near(box[0]):
            if dress.box_overlap(box, obox):
                bad['BALCONY_OVERLAP'].append(f'{address(owner)} {[x, z]} y={y} and {[obal[0], obal[2]]} y={obal[1]}')
        bal_pairs.add(box[0], (bal, box))
        if owner and owner['osm'] in dress.ILYICH_MALL:
            continue
        other = walls.hit(box, owner)
        if other:
            bad['BALCONIES'].append(f'{address(owner)} {[x, z]} y={y}: inside {address(other)}')
        elif any(dress.box_overlap(box, over) for over in over_doors.near(box[0])):
            bad['BALCONIES'].append(f'{address(owner)} {[x, z]} y={y}: over entrance canopy')

    for s in data['signs']:
        box = dress.sign_box(s)
        y, w, h = s['y'], s['w'], s['h']
        wall = walls.wall_at(s['p'], s['yaw'], y - h / 2, y + h / 2)
        owner = wall[0] if wall else None
        # NGUFronts replaces these two placeholder signs together with their entrance kits.
        if (owner and owner['osm'] in dress.ILYICH_MALL) or (s['kind'] in ('board', 'canopy') and owner and
                                                           owner['key'] in ('ngu_new', 'ngu_main')):
            signs.add(box[0], box)
            continue
        reasons = []
        if wall:
            b, ri, ei, a, end = wall
            L = math.dist(a, end)
            u = geom.local(s['p'], a, geom.direction(a, end))[0]
            if u - w / 2 < -0.01 or u + w / 2 > L + 0.01 or y - h / 2 < b['base'] or y + h / 2 > b['top']:
                reasons.append('outside wall')
            glass = style.wall_glazing(b, L, b['ws'][ri][ei])
            hit = dress.glazing_hits(glass, u, y, w, h, allow_showcase=s['kind'] in ('shop', 'big') and h <= 0.4)
            if hit:
                reasons.append('second-floor window' if any(floor == 1 for floor, _ in hit) else 'window')
        else:
            reasons.append('no wall')
        other = walls.hit(box, owner)
        if other:
            reasons.append(f'inside {address(other)}')
        mount = None
        canopy_hits = [e for e, ob in canopies.near(box[0]) if dress.box_overlap(box, ob)]
        if s['kind'] == 'dorm_canopy':
            mount = next((e for e in canopy_hits if e[4] == 5 and e[2] == s['yaw']
                          and math.dist(s['p'], e[:2]) < 0.1 and w <= dress.CANOPIES[5][0] * 2), None)
            if mount is None:
                reasons.append('missing dorm canopy mount')
            elif y - h / 2 < mount[3] + 2.7:
                reasons.append('below 2.7 m over doorway')
        if any(e is not mount for e in canopy_hits):
            reasons.append('entrance canopy')
        # balconies 0.5 m off count only on the houses whose front is drawn (LATE); the rest of the city keeps
        # its committed signs, some of which are that close already
        near_grid = balconies_near if owner and owner['osm'] in LATE else balconies
        for label, grid in (('balcony', near_grid), ('other sign', signs)):
            if any(dress.box_overlap(box, ob) for ob in grid.near(box[0])):
                reasons.append(label)
        if reasons:
            bad['SIGNS'].append(f"{address(owner)} {s['p']} {s['text']!r}: {', '.join(reasons)}")
        signs.add(box[0], box)

    # footprints: two solids on one outline (or one inside the other) whose heights overlap. The same way twice is
    # a double draw; a near-coincident pair is the same building drawn twice.
    outers = []
    for b in data['buildings']:
        ring = [tuple(b['v'][i]) for i in b['rings'][0]]
        if len(ring) >= 3:
            outers.append((b, ring, geom.bbox(ring)))

    def share_inside(a, ring):
        """Fraction of the outline a (vertices and edge midpoints) that lies inside ring."""
        pts = []
        for p, q in style.edge_list(a):
            pts += [p, ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)]
        return sum(1 for p in pts if geom.inside(p, ring)) / max(1, len(pts))

    for i, (bi, ri, (ax0, az0, ax1, az1)) in enumerate(outers):
        for bj, rj, (bx0, bz0, bx1, bz1) in outers[i + 1:]:
            if bx0 > ax1 or ax0 > bx1 or bz0 > az1 or az0 > bz1:
                continue
            if min(bi['top'], bj['top']) - max(bi['base'], bj['base']) < 0.5:
                continue
            fi, fj = share_inside(ri, rj), share_inside(rj, ri)
            if fi >= 0.9 and fj >= 0.9:
                kind = 'same outline'
            elif fi >= 0.95 or fj >= 0.95:
                kind = 'one inside the other'
            else:
                continue
            bad['FOOTPRINT'].append(f"{kind}: {bi['osm']} {address(bi)} top {bi['top']} / {bj['osm']} "
                                    f"{address(bj)} top {bj['top']}")

    # roof furniture on a pitched or flat roof: the base of a roof pipe, box or aerial sits on the roof surface under
    # it (gap -0.3 .. +0.25 m); a flat roof's top is the surface
    for r in data['roofprops']:
        x, y, z, kind = r[0], r[1], r[2], r[4]
        if kind not in (0, 2, 3, 5):
            continue
        cands = [(b, ring) for b, ring, (x0, z0, x1, z1) in outers
                 if x0 <= x <= x1 and z0 <= z <= z1 and geom.inside((x, z), ring) and b['base'] <= y + 0.5]
        if not cands:
            continue
        b, _ = min(cands, key=lambda c: abs(c[0]['top'] - y))
        surf = roof_y(b, x, z)
        if surf is None:
            bad['ROOF_PROP'].append(f"{address(b)} {[x, z]} kind {kind}: off the roof")
        elif not (-0.3 <= y - surf <= 0.25):
            bad['ROOF_PROP'].append(f"{address(b)} {[x, z]} kind {kind}: base {y} vs roof {round(surf, 2)}")

    for key, issues in bad.items():
        print(f'{key} bad={len(issues)}')
        for issue in issues:
            print(f'  {issue}')
    return {key: len(issues) for key, issues in bad.items()}


def game_layout(keypoints, fronts, entrances, props, trees, roads, out_b, sboundary, srect, is_open, off_building,
                centre_of):
    """Everything the game needs on top of the map: route points, granny spawn spots (doors and benches),
    where the store and the getaway car stand, and the escape road out of the zone (parked cars and other
    solid props on it are taken away)."""
    kp = {k['id']: k for k in keypoints}
    tree_cells = defaultdict(list)
    for i in range(0, len(trees), 5):
        tree_cells[int(trees[i] // 4), int(trees[i + 1] // 4)].append((trees[i], trees[i + 1]))

    def clear(q, r=1.4, tree_r=1.2, test=is_open):
        if not geom.inside(q, sboundary) or not test(q):
            return False
        for dx, dz in ((r, 0), (-r, 0), (0, r), (0, -r)):
            if not test((q[0] + dx, q[1] + dz)):
                return False
        gx, gz = int(q[0] // 4), int(q[1] // 4)
        return not any(math.dist(q, t) < tree_r for x in (gx - 1, gx, gx + 1) for z in (gz - 1, gz, gz + 1)
                       for t in tree_cells.get((x, z), ()))

    def open_point(p, r=1.4):
        for ring in range(0, 30):
            for k in range(max(1, ring * 6)):
                a = math.tau * k / max(1, ring * 6)
                q = (p[0] + math.cos(a) * ring * 1.5, p[1] + math.sin(a) * ring * 1.5)
                if clear(q, r):
                    return q
        return p

    route = []
    for key, hint, kills, extra in ROUTE:
        extra = dict(extra)
        at = extra.pop('at', None)
        if key not in kp and at is None:   # a point of its own ("at") needs no landmark
            print(f'WARNING: route point {key} missing')
            continue
        if at:
            q = at
        else:
            p = kp[key]['p'] if key != 'tsvetnoy' else (centre_of('tsvetnoy') or kp[key]['p'])
            q = open_point(p, 2.5)
        route.append({'id': key, 'pos': r2(q), 'radius': 14, 'hint': hint, 'arena_kills': kills, **extra})

    # the store: the game's "Ярче!" model replaces the OSM box; its front goes on the OSM front wall
    (door, out, _) = fronts['yarche']
    yring = [p for b in out_b if b['key'] == 'yarche' for p in (b['v'][i] for i in b['rings'][0])]
    route.append({'id': 'yarche', 'pos': r2(door), 'radius': 3, 'hint': 'Войди в «Ярче!» и нажми красную кнопку',
                  'arena_kills': 0})

    def in_store(q, pad):
        # the model is 22.4 x 17.7 m, front on the door line, centred on the door
        t = (-out[1], out[0])
        dx, dz = q[0] - door[0], q[1] - door[1]
        along, depth = dx * t[0] + dz * t[1], -(dx * out[0] + dz * out[1])
        return abs(along) < 11.2 + pad and -pad < depth < 17.7 + pad

    # escape road: shortest drive along the streets from the store to a big road well outside the zone
    graph = defaultdict(list)
    cls_cost = {'trunk': 0.8, 'primary': 0.85, 'secondary': 0.9, 'tertiary': 1.0, 'unclassified': 1.2,
                'residential': 1.3, 'living_street': 1.5, 'service': 2.2}
    node_cls = {}

    def nk(p):
        return (round(p[0], 1), round(p[1], 1))
    for r in roads:
        if r['cls'] not in cls_cost:
            continue
        for a, b in zip(r['pts'], r['pts'][1:]):
            w = math.dist(a, b) * cls_cost[r['cls']]
            graph[nk(a)].append((nk(b), w))
            graph[nk(b)].append((nk(a), w))
            for q in (nk(a), nk(b)):
                if r['cls'] in MARKED:
                    node_cls[q] = r['cls']
    margin = 90.0
    rect_in = (srect[0] + 70, srect[1] + 70, srect[2] - 70, srect[3] - 70)

    def boundary_dist(q):
        return min(geom.seg_dist(q, a, b) for a, b in zip(sboundary, sboundary[1:] + sboundary[:1]))

    def is_exit(q):
        return q in node_cls and not geom.inside(q, sboundary) and boundary_dist(q) > margin and \
            rect_in[0] < q[0] < rect_in[2] and rect_in[1] < q[1] < rect_in[3]

    # the car: on open ground in front of the store, a little to the side of the door
    t = (-out[1], out[0])
    car = None
    for dist in (13.0, 16.0, 11.0, 19.0, 22.0):
        for side in (6.0, -6.0, 9.0, -9.0, 3.0, -3.0, 12.0, -12.0):
            q = (door[0] + out[0] * dist + t[0] * side, door[1] + out[1] * dist + t[1] * side)
            if clear(q, 2.6, 2.4) and not in_store(q, 3.0):
                car = q
                break
        if car:
            break
    car = car or (door[0] + out[0] * 14, door[1] + out[1] * 14)
    start = min(graph, key=lambda q: math.dist(q, car))
    dist_to = {start: 0.0}
    prev = {}
    heap = [(0.0, start)]
    best_exit = None
    while heap:
        d, q = heapq.heappop(heap)
        if d > dist_to.get(q, math.inf):
            continue
        if is_exit(q) and d > 250:
            best_exit = q
            break
        for nq, w in graph[q]:
            nd = d + w
            if nd < dist_to.get(nq, math.inf):
                dist_to[nq] = nd
                prev[nq] = q
                heapq.heappush(heap, (nd, nq))
    path = []
    q = best_exit
    while q is not None:
        path.append(q)
        q = prev.get(q)
    path.reverse()
    escape = [r2(car)] + [r2(p) for p in path if math.dist(p, car) > 3]
    # thin out points closer than 6 m, keep the ends
    thin = [escape[0]]
    for p in escape[1:-1]:
        if math.dist(p, thin[-1]) > 6:
            thin.append(p)
    thin.append(escape[-1])
    first = thin[1] if len(thin) > 1 else (car[0] + out[0], car[1] + out[1])
    car_yaw = math.degrees(math.atan2(-(first[0] - car[0]), -(first[1] - car[1])))  # front (-Z) to the road
    length = sum(math.dist(a, b) for a, b in zip(thin, thin[1:]))
    # nothing solid on the escape road (parked cars, bins, signs): the getaway must not get stuck
    cleared = 0
    for model in list(props):
        arr = props[model]
        keep = []
        for i in range(0, len(arr), 5):
            q = (arr[i], arr[i + 1])
            if arr[i + 4] == 1 and min(geom.seg_dist(q, a, b) for a, b in zip(thin, thin[1:])) < 5.5:
                cleared += 1
                continue
            keep += arr[i:i + 5]
        props[model] = keep
    print(f'escape road: {cleared} props taken off it')

    # granny spawn spots: just outside the doors of houses (kind 0) and on benches (kind 1)
    benches = props.get('bench', [])
    spots = []
    for e in entrances:
        if e[3] > 0.5:
            continue
        yaw = math.radians(e[2])
        n = (math.sin(yaw), math.cos(yaw))
        off = 6.0 if e[4] == 3 else 1.3
        q = (e[0] + n[0] * off, e[1] + n[1] * off)
        if clear(q, 0.5, 0.9, off_building) and not in_store(q, 4.0):
            spots += [round(q[0], 2), round(q[1], 2), round(e[2], 1), 0]
    for i in range(0, len(benches), 5):
        q = (benches[i], benches[i + 1])
        if geom.inside(q, sboundary) and not in_store(q, 4.0):
            spots += [benches[i], benches[i + 1], benches[i + 2], 1]
    return {'route': route, 'spots': spots, 'yarche': {'door': r2(door), 'out': [round(out[0], 4), round(out[1], 4)],
                                                       'ring': [r2(p) for p in yring]},
            'car': {'p': r2(car), 'yaw_deg': round(car_yaw, 1)}, 'escape': thin, 'escape_len': round(length, 1)}


def ground_floating(solids):
    """Put elevated pieces (min_height / building:min_level) on the ground when nothing stands under them.

    OSM sometimes tags a whole outline as starting on an upper floor (a gallery or a wing over a passage
    whose supports are not mapped); drawn as is, it hangs in the air. A piece counts as supported when
    at least 30 % of its footprint lies over lower pieces. Canopies (building=roof) keep their height, and so
    do the landmarks (their glass wings and roof pieces were checked against photos).
    Returns the OSM ids of the grounded pieces."""
    boxes = [geom.bbox(s['outer']) for s in solids]
    out = []
    for i, s in enumerate(solids):
        base, top = s['hb']
        kind = s['tags'].get('building') or s['tags'].get('building:part') or ''
        if base <= 0.4 or kind == 'roof' or s['key']:
            continue
        x0, z0, x1, z1 = boxes[i]
        lower = [j for j, o in enumerate(solids) if j != i and o['hb'][0] < base - 0.3 and o['hb'][1] > base - 1.5
                 and not (boxes[j][0] > x1 or boxes[j][2] < x0 or boxes[j][1] > z1 or boxes[j][3] < z0)]
        n = hit = 0
        for a in range(8):
            for b in range(8):
                p = (x0 + (x1 - x0) * (a + 0.5) / 8, z0 + (z1 - z0) * (b + 0.5) / 8)
                if not geom.inside(p, s['outer']):
                    continue
                n += 1
                if any(geom.inside(p, solids[j]['outer']) and not any(geom.inside(p, h) for h in solids[j]['holes'])
                       for j in lower):
                    hit += 1
        if not n or hit / n >= 0.3:
            continue
        if s['part']:
            # a part between two lower parts is a bridge or a gallery over a passage: keep it up there
            near = [j for j, o in enumerate(solids) if j != i and o['hb'][0] < base - 0.3
                    and not (boxes[j][0] > x1 + 2 or boxes[j][2] < x0 - 2 or boxes[j][1] > z1 + 2 or boxes[j][3] < z0 - 2)]
            if kind == 'bridge' or sum(geom.ring_dist(s['outer'], solids[j]['outer']) < 2.0 for j in near) >= 2:
                continue
        s['hb'] = (0.0, top)
        out.append(s['osm'] if s['part'] else s['parent']['osm'])
    return out


def dilate(m, k):
    """Square dilation by k pixels (no wrap-around)."""
    if k <= 0:
        return m.copy()
    out = m.copy()
    for d in range(1, k + 1):
        out[:, d:] |= m[:, :-d]
        out[:, :-d] |= m[:, d:]
    m2 = out.copy()
    for d in range(1, k + 1):
        out[d:, :] |= m2[:-d, :]
        out[:-d, :] |= m2[d:, :]
    return out


def landmark_signs(dr, bwalls, parents, entrances, street_dist):
    """Big letters and plates that make the story landmarks readable (see tools/akadem/REFERENCES.md)."""
    def facing_edge(bw, min_len=6.0, others=()):
        """The longest street-facing wall that is really outside (not buried in another part)."""
        best = None
        for ei, (a, b) in enumerate(bw['edges']):
            L = bw['lens'][ei]
            if L < min_len:
                continue
            n = ((b[1] - a[1]) / L, -(b[0] - a[0]) / L)
            mid = ((a[0] + b[0]) / 2 + n[0] * 8, (a[1] + b[1]) / 2 + n[1] * 8)
            if geom.inside(mid, bw['ring']):
                continue
            near = ((a[0] + b[0]) / 2 + n[0] * 1.0, (a[1] + b[1]) / 2 + n[1] * 1.0)
            if any(o is not bw and o['b']['base'] < 2.0 and geom.inside(near, o['ring']) for o in others):
                continue
            sc = street_dist(mid) - 0.15 * L
            if best is None or sc < best[0]:
                best = (sc, ei)
        return None if best is None else best[1]

    def best_front(cands, min_len, others):
        best = None
        for bw in cands:
            ei = facing_edge(bw, min_len, others)
            if ei is None:
                continue
            a, b = bw['edges'][ei]
            L = bw['lens'][ei]
            n = ((b[1] - a[1]) / L, -(b[0] - a[0]) / L)
            sc = street_dist(((a[0] + b[0]) / 2 + n[0] * 8, (a[1] + b[1]) / 2 + n[1] * 8)) - 0.6 * bw['b']['top']
            if best is None or sc < best[0]:
                best = (sc, bw, ei)
        return (None, None) if best is None else best[1:]

    def drop_entrances_on(bw):
        ring = bw['ring']
        keep = [e for e in entrances if not (min(geom.seg_dist((e[0], e[1]), a, b) for a, b in bw['edges']) < 0.3
                                             and abs(e[3] - bw['b']['base']) < 0.1)]
        entrances[:] = keep

    fronts = {}

    def forecourt(p, n, width, depth):
        """Paved apron in front of a landmark door; kept free of trees, lamps and benches."""
        t = (-n[1], n[0])
        hw = width / 2
        ring = [(p[0] + t[0] * s * hw + n[0] * d, p[1] + t[1] * s * hw + n[1] * d)
                for s, d in ((-1, 0.3), (1, 0.3), (1.0, depth), (-1.0, depth))]
        dr.extra_paint.append(('plaza', ring))
        k = 0.0
        while k <= depth:
            j = -hw
            while j <= hw:
                dr.mark((p[0] + t[0] * j + n[0] * k, p[1] + t[1] * j + n[1] * k), 1.6)
                j += 2.5
            k += 2.5

    def add_entrance(bw, ei, kind, court=None):
        a, b = bw['edges'][ei]
        L = bw['lens'][ei]
        n = ((b[1] - a[1]) / L, -(b[0] - a[0]) / L)
        p = ((a[0] + b[0]) / 2 + n[0] * 0.05, (a[1] + b[1]) / 2 + n[1] * 0.05)
        fronts[bw['b']['key']] = (p, n, L)
        if court:
            forecourt(p, n, *court)
        entrances.append([round(p[0], 2), round(p[1], 2), round(math.degrees(math.atan2(n[0], n[1])), 1),
                          round(bw['b']['base'], 2), kind])

    for key in ('dom_uchenyh', 'ngu_new', 'ngu_main', 'yarche'):
        parts = [bw for bw in bwalls if bw['b']['key'] == key]
        if not parts:
            continue
        if key == 'dom_uchenyh':
            hall = max(parts, key=lambda bw: bw['b']['top'])
            ei = facing_edge(hall, 12, parts)
            if ei is not None:
                L = hall['lens'][ei]
                # the big letters sit high on the blank tiled cube, above the dark glazed ground floor
                hy = hall['b']['base'] + max(5.0, (hall['b']['top'] - hall['b']['base']) * 0.7)
                dr.name_plate(hall, ei, 'ДОМ УЧЁНЫХ СО РАН', 'letters', y=hy, fg='#3A3027', h=1.5, w=min(L - 2, 17))
                drop_entrances_on(hall)
                add_entrance(hall, ei, 1, court=(min(L + 6, 34), 18))
        elif key == 'ngu_new':
            pyl = [bw for bw in parts if bw['look']['style'] == style.S_PYLON]
            tower, ei = best_front(pyl, 8, parts)
            if tower is not None:
                drop_entrances_on(tower)
                add_entrance(tower, ei, 3, court=(26, 22))
                L = tower['lens'][ei]
                dr.name_plate(tower, ei, 'НОВОСИБИРСКИЙ ГОСУДАРСТВЕННЫЙ\nУНИВЕРСИТЕТ', 'board', y=7.4,
                              bg='#24303A', fg='#E9C770', h=1.5, w=min(L - 1, 13))
        elif key == 'ngu_main':
            main = max(parts, key=lambda bw: abs(geom.signed_area(bw['ring'])))
            ei = facing_edge(main, 20, parts)
            if ei is not None:
                drop_entrances_on(main)
                add_entrance(main, ei, 4, court=(22, 18))
                dr.name_plate(main, ei, 'НОВОСИБИРСКИЙ ГОСУДАРСТВЕННЫЙ УНИВЕРСИТЕТ', 'canopy', y=3.55,
                              bg='#2A2E33', fg='#F2F2EE', h=0.62, w=11.6)
        elif key == 'yarche':
            shop = max(parts, key=lambda bw: abs(geom.signed_area(bw['ring'])))
            ei = facing_edge(shop, 8, parts)
            if ei is not None:
                L = shop['lens'][ei]
                dr.name_plate(shop, ei, 'Ярче!', 'big', y=shop['b']['top'] - 1.0, bg='#FFD200', fg='#A3122A',
                              h=1.5, w=min(L - 1.5, 12))
                drop_entrances_on(shop)
                add_entrance(shop, ei, 2, court=(12, 6))
                codes = shop['b']['ws'][0]
                codes[ei] = style.S_SHOP + 16 * style.GF_SHOP
    # names of public buildings and dorms next to their main door
    for pr in parents:
        name = pr['name']
        bw = pr['bw']
        if not name or not bw['b']['play'] or pr['arch'] in ('garage', 'utility', 'kiosk', 'shop'):
            continue
        if bw['b']['key'] in ('dom_uchenyh', 'ngu_new', 'ngu_main', 'yarche'):
            continue
        ents = [e for e in entrances if min(geom.seg_dist((e[0], e[1]), a, b) for a, b in bw['edges']) < 0.3]
        if ents:
            e = ents[len(ents) // 2]
            if bw['b']['key'] and bw['b']['key'] not in fronts:
                ya = math.radians(e[2])
                fronts[bw['b']['key']] = ((e[0], e[1]), (math.sin(ya), math.cos(ya)), 0.0)
            if bw['b']['key'] in ('dorm4', 'dorm5'):
                continue  # dorm_annexes puts the name on the new door
            ei = min(range(len(bw['edges'])), key=lambda i: geom.seg_dist((e[0], e[1]), *bw['edges'][i]))
            a, b = bw['edges'][ei]
            u = math.dist(a, (e[0], e[1]))
            L = bw['lens'][ei]
            w = max(1.8, min(4.2, 0.16 * len(name) + 0.9))
            u = u + 1.9 + w / 2 if u + 1.9 + w < L else u - 1.9 - w / 2
            if 0 < u - w / 2 and u + w / 2 < L:
                dr.name_plate(bw, ei, name, 'name', y=bw['b']['base'] + 2.0, h=0.9, w=w, u=u)
        elif bw['b']['key'] not in ('dorm4', 'dorm5'):
            ei = facing_edge(bw, 6)
            if ei is not None:
                dr.name_plate(bw, ei, name, 'name', y=bw['b']['base'] + 2.4, h=0.9,
                              w=max(1.8, min(4.2, 0.16 * len(name) + 0.9)))
    # unnamed landmarks (the dorms): their middle door is the front
    for key in ('dorm4', 'dorm5'):
        if key in fronts:
            continue
        parts = [bw for bw in bwalls if bw['b']['key'] == key]
        ents = [e for e in entrances for bw in parts
                if min(geom.seg_dist((e[0], e[1]), a, b) for a, b in bw['edges']) < 0.3]
        if ents:
            e = ents[len(ents) // 2]
            ya = math.radians(e[2])
            fronts[key] = ((e[0], e[1]), (math.sin(ya), math.cos(ya)), 0.0)
    return fronts


# ---------------------------------------------------------------- preview

CAT_RGB = {'residential': (150, 160, 175), 'public': (190, 160, 120), 'commercial': (110, 150, 190),
           'utility': (120, 120, 120), 'other': (165, 165, 165)}
KEY_RGB = {'ngu_new': (40, 110, 220), 'ngu_main': (90, 140, 220), 'dorm4': (230, 130, 40),
           'dorm5': (230, 100, 40), 'dom_uchenyh': (150, 80, 180), 'yarche': (40, 170, 80),
           'tsvetnoy': (225, 190, 40)}


def font(size, bold=False):
    for f in (('C:/Windows/Fonts/arialbd.ttf' if bold else 'C:/Windows/Fonts/arial.ttf'),
              'DejaVuSans-Bold.ttf' if bold else 'DejaVuSans.ttf'):
        try:
            return ImageFont.truetype(f, size)
        except OSError:
            pass
    return ImageFont.load_default()


def render_preview(d, ground, srect, dest, scale=1.0):
    W, H = int((srect[2] - srect[0]) * scale), int((srect[3] - srect[1]) * scale)
    im = ground.resize((W, H), Image.LANCZOS).convert('RGB')
    dr = ImageDraw.Draw(im)
    P = lambda p: ((p[0] - srect[0]) * scale, (p[1] - srect[1]) * scale)
    trees = d['trees']
    for i in range(0, len(trees), 5):
        x, y = P((trees[i], trees[i + 1]))
        dr.point((x, y), fill=(120, 150, 130) if trees[i + 2] == 0 else (160, 175, 150))
    for r in sorted(d['roads'], key=lambda r: r['w']):
        col = (120, 124, 132) if r['cls'] in CAR_ROADS else (176, 180, 186)
        dr.line([P(p) for p in r['pts']], fill=col, width=max(1, int(r['w'] * scale)), joint='curve')
    for b in d['buildings']:
        col = KEY_RGB.get(b['key'], CAT_RGB[b['cat']])
        if not b['play'] and not b['key']:
            col = tuple(int(c * 0.35 + 200 * 0.65) for c in col)
        for ri, ring in enumerate(b['rings']):
            dr.polygon([P(b['v'][i]) for i in ring], fill=col if ri == 0 else GROUND['base'], outline=(60, 60, 70))
    bd = [P(p) for p in d['boundary']]
    dr.line(bd + bd[:1], fill=(150, 150, 165), width=1)
    pcol = {'car': (200, 60, 60), 'swing': (240, 140, 20), 'slide': (240, 140, 20), 'climber': (240, 140, 20),
            'carousel': (240, 140, 20), 'sandbox': (240, 140, 20), 'bench': (120, 80, 50),
            'street_lamp': (90, 90, 90), 'kit:lamp_mushroom': (90, 90, 90), 'trash_container': (40, 120, 60)}
    for model, arr in d.get('props', {}).items():
        col = pcol.get('car' if model.startswith('car_') else model)
        if col is None:
            continue
        for i in range(0, len(arr), 5):
            x, y = P((arr[i], arr[i + 1]))
            dr.rectangle([x - 1, y - 1, x + 1, y + 1], fill=col)
    for rk in d.get('rinks', []):
        x, y = P((rk[0], rk[1]))
        dr.rectangle([x - rk[3] / 2 * scale, y - rk[4] / 2 * scale, x + rk[3] / 2 * scale, y + rk[4] / 2 * scale],
                     outline=(60, 110, 200))
    for sg in d.get('signs', []):
        x, y = P(sg['p'])
        dr.point((x, y), fill=(220, 0, 160))
    for s in d['stops']:
        x, y = P(s['p'])
        dr.rectangle([x - 3, y - 3, x + 3, y + 3], fill=(230, 40, 140) if s['key'] else (60, 60, 200))
    f_small, f_key = font(11), font(15, True)
    for lb in d['labels']:
        if lb['kind'] == 'street':
            dr.text(P(lb['p']), lb['text'], font=f_small, fill=(70, 70, 80), anchor='mm')
    for k in d['keypoints']:
        x, y = P(k['look'])
        dr.ellipse([x - 5, y - 5, x + 5, y + 5], outline=(200, 0, 0), width=2)
        dr.text((x + 8, y - 8), k['name'], font=f_key, fill=(20, 20, 30), stroke_width=3, stroke_fill=(255, 255, 255))
    x, y = P(d['spawn']['p'])
    dr.polygon([(x, y - 9), (x - 7, y + 6), (x + 7, y + 6)], fill=(220, 0, 0))
    dr.text((10, 10), f"Академгородок, прототип. Сжатие расстояний ×{K_POS}. {d['attribution']}",
            font=font(14, True), fill=(30, 30, 40))
    im.save(dest)


if __name__ == '__main__':
    if sys.argv[1:2] == ['--check-crossings']:
        path = Path(sys.argv[2]) if len(sys.argv) > 2 else OUT_DIR / 'akadem_proto.json'
        sys.exit(0 if check_crossings(json.loads(path.read_text(encoding='utf-8'))) else 1)
    main()
