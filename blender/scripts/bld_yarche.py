"""Neighbourhood grocery "Ярче!" on Tereshkova 19A, modelled after 2GIS photos (2026).

Blender +Y is the front (Godot -Z); Blender z is Godot y. Interior (shelves, tills, fridge, tiles, button,
lights) is unchanged. Outside: siding, blind front wall with the door left free, graphite fascia with the
sign, posters, address plate, canopy and a gable roof with snow.
"""
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
import bpy
from common_buildings import Batch, collider, mat

GRAPHITE = '#343B3D'
SIGN_GREEN = '#4CC22E'
SIDING = '#8E99A3'

# Outer faces of the walls and heights (Blender z). Door: 3 m wide, opening 2.5 m high.
X_OUT = 11.0
Y_FRONT = 8.0
Y_BACK = -8.0
FLOOR = .12
PLINTH = .55
DOOR_HALF = 1.5
DOOR_TOP = 2.62
WALL_TOP = 4.66
ROWS = ([PLINTH + k*(DOOR_TOP-PLINTH)/5 for k in range(6)]
        + [DOOR_TOP + k*(WALL_TOP-DOOR_TOP)/5 for k in range(1, 6)])   # 10 courses, 0.41 m each

# Roof: gable along X. Slab bottom 4.62; snow 0.08 on top; ridge height with snow 5.28 (limit 5.45).
RIDGE = 5.20
EAVE = 4.80
EAVE_Y = 8.15      # snow edge (bounds)
SLAB_Y = 8.11
SLAB_BOTTOM = 4.62
SNOW = .08
SLOPE = (RIDGE - EAVE) / EAVE_Y

SIGN_FACE = 8.37   # front of the graphite fascia


def roof_top(y):
    return RIDGE - abs(y)*SLOPE


# ------------------------------------------------------------------ small geometry helpers

def sub(a, b):
    return tuple(x-y for x, y in zip(a, b))


def cross(a, b):
    return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])


def dot(a, b):
    return sum(x*y for x, y in zip(a, b))


def centroid(pts):
    n = len(pts)
    return tuple(sum(p[i] for p in pts)/n for i in range(3))


def _emit(batch, tri, inside, material):
    a, b, c = tri
    n = cross(sub(b, a), sub(c, a))
    if dot(n, sub(centroid(tri), inside)) < 0:   # outward for convex solids
        b, c = c, b
    batch.face([a, b, c], material)


def prism(batch, a, b, material, skip=()):
    """Convex prism between two matching convex polygons a and b; side i (a[i]-a[i+1]) can be skipped."""
    inside = centroid(a+b)
    n = len(a)
    tris = [(a[0], a[i], a[i+1]) for i in range(1, n-1)]
    tris += [(b[0], b[i], b[i+1]) for i in range(1, n-1)]
    for i in range(n):
        if i in skip:
            continue
        j = (i+1) % n
        tris += [(a[i], a[j], b[j]), (a[i], b[j], b[i])]
    for t in tris:
        _emit(batch, t, inside, material)


def blob(batch, c, r, material, seg=7, rings=1):
    """Low-poly ellipsoid, poles along Y: flat in Y makes a fruit disc on a poster."""
    cx, cy, cz = c
    rx, ry, rz = r
    rows = []
    for i in range(1, rings+1):
        th = math.pi*i/(rings+1)
        rows.append([(cx+rx*math.sin(th)*math.cos(math.tau*j/seg), cy+ry*math.cos(th),
                      cz+rz*math.sin(th)*math.sin(math.tau*j/seg)) for j in range(seg)])
    top = (cx, cy+ry, cz)
    bot = (cx, cy-ry, cz)
    tris = [(top, rows[0][j], rows[0][(j+1) % seg]) for j in range(seg)]
    for k in range(len(rows)-1):
        A, B = rows[k], rows[k+1]
        for j in range(seg):
            j1 = (j+1) % seg
            tris += [(A[j], A[j1], B[j1]), (A[j], B[j1], B[j])]
    tris += [(bot, rows[-1][(j+1) % seg], rows[-1][j]) for j in range(seg)]
    for t in tris:
        _emit(batch, t, c, material)


def flat(batch, poly, y, material):
    """Flat convex polygon (x, z) in the plane y, facing +Y."""
    pts = [(x, y, z) for x, z in poly]
    for i in range(1, len(pts)-1):
        tri = (pts[0], pts[i], pts[i+1])
        if cross(sub(tri[1], tri[0]), sub(tri[2], tri[0]))[1] < 0:
            tri = (tri[0], tri[2], tri[1])
        batch.face(list(tri), material)


def rect(cx, cz, w, h):
    return [(cx-w/2, cz-h/2), (cx+w/2, cz-h/2), (cx+w/2, cz+h/2), (cx-w/2, cz+h/2)]


def segments(lo, hi, step, shift=0.0, extra=()):
    """Split [lo, hi] at joints lo+shift+k*step and at the extra cuts."""
    cuts = {lo, hi}
    cuts.update(c for c in extra if lo < c < hi)
    k = -1
    while True:
        p = lo + shift + k*step
        if p >= hi:
            break
        if p > lo:
            cuts.add(p)
        k += 1
    cuts = sorted(cuts)
    return list(zip(cuts, cuts[1:]))


def board(batch, face, t0, t1, z0, z1, s_bot, s_top, material):
    """Siding board on a wall: profile (z, out) with the bottom edge standing out s_bot."""
    prof = [(z0, 0.0), (z0, s_bot), (z1, s_top), (z1, 0.0)]
    a, b = [], []
    for z, s in prof:
        a.append(wall_point(face, t0, z, s))
        b.append(wall_point(face, t1, z, s))
    prism(batch, a, b, material, skip=(3,))   # back lies on the wall, hidden


def wall_point(face, t, z, s):
    if face == 'E':
        return (X_OUT+s, t, z)
    if face == 'W':
        return (-X_OUT-s, t, z)
    if face == 'F':
        return (t, Y_FRONT+s, z)
    return (t, Y_BACK-s, z)   # 'B'


# ------------------------------------------------------------------ text (Windows fonts, flat or extruded)

def font(name):
    path = os.path.join(os.environ.get('WINDIR', r'C:\Windows'), 'Fonts', name)
    assert os.path.isfile(path), 'Missing font: ' + path
    return bpy.data.fonts.load(path, check_existing=True)


def text_tris(body, face, extrude, res):
    """Triangles of a text line in font units (u right, v up, w out), oriented outward."""
    curve = bpy.data.curves.new('Label', 'FONT')
    curve.font = face
    curve.body = body
    curve.resolution_u = res
    curve.extrude = extrude
    obj = bpy.data.objects.new('Label', curve)
    bpy.context.collection.objects.link(obj)
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = evaluated.to_mesh()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    tris = [tuple(tuple(v.co) for v in f.verts) for f in bm.faces]
    bm.free()
    evaluated.to_mesh_clear()
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.curves.remove(curve)
    assert tris, 'No glyphs: ' + body
    volume = sum(dot(a, cross(b, c)) for a, b, c in tris)
    if volume < -1e-9 or (abs(volume) <= 1e-9 and sum(cross(sub(b, a), sub(c, a))[2] for a, b, c in tris) < 0):
        tris = [(a, c, b) for a, b, c in tris]
    return tris


def text_layout(body, face, box, depth=0.0, shear=0.0, res=2):
    """Text fitted into box = (cx, cz, width, height), reading left to right for a viewer in front.
    Typographic right is world -X. Returns triangles (x, out, z) with out = 0 at the face plane."""
    cx, cz, width, height = box
    flat_tris = text_tris(body, face, 0.0, res)
    us = [(p[0]+shear*p[1], p[1]) for tri in flat_tris for p in tri]
    u0, u1 = min(u for u, _ in us), max(u for u, _ in us)
    v0, v1 = min(v for _, v in us), max(v for _, v in us)
    s = min(width/(u1-u0), height/(v1-v0))
    mu, mv = (u0+u1)/2, (v0+v1)/2
    if depth > 0:
        solid = text_tris(body, face, depth/s, res)
        w0 = min(p[2] for tri in solid for p in tri)
    else:
        solid = flat_tris
        w0 = 0.0

    def world(p):
        u = (p[0]+shear*p[1]-mu)*s
        v = (p[1]-mv)*s
        w = (p[2]-w0)*s if depth > 0 else 0.0
        return (cx-u, w, cz+v)
    return [tuple(world(p) for p in tri) for tri in solid]


def emit(batch, tris, material, y0):
    for tri in tris:
        batch.face([(x, y0+w, z) for x, w, z in tri], material)


def flourish(batch, material, y0, x0, x1):
    """Tapered handwritten underline with a lift at the right end, flat on the front plane."""
    n = 16
    pts = []
    for k in range(n+1):
        s = k/n
        x = x0 + (x1-x0)*s
        z = 2.80 + .05*math.sin(math.pi*s) + (.12*((x-x1+1.3)/1.3)**2 if x > x1-1.3 else 0.0)
        pts.append((x, z))

    def width(s):
        return .012 + .022*math.sin(math.pi*s)
    for k in range(n):
        (ax, az), (bx, bz) = pts[k], pts[k+1]
        dx, dz = bx-ax, bz-az
        length = math.hypot(dx, dz)
        nx, nz = -dz/length, dx/length
        h0, h1 = width(k/n)/2, width((k+1)/n)/2
        quad = [(ax+nx*h0, az+nz*h0), (bx+nx*h1, bz+nz*h1), (bx-nx*h1, bz-nz*h1), (ax-nx*h0, az-nz*h0)]
        flat(batch, quad, y0, material)


# ------------------------------------------------------------------ build

def build():
    plaster = mat('Yarche_IvoryEnamel', '#E9E1CE')
    cream = mat('Yarche_CeramicCream', '#EEE9DC')
    tile = mat('Yarche_CeramicSage', '#C6D9CE')
    grout = mat('Yarche_Grout', '#9FAEA8')
    metal = mat('Yarche_AnodisedAluminium', '#ABBBC0', metallic=.38)
    trim = mat('Yarche_PetrolFrame', '#315052', metallic=.17)
    green = mat('Yarche_GroceryGreen', '#398449')
    lime = mat('Yarche_AppleGreen', '#A7CA44')
    yellow = mat('Yarche_Sunflower', '#FFD53B')
    roofmat = mat('Yarche_RoofFlashing', '#687C81', metallic=.25)
    snow = mat('Snow', '#F4F8FF')
    pane = mat('Yarche_AquaDisplayGlass', '#91CECD', roughness=.27)
    rgba = (*pane.diffuse_color[:3], .38)
    pane.diffuse_color = rgba
    pane.node_tree.nodes.get('Principled BSDF').inputs['Alpha'].default_value = .38
    button = mat('Yarche_SignalRed', '#FF292A', roughness=.32)
    goods = [mat('Yarche_'+n, c) for n, c in (
        ('Mandarin', '#F48B36'), ('Tomato', '#C9483D'), ('Milk', '#F8EFE0'),
        ('Tea', '#80AB5E'), ('Blueberry', '#576FBA'), ('Honey', '#F9CA54'))]
    graphite = mat('Yarche_Graphite', GRAPHITE)
    sign = mat('Yarche_SignGreen', SIGN_GREEN)
    siding = mat('Yarche_Siding', SIDING, metallic=.12, roughness=.6)
    plinth = mat('Yarche_Plinth', '#2D3538', roughness=.7)
    corner = mat('Yarche_CornerTrim', '#6B767F', metallic=.3, roughness=.5)
    canopy = mat('Yarche_CanopyMetal', '#7D8891', metallic=.2, roughness=.6)
    frame = mat('Yarche_PosterFrame', '#2A3236')
    paper = mat('Yarche_PosterCream', '#F1ECDD')
    cocoa = mat('Yarche_PosterBrown', '#4A3026')
    leaf = mat('Yarche_PosterGreen', '#1F6B3A')
    sand = mat('Yarche_PosterSand', '#FFE7A3')
    crate = mat('Yarche_Crate', '#9C6B3E')
    crust = mat('Yarche_BreadCrust', '#B87333')
    loaf = mat('Yarche_BreadLight', '#E3B776')
    address = mat('Yarche_AddressRed', '#C8102E')
    white = mat('Yarche_White', '#FFFFFF')
    bold = font('segoeuib.ttf')
    script = font('segoescb.ttf')

    # ---- shell: floor, inner walls (plaster), front core behind the boarding, door leaves, porch
    shell = Batch('ShopShell')

    def solid(batch, name, center, size, material):
        batch.box(center, size, material)
        collider(name+'-colonly', center, size)

    solid(shell, 'Floor', (0, 0, .06), (22, 16, .12), grout)
    solid(shell, 'Wall_W', (-10.86, 0, 2.39), (.28, 16, 4.54), plaster)
    solid(shell, 'Wall_E', (10.86, 0, 2.39), (.28, 16, 4.54), plaster)
    solid(shell, 'Wall_Rear', (0, -7.86, 2.39), (21.44, .28, 4.54), plaster)
    solid(shell, 'Lintel', (0, 7.86, 3.64), (21.44, .28, 2.04), plaster)
    # Blind front wall: the same plaster inside, the door (|x| < 1.5, z < 2.62) stays open.
    for sign_x in (-1, 1):
        shell.box((sign_x*6.11, 7.86, 1.37), (9.22, .28, 2.50), plaster)
    # Same collision as before the glazing was replaced: the blind wall blocks shots and walking.
    collider('Window_W-colonly', (-6.11, 7.86, 1.37), (9.22, .28, 2.50))
    collider('Window_E-colonly', (6.11, 7.86, 1.37), (9.22, .28, 2.50))
    # Sliding leaves, parked just inside the wall as before.
    for sign_x in (-1, 1):
        dx = sign_x*2.26
        shell.box((dx, 7.60, .16), (1.52, .10, .08), trim)
        shell.box((dx, 7.60, 2.55), (1.52, .10, .14), trim)
        for sx in (-.72, .72):
            shell.box((dx+sx, 7.60, 1.35), (.08, .10, 2.40), metal)
        shell.face([(dx-.72, 7.60, .20), (dx-.72, 7.60, 2.49),
                    (dx+.72, 7.60, 2.49), (dx+.72, 7.60, .20)], pane)
        shell.box((dx, 7.65, 1.2), (1.44, .02, .055), yellow)
    # Flat canopy over the door, underside at 2.62 m.
    shell.box((0, 8.30, 2.67), (4.8, .60, .10), canopy)   # y 8.0…8.6
    solid(shell, 'Porch', (0, 8.76, .05), (5.2, 1.52, .10), roofmat)
    shell.box((0, 8.62, .108), (3.3, .85, .016), roofmat)
    for i in range(9):
        shell.box(((i-4)*.34, 8.62, .12), (.035, .72, .009), metal)
    shell.finish()

    # ---- front: graphite fascia band, sign, four lines on each side
    facade = Batch('GroceryFascia')
    facade.box((0, 8.16, 3.64), (22, .42, 1.96), graphite)   # y 7.95…8.37, z 2.66…4.62
    # Flat letters on the front plane: a solid extrusion would cost ~3000 triangles for no visible gain.
    logo = text_layout('Ярче!', script, (0, 3.66, 4.6, 1.40), shear=.20)
    half = max(abs(x) for tri in logo for x, _, _ in tri)
    for s in (-1, 1):
        x0, x1 = half+.35, 10.6
        for z in (3.05, 3.49, 3.93, 4.37):
            facade.box((s*(x0+x1)/2, SIGN_FACE+.015, z), (x1-x0, .03, .07), sign)
    emit(facade, logo, sign, SIGN_FACE+.004)
    flourish(facade, sign, SIGN_FACE+.004, -half-.15, half+.45)
    facade.finish()

    # ---- siding: courses of boards, joints every 8 m, dark plinth, corner trims
    siding_b = Batch('Siding')
    for r, (z0, z1) in enumerate(zip(ROWS, ROWS[1:])):
        shift = 2.0 if r % 2 else 0.0
        lower = z1 <= DOOR_TOP+1e-6
        for face in 'EW':
            for t0, t1 in segments(-8.0, 8.0, 8.0, shift):
                board(siding_b, face, t0, t1, z0, z1, .022, .010, siding)
        for t0, t1 in segments(-X_OUT, X_OUT, 8.0, shift):
            board(siding_b, 'B', t0, t1, z0, z1, .022, .010, siding)
        for t0, t1 in segments(-X_OUT, X_OUT, 8.0, shift, (-DOOR_HALF, DOOR_HALF) if lower else ()):
            if lower and abs((t0+t1)/2) < DOOR_HALF:
                continue
            board(siding_b, 'F', t0, t1, z0, z1, .022, .010, siding)
    for face in 'EW':
        board(siding_b, face, -8.0, 8.0, FLOOR, PLINTH, .03, .03, plinth)
    board(siding_b, 'B', -X_OUT, X_OUT, FLOOR, PLINTH, .03, .03, plinth)
    for t0, t1 in segments(-X_OUT, X_OUT, 8.0, 0.0, (-DOOR_HALF, DOOR_HALF)):
        if abs((t0+t1)/2) < DOOR_HALF:
            continue
        board(siding_b, 'F', t0, t1, FLOOR, PLINTH, .03, .03, plinth)
    for sx in (-1, 1):
        for sy in (-1, 1):
            siding_b.box((sx*X_OUT, sy*8.0, 2.37), (.08, .08, 4.50), corner)
    siding_b.finish()

    # ---- posters beside the door, address plate
    posters = Batch('Posters')
    cz, pw, ph = 1.52, 3.4, 1.9
    # Viewer in front: left of the door is +X. Vegetables left, bakery right, plate far right.
    # left: vegetables on a crate, "Свежие продукты"
    cx = 3.65
    posters.box((cx, 8.02, cz), (pw+.1, .04, ph+.1), frame)
    flat(posters, rect(cx, cz, pw, ph), 8.045, paper)
    emit(posters, text_layout('Свежие продукты', bold, (cx, cz+.66, 2.9, .30), res=1), leaf, 8.05)
    posters.box((cx, 8.05, cz-.62), (2.3, .02, .46), crate)
    blob(posters, (cx-1.0, 8.05, cz-.28), (.17, .03, .17), goods[1])
    blob(posters, (cx-.6, 8.05, cz-.24), (.17, .03, .17), goods[1])
    blob(posters, (cx-.15, 8.05, cz-.27), (.19, .03, .19), goods[0])
    blob(posters, (cx+.3, 8.05, cz-.29), (.20, .03, .14), goods[5])
    blob(posters, (cx+.95, 8.05, cz-.25), (.42, .03, .08), goods[3])
    blob(posters, (cx+1.3, 8.05, cz-.32), (.20, .03, .20), green)
    # right: bread, "Горячая выпечка"
    cx = -3.65
    posters.box((cx, 8.02, cz), (pw+.1, .04, ph+.1), frame)
    flat(posters, rect(cx, cz, pw, ph), 8.045, cocoa)
    emit(posters, text_layout('Горячая выпечка', bold, (cx, cz+.66, 2.9, .30), res=1), sand, 8.05)
    posters.box((cx, 8.05, cz-.62), (2.5, .02, .46), crate)
    blob(posters, (cx-.7, 8.05, cz-.28), (.36, .04, .15), crust)
    blob(posters, (cx+.05, 8.05, cz-.24), (.36, .04, .15), crust)
    blob(posters, (cx+.9, 8.05, cz-.30), (.30, .035, .10), loaf)
    blob(posters, (cx-.2, 8.05, cz-.40), (.16, .03, .09), loaf)
    blob(posters, (cx+.45, 8.05, cz-.40), (.16, .03, .09), loaf)
    # address plate, red with white figures
    posters.box((-6.2, 8.015, 2.20), (.9, .03, .28), address)
    emit(posters, text_layout('19а', bold, (-6.2, 2.20, .62, .18), res=1), white, 8.034)
    posters.finish()

    # ---- roof: slab with snow, convex collider matching the snow surface
    roof = Batch('SnowRoof')

    def section(hw, z_base, lift):
        return [(-hw, z_base), (hw, z_base), (hw, roof_top(hw)+lift),
                (0.0, RIDGE+lift), (-hw, roof_top(hw)+lift)]

    def at_x(profile, x):
        return [(x, y, z) for y, z in profile]
    prism(roof, at_x(section(SLAB_Y, SLAB_BOTTOM, 0.0), -11.14), at_x(section(SLAB_Y, SLAB_BOTTOM, 0.0), 11.14), roofmat)
    prism(roof, at_x(section(EAVE_Y, EAVE-.02, SNOW), -11.18), at_x(section(EAVE_Y, EAVE-.02, SNOW), 11.18), snow)
    # Refrigeration units on the back half of the roof, tops at 5.39, snow lip to 5.455 (old bounds max).
    for x in (-5.25, -2.95):
        roof.box((x, -3.9, 5.175), (2.04, 1.26, .43), metal)
        roof.box((x, -3.9, 5.4225), (2.17, 1.40, .065), snow)
        for k in range(3):
            roof.box((x, -3.256, 5.06+.10*k), (1.71, .035, .05), trim)
    roof.finish()
    col = Batch('Roof-colonly')
    collision = mat('CollisionProxy', '#CC4488')
    prism(col, at_x(section(EAVE_Y, SLAB_BOTTOM, SNOW), -11.18), at_x(section(EAVE_Y, SLAB_BOTTOM, SNOW), 11.18), collision)
    col.finish().display_type = 'WIRE'

    # ---- interior (unchanged)
    floor = Batch('CeramicTiles')
    for ix in range(16):
        for iy in range(12):
            x = -10.72 + ix*1.34
            y = -7.72 + iy*1.30
            floor.face([(x+.01, y+.01, .122), (x+1.33, y+.01, .122),
                        (x+1.33, y+1.29, .122), (x+.01, y+1.29, .122)],
                       tile if (ix+iy) % 2 else cream)
    floor.finish()

    lights = Batch('CeilingStripLights')
    lamp = mat('Yarche_Fluorescent', '#FFF8D8')
    shader = lamp.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Emission Color'].default_value = (1, .91, .68, 1)
    shader.inputs['Emission Strength'].default_value = 1.4
    for x in (-5.6, 0, 5.6):
        for y in (-4.8, 0, 4.8):
            lights.box((x, y, 4.54), (.43, 2.36, .16), metal)
            lights.box((x, y, 4.45), (.35, 2.22, .06), lamp)
    lights.finish()

    for index, x in enumerate((-7.55, -3.7, 3.7, 7.55)):
        shelf = Batch('Gondola_%02d' % index)
        cy = -.65
        collider('Shelving_%02d-colonly' % index, (x, cy, .99), (1.15, 5.4, 1.74))
        shelf.box((x, cy, .98), (.13, 5.35, 1.70), metal)
        for j in range(3):
            z = .35+j*.55
            shelf.box((x, cy, z), (1.15, 5.4, .10), cream)
            for s in (-1, 1):
                shelf.box((x+s*.57, cy, z+.016), (.04, 5.41, .075), green)
                for k in range(5):
                    h = (.31, .38, .42)[(index+j+k) % 3]
                    sy = cy+(k-2)*1.03
                    mx = x+s*.32
                    shelf.box((mx, sy, z+.05+h/2), (.38, .80, h),
                              goods[(index*2+j+k//2+(s > 0)) % len(goods)])
                    lx, lz = mx+s*.195, z+.06+h*.52
                    label = [(lx, sy-.275, lz-.037), (lx, sy+.275, lz-.037),
                             (lx, sy+.275, lz+.037), (lx, sy-.275, lz+.037)]
                    shelf.face(label if s > 0 else label[::-1], cream)
        shelf.finish()

    for i, x in enumerate((-4.8, 4.8)):
        till = Batch('Checkout_%02d' % i)
        solid(till, 'Till_%02d' % i, (x, 4.51, .60), (2.90, 1.04, .96), green)
        till.box((x, 4.51, 1.10), (2.99, 1.13, .12), metal)
        till.box((x-.49, 4.51, 1.17), (1.6, .84, .04), trim)
        till.box((x+.78, 4.55, 1.24), (.58, .47, .19), cream)
        till.box((x+.78, 4.55, 1.40), (.15, .16, .30), trim)
        till.box((x+.78, 4.55, 1.64), (.68, .13, .43), trim)
        till.box((x+.78, 4.623, 1.64), (.55, .02, .30), lime)
        till.finish()

    cold = Batch('Refrigerator')
    solid(cold, 'Fridge', (-7.75, -6.96, 1.28), (4.7, 1.27, 2.32), cream)
    cold.box((-7.75, -6.30, 2.27), (4.73, .14, .32), green)
    for j in range(3):
        x = -9.29+j*1.54
        cold.box((x, -6.30, 1.23), (1.48, .10, 1.75), trim)
        cold.box((x, -6.234, 1.23), (1.36, .05, 1.62), tile)
        for k in range(3):
            z = .59+.50*k
            cold.box((x, -6.19, z), (1.32, .07, .045), metal)
            for col_i in (-1, 0, 1):
                bx = x+col_i*.36
                silhouette = [(-.112, 0), (-.112, .215), (-.055, .264), (-.055, .323),
                              (.055, .323), (.055, .264), (.112, .215), (.112, 0)]
                cold.face([(bx+a, -6.135, z+.026+b) for a, b in silhouette], goods[(j+k) % 6])
                cold.box((bx, -6.155, z+.359), (.132, .06, .033), cream)
        cold.box((x+.60, -6.13, 1.22), (.045, .12, .43), trim)
    cold.finish()

    # Concentric octagonal signal cap. Origin of the interactable is its centre.
    ped = Batch('ButtonPedestal')
    ped.box((0, -6.21, .23), (1.35, 1.25, .22), trim)
    ped.box((0, -6.21, .75), (.86, .83, .97), green)
    ped.box((0, -6.21, 1.26), (1.15, 1.06, .14), yellow)
    ped.box((0, -6.21, 1.36), (.64, .64, .10), trim)
    ped.finish()
    notice = Batch('ButtonHazardMarker')
    black = mat('Yarche_SafetyCharcoal', '#282C2B')
    notice.box((0, -7.64, 2.21), (2.28, .15, .72), black)
    notice.box((0, -7.55, 2.21), (2.18, .06, .62), yellow)
    for j in range(5):
        x = -.99+j*.405
        notice.face([(x, -7.512, 1.91), (x+.26, -7.512, 2.51),
                     (x+.44, -7.512, 2.51), (x+.18, -7.512, 1.91)], black)
    notice.finish()
    collider('Pedestal-colonly', (0, -6.21, .78), (1.15, 1.06, 1.31))
    cap = Batch('RedButton')

    def ring(r, z):
        return [(r*math.cos(i*math.tau/12), -6.21+r*math.sin(i*math.tau/12), z)
                for i in range(12)]
    low, mid, top = ring(.285, 1.40), ring(.285, 1.55), ring(.225, 1.60)
    cap.face(low[::-1], button)
    cap.face(top, button)
    for a, b in ((low, mid), (mid, top)):
        for i in range(12):
            j = (i+1) % 12
            cap.face([a[i], a[j], b[j], b[i]], button)
    cap.finish(origin=(0, -6.21, 1.50))


if __name__ == '__main__':
    from build_buildings import run
    run('store')
