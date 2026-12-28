"""M9 bayonet viewmodel: knife, gloved right hand (shape key Open) and sleeve.

Run: powershell -File tools/blender/run_blender.ps1 blender/scripts/weapon_m9.py
Blender axes: handle along Z, blade up (+Z), edge forward (+Y), flats face +-X. Origin - centre of the grip.
Godot after export: blade up (+Y), edge -Z. The log is also written to logs/blender-weapon_m9.log.
Optional extra views: set KNIFE_EXTRA_PREVIEWS to a folder (side, grip, open hand).
"""
from pathlib import Path
import json
import math
import os
import struct
import sys
import traceback

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import bpy
from mathutils import Matrix, Vector
import common_weapons as w

ROOT = w.ROOT
LOG = []
GRIP_R = .0145                  # handle radius
FINGER_R = .0076                # finger rod radius
WRIST = (.043, -.043, -.035)    # same wrist as the right hand of the rifles
KNIFE_DZ = -.0205               # knife moved down: fist centre stays at origin, guard sits 7 mm above the fist
FINGER_Z = (.0218, .0073, -.0072, -.0217)   # four fingers, stacked tightly


def say(*args):
    text = ' '.join(str(a) for a in args)
    LOG.append(text)
    print(text, flush=True)


# ------------------------------------------------------------------ blade
def blade_at(z):
    """Spine y, shoulder y, bevel y, edge y and half thickness at height z."""
    t = min(1, max(0, (z - .150) / .095))          # clip point: spine hollows out to the tip
    s = -.0175 + .0205 * t ** .55
    u = min(1, max(0, (z - .200) / .045))          # edge runs into the tip
    e = .0165 - .0135 * u ** 1.4
    width = e - s
    tm = .0023 * (.35 + .65 * min(1, width / .030))
    yb = e - min(.0085, .6 * width)                # bevel line of the light edge facet, 8.5 mm wide
    return s, s + .25 * width, yb, e, tm


def section(z):
    s, ysh, yb, e, tm = blade_at(z)
    return [(0, s, z), (tm, ysh, z), (tm, yb, z), (0, e, z), (-tm, yb, z), (-tm, ysh, z)]


def faces_mesh(verts, faces, mat):
    """Mesh from a shared vertex list, keeping only the vertices its faces use."""
    used = sorted({i for f in faces for i in f})
    remap = {v: k for k, v in enumerate(used)}
    return w.mesh([verts[i] for i in used], [tuple(remap[i] for i in f) for f in faces], mat)


def blade():
    """Lofted lens section: dark steel body, light bevel faces (indices 2 and 3 of the section)."""
    zs = [.064, .150, .180, .200, .215, .230, .2375]
    verts, dark, light = [], [], []
    for z in zs:
        verts += section(z)
    tip = len(verts)
    verts.append((0, .003, .245))
    for k in range(len(zs) - 1):
        for i in range(6):
            a, b = 6 * k + i, 6 * k + (i + 1) % 6
            (light if i in (2, 3) else dark).append((a, b, b + 6, a + 6))
    last = 6 * (len(zs) - 1)
    for i in range(6):
        a, b = last + i, last + (i + 1) % 6
        (light if i in (2, 3) else dark).append((a, b, tip))
    dark.append(tuple(range(6)))                   # base, hidden in the guard
    faces_mesh(verts, dark, 'blade')
    faces_mesh(verts, light, 'bladeedge')


def teeth():
    """Eight saw teeth on the spine, pointing out of the back."""
    for i in range(8):
        z = .078 + i * .0092
        s = blade_at(z)[0]
        w.profile([(s + .0006, z), (s - .0032, z + .0013), (s + .0006, z + .0084)], .004, 'blade')


def guard():
    """Cross guard in the blade plane, with a real ring on the spine side for the muzzle."""
    w.box((0, -.002, .061), (.0075, .046, .0095), 'dark', .0008)
    yc, zc, R, n = -.0345, .0605, .0125, 12
    p = [(0, yc + R * math.cos(math.tau * i / n), zc + R * math.sin(math.tau * i / n)) for i in range(n)]
    for i in range(n):
        w.rod(p[i], p[(i + 1) % n], .0032, 'dark', 6)


# ------------------------------------------------------------------ grip
def handle_rings():
    """(z, radius) rings from the pommel to the guard; the narrow rings are the grip grooves."""
    rings = [(-.0605, .0125), (-.0590, .0140), (-.0560, GRIP_R)]
    for k in range(10):
        z = -.0475 + k * .0105
        rings += [(z - .0016, GRIP_R), (z - .0006, .0126), (z + .0006, .0126), (z + .0016, GRIP_R)]
    return rings + [(.0575, GRIP_R)]


def lathe(rings, sides, mat):
    """Flat-shaded round grip from (z, radius) rings, bottom to top."""
    verts = []
    for z, r in rings:
        verts += [(r * math.cos(math.tau * (i + .5) / sides), r * math.sin(math.tau * (i + .5) / sides), z)
                  for i in range(sides)]
    faces = []
    for k in range(len(rings) - 1):
        for i in range(sides):
            a = k * sides + i
            b = k * sides + (i + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    top = (len(rings) - 1) * sides
    faces += [tuple(range(sides)), tuple(range(top, top + sides))]
    w.mesh(verts, faces, mat)


def knife():
    blade()
    teeth()
    w.box((0, -.00425, .118), (.0054, .0045, .060), 'dark')            # fuller on both flats
    hx = [(.0060 + .0038 * math.cos(math.tau * k / 6), .2100 + .0038 * math.sin(math.tau * k / 6))
          for k in range(6)]
    w.profile(hx, .0042, 'dark')                                       # hex insert near the tip
    guard()
    lathe(handle_rings(), 8, 'grip')
    w.box((0, 0, -.0628), (.0070, .0100, .0045), 'silver', .0008)     # pommel latch
    knife_obj = w.part('Knife')
    knife_obj.data.transform(Matrix.Translation((0, 0, KNIFE_DZ)))
    return knife_obj


# ------------------------------------------------------------------ hand
def polar(r, deg, z):
    a = math.radians(deg)
    return (r * math.cos(a), r * math.sin(a), z)


def hand_rods(o):
    """Glove rods (a, b, ra, rb, material, sides) of the right hand.
    o = 0: hammer grip round the handle; o = 1: open hand. Same list length, so the poses are shape keys."""
    rods = []
    # joints lie on a circle just outside the grip; the chord midpoints clear it too (see clearance())
    rc = (GRIP_R + FINGER_R) / math.cos(math.radians(20)) + .0002 + .008 * o
    for z in FINGER_Z:      # four fingers wrap the front of the grip, tight to each other
        a, b, c, d = (polar(rc, deg + 10 * o, z) for deg in (2, 42, 82, 116))
        rods += [(a, b, .0076, .0071, 'knuckle', 6), (b, c, .0071, .0066, 'glove', 6),
                 (c, d, .0066, .0062, 'glove', 6)]
    # thumb lies over the back of the grip, on its surface, not out to the side
    rt = (GRIP_R + .0080) / math.cos(math.radians(20)) + .0002 + .008 * o
    ta, tb, tc = (polar(rt, deg - 10 * o, 0) for deg in (-20, -60, -100))
    heel = (.036, -.014 - .012 * o, -.012)
    knuckle = polar(rc, 2, -.004)
    rods += [(WRIST, heel, .0165, .0125, 'glove', 6), (heel, knuckle, .0125, .0085, 'glove', 6)]
    rods += [(heel, ta, .0100, .0080, 'glove', 6), (ta, tb, .0080, .0076, 'knuckle', 6),
             (tb, tc, .0076, .0072, 'glove', 6)]
    return rods


def build_hand(name, o):
    for a, b, ra, rb, mat, n in hand_rods(o):
        w.rod(a, b, ra, mat, n, rb)
    return w.part(name)


def hand():
    obj = build_hand('Hand_R', 0)
    obj.shape_key_add(name='Basis')
    key = obj.shape_key_add(name='Open')
    tmp = build_hand('Open_tmp', 1)
    assert len(tmp.data.vertices) == len(obj.data.vertices)
    for i, v in enumerate(tmp.data.vertices):
        key.data[i].co = v.co
    shift = max((key.data[i].co - obj.data.vertices[i].co).length for i in range(len(key.data)))
    say(f'Open shape key max shift (m): {shift:.4f}')
    key.value = 0      # new keys start at 1.0 in Blender: the default pose is the closed grip
    w.nodes.remove(tmp)
    bpy.data.objects.remove(tmp)
    return obj


def sleeve():
    # Same as Sleeve_L: origin at the wrist, the arm runs along local -Y, the game turns it to the elbow.
    w.rod((0, -.62, 0), (0, -.014, 0), .068, 'cloth', 8, .036)
    w.rod((0, -.050, 0), (0, -.004, 0), .041, 'cuff', 8, .037)
    arm = w.part('Sleeve_R')
    arm.location = Vector(WRIST)
    arm.rotation_mode = 'QUATERNION'
    arm.rotation_quaternion = Vector((.053, -.128, -.057)).to_track_quat('-Y', 'Z')
    return arm


def clearance():
    """Smallest gap between the glove rods and the grip (m); below zero the fingers pass through the handle."""
    worst = 1.0
    for a, b, ra, rb, _, _ in hand_rods(0):
        a, b = Vector(a), Vector(b)
        for k in range(9):
            t = k / 8
            p = a.lerp(b, t)
            if abs(p.z) < .04:
                worst = min(worst, math.hypot(p.x, p.y) - (ra + (rb - ra) * t) - GRIP_R)
    return worst


# ------------------------------------------------------------------ output
def render(path, centre, away, scale, res=768):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    sh = scene.display.shading
    sh.color_type = 'MATERIAL'; sh.light = 'STUDIO'; sh.show_cavity = True; sh.cavity_type = 'WORLD'
    sh.show_shadows = True; sh.background_type = 'VIEWPORT'; sh.background_color = (.23, .29, .33)
    scene.view_settings.view_transform = 'Standard'
    bpy.ops.object.camera_add(location=Vector(centre) + Vector(away).normalized() * 3)
    cam = bpy.context.object
    cam.rotation_euler = (Vector(centre) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.type = 'ORTHO'; cam.data.ortho_scale = scale; scene.camera = cam
    scene.render.resolution_x = scene.render.resolution_y = res; scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'; scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam, do_unlink=True)


def posed_copy(obj, key):
    """Object with the same faces and materials, placed at the shape key's coordinates."""
    m = bpy.data.meshes.new('PosedCopy')
    m.from_pydata([tuple(p.co) for p in key.data], [], [tuple(p.vertices) for p in obj.data.polygons])
    m.update()
    for mat in obj.data.materials:
        m.materials.append(mat)
    for src, dst in zip(obj.data.polygons, m.polygons):
        dst.material_index = src.material_index
    ob = bpy.data.objects.new('PosedCopy', m)
    bpy.context.collection.objects.link(ob)
    return ob


def export(objs):
    out = ROOT / 'game/assets/models'
    prev = ROOT / 'blender/previews'
    out.mkdir(parents=True, exist_ok=True); prev.mkdir(parents=True, exist_ok=True)
    glb = out / 'knife_m9.glb'
    bpy.ops.object.select_all(action='DESELECT')
    for ob in objs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format='GLB', export_apply=False, export_morph=True,
                              export_morph_normal=True, export_yup=True, use_selection=True)
    binary = glb.read_bytes(); length = struct.unpack_from('<I', binary, 12)[0]
    doc = json.loads(binary[20:20 + length]); exported = {n['name']: n for n in doc['nodes']}
    assert set(exported) == {'Knife', 'Hand_R', 'Sleeve_R'}, exported.keys()
    hand_mesh = doc['meshes'][exported['Hand_R']['mesh']]
    assert all(len(p.get('targets', [])) == 1 for p in hand_mesh['primitives'])
    assert hand_mesh.get('extras', {}).get('targetNames', ['Open']) == ['Open']
    assert objs[1].data.shape_keys.key_blocks['Open'].value == 0
    for ob in objs:
        x, y, z = ob.location
        assert all(abs(a - b) < 1e-5 for a, b in zip(exported[ob.name].get('translation', [0, 0, 0]), (x, z, -y))), ob.name
    knife_z = [v.co.z for v in objs[0].data.vertices]
    assert abs((max(knife_z) - min(knife_z)) - .31) < .006, (min(knife_z), max(knife_z))
    tris = sum(len(p.vertices) - 2 for ob in objs if ob.type == 'MESH' for p in ob.data.polygons)
    assert tris <= 1800, tris
    say(f'ASSET_OK knife_m9 tris={tris}')
    say([(o.name, tuple(round(v, 4) for v in o.location)) for o in objs])
    return tris


def build_scene():
    knife_obj = knife()
    hand_obj = hand()
    arm = sleeve()
    return [knife_obj, hand_obj, arm]


def build():
    # stdout of the Microsoft Store launcher is not captured, so keep our own log as well
    log = ROOT / 'logs' / 'blender-weapon_m9.log'

    def save():
        try:
            log.parent.mkdir(parents=True, exist_ok=True)
            log.write_text('\n'.join(LOG), encoding='utf-8')
        except OSError:
            pass  # Blender may not be allowed to write outside game/ (see tools/blender/redirect.py)
    try:
        w.begin()
        objs = build_scene()
        say(f'grip clearance (m, must be >= 0): {clearance():.5f}')
        export(objs)
        knife_obj, hand_obj, arm = objs
        render(ROOT / 'blender/previews/knife_m9.png', (0, -.04, .07), (1.6, -.85, .75), .40)
        extra = os.environ.get('KNIFE_EXTRA_PREVIEWS')
        if extra:
            folder = Path(extra); folder.mkdir(parents=True, exist_ok=True)
            hand_obj.hide_render = arm.hide_render = True
            render(folder / 'knife_side.png', (0, 0, .07), (1, 0, 0), .36)
            hand_obj.hide_render = arm.hide_render = False
            render(folder / 'knife_player.png', (0, -.02, .06), (.25, -1, .55), .40)   # player's eye: behind, above
            render(folder / 'knife_grip.png', (0, 0, 0), (1.6, -.85, .75), .22)
            # the Open pose as a fresh object: the workbench draw ignores key and vertex edits made in place
            open_obj = posed_copy(hand_obj, hand_obj.data.shape_keys.key_blocks['Open'])
            hand_obj.hide_render = True
            render(folder / 'knife_open.png', (0, 0, 0), (1.6, -.85, .75), .22)
            hand_obj.hide_render = False
            mesh = open_obj.data
            bpy.data.objects.remove(open_obj, do_unlink=True)
            bpy.data.meshes.remove(mesh)
        say(f'preview written: {ROOT / "blender/previews/knife_m9.png"}')
    except BaseException:
        say(traceback.format_exc())
        save()
        raise
    save()


if __name__ == '__main__':
    build()
