"""Pitched roofs for outlines that style.hip_roof cannot take: hips on L/U/T-shaped outlines and gable roofs.

The outline is covered by axis-aligned wings, rectangles along its two main directions (the longest edge and
the edge at right angles to it). Each wing gets a hip or gable roof with the pitch and eave of style.hip_roof.
Wings may overlap: where two cross, a valley forms. Wing k is lowered by k * STEP, so two wings never have
coplanar faces (z-fighting). An outline that does not fit a set of wings is rejected: roof() returns None and
the caller keeps its flat roof. Plain right-angled rectangles stay with style.hip_roof (exact for them; this
module agrees with it to a few cm on near-rectangles).

roof(ring, top, gabled=False, holes=()) -> (verts, tris, rise), the style.hip_roof format: verts [[x, y, z]]
with absolute y, tris a flat index list with front faces up, rise = ridge height above the eave.
Courtyards must be passed as holes (inner rings), or the roof covers them.
"""
import math

import geom

PITCH = math.tan(math.radians(24.0))  # as style.hip_roof
EAVE = 0.45
STEP = 0.03        # height step between wings
MIN_WIDTH = 2.5    # narrower wings are not roofed
MAX_WINGS = 6
MAX_CELLS = 400
ORTHO_DEG = 8.0    # edges of 2 m or more must lie this close to the two main directions
GRID = 0.25        # sample step of the coverage check
LINE_TOL = 0.3     # edge lines closer than this count as one line


def roof(ring, top, gabled=False, holes=(), pitch=24.0):
    """Roof for the outline, or None when it is not a reliable set of wings. holes: inner rings (courtyards).

    pitch: roof slope in degrees (24 as style.hip_roof by default)."""
    outer = geom.clean_ring([tuple(p) for p in ring])
    inner = [geom.clean_ring([tuple(p) for p in h]) for h in holes]
    if len(outer) < 4 or abs(geom.signed_area(outer)) < 20 or not _simple(outer):
        return None
    if any(len(h) < 3 for h in inner):
        return None
    # main directions: the longest edge and the one at right angles to it
    a, b = max(_edges(outer), key=lambda e: math.dist(*e))
    ang = math.atan2(b[1] - a[1], b[0] - a[0])
    for p, q in _edges(outer):
        if math.dist(p, q) >= 2.0:
            d = (math.atan2(q[1] - p[1], q[0] - p[0]) - ang) % (math.pi / 2)
            if min(d, math.pi / 2 - d) > math.radians(ORTHO_DEG):
                return None
    c, s = math.cos(ang), math.sin(ang)
    ox = sum(p[0] for p in outer) / len(outer)
    oz = sum(p[1] for p in outer) / len(outer)

    def to_local(p):
        dx, dz = p[0] - ox, p[1] - oz
        return (dx * c + dz * s, dz * c - dx * s)

    def to_world(p):
        return (ox + p[0] * c - p[1] * s, oz + p[0] * s + p[1] * c)

    loc = [to_local(p) for p in outer]
    holes_l = [[to_local(p) for p in h] for h in inner]
    wings = _wings(loc, holes_l)
    if wings is None or not _covers(loc, holes_l, wings):
        return None
    return _build(wings, loc, holes_l, top, gabled, to_world, math.tan(math.radians(pitch)))


# ---------------------------------------------------------------- outline

def _edges(ring):
    return list(zip(ring, ring[1:] + ring[:1]))


def _cross_seg(p1, p2, q1, q2):
    def o(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    return o(p1, p2, q1) * o(p1, p2, q2) < 0 and o(q1, q2, p1) * o(q1, q2, p2) < 0


def _simple(ring):
    e = _edges(ring)
    for i in range(len(e)):
        for j in range(i + 2, len(e)):
            if i == 0 and j == len(e) - 1:
                continue
            if _cross_seg(*e[i], *e[j]):
                return False
    return True


def _solid(p, outer, holes):
    return geom.inside(p, outer) and not any(geom.inside(p, h) for h in holes)


def _lines(v):
    """Sorted values, merged where they lie within LINE_TOL: one line per group (its mean)."""
    v = sorted(v)
    groups = [[v[0]]]
    for x in v[1:]:
        if x - groups[-1][-1] <= LINE_TOL:
            groups[-1].append(x)
        else:
            groups.append([x])
    return [sum(g) / len(g) for g in groups]


# ---------------------------------------------------------------- wings

def _wings(outer, holes):
    """Maximal rectangles of the solid cells of the grid made from the edge lines, largest first.

    Wings may overlap, so the union is exact. None when there are too many, or one is too narrow.
    """
    xl = [min(p[0] for p in outer), max(p[0] for p in outer)]
    zl = [min(p[1] for p in outer), max(p[1] for p in outer)]
    for r in [outer] + holes:
        for p, q in _edges(r):
            if math.dist(p, q) < 0.3:
                continue
            if abs(q[0] - p[0]) >= abs(q[1] - p[1]):
                zl.append((p[1] + q[1]) / 2)   # edge along x: a line of constant z
            else:
                xl.append((p[0] + q[0]) / 2)
    X, Z = _lines(xl), _lines(zl)
    nx, nz = len(X) - 1, len(Z) - 1
    if nx < 1 or nz < 1 or nx * nz > MAX_CELLS:
        return None
    solid = {(i, j) for i in range(nx) for j in range(nz)
             if _solid(((X[i] + X[i + 1]) / 2, (Z[j] + Z[j + 1]) / 2), outer, holes)}
    if not solid:
        return None
    P = [[0] * (nz + 1) for _ in range(nx + 1)]   # prefix counts of solid cells
    for i in range(nx):
        for j in range(nz):
            P[i + 1][j + 1] = P[i][j + 1] + P[i + 1][j] - P[i][j] + ((i, j) in solid)
    rects = [(i0, i1, j0, j1) for i0 in range(nx) for i1 in range(i0 + 1, nx + 1)
             for j0 in range(nz) for j1 in range(j0 + 1, nz + 1)
             if P[i1][j1] - P[i0][j1] - P[i1][j0] + P[i0][j0] == (i1 - i0) * (j1 - j0)]
    # only wide enough rectangles may be wings (a thin bar would otherwise be picked for its area)
    rects = [r for r in rects if min(X[r[1]] - X[r[0]], Z[r[3]] - Z[r[2]]) >= MIN_WIDTH]
    rects.sort(key=lambda r: -(X[r[1]] - X[r[0]]) * (Z[r[3]] - Z[r[2]]))

    def cells(r):
        return {(i, j) for i in range(r[0], r[1]) for j in range(r[2], r[3])}

    chosen, done = [], set()
    for r in rects:
        if not cells(r) <= done:
            chosen.append(r)
            done |= cells(r)
            if done >= solid:
                break
    if done < solid:
        return None
    keep = list(chosen)                                # drop wings that the other wings already cover
    for r in sorted(chosen, key=lambda r: (r[1] - r[0]) * (r[3] - r[2])):
        rest = set().union(*[cells(o) for o in keep if o != r])
        if cells(r) <= rest:
            keep.remove(r)
    if len(keep) > MAX_WINGS:
        return None
    return [(X[i0], X[i1], Z[j0], Z[j1]) for i0, i1, j0, j1 in keep]


def _covers(outer, holes, wings):
    """The wings fill the outline without holes, without eaves hanging inside it and without roof beyond the eave.

    A solid point deeper than 0.5 m must lie in a wing (not only in an eave). Outside the outline a wing may reach
    0.25 m past the wall (slanted walls), and its eave 1.5 * EAVE past it (a corner eave reaches EAVE * sqrt 2).
    """
    edges = [e for r in [outer] + holes for e in _edges(r)]

    def dist(p):
        return min(geom.seg_dist(p, a, b) for a, b in edges)

    xs = [p[0] for p in outer]
    zs = [p[1] for p in outer]
    x = min(xs) + GRID / 2
    while x < max(xs):
        z = min(zs) + GRID / 2
        while z < max(zs):
            p = (x, z)
            in_wall = any(w[0] <= x <= w[1] and w[2] <= z <= w[3] for w in wings)
            in_eave = in_wall or any(w[0] - EAVE <= x <= w[1] + EAVE and w[2] - EAVE <= z <= w[3] + EAVE
                                     for w in wings)
            solid = _solid(p, outer, holes)
            if solid:
                if not in_eave and dist(p) > 0.1:
                    return False                      # hole
                if in_eave and not in_wall and dist(p) > 0.5:
                    return False                      # eave hangs inside the building
            elif in_wall and dist(p) > 0.25:
                return False                          # roof beyond the wall (or over a yard)
            elif in_eave and dist(p) > 1.5 * EAVE:
                return False                          # eave over a yard
            z += GRID
        x += GRID
    return True


# ---------------------------------------------------------------- geometry

def _sub(p, q):
    return (p[0] - q[0], p[1] - q[1], p[2] - q[2])


def _cross(u, v):
    return (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])


def _dot(u, v):
    return u[0] * v[0] + u[1] * v[1] + u[2] * v[2]


def _front(idx, verts, centre):
    """Winding: the right-hand normal points into the solid (down on a roof, inward on a gable end).

    Returns the index triple in that order, or None for a degenerate triangle.
    """
    p, q, r = (verts[i] for i in idx)
    n = _cross(_sub(q, p), _sub(r, p))
    size = math.hypot(*n)
    if size < 1e-3:
        return None
    if abs(n[1]) >= 0.5 * size:
        want = (0.0, -1.0, 0.0)                       # roof face
    else:
        g = ((p[0] + q[0] + r[0]) / 3, (p[2] + q[2] + r[2]) / 3)
        want = (centre[0] - g[0], 0.0, centre[1] - g[1])   # gable end: towards the wing centre
    return list(idx) if _dot(n, want) > 0 else [idx[0], idx[2], idx[1]]


def _wing_mesh(a, b, top, gabled, exposed, slope=PITCH):
    """One wing in (s, t, y): s along the ridge (half length a), t across (half width b). Returns (pts, tris, rise).

    Hip: eaves at all four sides, ridge height top + b * slope (same as style.hip_roof). Gable: eaves on the long
    sides only; a gable end (its triangle from the wall top to the ridge) is drawn only where it is exposed.
    slope = tan(pitch).
    """
    ye = top - EAVE * slope
    yr = top + b * slope
    if gabled:
        e = b + EAVE
        pts = [(-a, -e, ye), (a, -e, ye), (a, e, ye), (-a, e, ye), (-a, 0, yr), (a, 0, yr)]
        tris = [(0, 1, 5), (0, 5, 4), (3, 2, 5), (3, 5, 4)]
        if exposed[0]:
            k = len(pts)
            pts += [(a, -b, top), (a, b, top)]
            tris.append((k, k + 1, 5))
        if exposed[1]:
            k = len(pts)
            pts += [(-a, -b, top), (-a, b, top)]
            tris.append((k, k + 1, 4))
        return pts, tris, (b + EAVE) * slope
    hu, hv = a + EAVE, b + EAVE
    ridge = hu - hv
    if ridge < 0.05:                                   # square wing: pyramid
        pts = [(-hu, -hv, ye), (hu, -hv, ye), (hu, hv, ye), (-hu, hv, ye), (0, 0, yr)]
        tris = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)]
    else:
        pts = [(-hu, -hv, ye), (hu, -hv, ye), (hu, hv, ye), (-hu, hv, ye), (-ridge, 0, yr), (ridge, 0, yr)]
        tris = [(0, 1, 5), (0, 5, 4), (1, 2, 5), (2, 3, 4), (2, 4, 5), (3, 0, 4)]
    return pts, tris, hv * slope


def _build(wings, outer, holes, top, gabled, to_world, slope=math.tan(math.radians(24.0))):
    verts, tris, rise = [], [], 0.0
    for k, (x0, x1, z0, z1) in enumerate(wings):      # largest first; wing k sits k * STEP lower
        cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
        long_x = x1 - x0 >= z1 - z0
        a = (x1 - x0 if long_x else z1 - z0) / 2
        b = (z1 - z0 if long_x else x1 - x0) / 2

        def at(s, t):                                  # wing (s, t) -> outline (x, z)
            return (cx + s, cz + t) if long_x else (cx + t, cz + s)

        exposed = (not _solid(at(a + 0.3, 0), outer, holes), not _solid(at(-a - 0.3, 0), outer, holes))
        pts, ts, r = _wing_mesh(a, b, top - STEP * k, gabled, exposed, slope)
        rise = max(rise, r)
        centre = to_world((cx, cz))
        base = len(verts)
        for s, t, y in pts:
            wx, wz = to_world(at(s, t))
            verts.append([round(wx, 2), round(y, 2), round(wz, 2)])
        for tri in ts:
            f = _front([base + i for i in tri], verts, centre)
            if f is not None:
                tris += f
    if not tris:
        return None
    return verts, tris, round(rise, 2)
