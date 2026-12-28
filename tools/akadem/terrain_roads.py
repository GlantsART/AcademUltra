"""Bake terrain-following road meshes. build(data) adds the NGU links and returns bytes."""
import math
import struct
import zlib

import terrain

ROAD_Y = {'trunk': .07, 'primary': .07, 'secondary': .065, 'tertiary': .06,
          'unclassified': .055, 'residential': .055, 'living_street': .05,
          'service': .045, 'pedestrian': .04, 'footway': .035, 'cycleway': .035,
          'path': .03, 'track': .03, 'steps': .035, 'bridleway': .03}
TILE = 1024.0  # metres; smaller tiles cost more draw calls than they save
MAIN = {'trunk', 'primary', 'secondary', 'tertiary'}
CAR = MAIN | {'unclassified', 'residential', 'living_street', 'service'}
LINKS = [
    ('service', 3.5, (-478.29, -227.2), (-463.78, -231.71), (-488.08, -223.03), (-456.8, -233.84)),
    ('footway', 2.2, (-443.76, -294.26), (-438.99, -279.83), (-444.87, -297.59), (-436.28, -271.64)),
]


def add(a, b):
    return (a[0] + b[0], a[1] + b[1])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1])


def mul(a, s):
    return (a[0] * s, a[1] * s)


def unit(a):
    length = math.hypot(*a)
    return mul(a, 1 / length) if length else (0.0, 0.0)


def mix(a, b, t):
    return add(a, mul(sub(b, a), t))


def cross(a, b):
    return a[0] * b[1] - a[1] * b[0]


def offsets(pts, off):
    out = []
    for i, p in enumerate(pts):
        if i == 0:
            d, scale = unit(sub(pts[1], p)), 1
        elif i == len(pts) - 1:
            d, scale = unit(sub(p, pts[i-1])), 1
        else:
            d0, d1 = unit(sub(p, pts[i-1])), unit(sub(pts[i+1], p))
            d = unit(add(d0, d1))
            if d == (0.0, 0.0):
                d = d1
            scale = min(2.0, 1.0 / max(abs(d[0]*d0[0] + d[1]*d0[1]), .01))
        out.append(add(p, mul((-d[1], d[0]), off * scale)))
    return out


def clip(poly, nx, nz, limit):
    if not poly:
        return []
    out = []
    prev = poly[-1]
    pd = prev[0]*nx + prev[1]*nz - limit
    for p in poly:
        d = p[0]*nx + p[1]*nz - limit
        if (d <= 0) != (pd <= 0):
            out.append(mix(prev, p, pd / (pd-d)))
        if d <= 0:
            out.append(p)
        prev, pd = p, d
    return out


def hull(points):
    p = sorted(set(map(tuple, points)))
    if len(p) < 3:
        return []
    def half(seq):
        out = []
        for v in seq:
            while len(out) >= 2 and cross(sub(out[-1], out[-2]), sub(v, out[-1])) <= 0:
                out.pop()
            out.append(v)
        return out
    return half(p)[:-1] + half(reversed(p))[:-1]


class Mesh:
    def __init__(self):
        self.vertices = bytearray()
        self.normals = bytearray()
        self.indices = bytearray()
        self.lookup = {}

    def triangle(self, a, b, c, normal):
        for p in (a, b, c):
            pos = struct.pack('<3f', *p)
            norm = struct.pack('<3f', *normal)
            key = pos + norm
            idx = self.lookup.get(key)
            if idx is None:
                idx = len(self.vertices) // 12
                self.lookup[key] = idx
                self.vertices.extend(pos)
                self.normals.extend(norm)
            self.indices.extend(struct.pack('<I', idx))


class Layer:
    """One road layer, split into TILE x TILE metre meshes; triangle order is kept per tile."""
    def __init__(self):
        self.tiles = {}

    def triangle(self, a, b, c, normal):
        cx, cz = (a[0] + b[0] + c[0]) / 3, (a[2] + b[2] + c[2]) / 3
        key = (math.floor(cx / TILE), math.floor(cz / TILE))
        mesh = self.tiles.get(key)
        if mesh is None:
            mesh = self.tiles[key] = Mesh()
        mesh.triangle(a, b, c, normal)


class Baker:
    def __init__(self, grid):
        self.grid = grid
        self.ox, self.oz = grid['origin']
        self.step = grid['step']
        self.width, self.depth, self.cm = grid['width'], grid['depth'], grid['cm']
        if self.step <= 0 or self.width < 2 or self.depth < 2 or len(self.cm) != self.width*self.depth:
            raise ValueError('Invalid terrain grid')
        self.meshes = [Layer() for _ in range(6)]

    def point(self, p, y, outside=False):
        if outside:
            return (p[0], y, p[1])
        x = min(max(p[0], self.ox), self.ox + (self.width-1)*self.step)
        z = min(max(p[1], self.oz), self.oz + (self.depth-1)*self.step)
        return (p[0], terrain.height(self.grid, x, z) + y, p[1])

    def emit(self, mesh, poly, y, outside):
        if len(poly) < 3:
            return
        for i in range(1, len(poly)-1):
            a, b, c = poly[0], poly[i], poly[i+1]
            area = cross(sub(b, a), sub(c, a))
            if abs(area) < 1e-7:
                continue
            if area < 0:
                b, c = c, b
            va, vb, vc = self.point(a, y, outside), self.point(b, y, outside), self.point(c, y, outside)
            ux, uy, uz = (vb[j]-va[j] for j in range(3))
            vx, vy, vz = (vc[j]-va[j] for j in range(3))
            # Front normal is v x u (clockwise winding seen from the top).
            n = (vy*uz-vz*uy, vz*ux-vx*uz, vx*uy-vy*ux)
            if n[1] <= 0:
                raise ValueError('Terrain surface faces down')
            length = math.sqrt(sum(k*k for k in n))
            mesh.triangle(va, vb, vc, tuple(k/length for k in n))

    def surface(self, mesh, poly, y):
        if len(poly) < 3:
            return
        if len(poly) == 4:
            turns = [cross(sub(poly[(i+1) % 4], poly[i]),
                           sub(poly[(i+2) % 4], poly[(i+1) % 4])) for i in range(4)]
            if min(turns) < -1e-9 and max(turns) > 1e-9:
                # Keep a concave or crossed miter from being filled as a convex polygon.
                a, b, c, d = poly
                ac1, ac2 = cross(sub(b, a), sub(c, a)), cross(sub(c, a), sub(d, a))
                bd1, bd2 = cross(sub(c, b), sub(d, b)), cross(sub(d, b), sub(a, b))
                if ac1 * ac2 >= 0 or bd1 * bd2 < 0:
                    self.surface(mesh, [a, b, c], y)
                    self.surface(mesh, [a, c, d], y)
                else:
                    self.surface(mesh, [b, c, d], y)
                    self.surface(mesh, [b, d, a], y)
                return
        s, ox, oz = self.step, self.ox, self.oz
        xmin, xmax = min(p[0] for p in poly), max(p[0] for p in poly)
        for ix in range(math.floor((xmin-ox)/s), math.floor((xmax-ox)/s)+1):
            x = ox + ix*s
            strip = clip(clip(poly, -1, 0, -x), 1, 0, x+s)
            if len(strip) < 3:
                continue
            zmin, zmax = min(p[1] for p in strip), max(p[1] for p in strip)
            for iz in range(math.floor((zmin-oz)/s), math.floor((zmax-oz)/s)+1):
                z = oz + iz*s
                cell = clip(clip(strip, 0, -1, -z), 0, 1, z+s)
                if len(cell) >= 3:
                    outside = ix < 0 or iz < 0 or ix >= self.width-1 or iz >= self.depth-1
                    self.emit(mesh, clip(cell, 1, 1, x+z+s), y, outside)
                    self.emit(mesh, clip(cell, -1, -1, -x-z-s), y, outside)

    def ribbon(self, mesh, pts, width, y):
        if len(pts) < 2:
            return
        left, right = offsets(pts, width/2), offsets(pts, -width/2)
        for i in range(len(pts)-1):
            self.surface(mesh, [left[i], right[i], right[i+1], left[i+1]], y)
        for p in (pts[0], pts[-1]):
            poly = [add(p, (math.cos(math.tau*k/10)*width/2, math.sin(math.tau*k/10)*width/2))
                    for k in range(10)]
            self.surface(mesh, poly, y)

    def edge_breaks(self, a, b):
        """Parameters where an edge crosses a terrain cell boundary or diagonal."""
        result = [0.0, 1.0]
        for start, end, origin in ((a[0], b[0], self.ox), (a[1], b[1], self.oz),
                                   (a[0]+a[1], b[0]+b[1], self.ox+self.oz)):
            delta = end-start
            if abs(delta) < 1e-12:
                continue
            lo, hi = sorted((start, end))
            first = math.floor((lo-origin)/self.step)+1
            last = math.ceil((hi-origin)/self.step)
            for k in range(first, last):
                t = (origin+k*self.step-start)/delta
                if 1e-10 < t < 1-1e-10:
                    result.append(t)
        result.sort()
        return [t for i, t in enumerate(result) if i == 0 or t-result[i-1] > 1e-9]

    def kerb(self, pts, off, spans):
        left, right = offsets(pts, off-.11), offsets(pts, off+.11)
        top, side = self.meshes[3:5]
        for i in range(len(pts)-1):
            d = unit(sub(pts[i+1], pts[i]))
            n = (-d[1], 0.0, d[0])
            key = '%d:%d' % (1 if off > 0 else -1, i)
            for start, end in spans.get(key, [[0, 1]]):
                a, b = mix(left[i], left[i+1], start), mix(left[i], left[i+1], end)
                c, d1 = mix(right[i], right[i+1], start), mix(right[i], right[i+1], end)
                self.surface(top, [a, b, d1, c], .14)
                for first, last, normal in ((a, b, tuple(-v for v in n)), (c, d1, n)):
                    breaks = self.edge_breaks(first, last)
                    for t, u in zip(breaks, breaks[1:]):
                        p, q = mix(first, last, t), mix(first, last, u)
                        middle = mix(p, q, .5)
                        outside = (middle[0] < self.ox or middle[1] < self.oz or
                                   middle[0] > self.ox + (self.width-1)*self.step or
                                   middle[1] > self.oz + (self.depth-1)*self.step)
                        v0, v1 = self.point(p, .14, outside), self.point(q, .14, outside)
                        v2, v3 = self.point(q, -.03, outside), self.point(p, -.03, outside)
                        # Builder.tri uses clockwise winding as seen from the front.
                        ux, uy, uz = (v1[k]-v0[k] for k in range(3))
                        vx, vy, vz = (v2[k]-v0[k] for k in range(3))
                        cross3 = (uy*vz-uz*vy, uz*vx-ux*vz, ux*vy-uy*vx)
                        if sum(cross3[k]*normal[k] for k in range(3)) > 0:
                            side.triangle(v0, v2, v1, normal)
                            side.triangle(v0, v3, v2, normal)
                        else:
                            side.triangle(v0, v1, v2, normal)
                            side.triangle(v0, v2, v3, normal)


def build(data):
    """Return compressed binary; modifies data['roads'] by adding NGU arch links once."""
    roads = data['roads']
    for cls, width, a, b, near_a, near_b in LINKS:
        start, end = add(a, mul(unit(sub(near_a, a)), .5)), add(b, mul(unit(sub(near_b, b)), .5))
        link = {'cls': cls, 'w': width, 'pts': [list(start), list(end)], 'mark': False, 'oneway': False}
        if link not in roads:
            roads.append(link)
    baker = Baker(data['terrain'])
    main, car, walk, _, _, marks = baker.meshes
    for r in roads:
        cls, pts, width = r.get('cls', 'footway'), r.get('pts', []), float(r.get('w', 2))
        baker.ribbon(main if cls in MAIN else car if cls in CAR else walk, pts, width, ROAD_Y.get(cls, .03))
        if cls in CAR and cls != 'service' and len(pts) > 1:
            for sign in (-1, 1):
                baker.kerb(pts, sign*(width/2+.1), r.get('spans', {}))
        if not r.get('mark', False):
            continue
        acc = 0.0
        for i in range(len(pts)-1):
            a, b = pts[i], pts[i+1]
            seg = math.dist(a, b)
            if seg < .01:
                continue
            direction = mul(sub(b, a), 1/seg)
            n = mul((-direction[1], direction[0]), .08)
            for lo, hi in r.get('spans', {}).get('0:%d' % i, [[0, 1]]):
                start, end = seg*lo, seg*hi
                t = start - math.fmod(acc+start, 9)
                while t < end:
                    low, high = max(start, t), min(t+3, end)
                    if high-low > .55:
                        p, q = add(a, mul(direction, low)), add(a, mul(direction, high))
                        baker.surface(marks, [add(p, n), sub(p, n), sub(q, n), add(q, n)], .085)
                    t += 9
            acc += seg
    for patch in data.get('junctions', []):
        points = hull(patch[1])
        baker.surface(main if patch[0] else car, points, .071 if patch[0] else .056)
    for c in data.get('crossings', []):
        p, d = c['p'], unit(c['d'])
        across = (-d[1], d[0])
        half, k = c.get('w', 8)*.5-.4, -c.get('w', 8)*.5+.4
        while k <= half:
            q, a, b = add(p, mul(across, k)), mul(d, 1.6), mul(across, .25)
            baker.surface(marks, [sub(sub(q, a), b), sub(add(q, a), b), add(add(q, a), b), add(sub(q, a), b)], .085)
            k += 1
    # ARD2: per layer, tile count, then per tile vertices, normals, indices (no empty tiles).
    result = bytearray(b'ARD2')
    for layer in baker.meshes:
        result.extend(struct.pack('<I', len(layer.tiles)))
        for key in sorted(layer.tiles):
            mesh = layer.tiles[key]
            for buf in (mesh.vertices, mesh.normals, mesh.indices):
                packed = zlib.compress(buf, 6)
                result.extend(struct.pack('<II', len(buf), len(packed)))
                result.extend(packed)
    return bytes(result)
