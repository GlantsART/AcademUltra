"""Story props for stages 3 and 4: the altar with the exam ticket (new NSU building), the minigun on a tripod
and the furniture barricades in front of dormitory No.4 (chairs, sofa, kitchen stove, desk, wardrobe, mattress,
barbed wire).

Run from the project root:
    powershell -File tools/blender/run_blender.ps1 blender/scripts/build_missions.py
After --, asset names restrict the build. Front of every asset is +Y (Godot -Z), origin on the ground.
"""
from pathlib import Path
from math import sin, cos, pi, tau
import json
import os
import struct
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy
import bmesh
from mathutils import Vector, Matrix
from common_props import paint, box, rod, ball, mesh, collider, ROOT

MODELS = ROOT / 'game/assets/models'
PREVIEWS = ROOT / 'blender/previews'
FONT = Path(os.environ.get('WINDIR', r'C:\Windows')) / 'Fonts' / 'arialbd.ttf'


def glow(name, hex, strength=5.0):
    """A material that glows (candle flames): emission survives the glTF export."""
    m = bpy.data.materials.get(name)
    if m is None:
        m = paint(name, hex)
        p = m.node_tree.nodes.get('Principled BSDF')
        p.inputs['Emission Color'].default_value = m.diffuse_color
        p.inputs['Emission Strength'].default_value = strength
    return m


def metal(name, hex, k=.6):
    m = bpy.data.materials.get(name) or paint(name, hex, k)
    m.node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value = .45
    return m


def tube(name, pts, r, mat, n=4):
    """An open tube along a polyline (barbed wire): no caps, few triangles."""
    verts, faces = [], []
    for i, p in enumerate(pts):
        p = Vector(p)
        d = (Vector(pts[min(i + 1, len(pts) - 1)]) - Vector(pts[max(i - 1, 0)])).normalized()
        u = d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
        v = d.cross(u)
        verts.extend(tuple(p + r * (cos(tau * k / n) * u + sin(tau * k / n) * v)) for k in range(n))
        if i:
            a, b = (i - 1) * n, i * n
            faces.extend((a + k, a + (k + 1) % n, b + (k + 1) % n, b + k) for k in range(n))
    return mesh(name, verts, faces, mat)


def text(name, body, size, mat, at, rot_z=0.0, lift=.0006):
    """Flat Cyrillic text in the XY plane (reads along +X, up is +Y), centred on `at`, then turned by rot_z."""
    curve = bpy.data.curves.new(name, 'FONT')
    curve.font = bpy.data.fonts.load(str(FONT), check_existing=True)
    curve.body = body
    curve.size = size
    curve.align_x = 'CENTER'
    curve.align_y = 'CENTER'
    curve.resolution_u = 2
    curve.extrude = 0
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    graph = bpy.context.evaluated_depsgraph_get()
    m = bpy.data.meshes.new_from_object(obj.evaluated_get(graph))
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.curves.remove(curve)
    assert len(m.polygons) > 0, 'empty text: ' + body
    rot = Matrix.Rotation(rot_z, 4, 'Z')
    m.transform(Matrix.Translation(Vector((at[0], at[1], at[2] + lift))) @ rot)
    o = bpy.data.objects.new(name, m)
    bpy.context.collection.objects.link(o)
    o.data.materials.clear()
    o.data.materials.append(mat)
    return o


# ---------------------------------------------------------------- export

def _clear():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    bpy.data.orphans_purge(do_recursive=True)


def _normals(objs):
    for o in objs:
        if o.type != 'MESH':
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()


def _join(name, objs, pivot=(0, 0, 0)):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if len(objs) > 1:
        bpy.ops.object.join()
    body = bpy.context.object
    body.name = name
    body.data.name = name + 'Mesh'
    bpy.context.scene.cursor.location = pivot
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    bpy.context.scene.cursor.location = (0, 0, 0)
    return body


def _tris(objs):
    return sum(len(f.vertices) - 2 for o in objs if o.type == 'MESH' for f in o.data.polygons)


def _preview(name, objs, direction=(-.62, 1, .52)):
    sc = bpy.context.scene
    camdata = bpy.data.cameras.new('Preview')
    cam = bpy.data.objects.new('Preview', camdata)
    sc.collection.objects.link(cam)
    sc.camera = cam
    direction = Vector(direction).normalized()
    cam.rotation_euler = (-direction).to_track_quat('-Z', 'Y').to_euler()
    rot = cam.rotation_euler.to_quaternion()
    pts = [rot.inverted() @ (o.matrix_world @ v.co) for o in objs if o.type == 'MESH' and not o.name.endswith('-colonly')
           for v in o.data.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    cam.location = rot @ ((lo + hi) * .5) + direction * 25
    camdata.type = 'ORTHO'
    camdata.ortho_scale = max((hi - lo)[:2]) * 1.13
    sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading
    sh.light = 'STUDIO'
    sh.color_type = 'MATERIAL'
    sh.show_shadows = True
    sh.show_cavity = True
    sh.cavity_type = 'WORLD'
    sh.background_type = 'VIEWPORT'
    sh.background_color = (.29, .36, .43)
    sc.view_settings.view_transform = 'Standard'
    sc.render.resolution_x = sc.render.resolution_y = 768
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = 'PNG'
    sc.render.filepath = str(PREVIEWS / (name + '.png'))
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam, do_unlink=True)


def _export(name, objs):
    MODELS.mkdir(parents=True, exist_ok=True)
    PREVIEWS.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    path = MODELS / (name + '.glb')
    res = bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_apply=True, export_yup=True,
                                    use_selection=True, export_cameras=False, export_lights=False)
    assert 'FINISHED' in res
    raw = path.read_bytes()
    magic, version, length, jsize, tag = struct.unpack_from('<4sIII4s', raw)
    assert (magic, version, length, tag) == (b'glTF', 2, len(raw), b'JSON')
    return json.loads(raw[20:20 + jsize])


def single(name, build, budget=2000, needs_collider=True):
    """Everything visible joins into one mesh named `name`; `-colonly` boxes stay separate (Godot colliders)."""
    _clear()
    build()
    parts = list(bpy.context.scene.objects)
    cols = [o for o in parts if o.name.endswith('-colonly')]
    visible = [o for o in parts if o not in cols]
    body = _join(name, visible)
    for o in cols:
        o.select_set(True)
    _normals([body] + cols)
    tris = _tris([body])
    assert tris <= budget, f'{name} exceeds budget: {tris}'
    assert cols or not needs_collider, f'{name}: missing collider'
    doc = _export(name, [body] + cols)
    assert {n['name'] for n in doc['nodes']} == {o.name for o in [body] + cols}, doc['nodes']
    for o in cols:
        o.hide_render = True
    _preview(name, [body])
    print(f'ASSET_OK {name} tris={tris}', flush=True)


# ---------------------------------------------------------------- altar and ticket

ALTAR_TOP = 1.14   # height of the cloth the ticket lies on (the game puts the ticket there)


def altar():
    stone, light, dark = '#8D949B', '#AEB4BA', '#6E757C'
    velvet, gold, wax = '#9C1B2B', '#D9A931', '#F2E6C8'
    box('Plinth', (0, 0, .11), (1.95, 1.25, .22), stone)
    box('Step', (0, 0, .30), (1.62, .98, .16), light)
    box('Body', (0, 0, .67), (1.30, .70, .58), light)
    # 0.18 wide, not 0.14: the outer face sits 2 cm proud of the body's side (x = ±.65), not on it (z-fighting)
    for x in (-.58, .58):
        box('Pilaster', (x, .0, .67), (.18, .76, .58), dark)
    box('Slab', (0, 0, 1.03), (1.52, .88, .14), stone)
    box('Slab lip', (0, 0, .955), (1.40, .80, .04), dark)
    # red cloth over the middle, hanging down front and back, gold fringe
    # cloth top and flaps are 1.02 wide; the top is 1.00 and the flap top 1 cm lower, so no side or top faces coincide
    box('Cloth top', (0, 0, ALTAR_TOP - .01), (1.00, .9, .02), velvet)
    for y in (-.45, .45):
        box('Cloth flap', (0, y, .93), (1.02, .02, .40), velvet)
        box('Fringe', (0, y * 1.03, .735), (1.00, .03, .03), gold)
    # carved front: a ring and a bar, like a seal
    box('Seal bar', (0, .352, .67), (.62, .02, .05), dark)
    rod('Seal ring', (0, .35, .67), (0, .37, .67), .17, dark, 12)
    rod('Seal inner', (0, .36, .67), (0, .375, .67), .12, light, 12)
    # candles on the corners of the slab
    for x in (-.64, .64):
        for y in (-.33, .33):
            rod('Candle', (x, y, 1.10), (x, y, 1.10 + (.26 if y > 0 else .18)), .034, wax, 8)
            ball('Flame', (x, y, 1.10 + (.26 if y > 0 else .18) + .045), (.02, .02, .045), glow('Flame', '#FFB52E', 6.0))
            ball('Wax drip', (x, y, 1.105), (.05, .05, .012), wax)
    for x, y in ((-.86, .52), (.86, -.52), (.8, .55), (-.9, -.5)):
        ball('Snow drift', (x, y, .2), (.22, .12, .08), 'Snow')
    box('Snow on step', (-.55, .42, .39), (.5, .12, .02), 'Snow')
    box('Snow on slab', (.62, -.3, 1.105), (.22, .2, .02), 'Snow')
    collider('Altar', (0, 0, .58), (1.5, .9, 1.16))


def exam_ticket():
    """0.40 x 0.28 m exam ticket. Built for a reader at -Y, then turned to face +Y (the altar's front)."""
    paper, ink, red, blue = '#F6F1E2', '#1E2533', '#B3121F', '#2C4FA8'
    parts = [box('Paper', (0, 0, .002), (.40, .28, .004), paper)]
    z = .004
    parts.append(text('Header', 'ЭКЗАМЕНАЦИОННЫЙ БИЛЕТ', .02, paint('Ink', ink), (0, .105, z)))
    parts.append(box('Rule', (0, .085, z + .0004), (.34, .003, .0008), ink))
    parts.append(text('Title', 'АВТОМАТ', .074, paint('RedInk', red), (0, .03, z)))
    parts.append(text('Subject', 'по ОРГ', .05, paint('Ink', ink), (0, -.04, z)))
    parts.append(box('Line', (-.06, -.1, z + .0004), (.16, .002, .0008), ink))
    for k, (a, b) in enumerate((((-.13, -.09), (-.1, -.075)), ((-.1, -.075), (-.08, -.095)), ((-.08, -.095), (-.04, -.08)))):
        parts.append(rod('Signature', (a[0], a[1], z + .0008), (b[0], b[1], z + .0008), .0018, paint('BlueInk', blue), 4))
    parts.append(rod('Stamp', (.12, -.08, z), (.12, -.08, z + .0006), .045, paint('BlueInk', blue), 16))
    parts.append(rod('Stamp hole', (.12, -.08, z + .0006), (.12, -.08, z + .0012), .037, paper, 16))
    parts.append(text('Stamp text', 'НГУ', .022, paint('BlueInk', blue), (.12, -.08, z + .0012)))
    for o in parts:   # turn the sheet so that it reads from the altar's front (+Y)
        o.matrix_world = Matrix.Rotation(pi, 4, 'Z') @ o.matrix_world


# ---------------------------------------------------------------- minigun on a tripod

MG_PIVOT = (0, 0, 1.0)     # Yaw: top of the tripod column
MG_TRUNNION = (0, 0, 1.12)  # Gun: pitch axis; the barrels point +Y along z = 1.12
MG_MUZZLE = (0, 1.02, 1.12)


def minigun_build():
    olive, steel, dark, brass, black = '#4B5640', '#3C4148', '#2A2E33', '#C9A13B', '#1C1E21'
    m_steel = metal('GunSteel', steel)
    m_dark = metal('GunDark', dark)
    tripod = [rod('Column', (0, 0, .55), (0, 0, .98), .045, m_dark, 10),
              rod('Collar', (0, 0, .58), (0, 0, .66), .07, olive, 10)]
    for a in (pi / 2, pi / 2 + tau / 3, pi / 2 + 2 * tau / 3):
        foot = (cos(a) * .78, sin(a) * .78, .03)
        tripod.append(rod('Leg', (cos(a) * .05, sin(a) * .05, .62), foot, .028, olive, 8))
        tripod.append(rod('Brace', (0, 0, .4), (cos(a) * .4, sin(a) * .4, .33), .015, olive, 6))
        tripod.append(box('Foot', (foot[0], foot[1], .015), (.12, .12, .03), olive))
        tripod.append(ball('Snow on foot', (foot[0], foot[1], .04), (.1, .1, .035), 'Snow'))
    yaw = [rod('Turntable', (0, 0, .98), (0, 0, 1.03), .09, m_steel, 12)]
    for x in (-.115, .115):
        yaw.append(box('Cradle plate', (x, 0, 1.08), (.025, .16, .16), m_steel))
    gun = [box('Receiver', (0, -.07, 1.12), (.15, .40, .15), m_dark),
           rod('Motor', (0, -.2, 1.215), (0, .02, 1.215), .045, m_steel, 10),
           box('Feed', (-.09, -.03, 1.1), (.05, .16, .09), m_steel)]
    for x in (-.13, .13):   # spade grips with the trigger bar
        gun.append(rod('Grip arm', (x * .6, -.26, 1.12), (x, -.42, 1.12), .016, m_dark, 6))
        gun.append(rod('Spade grip', (x, -.42, 1.02), (x, -.42, 1.22), .022, black, 8))
    gun.append(rod('Trigger bar', (-.13, -.40, 1.15), (.13, -.40, 1.15), .01, black, 6))
    gun.append(box('Ammo box', (-.33, -.08, .98), (.20, .32, .22), olive))
    gun.append(box('Ammo lid', (-.33, -.08, 1.10), (.21, .33, .02), m_dark))
    gun.append(ball('Snow on box', (-.35, -.1, 1.115), (.08, .12, .018), 'Snow'))
    prev = None
    for k in range(9):   # ammo belt from the box up to the feed
        t = k / 8
        p = (-.33 + .24 * t, -.05 + .02 * t, 1.11 + .1 * sin(pi * t) - .02 * t)
        if prev:
            gun.append(rod('Belt', prev, p, .022, paint('Brass', brass), 6))
        prev = p
    barrels = []
    for k in range(6):
        a = tau * k / 6
        x, z = cos(a) * .045, 1.12 + sin(a) * .045
        barrels.append(rod('Barrel', (x, .12, z), (x, .98, z), .014, m_steel, 6))
        barrels.append(rod('Muzzle ring', (x, .97, z), (x, 1.0, z), .017, m_dark, 6))
    for y in (.16, .55, .9):
        barrels.append(rod('Clamp', (0, y, 1.12), (0, y + .035, 1.12), .072, m_dark, 12))
    barrels.append(rod('Rotor', (0, .05, 1.12), (0, .16, 1.12), .07, m_steel, 12))
    return tripod, yaw, gun, barrels


def build_minigun():
    """Separate nodes for the game: Tripod (fixed), Yaw (turns), Gun (pitches, child of Yaw),
    Barrels (spin about +Y, child of Gun) and the Muzzle empty."""
    _clear()
    tripod, yaw, gun, barrels = minigun_build()
    t = _join('Tripod', tripod)
    y = _join('Yaw', yaw, MG_PIVOT)
    g = _join('Gun', gun, MG_TRUNNION)
    b = _join('Barrels', barrels, MG_TRUNNION)
    mz = bpy.data.objects.new('Muzzle', None)
    bpy.context.collection.objects.link(mz)
    mz.location = MG_MUZZLE
    for child, parent in ((g, y), (b, g), (mz, g)):
        child.parent = parent
        child.matrix_parent_inverse = parent.matrix_world.inverted()
    objs = [t, y, g, b, mz]
    _normals(objs)
    tris = _tris(objs)
    assert tris <= 4000, tris
    doc = _export('minigun', objs)
    nodes = {n['name']: n for n in doc['nodes']}
    assert set(nodes) == {'Tripod', 'Yaw', 'Gun', 'Barrels', 'Muzzle'}, nodes.keys()
    # glTF is Y-up: a Blender point (x, y, z) is (x, z, -y) there; check the pivots came out right
    def local(o):
        return (o.parent.matrix_world.inverted() @ o.matrix_world if o.parent else o.matrix_world).translation
    for o in objs:
        x, yy, z = local(o)
        tr = nodes[o.name].get('translation', [0, 0, 0])
        assert all(abs(a - b) < 1e-4 for a, b in zip(tr, (x, z, -yy))), (o.name, tr, (x, z, -yy))
    assert [doc['nodes'][i]['name'] for i in nodes['Gun']['children']] in (['Barrels', 'Muzzle'], ['Muzzle', 'Barrels'])
    _preview('minigun', [t, y, g, b])
    print(f'ASSET_OK minigun tris={tris}', flush=True)


# ---------------------------------------------------------------- barricade furniture

def fort_sofa():
    fabric, dark, wood = '#6F7F4A', '#55633A', '#6B4A32'
    box('Base', (0, 0, .21), (1.84, .80, .26), dark)
    for x in (-.43, .43):
        box('Seat cushion', (x, .07, .41), (.84, .62, .15), fabric)
    back = box('Backrest', (0, -.31, .66), (1.68, .20, .50), fabric)
    back.rotation_euler.x = -.14
    for x in (-.92, .92):
        box('Armrest', (x, 0, .40), (.13, .82, .48), wood)
        box('Snow on armrest', (x, 0, .652), (.11, .7, .03), 'Snow')
    for x in (-.85, .85):
        for y in (-.33, .33):
            rod('Leg', (x, y, 0), (x, y, .09), .025, wood, 6)
    box('Snow on back', (0, -.36, .93), (1.5, .16, .04), 'Snow')
    ball('Snow on seat', (.35, .1, .49), (.4, .22, .03), 'Snow')
    collider('Sofa', (0, 0, .43), (1.97, .84, .86))


def fort_chair():
    wood, vinyl = '#A0703F', '#7A2E25'
    box('Seat', (0, 0, .45), (.42, .42, .04), wood)
    box('Seat pad', (0, .01, .48), (.38, .36, .03), vinyl)
    for x in (-.18, .18):
        for y in (-.18, .18):
            rod('Leg', (x, y, 0), (x, y, .45), .018, wood, 6)
        rod('Back post', (x, -.19, .45), (x, -.22, .92), .018, wood, 6)
    box('Back board', (0, -.21, .8), (.4, .03, .16), wood)
    box('Back rail', (0, -.205, .58), (.36, .02, .04), wood)
    ball('Snow on seat', (0, .02, .505), (.17, .15, .025), 'Snow')
    box('Snow on back', (0, -.215, .885), (.38, .04, .025), 'Snow')
    collider('Chair', (0, -.02, .46), (.44, .46, .92))


def fort_table():
    top, wood, metal_c = '#B58B5B', '#7D5A3A', '#8F959B'
    box('Top', (0, 0, .735), (1.2, .62, .035), top)
    box('Apron', (0, 0, .68), (1.1, .52, .07), wood)
    for x in (-.54, .54):
        for y in (-.25, .25):
            box('Leg', (x, y, .34), (.045, .045, .68), wood)
    box('Drawer box', (.32, 0, .6), (.42, .5, .1), wood)
    box('Drawer front', (.32, .26, .6), (.4, .02, .08), top)
    rod('Drawer pull', (.26, .28, .6), (.38, .28, .6), .008, metal_c, 6)
    box('Snow on top', (-.15, .02, .763), (.8, .5, .025), 'Snow')
    collider('Table', (0, 0, .38), (1.2, .62, .76))


def fort_stove():
    enamel, black, chrome, glass = '#ECECE6', '#26282B', '#A9AFB6', '#2B3540'
    box('Body', (0, 0, .43), (.5, .56, .86), enamel)
    box('Plinth', (0, .02, .04), (.48, .54, .08), black)
    box('Top', (0, 0, .865), (.52, .58, .015), enamel)
    for x in (-.12, .12):
        for y in (-.12, .12):
            rod('Burner', (x, y, .87), (x, y, .885), .072 if y > 0 else .058, black, 12)
    box('Back panel', (0, -.27, .94), (.5, .03, .14), enamel)
    box('Oven door', (0, .285, .4), (.44, .02, .44), enamel)
    box('Oven window', (0, .297, .42), (.3, .01, .2), glass)
    rod('Door handle', (-.17, .31, .64), (.17, .31, .64), .012, chrome, 6)
    for x in (-.15, -.05, .05, .15):
        rod('Knob', (x, .28, .76), (x, .32, .76), .022, black, 8)
    box('Rust streak', (.16, .286, .18), (.06, .01, .16), '#9C6A3C')
    box('Snow on top', (.0, -.05, .885), (.4, .3, .025), 'Snow')
    collider('Stove', (0, 0, .47), (.52, .6, .94))


def fort_wardrobe():
    wood, door, chrome = '#7A5436', '#8B6240', '#B9BEC4'
    box('Carcass', (0, 0, .95), (.9, .55, 1.9), wood)
    box('Cornice', (0, 0, 1.92), (.96, .6, .05), wood)
    for x in (-.222, .222):
        box('Door', (x, .282, 1.0), (.43, .02, 1.7), door)
        rod('Handle', (x * .12, .3, .95), (x * .12, .3, 1.15), .009, chrome, 6)
    box('Mirror', (.222, .294, 1.2), (.3, .005, .8), '#AFC3CF')
    for x in (-.4, .4):
        box('Foot', (x, .2, .025), (.06, .06, .05), wood)
    box('Snow on top', (0, 0, 1.955), (.86, .52, .03), 'Snow')
    collider('Wardrobe', (0, 0, .97), (.92, .58, 1.94))


def fort_mattress():
    white, blue = '#E7E3D6', '#4466AA'
    box('Mattress', (0, 0, .08), (1.9, .8, .16), white)
    for k in range(7):
        x = -.81 + k * .27
        box('Stripe', (x, 0, .161), (.07, .8, .004), blue)
        for y in (-.401, .401):
            box('Stripe side', (x, y, .08), (.07, .004, .16), blue)
    for x in (-.6, 0, .6):
        for y in (-.2, .2):
            ball('Button', (x, y, .163), (.018, .018, .008), '#8A8573')
    box('Stain', (.3, .1, .162), (.22, .16, .003), '#C8B98F')
    ball('Snow', (-.4, -.05, .17), (.4, .25, .03), 'Snow')
    collider('Mattress', (0, 0, .08), (1.9, .8, .16))


def fort_wire():
    """3 m of concertina wire on three X-shaped wooden stakes; no collider (grannies wade through it slower)."""
    steel = metal('Wire', '#8A8F96', .7)
    wood = '#6B5136'
    loops, per = 13, 10
    pts = []
    for i in range(loops * per + 1):
        t = i / per
        a = tau * t
        pts.append((-1.45 + 2.9 * i / (loops * per), sin(a) * .42, .47 + cos(a) * .42))
    tube('Coil', pts, .006, steel)
    for i in range(0, loops * per, 4):   # barbs: little crosses on the coil
        p = Vector(pts[i])
        tube('Barb', [tuple(p + Vector((-.025, -.02, .02))), tuple(p + Vector((.025, .02, -.02)))], .004, steel)
    for x in (-1.3, 0, 1.3):
        for s in (-1, 1):
            rod('Stake', (x, s * .38, 0), (x, -s * .3, .98), .03, wood, 6)
        ball('Snow on stake', (x, 0, .7), (.08, .06, .03), 'Snow')
    rod('Top wire', (-1.45, 0, .92), (1.45, 0, .92), .005, steel, 4)


FORTS = {
    'fort_sofa': fort_sofa, 'fort_chair': fort_chair, 'fort_table': fort_table, 'fort_stove': fort_stove,
    'fort_wardrobe': fort_wardrobe, 'fort_mattress': fort_mattress,
}


def run(targets):
    if 'altar' in targets:
        single('altar', altar)
    if 'exam_ticket' in targets:
        single('exam_ticket', exam_ticket, budget=6000, needs_collider=False)
    if 'minigun' in targets:
        build_minigun()
    for name, fn in FORTS.items():
        if name in targets:
            single(name, fn)
    if 'fort_wire' in targets:
        single('fort_wire', fort_wire, budget=2600, needs_collider=False)


ALL = ['altar', 'exam_ticket', 'minigun', *FORTS, 'fort_wire']

if __name__ == '__main__':
    names = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    unknown = set(names) - set(ALL)
    assert not unknown, f'unknown assets: {unknown}'
    run(names or ALL)
