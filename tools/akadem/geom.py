"""Small 2D geometry helpers (no external deps). Points are (x, z) tuples in metres."""
import math


def signed_area(ring):
    return 0.5 * sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1]))


def centroid(ring):
    a = signed_area(ring)
    if abs(a) < 1e-9:
        return (sum(p[0] for p in ring) / len(ring), sum(p[1] for p in ring) / len(ring))
    cx = cz = 0.0
    for p, q in zip(ring, ring[1:] + ring[:1]):
        f = p[0] * q[1] - q[0] * p[1]
        cx += (p[0] + q[0]) * f
        cz += (p[1] + q[1]) * f
    return (cx / (6 * a), cz / (6 * a))


def inside(p, ring):
    x, z = p
    hit = False
    for (a, b), (c, d) in zip(ring, ring[1:] + ring[:1]):
        if (b > z) != (d > z) and x < a + (c - a) * (z - b) / (d - b):
            hit = not hit
    return hit


def seg_dist(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dz * dz
    t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l2))
    return math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dz)


def along(a, d, t, side=0):
    return (a[0] + t * d[0] - side * d[1], a[1] + t * d[1] + side * d[0])


def direction(a, b):
    length = math.dist(a, b) or 1
    return ((b[0] - a[0]) / length, (b[1] - a[1]) / length)


def local(p, origin, d):
    x, z = p[0] - origin[0], p[1] - origin[1]
    return x * d[0] + z * d[1], z * d[0] - x * d[1]


def capsule_cut(p, d, length, a, b, radius):
    """Interval of a straight kerb/stripe p + d*t covered by the round-ended ribbon a..b."""
    axis = direction(a, b)
    u = local(p, a, axis)
    v = local(along(p, d, length), a, axis)
    cut = clip_segment_rect(u, v, (0, -radius, math.dist(a, b), radius))
    ts = [math.dist(u, q) for q in cut] if cut and a != b else []
    for q in (a, b):
        t, h = local(q, p, d)
        if abs(h) < radius:
            dx = math.sqrt(radius * radius - h * h)
            ts.extend([t - dx, t + dx])
    if ts and max(ts) > 0 and min(ts) < length:
        return max(0, min(ts)), min(length, max(ts))


def ribbon_edge(pts, offset):
    """Same capped miters as AkademWorld._offsets."""
    result = []
    for i, p in enumerate(pts):
        a = direction(pts[i - 1], p) if i else direction(p, pts[1])
        b = direction(p, pts[i + 1]) if i + 1 < len(pts) else a
        d = direction((-a[0], -a[1]), b)
        if d == (0, 0):
            d = b
        result.append(along(p, d, 0, offset / max(0.5, a[0] * d[0] + a[1] * d[1])))
    return result


def ring_dist(r1, r2):
    """Distance between two polygon outlines (0 if one contains a vertex of the other)."""
    if inside(r1[0], r2) or inside(r2[0], r1):
        return 0.0
    best = math.inf
    for p in r1:
        for a, b in zip(r2, r2[1:] + r2[:1]):
            best = min(best, seg_dist(p, a, b))
    for p in r2:
        for a, b in zip(r1, r1[1:] + r1[:1]):
            best = min(best, seg_dist(p, a, b))
    return best


def bbox(points):
    xs = [p[0] for p in points]
    zs = [p[1] for p in points]
    return (min(xs), min(zs), max(xs), max(zs))


def clean_ring(ring, eps=0.05):
    """Drop the closing duplicate, near-duplicate and collinear vertices."""
    if len(ring) > 1 and math.dist(ring[0], ring[-1]) < eps:
        ring = ring[:-1]
    out = []
    for p in ring:
        if not out or math.dist(out[-1], p) > eps:
            out.append(p)
    if len(out) > 1 and math.dist(out[0], out[-1]) <= eps:
        out.pop()
    changed = True
    while changed and len(out) > 3:
        changed = False
        for i in range(len(out)):
            a, b, c = out[i - 1], out[i], out[(i + 1) % len(out)]
            cross = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
            if abs(cross) < eps * max(math.dist(a, c), 1e-6):
                out.pop(i)
                changed = True
                break
    return out


def clip_segment_rect(a, b, rect):
    """Liang-Barsky. rect = (x0, z0, x1, z1). Returns clipped (a, b) or None."""
    lo, hi = 0.0, 1.0
    d = (b[0] - a[0], b[1] - a[1])
    for i in (0, 1):
        mn, mx = rect[i], rect[i + 2]
        if abs(d[i]) < 1e-12:
            if not mn <= a[i] <= mx:
                return None
        else:
            s, t = (mn - a[i]) / d[i], (mx - a[i]) / d[i]
            lo, hi = max(lo, min(s, t)), min(hi, max(s, t))
            if lo > hi:
                return None
    return ((a[0] + d[0] * lo, a[1] + d[1] * lo), (a[0] + d[0] * hi, a[1] + d[1] * hi))


def clip_polyline_rect(pts, rect):
    runs, cur = [], []
    for a, b in zip(pts, pts[1:]):
        c = clip_segment_rect(a, b, rect)
        if c is None:
            if len(cur) > 1:
                runs.append(cur)
            cur = []
            continue
        if cur and math.dist(cur[-1], c[0]) < 1e-6:
            cur.append(c[1])
        else:
            if len(cur) > 1:
                runs.append(cur)
            cur = [c[0], c[1]]
    if len(cur) > 1:
        runs.append(cur)
    return runs


def _cross(o, a, b):
    return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


def _seg_hit(p1, p2, q1, q2):
    """Proper intersection (touching at endpoints does not count)."""
    d1, d2 = _cross(q1, q2, p1), _cross(q1, q2, p2)
    d3, d4 = _cross(p1, p2, q1), _cross(p1, p2, q2)
    return ((d1 > 1e-9 and d2 < -1e-9) or (d1 < -1e-9 and d2 > 1e-9)) and \
           ((d3 > 1e-9 and d4 < -1e-9) or (d3 < -1e-9 and d4 > 1e-9))


def triangulate(outer, holes=()):
    """Ear clipping with hole bridging.

    Returns (vertices, triangles): vertices = outer + holes concatenated (outer CCW,
    holes CW after normalisation), triangles = flat index list, CCW.
    """
    outer = list(outer)
    if signed_area(outer) < 0:
        outer.reverse()
    hs = []
    for h in holes:
        h = list(h)
        if len(h) < 3:
            continue
        if signed_area(h) > 0:
            h.reverse()
        hs.append(h)
    verts = outer[:]
    poly = list(range(len(outer)))
    hole_idx = []
    for h in hs:
        hole_idx.append(list(range(len(verts), len(verts) + len(h))))
        verts.extend(h)

    def edges_of(idx_list):
        return [(verts[idx_list[i]], verts[idx_list[(i + 1) % len(idx_list)]]) for i in range(len(idx_list))]

    # bridge holes, rightmost first
    order = sorted(range(len(hole_idx)), key=lambda k: -max(verts[i][0] for i in hole_idx[k]))
    for k in order:
        hid = hole_idx[k]
        mi = max(range(len(hid)), key=lambda j: verts[hid[j]][0])
        m = verts[hid[mi]]
        blockers = edges_of(poly) + [e for kk in order for e in edges_of(hole_idx[kk])]
        cands = sorted(range(len(poly)), key=lambda j: math.dist(verts[poly[j]], m))
        pick = cands[0]
        for j in cands:
            p = verts[poly[j]]
            if not any(_seg_hit(m, p, a, b) for a, b in blockers):
                pick = j
                break
        rot = hid[mi:] + hid[:mi]
        poly = poly[:pick + 1] + rot + [rot[0], poly[pick]] + poly[pick + 1:]

    tris = []
    idx = poly[:]
    guard = 0
    while len(idx) > 3 and guard < 100000:
        guard += 1
        n = len(idx)
        found = False
        for i in range(n):
            ia, ib, ic = idx[i - 1], idx[i], idx[(i + 1) % n]
            a, b, c = verts[ia], verts[ib], verts[ic]
            if _cross(a, b, c) <= 1e-9:
                continue
            ok = True
            for j in idx:
                p = verts[j]
                if p == a or p == b or p == c:
                    continue
                if _cross(a, b, p) >= -1e-9 and _cross(b, c, p) >= -1e-9 and _cross(c, a, p) >= -1e-9:
                    ok = False
                    break
            if ok:
                tris += [ia, ib, ic]
                idx.pop(i)
                found = True
                break
        if not found:
            # degenerate leftovers: drop the flattest vertex and keep going
            n = len(idx)
            i = min(range(n), key=lambda i: abs(_cross(verts[idx[i - 1]], verts[idx[i]], verts[idx[(i + 1) % n]])))
            idx.pop(i)
    if len(idx) == 3 and _cross(verts[idx[0]], verts[idx[1]], verts[idx[2]]) > 1e-9:
        tris += idx
    return verts, tris
