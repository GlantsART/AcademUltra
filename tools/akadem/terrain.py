"""Build the offline, metre-scale terrain from the bundled Copernicus DSM crop."""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

STEP = 8.0
SOURCE = Path(__file__).with_name('terrain_source.npz')
# Sand courts, akadem_world.gd `courts`: yaw 25 deg, 26 x 33 m marked area.
COURTS = (11.7, -623.5)
COURTS_YAW = 25.0
# Grade limit per cell edge, as in _relax.
LIMIT = STEP * .065


def height(t, x, z):
    """Match AkademTerrain.height, including the flat continuation outside the grid."""
    width, depth = t['width'], t['depth']
    u = (x - t['origin'][0]) / t['step']
    v = (z - t['origin'][1]) / t['step']
    if u < 0 or v < 0 or u > width - 1 or v > depth - 1:
        return 0.0
    ix, iz = min(math.floor(u), width - 2), min(math.floor(v), depth - 2)
    fx, fz = u - ix, v - iz
    i = iz * width + ix
    a, b, c = t['cm'][i], t['cm'][i+1], t['cm'][i+width]
    if fx + fz <= 1:
        return (a + (b-a)*fx + (c-a)*fz) * .01
    d = t['cm'][i+width+1]
    return (d + (c-d)*(1-fx) + (b-d)*(1-fz)) * .01


def _building_nodes(data, x0, z0, width, depth):
    """Conservative footprint cells and centroid, independently for each building."""
    all_nodes, owners = [], []
    for owner, b in enumerate(data['buildings']):
        pts = np.asarray(b['v'], dtype=float)
        if not len(pts):
            continue
        lo, hi = pts.min(axis=0), pts.max(axis=0)
        ix0 = max(0, math.floor((lo[0]-x0)/STEP)-1)
        iz0 = max(0, math.floor((lo[1]-z0)/STEP)-1)
        ix1 = min(width-1, math.ceil((hi[0]-x0)/STEP)+1)
        iz1 = min(depth-1, math.ceil((hi[1]-z0)/STEP)+1)
        if ix0 >= ix1 or iz0 >= iz1:
            continue
        nx, nz = ix1-ix0, iz1-iz0
        # Draw at 1 m and expand by a pixel to include polygon/cell crossings.
        im = Image.new('1', (nx*8+1, nz*8+1))
        dr = ImageDraw.Draw(im)
        for ring in b.get('rings', [])[:1]:
            poly = [(float(pts[j, 0]-x0-ix0*STEP),
                     float(pts[j, 1]-z0-iz0*STEP)) for j in ring]
            dr.polygon(poly, fill=1)
            dr.line(poly + poly[:1], fill=1, width=3)
        a = np.asarray(im)
        cells = np.zeros((nz, nx), dtype=bool)
        for dz in range(9):
            for dx in range(9):
                cells |= a[dz:dz+nz*8:8, dx:dx+nx*8:8]
        nodes = np.zeros((nz+1, nx+1), dtype=bool)
        for dz in (0, 1):
            for dx in (0, 1):
                nodes[dz:dz+nz, dx:dx+nx] |= cells
        centre = pts.mean(axis=0)
        cx = math.floor((centre[0]-x0)/STEP) - ix0
        cz = math.floor((centre[1]-z0)/STEP) - iz0
        for dz in (0, 1):
            for dx in (0, 1):
                if 0 <= cz+dz <= nz and 0 <= cx+dx <= nx:
                    nodes[cz+dz, cx+dx] = True
        zz, xx = np.nonzero(nodes)
        all_nodes.extend(((zz+iz0)*width + xx+ix0).tolist())
        owners.extend([owner] * len(zz))
    return np.asarray(all_nodes, dtype=np.int32), np.asarray(owners, dtype=np.int32)


def _relax(h, fixed, values, nodes, owners, count):
    """Soft independent footprint penalties; no connected-component merging."""
    shape = h.shape
    base = h.copy()
    anchor_weight = 1.0 + fixed.ravel()[nodes] * 150.0
    sizes = np.bincount(owners, weights=anchor_weight, minlength=count)
    weights = np.bincount(nodes, minlength=h.size).reshape(shape)
    # Equalization competes with source fidelity, smoothing and grade limiting.
    for _ in range(900):
        flat = h.ravel()
        means = np.bincount(owners, weights=flat[nodes]*anchor_weight, minlength=count) / np.maximum(sizes, 1)
        targets = np.bincount(nodes, weights=means[owners], minlength=h.size).reshape(shape)
        p = np.pad(h, 1, mode='edge')
        neighbours = p[1:-1, :-2] + p[1:-1, 2:] + p[:-2, 1:-1] + p[2:, 1:-1]
        candidate = (base*.04 + neighbours*.35 + targets*100.0) / (1.44 + weights*100.0)
        h = h*.35 + candidate*.65
        h[fixed] = values[fixed]
        # Pairwise slope projection, with anchored points remaining immovable.
        for _ in range(4):
            for axis in (0, 1):
                a = (slice(None, -1), slice(None)) if axis == 0 else (slice(None), slice(None, -1))
                b = (slice(1, None), slice(None)) if axis == 0 else (slice(None), slice(1, None))
                diff = h[b] - h[a]
                excess = np.sign(diff) * np.maximum(abs(diff) - STEP*.065, 0)
                fa, fb = fixed[a], fixed[b]
                h[a] += excess * np.where(fa, 0, np.where(fb, 1, .5))
                h[b] -= excess * np.where(fb, 0, np.where(fa, 1, .5))
        h[fixed] = values[fixed]
    return h


def _smooth(a):
    # A small binomial low-pass suppresses isolated roofs and tree crowns.
    for axis in (0, 1):
        p = np.pad(a, [(2, 2) if i == axis else (0, 0) for i in range(2)], mode='edge')
        a = sum(w * np.take(p, np.arange(a.shape[axis]) + i, axis=axis)
                for i, w in enumerate((1, 4, 6, 4, 1))) / 16.0
    return a


def _sample(a, x, y):
    ix, iy = np.floor(x).astype(int), np.floor(y).astype(int)
    if np.any(ix < 0) or np.any(iy < 0) or np.any(ix + 1 >= a.shape[1]) or np.any(iy + 1 >= a.shape[0]):
        raise ValueError('Terrain source crop does not cover ground.rect')
    fx, fy = x - ix, y - iy
    return ((1-fx)*(1-fy)*a[iy, ix] + fx*(1-fy)*a[iy, ix+1]
            + (1-fx)*fy*a[iy+1, ix] + fx*fy*a[iy+1, ix+1])


def _cell(h, x0, z0, x, z):
    """Row and column of the cell that holds (x, z), clamped as height() clamps it."""
    depth, width = h.shape
    ix = min(max(math.floor((x - x0) / STEP), 0), width - 2)
    iz = min(max(math.floor((z - z0) / STEP), 0), depth - 2)
    return iz, ix


def _bilinear(h, x0, z0, x, z):
    """The triangle formula of height(), on the unrounded metre grid."""
    iz, ix = _cell(h, x0, z0, x, z)
    fx, fz = (x - x0) / STEP - ix, (z - z0) / STEP - iz
    a, b, c, d = h[iz, ix], h[iz, ix+1], h[iz+1, ix], h[iz+1, ix+1]
    if fx + fz <= 1:
        return a + (b-a)*fx + (c-a)*fz
    return d + (c-d)*(1-fx) + (b-d)*(1-fz)


def _grade(h0, fixed, data, x0, z0, stadium_level):
    """Post-pass after _relax: one flat level for the sand courts, graded out to the terrain.

    Plazas and the cells under the points the game reads (spawn, route, spots, doors, stops)
    keep their values. Free nodes move only enough to keep each edge at most
    max(LIMIT, its grade before this pass), so no other slope gets steeper.
    """
    depth, width = h0.shape
    xs = x0 + STEP * np.arange(width)
    zs = z0 + STEP * np.arange(depth)
    x, z = np.meshgrid(xs, zs)
    pinned = fixed.copy()
    points = [p['pos'] for p in data['game']['route']] + [data['spawn']['p']]
    points += [k['p'] for k in data.get('keypoints', [])] + [s['p'] for s in data.get('stops', [])]
    points += [e[:2] for e in data.get('entrances', [])]
    spots = data['game'].get('spots', [])
    points += [spots[j:j+2] for j in range(0, len(spots) - 3, 4)]
    for p in points:
        iz, ix = _cell(h0, x0, z0, float(p[0]), float(p[1]))
        pinned[iz:iz+2, ix:ix+2] = True
    # The courts take the stadium level, so the stadium, its rink and the courts meet without a step.
    cx, cz = COURTS
    level = stadium_level if stadium_level is not None else _bilinear(h0, x0, z0, cx, cz)
    c, s = math.cos(-math.radians(COURTS_YAW)), math.sin(-math.radians(COURTS_YAW))
    u = (x-cx)*c + (z-cz)*s
    v = -(x-cx)*s + (z-cz)*c
    court = (np.abs(u) <= 13.2+16) & (np.abs(v) <= 16.7+16)   # marked area plus two cells
    h = h0.copy()
    h[court & ~pinned] = level
    pinned |= court
    free = ~pinned
    lim = [np.maximum(LIMIT, np.abs(np.diff(h0, axis=ax))) for ax in (0, 1)]
    for _ in range(300):
        for _ in range(4):
            for axis in (0, 1):
                a = (slice(None, -1), slice(None)) if axis == 0 else (slice(None), slice(None, -1))
                b = (slice(1, None), slice(None)) if axis == 0 else (slice(None), slice(1, None))
                diff = h[b] - h[a]
                excess = np.sign(diff) * np.maximum(np.abs(diff) - lim[axis], 0)
                fa, fb = free[a], free[b]
                h[a] += excess * np.where(fa, np.where(fb, .5, 1), 0)
                h[b] -= excess * np.where(fb, np.where(fa, .5, 1), 0)
    return h


def build(data):
    x0, z0, x1, z1 = data['ground']['rect']
    x0, z0 = math.floor(x0 / STEP) * STEP, math.floor(z0 / STEP) * STEP
    x1, z1 = math.ceil(x1 / STEP) * STEP, math.ceil(z1 / STEP) * STEP
    xs = np.arange(round((x1-x0)/STEP)+1) * STEP + x0
    zs = np.arange(round((z1-z0)/STEP)+1) * STEP + z0
    x, z = np.meshgrid(xs, zs)
    with np.load(SOURCE, allow_pickle=False) as src:
        a = _smooth(src['elevation'].astype(np.float64))
        lat0, lon0 = data['origin_latlon']
        f = math.radians(lat0)
        mlat = 111132.954 - 559.822 * math.cos(2*f) + 1.175 * math.cos(4*f)
        mlon = 111412.84 * math.cos(f) - 93.5 * math.cos(3*f)
        lon = lon0 + x / (data['k_pos'] * mlon)
        lat = lat0 - z / (data['k_pos'] * mlat)
        h = _sample(a, (lon-float(src['lon0']))/float(src['dlon']),
                    (lat-float(src['lat0']))/float(src['dlat']))
    # The Co.Mein street level is the datum, not sea level.
    bx, bz = next(p['pos'] for p in data['game']['route'] if p['id'] == 'comein')
    datum = float(h[np.argmin(abs(zs-bz)), np.argmin(abs(xs-bx))])
    h = (h - datum) * 0.8
    fixed = np.zeros(h.shape, dtype=bool)
    fixed_height = np.zeros(h.shape)

    def level_at(px, pz):
        return float(h[np.argmin(abs(zs-pz)), np.argmin(abs(xs-px))])

    def pad(distance, height, transition=48.0):
        t = np.clip(distance / transition, 0, 1)
        t = t*t*(3-2*t)
        nonlocal h
        h = height * (1-t) + h * t
        inside = distance <= 0
        fixed[inside] = True
        fixed_height[inside] = height

    def rectangle(cx, cz, hx, hz, height, angle=0.0, transition=48.0):
        c, s = math.cos(angle), math.sin(angle)
        dx, dz = x-cx, z-cz
        u, v = dx*c + dz*s, -dx*s + dz*c
        distance = np.hypot(np.maximum(abs(u)-hx, 0), np.maximum(abs(v)-hz, 0))
        pad(distance, height, transition)

    # Building bases and the hand-built NSU plaza share the bar datum.
    rectangle(-302, -266, 207, 125, 0.0, transition=80)
    for key in ('dorm4', 'dom_uchenyh', 'yarche'):
        buildings = [b for b in data['buildings'] if b['key'] == key]
        if not buildings:
            continue
        points = [p for b in buildings for p in b['v']]
        ax, az = np.min(points, axis=0)
        bx1, bz1 = np.max(points, axis=0)
        cx, cz = (ax+bx1)/2, (az+bz1)/2
        margin = {'dorm4': 35, 'dom_uchenyh': 38, 'yarche': 30}[key]
        rectangle(cx, cz, (bx1-ax)/2+margin, (bz1-az)/2+margin, level_at(cx, cz))
    stadium_level = None
    if data.get('stadium'):
        s = data['stadium']
        cx, cz = s['p']
        # The stadium DSM includes vegetation and is close to the flat NSU plaza.
        # Reduce that local depression so the intervening blocks and roads can grade smoothly.
        stadium_level = level_at(cx, cz) * .55
        rectangle(cx, cz, s['straight']+s['outer']+10, s['outer']+12,
                  stadium_level, -math.radians(s['yaw']))
    for cx, cz, yaw, length, width, _ in data.get('rinks', []):
        height = level_at(cx, cz)
        if stadium_level is not None and math.dist((cx, cz), data['stadium']['p']) < 120:
            height = stadium_level
        rectangle(cx, cz, length/2+8, width/2+8, height, -math.radians(yaw))
    # Include one cell diagonal so interpolation remains exactly zero within 55 m.
    bx, bz = next(p['pos'] for p in data['game']['route'] if p['id'] == 'comein')
    pad(np.maximum(np.hypot(x-bx, z-bz) - 67.0, 0), 0.0, 64.0)
    edge = np.minimum.reduce(np.broadcast_arrays(x-x0, x1-x, z-z0, z1-z))
    t = np.clip(edge / 160.0, 0, 1)
    h *= t*t*(3-2*t)
    fixed[edge == 0] = True
    fixed_height[edge == 0] = 0
    h[fixed] = fixed_height[fixed]
    nodes, owners = _building_nodes(data, x0, z0, len(xs), len(zs))
    h = _relax(h, fixed, fixed_height, nodes, owners, len(data['buildings']))
    h = _grade(h, fixed, data, x0, z0, stadium_level)
    return {'origin': [x0, z0], 'step': STEP, 'width': len(xs), 'depth': len(zs),
            'cm': np.rint(h * 100).astype(int).ravel().tolist()}
