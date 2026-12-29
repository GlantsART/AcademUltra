"""Street and yard dressing for the Akademgorodok map: playgrounds, rinks, parked cars, lamps, benches,
bins, road signs and fences, shop signs and address plates. Works in squeezed map metres.

Instances are exported as {model: [x, z, yaw_deg, scale, flags, ...]} where yaw follows Godot's
Basis(Vector3.UP, yaw): local +Z turns to (sin yaw, cos yaw). Models without a "kit:" prefix are the
game's Blender assets in game/assets/models (their front is local -Z); "kit:" models are built in
game/scripts/akadem/akadem_kit.gd.
"""
import math
from collections import defaultdict

import numpy as np
from PIL import ImageDraw

import geom
import style

CARS = ['car_lada_a', 'car_lada_b', 'car_lada_c', 'car_moskvich_a', 'car_moskvich_b', 'car_moskvich_c',
        'car_niva_a', 'car_niva_b', 'car_niva_c']
PLAY_ITEMS = [('swing', 2.6), ('slide', 2.4), ('climber', 2.6), ('carousel', 2.2), ('sandbox', 2.0)]
RESIDENTIAL_ARCH = ('khrush', 'panel9', 'modern', 'stalin', 'dorm')
ILYICH_MALL = {'w72016473', 'w72016474', 'w72016475', 'w72016477', 'w44691769'}

# Entrance canopy bounds from AkademKit and ENT_HALF in AkademWorld: half, depth, underside, top.
CANOPIES = ((1.2, 1.45, 2.65, 2.84), (2.4, 2.3, 3.02, 3.27), (1.3, 1.0, 2.64, 2.82),
            (4.4, 7.1, 3.99, 7.0), (5.75, 4.4, 3.24, 3.94), (1.55, 2.0, 2.75, 2.96),
            (2.42, 1.45, 0.0, 1.5),   # 6: side stair, platform and flight (entrance_6 in akadem_kit.gd)
            (4.75, 2.8, 3.35, 4.25))  # 7: No. 5 portal, hexagonal canopy and wide steps (entrance_7)
STAIR_SHIFT = 1.26   # kind 6: the box centre lies this far along the flight (local +X), see canopy_box
SIGN_OUT = {'canopy': 3.32, 'dorm_canopy': 1.98}  # AkademWorld._build_signs


def yaw_facing(dx, dz):
    """Yaw that turns local -Z (model front) towards (dx, dz)."""
    return math.degrees(math.atan2(-dx, -dz))


def yaw_along(dx, dz):
    """Yaw that turns local +X along (dx, dz)."""
    return math.degrees(math.atan2(-dz, dx))


class SegIndex:
    """Grid of line segments for nearest-segment queries."""

    def __init__(self, cell=40.0):
        self.cell = cell
        self.grid = defaultdict(list)
        self.items = []

    def add(self, a, b, data):
        i = len(self.items)
        self.items.append((a, b, data))
        x0, x1 = sorted((a[0], b[0]))
        z0, z1 = sorted((a[1], b[1]))
        for gx in range(int(x0 // self.cell), int(x1 // self.cell) + 1):
            for gz in range(int(z0 // self.cell), int(z1 // self.cell) + 1):
                self.grid[gx, gz].append(i)

    def near(self, p, radius):
        gx, gz = int(p[0] // self.cell), int(p[1] // self.cell)
        r = int(radius // self.cell) + 1
        seen = set()
        out = []
        for x in range(gx - r, gx + r + 1):
            for z in range(gz - r, gz + r + 1):
                for i in self.grid.get((x, z), ()):
                    if i in seen:
                        continue
                    seen.add(i)
                    a, b, data = self.items[i]
                    d = geom.seg_dist(p, a, b)
                    if d <= radius:
                        out.append((d, a, b, data))
        out.sort(key=lambda t: t[0])
        return out

    def dist(self, p, radius=200.0):
        n = self.near(p, radius)
        return n[0][0] if n else radius


def obb(ring):
    """Oriented box from the longest edge: (centre, u, half_u, v, half_v)."""
    best = None
    for a, b in zip(ring, ring[1:] + ring[:1]):
        L = math.dist(a, b)
        if best is None or L > best[0]:
            best = (L, a, b)
    _, a, b = best
    L = math.dist(a, b) or 1
    u = ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
    v = (-u[1], u[0])
    pu = [p[0] * u[0] + p[1] * u[1] for p in ring]
    pv = [p[0] * v[0] + p[1] * v[1] for p in ring]
    cu, cv = (min(pu) + max(pu)) / 2, (min(pv) + max(pv)) / 2
    c = (u[0] * cu + v[0] * cv, u[1] * cu + v[1] * cv)
    return c, u, (max(pu) - min(pu)) / 2, v, (max(pv) - min(pv)) / 2


def overlaps(lo, hi, start, end):
    return min(hi, end) - max(lo, start) > 1e-5


def detail_box(p, yaw, half, near, far, low, high):
    rad = math.radians(yaw)
    nx, nz = math.sin(rad), math.cos(rad)
    ring = [(p[0] + nz * u + nx * z, p[1] - nx * u + nz * z)
            for u, z in ((-half, near), (half, near), (half, far), (-half, far))]
    return ring, low, high


def convex_overlap(a, b):
    """Separating axis test in plan; touching faces alone are fine."""
    for ring in (a, b):
        for p, q in style.edge_list(ring):
            d = geom.direction(p, q)
            if d == (0, 0):
                continue
            pa = [geom.local(v, p, d)[1] for v in a]
            pb = [geom.local(v, p, d)[1] for v in b]
            if not overlaps(min(pa), max(pa), min(pb), max(pb)):
                return False
    return True


def box_overlap(a, b):
    return overlaps(*a[1:], *b[1:]) and convex_overlap(a[0], b[0])


def balcony_box(bal, grow=0.0):
    """Footprint and height of a balcony; grow widens it on every side (check_details keeps signs 0.5 m off)."""
    x, y, z, yaw, _ = bal
    return detail_box((x, z), yaw, 1.4 + grow, -grow, 1.1 + grow, y - 0.14 - grow, y + 2.2 + grow)


def canopy_box(e, include_porch=False, above=0.0):
    half, depth, underside, top = CANOPIES[e[4]]
    p = e[:2]
    if e[4] == 6:   # the side stair reaches along its flight: local +X is (cos yaw, -sin yaw)
        rad = math.radians(e[2])
        p = (e[0] + STAIR_SHIFT * math.cos(rad), e[1] - STAIR_SHIFT * math.sin(rad))
    return detail_box(p, e[2], half, 0.01, depth, e[3] + (0 if include_porch else underside),
                      e[3] + top + above)


def sign_box(s, gap=0):
    depth = SIGN_OUT.get(s['kind'], 0.0)
    return detail_box(s['p'], s['yaw'], s['w'] / 2 + gap, depth - 0.11, depth + 0.01,
                      s['y'] - s['h'] / 2 - gap, s['y'] + s['h'] / 2 + gap)


class DetailGrid:
    """Spatial buckets for footprint queries."""
    def __init__(self):
        self.items = []
        self.grid = defaultdict(list)

    @staticmethod
    def cells(bounds):
        x0, z0, x1, z1 = bounds
        for x in range(math.floor(x0 / 12), math.floor(x1 / 12) + 1):
            for z in range(math.floor(z0 / 12), math.floor(z1 / 12) + 1):
                yield x, z

    def add(self, ring, value):
        i = len(self.items)
        bounds = geom.bbox(ring)
        self.items.append((bounds, value))
        for cell in self.cells(bounds):
            self.grid[cell].append(i)

    def near(self, ring):
        bounds = geom.bbox(ring)
        x0, z0, x1, z1 = bounds
        ids = {i for cell in self.cells(bounds) for i in self.grid.get(cell, ())}
        for i in sorted(ids):
            (a0, b0, a1, b1), value = self.items[i]
            if x0 <= a1 and a0 <= x1 and z0 <= b1 and b0 <= z1:
                yield value


class DetailWalls:
    def __init__(self, buildings):
        self.edges = SegIndex(20)
        self.solids = DetailGrid()
        self.outer = {}
        for b in buildings:
            verts = b['v']
            outer = [verts[i] for i in b['rings'][0]]
            self.outer[id(b)] = style.edge_list(outer)
            tris = [tuple(verts[i] for i in b['tris'][j:j + 3]) for j in range(0, len(b['tris']), 3)]
            self.solids.add(outer, (b, tris))
            for ri, indices in enumerate(b['rings']):
                ring = [verts[i] for i in indices]
                for ei, (a, end) in enumerate(style.edge_list(ring)):
                    if a != end:
                        self.edges.add(a, end, (b, ri, ei))

    def wall_at(self, p, yaw, low, high):
        """Find the supporting wall, by position, outward direction and height."""
        yaw = math.radians(yaw)
        for _, a, end, (b, ri, ei) in self.edges.near(p, 0.3):
            if not overlaps(low, high, b['base'], b['top']):
                continue
            d = geom.direction(a, end)
            if math.sin(yaw) * d[1] - math.cos(yaw) * d[0] > 0.98:
                return b, ri, ei, a, end
        return None

    def hit(self, box, owner):
        ring, bottom, top = box
        for b, tris in self.solids.near(ring):
            if b is owner or not overlaps(bottom, top, b['base'], b['top']):
                continue
            if any(abs(geom.signed_area(t)) > 1e-6 and convex_overlap(ring, t) for t in tris):
                return b
        return None


def wall_slots(L, w, want, pad=0.25):
    """Sample from nearest to farthest, including both ends of the usable wall."""
    lo, hi = w / 2 + pad, L - w / 2 - pad
    if hi < lo:
        return []
    want = min(hi, max(lo, want))
    slots = [want, lo, hi]
    for i in range(1, math.ceil(max(hi - want, want - lo) / 0.2)):
        slots.extend(u for u in (want - i * 0.2, want + i * 0.2) if lo < u < hi)
    return sorted(set(slots), key=lambda u: (abs(u - want), u))


def glazing_hits(glass, u, y, w, h, allow_showcase=False, pad=0.0):
    left, right = u - w / 2 - pad, u + w / 2 + pad
    bottom, top = y - h / 2 - pad, y + h / 2 + pad
    return [(floor, showcase) for a, b, lo, hi, floor, showcase in glass
            if overlaps(left, right, a, b) and overlaps(bottom, top, lo, hi)
            and not (showcase and allow_showcase)]


def filter_facade_details(data, walls):
    """Work on the exported instances after dressing and spawn layout have used the original lists."""
    entrances = []
    entrance_boxes = DetailGrid()
    blocked = {}
    for i, e in enumerate(data['entrances']):
        wall = walls.wall_at(e[:2], e[2], e[3], e[3] + 0.09)
        owner = wall[0] if wall else None
        box = canopy_box(e, include_porch=True)
        if not (owner and owner['osm'] in ILYICH_MALL) and walls.hit(box, owner):
            blocked[i] = wall
        else:
            entrance_boxes.add(box[0], box)
    for i, e in enumerate(data['entrances']):
        if i in blocked:
            wall = blocked[i]
            if not wall:
                continue
            owner, _, _, a, end = wall
            d = geom.direction(a, end)
            u, v = geom.local(e[:2], a, d)
            for slot in wall_slots(math.dist(a, end), CANOPIES[e[4]][0] * 2, u):
                p = geom.along(a, d, slot, v)
                moved = [round(p[0], 2), round(p[1], 2), *e[2:]]
                box = canopy_box(moved, include_porch=True)
                if not walls.hit(box, owner) and not any(
                        box_overlap(box, other) for other in entrance_boxes.near(box[0])):
                    e = moved
                    entrance_boxes.add(box[0], box)
                    break
            else:
                continue
        entrances.append(e)
    data['entrances'] = entrances

    over_doors = DetailGrid()
    for e in entrances:
        box = canopy_box(e, above=1.0)  # a balcony directly over a canopy also crowds it
        over_doors.add(box[0], box)
    flat = data['balconies']
    balconies = []
    for i in range(0, len(flat), 5):
        bal = flat[i:i + 5]
        x, y, z, yaw, _ = bal
        wall = walls.wall_at((x, z), yaw, y - 0.14, y + 2.2)
        owner = wall[0] if wall else None
        box = balcony_box(bal)
        if (owner and owner['osm'] in ILYICH_MALL) or (
                not walls.hit(box, owner) and not any(box_overlap(box, e) for e in over_doors.near(box[0]))):
            balconies += bal
    data['balconies'] = balconies


class Dresser:
    def __init__(self, ctx):
        self.c = ctx
        self.rng = ctx.rng
        self.props = defaultdict(list)
        self.ilyicha_lamps = set()
        self.signs = []
        self.sign_requests = []
        self.rinks = []
        self.new_playgrounds = []
        self.occ = np.zeros((ctx.H, ctx.W), bool)
        self.extra_paint = []   # (cls, ring)

    # ------------------------------------------------------------ grid helpers
    def cell(self, p):
        return self.c.cell(p)

    def blocked(self, p, r=1.0, allow_road=False, allow_forest=True):
        c = self.c
        for dx, dz in ((0, 0), (r, 0), (-r, 0), (0, r), (0, -r)):
            ix, iy = self.cell((p[0] + dx, p[1] + dz))
            if not (0 <= ix < c.W and 0 <= iy < c.H):
                return True
            if c.bld[iy, ix] or self.occ[iy, ix]:
                return True
            if not allow_road and (c.car[iy, ix] or c.paths_tight[iy, ix]):
                return True
            if not allow_forest and c.area['forest'][iy, ix]:
                return True
        return False

    def mark(self, p, r):
        c = self.c
        ix, iy = self.cell(p)
        k = max(1, int(r * c.PX))
        self.occ[max(0, iy - k):iy + k + 1, max(0, ix - k):ix + k + 1] = True

    def put(self, model, p, yaw, scale=1.0, collide=1, r=1.0):
        self.props[model] += [round(p[0], 2), round(p[1], 2), round(yaw, 1), round(scale, 2), collide]
        self.mark(p, r)

    # ------------------------------------------------------------ playgrounds
    def fill_playground(self, ring, fence=True):
        rng = self.rng
        area = abs(geom.signed_area(ring))
        c, u, hu, v, hv = obb(ring)
        n = max(2, min(6, int(area / 45)))
        items = PLAY_ITEMS[:]
        rng.shuffle(items)
        placed = []
        tries = 0
        while len(placed) < n and tries < 80:
            tries += 1
            name, rad = items[len(placed) % len(items)]
            a = rng.uniform(-hu + rad + 0.8, hu - rad - 0.8) if hu > rad + 0.8 else 0
            b = rng.uniform(-hv + rad + 0.8, hv - rad - 0.8) if hv > rad + 0.8 else 0
            p = (c[0] + u[0] * a + v[0] * b, c[1] + u[1] * a + v[1] * b)
            if not geom.inside(p, ring) or any(math.dist(p, q) < rad + r2 + 0.8 for q, r2 in placed):
                continue
            if self.blocked(p, 0.6, allow_road=True):
                continue
            placed.append((p, rad))
            self.put(name, p, yaw_along(*u) + rng.choice([0, 90, 180, 270]) + rng.uniform(-4, 4), 1.0, 1, 0.5)
        if rng.random() < 0.35:
            a, b = rng.uniform(-hu * 0.6, hu * 0.6), rng.uniform(-hv * 0.6, hv * 0.6)
            p = (c[0] + u[0] * a + v[0] * b, c[1] + u[1] * a + v[1] * b)
            if geom.inside(p, ring) and all(math.dist(p, q) > r + 1.2 for q, r in placed):
                self.put('snowman', p, rng.uniform(0, 360), rng.uniform(0.9, 1.1), 1, 0.6)
        if fence and area < 1400:
            edges = list(zip(ring, ring[1:] + ring[:1]))
            gate = max(range(len(edges)), key=lambda i: math.dist(*edges[i]))
            for i, (a, b) in enumerate(edges):
                L = math.dist(a, b)
                if L < 1.5:
                    continue
                d = ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
                k = max(1, int(round(L / 2.0)))
                step = L / k
                for j in range(k):
                    t = (j + 0.5) * step
                    if i == gate and abs(t - L / 2) < 1.8:
                        continue
                    p = (a[0] + d[0] * t, a[1] + d[1] * t)
                    if self.blocked(p, 0.2, allow_road=True):
                        continue
                    self.props['fence_section'] += [round(p[0], 2), round(p[1], 2), round(yaw_along(*d), 1),
                                                    round(step / 2.0, 3), 0]
        # benches on the long sides
        for s in (-1, 1):
            p = (c[0] + v[0] * (hv + 1.4) * s, c[1] + v[1] * (hv + 1.4) * s)
            if not self.blocked(p, 0.8):
                self.put('bench', p, yaw_facing(-v[0] * s, -v[1] * s), 1.0, 1, 1.0)

    def playgrounds(self, osm_play, osm_nodes, residential):
        c = self.c
        done = []
        for ring in osm_play:
            cc = geom.centroid(ring)
            if c.in_play(cc) and abs(geom.signed_area(ring)) > 30:
                self.fill_playground(ring)
                done.append(cc)
        for p in osm_nodes:
            if c.in_play(p) and all(math.dist(p, q) > 25 for q in done):
                ring = [(p[0] - 6, p[1] - 4.5), (p[0] + 6, p[1] - 4.5), (p[0] + 6, p[1] + 4.5), (p[0] - 6, p[1] + 4.5)]
                if not any(self.blocked(q, 0.5) for q in ring + [p]):
                    self.fill_playground(ring)
                    self.extra_paint.append(('playground', ring))
                    done.append(p)
        # yards without a playground get one (the user asked for lively yards)
        cents = [(geom.centroid(r['ring']), r) for r in residential]
        cand = []
        step = 8.0
        z = c.srect[1]
        far_free = c.bld_far  # buildings dilated ~7 m
        while z < c.srect[3]:
            x = c.srect[0]
            while x < c.srect[2]:
                p = (x, z)
                ix, iy = self.cell(p)
                if 0 <= ix < c.W and 0 <= iy < c.H and c.in_play(p) and not far_free[iy, ix] and \
                        not c.paths_wide[iy, ix] and not c.car[iy, ix] and not self.occ[iy, ix] and \
                        not any(c.area[k][iy, ix] for k in ('parking', 'pitch', 'paved', 'construction', 'water',
                                                              'playground', 'school')):
                    near = [r for q, r in cents if math.dist(p, q) < 55]
                    if len(near) >= 2:
                        dmin = min(math.dist(p, q) for q, _ in cents)
                        cand.append((len(near) - 0.02 * dmin, p, near))
                x += step
            z += step
        cand.sort(key=lambda t: -t[0])
        for score, p, near in cand:
            if len(self.new_playgrounds) >= 28:
                break
            if any(math.dist(p, q) < 85 for q in done):
                continue
            # orient along the closest house
            r = min(near, key=lambda r: math.dist(p, geom.centroid(r['ring'])))
            _, u, _, v, _ = obb(r['ring'])
            hw, hd = 7.0, 5.0
            ring = [(p[0] + u[0] * a + v[0] * b, p[1] + u[1] * a + v[1] * b)
                    for a, b in ((-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd))]
            if any(self.blocked(q, 0.8) for q in ring):
                continue
            ok = True
            for q in ring:
                ix, iy = self.cell(q)
                if c.bld_far[iy, ix] or c.paths_wide[iy, ix]:
                    ok = False
            if not ok:
                continue
            self.fill_playground(ring, fence=self.rng.random() < 0.6)
            self.extra_paint.append(('playground', ring))
            self.new_playgrounds.append(ring)
            done.append(p)

    # ------------------------------------------------------------ rinks & courts
    def courts(self, pitches):
        c = self.c
        for ring, sport in pitches:
            cc = geom.centroid(ring)
            if not c.in_play(cc):
                continue
            area = abs(geom.signed_area(ring))
            ce, u, hu, v, hv = obb(ring)
            if sport in ('hockey', 'ice_hockey') or (sport in ('', 'multi', 'basketball', 'volleyball', 'soccer')
                                                     and 250 < area < 1700):
                kind = 0
            elif sport == 'tennis':
                kind = 1
            else:
                continue
            self.rinks.append([round(ce[0], 2), round(ce[1], 2), round(yaw_along(*u), 1),
                               round(hu * 2, 2), round(hv * 2, 2), kind])
            self.mark(ce, max(hu, hv))
            if kind == 0:
                self.extra_paint.append(('ice', [(ce[0] + u[0] * a + v[0] * b, ce[1] + u[1] * a + v[1] * b)
                                                 for a, b in ((-hu, -hv), (hu, -hv), (hu, hv), (-hu, hv))]))

    # ------------------------------------------------------------ cars
    def parking(self, lots, service_roads):
        c, rng = self.c, self.rng
        for ring in lots:
            cc = geom.centroid(ring)
            if not c.in_play(cc) or abs(geom.signed_area(ring)) < 40:
                continue
            ce, u, hu, v, hv = obb(ring)
            occupancy = rng.uniform(0.45, 0.75)
            rows = max(1, int((2 * hv) // 6.0))
            for ri in range(rows):
                b = -hv + 2.8 + ri * 6.0
                if b > hv - 2.4:
                    break
                a = -hu + 1.6
                while a < hu - 1.4:
                    p = (ce[0] + u[0] * a + v[0] * b, ce[1] + u[1] * a + v[1] * b)
                    corners = [(p[0] + u[0] * da + v[0] * db, p[1] + u[1] * da + v[1] * db)
                               for da, db in ((-1.0, -2.3), (1.0, -2.3), (1.0, 2.3), (-1.0, 2.3))]
                    if rng.random() < occupancy and all(geom.inside(q, ring) for q in corners) and \
                            not self.blocked(p, 1.2, allow_road=False):
                        flip = 1 if rng.random() < 0.5 else -1
                        self.put(rng.choice(CARS), p, yaw_facing(v[0] * flip, v[1] * flip) + rng.uniform(-5, 5),
                                 1.0, 1, 1.6)
                    a += 2.7
        # parallel parking along yard driveways
        for r in service_roads:
            pts = r['pts']
            if len(pts) < 2:
                continue
            acc = rng.uniform(0, 8)
            for a, b in zip(pts, pts[1:]):
                L = math.dist(a, b)
                if L < 0.1:
                    continue
                d = ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
                n = (-d[1], d[0])
                t = acc
                while t < L:
                    p0 = (a[0] + d[0] * t, a[1] + d[1] * t)
                    if c.in_play(p0) and rng.random() < 0.22:
                        side = 1 if rng.random() < 0.5 else -1
                        off = r['w'] / 2 + 1.1
                        p = (p0[0] + n[0] * off * side, p0[1] + n[1] * off * side)
                        if not self.blocked(p, 1.3, allow_road=False) and \
                                not self.blocked((p[0] + d[0] * 1.9, p[1] + d[1] * 1.9), 0.6) and \
                                not self.blocked((p[0] - d[0] * 1.9, p[1] - d[1] * 1.9), 0.6):
                            fwd = 1 if rng.random() < 0.5 else -1
                            self.put(rng.choice(CARS), p, yaw_facing(d[0] * fwd, d[1] * fwd) + rng.uniform(-3, 3),
                                     1.0, 1, 1.7)
                    t += 6.5
                acc = t - L

    # ------------------------------------------------------------ street furniture
    def lamps(self, roads, crossings):
        c, rng = self.c, self.rng
        for r in roads:
            if r['cls'] not in ('primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street'):
                continue
            pts = r['pts']
            spacing = 32.0 if r['cls'] in ('primary', 'secondary', 'tertiary') else 38.0
            acc = spacing * 0.5
            side = 1
            for a, b in zip(pts, pts[1:]):
                L = math.dist(a, b)
                if L < 0.1:
                    continue
                d = ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
                n = (-d[1], d[0])
                t = acc
                while t < L:
                    p0 = (a[0] + d[0] * t, a[1] + d[1] * t)
                    if c.in_play_margin(p0, 40):
                        off = r['w'] / 2 + 1.3
                        p = (p0[0] + n[0] * off * side, p0[1] + n[1] * off * side)
                        if not self.blocked(p, 0.5):
                            self.put('street_lamp', p, yaw_facing(-n[0] * side, -n[1] * side), 1.0, 1, 0.4)
                            if r['name'] == 'улица Ильича':
                                self.ilyicha_lamps.add(tuple(self.props['street_lamp'][-5:-3]))
                            if r['cls'] in ('primary', 'secondary', 'tertiary'):
                                side = -side
                    t += spacing
                acc = t - L
        # Akademgorodok "mushroom" lamps along walkways
        for r in roads:
            if r['cls'] not in ('footway', 'pedestrian', 'path', 'cycleway'):
                continue
            pts = r['pts']
            acc = rng.uniform(5, 20)
            for a, b in zip(pts, pts[1:]):
                L = math.dist(a, b)
                if L < 0.1:
                    continue
                d = ((b[0] - a[0]) / L, (b[1] - a[1]) / L)
                n = (-d[1], d[0])
                t = acc
                while t < L:
                    p0 = (a[0] + d[0] * t, a[1] + d[1] * t)
                    if c.in_play(p0) and rng.random() < 0.55:
                        p = (p0[0] + n[0] * (r['w'] / 2 + 0.7), p0[1] + n[1] * (r['w'] / 2 + 0.7))
                        if not self.blocked(p, 0.4):
                            self.put('kit:lamp_mushroom', p, 0, 1.0, 1, 0.3)
                    t += 27.0
                acc = t - L
        # pedestrian crossing signs on both kerbs, barrier fences next to crossings on big streets
        for x in crossings:
            p = x['p']
            d = x['d']
            n = (-d[1], d[0])
            half = x['w'] / 2 + 1.0
            for s in (-1, 1):
                # Right-hand traffic. The blue side of the kit is local +Z.
                for off, t in ((off, t) for off in (0, -.35, .65, 1.3, 2.0) for t in (-2.2, -2.8, -3.4, 2.2, 2.8)):
                    q = geom.along(p, d, t * s, (half + off) * s)
                    if not self.blocked(q, 0.16):
                        self.put('kit:sign_crossing', q, yaw_facing(d[0] * s, d[1] * s), 1.0, 1, 0.2)
                        break
            if x.get('big'):
                for s in (-1, 1):
                    for side in (-1, 1):
                        for k in range(3, 12):
                            t = side * (2.0 + k * 2.5)
                            q = (p[0] + d[0] * t + n[0] * (half - 0.4) * s, p[1] + d[1] * t + n[1] * (half - 0.4) * s)
                            if c.in_play(q) and all(not self.blocked(geom.along(q, d, dt), .1)
                                                    for dt in (-1.25, 0, 1.25)) and not any(
                                    math.dist(q, y['p']) < y['w'] / 2 + 4 for y in crossings if y is not x):
                                self.props['kit:road_fence'] += [round(q[0], 2), round(q[1], 2),
                                                                 round(yaw_along(*d), 1), 1.0, 1]

    def yards(self, residential):
        c, rng = self.c, self.rng
        for r in residential:
            ring = r['ring']
            ents = r['ents']
            # bench by the entrance: back to the wall, facing the yard
            for e in ents:
                p, yaw = (e[0], e[1]), math.radians(e[2])
                n = (math.sin(yaw), math.cos(yaw))
                along = (n[1], -n[0])
                if rng.random() < 0.65:
                    s = rng.choice((-1, 1))
                    q = (p[0] + n[0] * 2.3 + along[0] * 2.6 * s, p[1] + n[1] * 2.3 + along[1] * 2.6 * s)
                    if not self.blocked(q, 0.7):
                        self.put('bench', q, yaw_facing(*n), 1.0, 1, 0.9)
            # rubbish container site near one end of the house
            if r['arch'] in ('khrush', 'panel9', 'modern', 'dorm') and ents and rng.random() < 0.45:
                e = ents[0] if rng.random() < 0.5 else ents[-1]
                yaw = math.radians(e[2])
                n = (math.sin(yaw), math.cos(yaw))
                along = (n[1], -n[0])
                for dist_out in (9.0, 12.0, 15.0):
                    s = rng.choice((-1, 1))
                    q = (e[0] + n[0] * dist_out + along[0] * 5 * s, e[1] + n[1] * dist_out + along[1] * 5 * s)
                    if not self.blocked(q, 2.5, allow_road=False):
                        for k in range(-1, 2):
                            qq = (q[0] + along[0] * 1.9 * k, q[1] + along[1] * 1.9 * k)
                            self.put('trash_container', qq, yaw_facing(*n), 1.0, 1, 1.1)
                        back = (q[0] - n[0] * 1.3, q[1] - n[1] * 1.3)
                        self.put('kit:container_fence', back, yaw_facing(*n) + 180, 1.0, 1, 0.5)
                        break
            # laundry poles in old yards
            if r['arch'] in ('khrush', 'stalin') and ents and rng.random() < 0.18:
                e = ents[len(ents) // 2]
                yaw = math.radians(e[2])
                n = (math.sin(yaw), math.cos(yaw))
                q = (e[0] + n[0] * 16, e[1] + n[1] * 16)
                if not self.blocked(q, 2.0):
                    self.put('laundry_pole', q, math.degrees(yaw), 1.0, 0, 1.5)

    def snowdrifts(self):
        c, rng = self.c, self.rng
        n = int((c.srect[2] - c.srect[0]) * (c.srect[3] - c.srect[1]) / 1400)
        for _ in range(n):
            p = (rng.uniform(c.srect[0], c.srect[2]), rng.uniform(c.srect[1], c.srect[3]))
            if c.in_play_margin(p, 30) and not self.blocked(p, 2.0, allow_forest=False):
                self.props[rng.choice(['snowdrift_1', 'snowdrift_2', 'snowdrift_3'])] += [
                    round(p[0], 2), round(p[1], 2), round(rng.uniform(0, 360), 0), round(rng.uniform(0.6, 1.3), 2), 0]

    # ------------------------------------------------------------ signs
    def add_sign(self, wall, u, y, w, h, text, bg, fg, kind='shop'):
        """wall = (a, b) outer edge; u = metres from a; sign stands 0.12 m off the wall."""
        self.signs.append(self._sign(wall, u, y, w, h, text, bg, fg, kind))

    @staticmethod
    def _sign(wall, u, y, w, h, text, bg, fg, kind):
        a, b = wall
        d = geom.direction(a, b)
        n = (d[1], -d[0])
        p = geom.along(a, d, u, -0.12)
        return {'p': [round(p[0], 2), round(p[1], 2)], 'y': round(y, 2),
                'yaw': round(math.degrees(math.atan2(n[0], n[1])), 1), 'w': round(w, 2),
                'h': round(h, 2), 'text': text, 'bg': bg, 'fg': fg, 'kind': kind}

    # ------------------------------------------------------------ shop signs & plates
    def _mall_slot(self, used, key, L, want, w):
        """Keep the original layout in the mall awaiting its own model."""
        lo, hi = w / 2 + 0.3, L - w / 2 - 0.3
        if hi < lo:
            return None
        for k in range(0, 12):
            for s in ((1,) if k == 0 else (1, -1)):
                u = min(hi, max(lo, want + s * k * (w * 0.55 + 0.2)))
                if all(abs(u - u2) > (w + w2) / 2 + 0.3 for u2, w2 in used[key]):
                    used[key].append((u, w))
                    return u
        return None

    def shop_signs(self, pois, bwalls, edge_index, street_dist):
        """pois: list of (p, tags). Signs go on the wall of the house the shop is in, street side first."""
        used = defaultdict(list)
        placed_text = defaultdict(int)
        for p, t in pois:
            text, bg, fg = sign_style(t)
            if not text:
                continue
            near = edge_index.near(p, 30.0)
            if not near:
                continue
            bi = near[0][3][0]
            for d, a, b, (bj, ej) in near:
                if geom.inside(p, bwalls[bj]['ring']):
                    bi = bj
                    break
            bw = bwalls[bi]
            if not bw['b']['play'] and not self.c.in_play_margin(p, 20):
                continue
            if bw['b']['key'] in LANDMARK_KEYS:
                continue  # landmarks carry their own lettering (build_akadem.landmark_signs)
            if bw['b']['osm'] in NO_POI_SIGN:
                continue  # No. 4/1: the big name sign is not confirmed by the photos (review 29.12.2026); the plate stays
            if placed_text[(bi, text)] >= 1:
                continue
            walls = []
            for ei, (a, b) in enumerate(bw['edges']):
                L = bw['lens'][ei]
                if L < 3.5:
                    continue
                dx, dz = b[0] - a[0], b[1] - a[1]
                n = (dz / L, -dx / L)
                mid = ((a[0] + b[0]) / 2 + n[0] * 7, (a[1] + b[1]) / 2 + n[1] * 7)
                score = geom.seg_dist(p, a, b) + 0.7 * min(street_dist(mid), 40)
                want = ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / L
                walls.append((score, ei, want))
            if not walls:
                print(f"SKIP SIGN {bw['b']['addr'] or bw['b']['osm']}: {text!r} (no wall)")
                continue
            walls.sort()
            if bw['b']['osm'] not in ILYICH_MALL:
                candidates = [(ei, want) for _, ei, want in walls]
                w = max(1.8, min(9.0, 0.34 * len(text) + 1.0))
                self.sign_requests.append((bw['b'], candidates, w, 0.85, text, bg, fg, 'shop'))
                placed_text[(bi, text)] += 1
                continue
            _, ei, want = walls[0]
            a, b = bw['edges'][ei]
            L = bw['lens'][ei]
            w = max(1.8, min(9.0, 0.34 * len(text) + 1.0, L - 0.8))
            u = self._mall_slot(used, (bi, ei), L, want, w)
            if u is None:
                continue
            look = bw['look']
            base = bw['b']['base']
            fh, _, _, _, plinth = look['f']
            if bw['b']['top'] - base < 6.5:
                y = bw['b']['top'] - 0.75
            else:
                y = base + plinth + fh + 0.55
            self.add_sign((a, b), u, y, w, 0.85, text, bg, fg, 'shop')
            placed_text[(bi, text)] += 1
            # ground floor of that wall turns into shop windows
            codes = bw['b']['ws'][0]
            codes[ei] = (codes[ei] % 16) + 16 * 1 + 256 * (codes[ei] // 256)

    def plates(self, parents, street_dist):
        """Blue address plates on the street-facing corner of every house in the play area."""
        for pr in parents:
            if not pr['addr'] or pr['arch'] in ('garage', 'utility', 'kiosk'):
                continue
            bw = pr['bw']
            if not self.c.in_play(geom.centroid(bw['ring'])):
                continue
            cands = []
            for ei, (a, b) in enumerate(bw['edges']):
                L = bw['lens'][ei]
                if L < 4:
                    continue
                dx, dz = b[0] - a[0], b[1] - a[1]
                n = (dz / L, -dx / L)
                mid = ((a[0] + b[0]) / 2 + n[0] * 6, (a[1] + b[1]) / 2 + n[1] * 6)
                if geom.inside(mid, bw['ring']):
                    continue
                cands.append((street_dist(mid), ei))
            cands.sort()
            street, num = pr['addr']
            for k, (_, ei) in enumerate(cands[:2]):
                if bw['b']['osm'] not in ILYICH_MALL:
                    candidates = [(j, 1.2) for _, j in cands[k:] + cands[:k]]
                    self.sign_requests.append((bw['b'], candidates, 0.95, 0.55, f'{num}\n{street}',
                                               '#1F4E8C', '#FFFFFF', 'plate'))
                    continue
                a, b = bw['edges'][ei]
                L = bw['lens'][ei]
                y = min(3.1, bw['b']['top'] - 0.6) + bw['b']['base']
                self.add_sign((a, b), min(1.2, L / 2), y, 0.95, 0.55, f'{num}\n{street}', '#1F4E8C', '#FFFFFF', 'plate')

    def name_plate(self, bw, ei, text, kind='name', y=None, bg='#F4F2EC', fg='#1E2A3A', h=0.7, w=None, u=None):
        a, b = bw['edges'][ei]
        L = bw['lens'][ei]
        if w is None:
            w = max(1.6, min(L - 0.6, 0.16 * len(text) + 0.8))
        u = L / 2 if u is None else u
        if kind in ('name', 'big') and bw['b']['osm'] not in ILYICH_MALL:
            others = sorted((j for j in range(len(bw['edges'])) if j != ei), key=lambda j: -bw['lens'][j])
            candidates = [(ei, u)] + [(j, bw['lens'][j] / 2) for j in others]
            self.sign_requests.append((bw['b'], candidates, w, h, text, bg, fg, kind))
            return
        if y is None:
            y = bw['b']['base'] + 2.7
        self.add_sign((a, b), u, y, w, h, text, bg, fg, kind)

    def place_signs(self, data, walls):
        obstacles = DetailGrid()
        for e in data['entrances']:
            box = canopy_box(e)
            obstacles.add(box[0], box)
        for s in self.signs:
            box = sign_box(s)
            obstacles.add(box[0], box)
        balconies = DetailGrid()
        flat = data['balconies']
        for i in range(0, len(flat), 5):
            box = balcony_box(flat[i:i + 5])
            balconies.add(box[0], (i, box))
        removed = set()
        plate_walls = defaultdict(set)
        priority = {'big': 0, 'shop': 0, 'name': 1, 'plate': 2}
        for request in sorted(self.sign_requests, key=lambda r: priority[r[-1]]):
            b, candidates, w, h, text, bg, fg, kind = request
            if id(b) not in walls.outer:
                continue
            if kind == 'plate':
                candidates = [(ei, u) for ei, u in candidates if ei not in plate_walls[id(b)]]
            result = self._find_sign(walls, obstacles, balconies, flat, removed, b, candidates,
                                     w, h, text, bg, fg, kind)
            if not result:
                print(f"SKIP SIGN {b['addr'] or b['osm']}: {text!r} (no free facade)")
                continue
            s, ei, code, hits = result
            self.signs.append(s)
            b['ws'][0][ei] = code
            if kind == 'plate':
                plate_walls[id(b)].add(ei)
            box = sign_box(s)
            obstacles.add(box[0], box)
            removed.update(hits)
        data['balconies'] = [v for i in range(0, len(flat), 5) if i not in removed for v in flat[i:i + 5]]

    def _find_sign(self, walls, obstacles, balconies, flat, removed, b, candidates, w, h, text, bg, fg, kind):
        shop = kind in ('shop', 'big')
        min_w = min(w, 1.8)
        widths = [max(min_w, w - i * 0.4) for i in range(math.ceil((w - min_w) / 0.4) + 1)]
        passes = [(width, False) for width in widths]
        if shop:
            passes.append((min_w, True))
        y0, ytop, _, nf, _, _, _, _ = style.facade_rows(b)
        for width, replace_balconies in passes:
            for ei, want in candidates:
                wall = walls.outer[id(b)][ei]
                L = math.dist(*wall)
                slots = wall_slots(L, width, want)
                if not slots:
                    continue
                code = b['ws'][0][ei]
                s = code % 16
                if kind == 'shop' and b.get('bands') != style.HOTEL_BANDS and b['base'] < 0.2 and nf > 1 and s not in (
                        style.S_SHOP, style.S_CURTAIN, style.S_PYLON, style.S_STAINED, style.S_STRIPS):
                    code = s + 16 * style.GF_SHOP + 256 * (code // 256)
                low, high = style.sign_band(b, code)
                glass = list(style.wall_glazing(b, L, code))
                preferred = (low + high) / 2
                if shop and high - low < 0.45 and any(window[-1] for window in glass):
                    heights = [(min(low, high - 0.26), 0.4, True)]
                else:
                    heights = [(preferred, min(0.85, h, high - low - 0.11), False)]
                # A solid pier is an alternative to the horizontal band.
                fallback_h = min(h, 0.4 if high - low < 0.45 else 0.85)
                if not shop or s in (style.S_CURTAIN, style.S_STRIPS, style.S_PYLON, style.S_STAINED,
                                      style.S_BLANK_PANEL, style.S_SHOP) or high - low < 0.45:
                    options = wall_slots(ytop - y0, fallback_h, preferred - y0, pad=0.06)
                    heights.extend((y0 + option, fallback_h, False) for option in options)
                for y, height, showcase in heights:
                    if height < 0.15 or y - height / 2 < b['base'] + 0.05:
                        continue
                    for u in slots:
                        if glazing_hits(glass, u, y, width, height, showcase, pad=0.05):
                            continue
                        sign = self._sign(wall, u, y, width, height, text, bg, fg, kind)
                        box = sign_box(sign, gap=0.04)
                        if walls.hit(box, b) or any(box_overlap(box, ob) for ob in obstacles.near(box[0])):
                            continue
                        hits = [i for i, bal in balconies.near(box[0]) if i not in removed and box_overlap(box, bal)]
                        if hits and (not replace_balconies or any(
                                not self._second_floor_balcony(flat[i:i + 5], b, walls) for i in hits)):
                            continue
                        return sign, ei, code, hits
        return None

    @staticmethod
    def _second_floor_balcony(bal, b, walls):
        x, y, z, yaw, _ = bal
        if abs(y - (b['base'] + b['f'][4] + b['f'][0])) > 0.05:
            return False
        wall = walls.wall_at((x, z), yaw, y - 0.14, y + 2.2)
        return wall is not None and wall[0] is b


# ---------------------------------------------------------------- sign colours

LANDMARK_KEYS = ('dom_uchenyh', 'ngu_new', 'ngu_main', 'yarche')
NO_POI_SIGN = ('w1071823874',)   # No. 4/1: no big POI sign on the north wall

BRANDS = {
    'ярче': ('Ярче!', '#FFD200', '#A3122A'),
    'мария-ра': ('Мария-Ра', '#FFFFFF', '#D7141A'),
    'сбербанк': ('СберБанк', '#21A038', '#FFFFFF'),
    'альфа': ('Альфа-Банк', '#EF3124', '#FFFFFF'),
    'совкомбанк': ('Совкомбанк', '#1F3C88', '#FFFFFF'),
    'левобережный': ('Банк Левобережный', '#C8102E', '#FFFFFF'),
    'открытие': ('Открытие', '#00B3E3', '#FFFFFF'),
    'экспобанк': ('Экспобанк', '#0B3D91', '#FFFFFF'),
    'додо': ('Додо Пицца', '#FF6900', '#FFFFFF'),
    'ozon': ('OZON', '#005BFF', '#FFFFFF'),
    'wildberries': ('Wildberries', '#A73AFD', '#FFFFFF'),
    'boxberry': ('Boxberry', '#E5004B', '#FFFFFF'),
    'сдэк': ('СДЭК', '#1AB248', '#FFFFFF'),
    'читай-город': ('Читай-город', '#E85B25', '#FFFFFF'),
    'инвитро': ('Инвитро', '#00A3E0', '#FFFFFF'),
    'гемотест': ('Гемотест', '#E4003A', '#FFFFFF'),
    'skuratov': ('Skuratov Coffee', '#1E1E1E', '#F2E6D0'),
    'пельменис': ('Пельмениссимо', '#B5121B', '#FFFFFF'),
    'билайн': ('Билайн', '#FFC800', '#000000'),
}
TYPE_STYLE = {
    'supermarket': ('#2E8B3E', '#FFFFFF'), 'convenience': ('#2E8B3E', '#FFFFFF'),
    'greengrocer': ('#5BA33B', '#FFFFFF'), 'butcher': ('#9B2A22', '#FFFFFF'), 'confectionery': ('#F3D9E4', '#8A2350'),
    'department_store': ('#25476E', '#FFFFFF'), 'pharmacy': ('#1F9A50', '#FFFFFF'), 'cafe': ('#4A3426', '#F6E7C8'),
    'restaurant': ('#3A2A22', '#F6E0B0'), 'fast_food': ('#D9472B', '#FFFFFF'), 'bar': ('#2A2A2A', '#F2C94C'),
    'pub': ('#1F3B2A', '#F2C94C'), 'bank': ('#1E4C8C', '#FFFFFF'), 'beauty': ('#F2C6D4', '#6A2040'),
    'hairdresser': ('#F2C6D4', '#6A2040'), 'clothes': ('#2B2B2B', '#FFFFFF'), 'shoes': ('#2B2B2B', '#FFFFFF'),
    'books': ('#E85B25', '#FFFFFF'), 'florist': ('#F7F2E8', '#3C7A3C'), 'outpost': ('#5B2B8C', '#FFFFFF'),
    'dentist': ('#FFFFFF', '#1E6FB5'), 'clinic': ('#FFFFFF', '#1E6FB5'), 'doctors': ('#FFFFFF', '#1E6FB5'),
    'post_office': ('#1F5AA6', '#FFFFFF'), 'cinema': ('#7A1F2B', '#FFE7A0'), 'library': ('#F4F2EC', '#1E2A3A'),
    'kiosk': ('#3C6FA8', '#FFFFFF'),
}
TYPE_TEXT = {'pharmacy': 'Аптека', 'fast_food': 'Кафе', 'cafe': 'Кафе', 'kiosk': 'Киоск', 'convenience': 'Продукты',
             'supermarket': 'Супермаркет', 'bank': 'Банк', 'hairdresser': 'Парикмахерская', 'beauty': 'Салон красоты',
             'books': 'Книги', 'florist': 'Цветы', 'greengrocer': 'Овощи-фрукты', 'butcher': 'Мясо',
             'clothes': 'Одежда', 'shoes': 'Обувь', 'post_office': 'Почта России', 'dentist': 'Стоматология'}
SIGN_TYPES = set(TYPE_STYLE) | {'gift', 'tobacco', 'mobile_phone', 'computer', 'hardware', 'houseware', 'tea',
                                'chemist', 'medical_supply', 'jewelry', 'sports', 'travel_agency', 'optician',
                                'stationery', 'copyshop', 'laundry', 'tailor', 'spices', 'ice_cream', 'nutrition_supplements',
                                'furniture', 'curtain', 'yarn', 'massage', 'car_parts', 'rental', 'ticket', 'photo_studio',
                                'driving_school', 'estate_agent', 'veterinary', 'sports_centre', 'theatre', 'garden_centre'}


def sign_style(t):
    kind = t.get('shop') or t.get('amenity') or t.get('leisure') or t.get('office') or ''
    if kind not in SIGN_TYPES:
        return None, None, None
    name = (t.get('name') or t.get('brand') or '').strip()
    low = (name + ' ' + t.get('brand', '')).lower()
    for k, (text, bg, fg) in BRANDS.items():
        if k in low:
            return text, bg, fg
    bg, fg = TYPE_STYLE.get(kind, ('#F4F2EC', '#1E3A5F'))
    if not name:
        name = TYPE_TEXT.get(kind, '')
    if kind == 'pharmacy' and 'апт' not in name.lower():
        name = 'Аптека ' + name
    if len(name) > 26:
        name = name[:25] + '…'
    return name, bg, fg
