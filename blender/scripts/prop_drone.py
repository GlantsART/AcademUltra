"""Kamikaze FPV quadcopter («судный дрон»): 5-inch X-frame, strapped RPG-style warhead.

Export: game/assets/models/fpv_drone.glb, preview: blender/previews/fpv_drone*.png.
Blender: Z up, nose toward +Y (becomes -Z in Godot). Origin = centre of the frame.
Separate objects (names are used by game/scripts/fpv_drone.gd):
  Body, Payload, Prop_0 (front-left), Prop_1 (front-right), Prop_2 (rear-left), Prop_3 (rear-right)
  - the origin of every prop lies on its motor axis (spin around the local Y in Godot) and carries a
  translucent Blur_<i> disc as a child; Led - a small emissive red sphere (+ child LedGlow).
"""
from pathlib import Path
import json
import math
import struct
import sys
import time
import bpy
import bmesh
from mathutils import Vector, Matrix

ROOT = Path(__file__).resolve().parents[2]
NAME = 'fpv_drone'
BUDGET = 2000       # ASSET_SPEC.md: props up to 2k triangles

# name: (hex, metallic, roughness)
COLORS = dict(
    carbon=('1D1F24', 0.0, 0.55), plate=('363A43', 0.0, 0.5), orange=('FF6A12', 0.0, 0.45),
    white=('ECEFF2', 0.0, 0.6), olive=('5E6B2F', 0.0, 0.8), olive_dark=('424D22', 0.0, 0.85),
    strap=('B39C63', 0.0, 0.9), battery=('2C3C5A', 0.0, 0.6), steel=('8A93A0', 0.4, 0.45),
    yellow=('F2C230', 0.0, 0.6), board=('1E5A55', 0.0, 0.6), blade=('15161A', 0.0, 0.5),
)
pending, nodes, mats, LOG = [], [], {}, []


def say(*args):
    text = ' '.join(str(a) for a in args)
    LOG.append(text)
    print(text, flush=True)


def lin(hex_color):
    rgb = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in rgb]


def material(name, hex_color, metallic=0.0, rough=0.8, emission=0.0, alpha=1.0):
    m = bpy.data.materials.new(name)
    rgba = lin(hex_color) + [alpha]
    m.diffuse_color = rgba
    m.use_nodes = True
    sh = m.node_tree.nodes.get('Principled BSDF')
    sh.inputs['Base Color'].default_value = rgba
    sh.inputs['Metallic'].default_value = metallic
    sh.inputs['Roughness'].default_value = rough
    if emission:
        sh.inputs['Emission Color'].default_value = rgba
        sh.inputs['Emission Strength'].default_value = emission
    if alpha < 1.0:
        sh.inputs['Alpha'].default_value = alpha
        if hasattr(m, 'surface_render_method'):
            m.surface_render_method = 'BLENDED'
        if hasattr(m, 'blend_method'):
            try:
                m.blend_method = 'BLEND'
            except TypeError:
                pass
        m.use_backface_culling = False
    return m


def begin():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    for block in (bpy.data.meshes, bpy.data.materials):
        for item in list(block):
            block.remove(item)
    pending.clear(); nodes.clear(); mats.clear()
    for key, (h, metal, rough) in COLORS.items():
        mats[key] = material('Drone_' + key.title().replace('_', ''), h, metal, rough)
    # small emissive accents: they read in the dark and at distance
    mats['orange_glow'] = material('Drone_OrangeGlow', 'FF6A12', 0.0, 0.45, emission=1.2)
    mats['lens'] = material('Drone_Lens', '3F95FF', 0.0, 0.2, emission=1.6)
    mats['led'] = material('Drone_Led', 'FF1010', 0.0, 0.3, emission=8.0)
    mats['led_glow'] = material('Drone_LedGlow', 'FF2A14', 0.0, 0.5, emission=3.0, alpha=0.3)
    mats['blur'] = material('Drone_PropBlur', 'BFCCD9', 0.0, 0.5, alpha=0.16)


def xf(T, p):
    return (T @ Vector(p)) if T is not None else Vector(p)


def mesh(verts, faces, mat, T=None):
    pts = [tuple(xf(T, v)) for v in verts]
    data = bpy.data.meshes.new('Facet')
    data.from_pydata(pts, [], faces)
    data.update()
    ob = bpy.data.objects.new('Facet', data)
    bpy.context.collection.objects.link(ob)
    data.materials.append(mats[mat])
    bm = bmesh.new(); bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(data); bm.free(); data.update()
    pending.append(ob)
    return ob


def prism(plan, z0, z1, mat, T=None):
    """Convex plan polygon (x, y) extruded between z0 and z1."""
    n = len(plan)
    verts = [(x, y, z0) for x, y in plan] + [(x, y, z1) for x, y in plan]
    faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
    faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    return mesh(verts, faces, mat, T)


def box(center, dims, mat, T=None):
    cx, cy, cz = center
    w, d, h = dims
    plan = [(cx - w / 2, cy - d / 2), (cx + w / 2, cy - d / 2), (cx + w / 2, cy + d / 2), (cx - w / 2, cy + d / 2)]
    return prism(plan, cz - h / 2, cz + h / 2, mat, T)


def rod(a, b, r1, mat, n=8, r2=None, T=None, bottom=True):
    """Frustum / cone / cylinder between two points; r2=0 makes a cone with an apex.
    bottom=False leaves out the cap at a (hidden faces cost triangles for nothing)."""
    a, b = Vector(a), Vector(b)
    r2 = r1 if r2 is None else r2
    q = (b - a).to_track_quat('Z', 'Y')

    def ring(p, rad):
        return [p + q @ Vector((rad * math.cos(i * math.tau / n), rad * math.sin(i * math.tau / n), 0)) for i in range(n)]
    verts = ring(a, r1)
    faces = [tuple(reversed(range(n)))] if bottom else []
    if r2 > 0:
        verts += ring(b, r2)
        faces.append(tuple(range(n, 2 * n)))
        faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    else:
        verts.append(b)
        faces += [(i, (i + 1) % n, n) for i in range(n)]
    if r1 == 0:
        raise ValueError('r1 must be > 0')
    return mesh([tuple(v) for v in verts], faces, mat, T)


def disc(center, r, n, mat, T=None):
    cx, cy, cz = center
    verts = [(cx + r * math.cos(i * math.tau / n), cy + r * math.sin(i * math.tau / n), cz) for i in range(n)]
    return mesh(verts, [tuple(range(n))], mat, T)


def ball(center, r, mat, seg=8, rings=4):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r)
    verts = [tuple(Vector(v.co) + Vector(center)) for v in bm.verts]
    faces = [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return mesh(verts, faces, mat)


def part(name, pivot=(0, 0, 0), parent=None):
    """Joins everything built since the last part() into one object with its origin at pivot."""
    bpy.ops.object.select_all(action='DESELECT')
    ob = pending[0]
    for item in pending:
        item.select_set(True)
    bpy.context.view_layer.objects.active = ob
    if len(pending) > 1:
        bpy.ops.object.join()
    ob.data.transform(Matrix.Translation(-Vector(pivot)) @ ob.matrix_world)
    ob.matrix_world = Matrix.Translation(pivot)
    ob.name = name
    ob.data.name = name
    pending.clear()
    if parent is not None:
        ob.parent = parent
        ob.matrix_parent_inverse = parent.matrix_world.inverted()
    nodes.append(ob)
    return ob


# ------------------------------------------------------------------ geometry

R = 0.16            # motor offset along X and Y
PROP_Z = 0.047      # prop plane height above the frame centre
PROP_R = 0.095
PAY_Z = -0.058      # payload axis


def arm_plan(end, w0, w1, pad):
    """Tapered arm from the centre to the motor mount + octagonal pad."""
    ex, ey = end
    ln = math.hypot(ex, ey)
    ux, uy = ex / ln, ey / ln
    nx, ny = -uy, ux
    return [(nx * w0 / 2, ny * w0 / 2), (ex + nx * w1 / 2, ey + ny * w1 / 2),
            (ex - nx * w1 / 2, ey - ny * w1 / 2), (-nx * w0 / 2, -ny * w0 / 2)]


def build_body():
    # X-frame: arms (thinner) + thicker centre plate + top plate, orange standoffs, ESC board between
    for sx in (-1, 1):
        for sy in (-1, 1):
            end = (sx * R, sy * R)
            prism(arm_plan(end, .040, .028, 0), -.006, .006, 'carbon')
            pad = [(end[0] + .022 * math.cos(i * math.tau / 10), end[1] + .022 * math.sin(i * math.tau / 10)) for i in range(10)]
            prism(pad, -.0055, .0055, 'plate')
            # motor: stator base, bell with a ring, anodised cap
            rod((end[0], end[1], .0055), (end[0], end[1], .013), .015, 'plate', 6, bottom=False)
            rod((end[0], end[1], .013), (end[0], end[1], .036), .0225, 'carbon', 8, .0205)
            rod((end[0], end[1], .028), (end[0], end[1], .031), .0232, 'orange', 8, bottom=False)
            rod((end[0], end[1], .036), (end[0], end[1], .0405), .0135, 'orange_glow', 8, bottom=False)
    centre = [(-.020, .118), (.020, .118), (.050, .074), (.052, -.070), (.032, -.116),
              (-.032, -.116), (-.052, -.070), (-.050, .074)]
    prism(centre, -.008, .008, 'plate')
    prism([(x * .86, y * .94) for x, y in centre], .036, .042, 'carbon')
    for sx in (-1, 1):
        for y in (.080, -.058):
            rod((sx * .037, y, .008), (sx * .037, y, .036), .0055, 'orange', 6)
    box((0, .004, .022), (.064, .075, .010), 'board')
    # payload mount between the frame and the warhead
    box((0, .010, -.015), (.034, .110, .014), 'plate')
    # battery with strap, label, arrow and XT60 plug
    box((0, -.012, .059), (.052, .120, .034), 'battery')
    box((0, -.012, .0775), (.030, .070, .003), 'white')
    for y in (.020, -.044):
        box((0, y, .060), (.0595, .014, .044), 'orange')
        box((0, y, .0805), (.016, .016, .003), 'plate')
    box((0, -.078, .056), (.017, .016, .012), 'yellow')
    prism([(0, .098), (-.014, .066), (.014, .066)], .042, .0432, 'white')
    # FPV camera on the nose, tilted up 25 degrees
    T = Matrix.Translation((0, .108, .025)) @ Matrix.Rotation(math.radians(25), 4, 'X')
    box((0, 0, 0), (.036, .028, .036), 'plate', T)
    for sx in (-1, 1):
        box((sx * .0215, 0, -.001), (.005, .042, .044), 'orange', T)
    rod((0, .013, 0), (0, .024, 0), .0135, 'carbon', 10, T=T)
    rod((0, .024, 0), (0, .0262, 0), .0105, 'orange', 10, T=T)
    rod((0, .0262, 0), (0, .0290, 0), .0085, 'lens', 10, T=T)
    # two antennas (video + receiver) behind the battery
    for sx, tilt, ln, tip in ((1, (.12, -.45, 1.0), .150, 'orange'), (-1, (-.18, -.62, 1.0), .105, 'white')):
        base = Vector((sx * .024, -.106, .042))
        box((sx * .024, -.106, .047), (.016, .014, .012), 'plate')
        d = Vector(tilt).normalized()
        top = base + d * ln
        rod(base + Vector((0, 0, .004)), top, .0034, 'carbon', 5, .0024)
        rod(top - d * .012, top, .0042, tip, 5, .0038)
    return part('Body')


def build_payload():
    z = PAY_Z
    charge = ((0, -.062, z), (0, .060, z))
    rod(charge[0], charge[1], .034, 'olive', 10)
    rod((0, .060, z), (0, .122, z), .034, 'olive', 10, .012)            # ogive
    rod((0, .122, z), (0, .150, z), .012, 'orange_glow', 10, .0)         # nose cone
    rod((0, -.062, z), (0, -.108, z), .019, 'olive_dark', 8)            # motor tube
    rod((0, -.108, z), (0, -.134, z), .020, 'steel', 8, .027)           # nozzle
    for ang in (0, 90):                                                  # tail fins
        T = Matrix.Translation((0, 0, z)) @ Matrix.Rotation(math.radians(ang), 4, 'Y')
        box((0, -.099, 0), (.0035, .034, .088), 'olive_dark', T)
    rod((0, -.010, z), (0, -.001, z), .0352, 'orange', 10)               # warning bands
    rod((0, .036, z), (0, .045, z), .0352, 'white', 10)
    for y in (-.038, .026):                                              # straps + buckles
        rod((0, y, z), (0, y + .012, z), .0366, 'strap', 10)
        box((0, y + .006, z + .0375), (.014, .016, .006), 'plate')
    for sx in (-1, 1):
        box((sx * .0245, .010, z + .028), (.003, .1, .024), 'plate')    # mount cheeks
    return part('Payload', (0, 0, z))


def build_props():
    out = []
    names = ((-1, 1), (1, 1), (-1, -1), (1, -1))        # front-left, front-right, rear-left, rear-right
    for i, (sx, sy) in enumerate(names):
        o = Vector((sx * R, sy * R, PROP_Z))
        tip = 'orange_glow' if sy > 0 else 'white'
        base = Matrix.Translation(o)
        rod((0, 0, -.004), (0, 0, .011), .0085, 'orange' if sy > 0 else 'white', 8, T=base)
        for k in range(3):
            T = base @ Matrix.Rotation(math.tau * k / 3 + i * .4, 4, 'Z') @ Matrix.Rotation(math.radians(11), 4, 'X')
            w = lambda x: .0095 - .0043 * (x - .008) / (PROP_R - .008)   # half width along the blade
            sw = lambda x: .004 * ((x - .008) / (PROP_R - .008)) ** 2      # a little sweep
            xs = (.008, PROP_R - .020, PROP_R)

            def outline(a, b):
                return [(a, -w(a) + sw(a)), (b, -w(b) + sw(b)), (b, w(b) + sw(b)), (a, w(a) + sw(a))]
            prism(outline(xs[0], xs[2]), -.0016, .0016, 'blade', T)
            prism(outline(xs[1], xs[2]), -.0019, .0019, tip, T)
        prop = part('Prop_%d' % i, tuple(o))
        disc((o.x, o.y, o.z + .002), .098, 14, 'blur')
        part('Blur_%d' % i, tuple(o), parent=prop)
        out.append(prop)
    return out


def build_led():
    c = (0, -.094, .0505)
    box((0, -.094, .0455), (.016, .016, .007), 'board')
    ball(c, .0085, 'led', 6, 3)
    led = part('Led', c)
    ball(c, .024, 'led_glow', 6, 3)
    part('LedGlow', c, parent=led)
    return led


# ------------------------------------------------------------------ export + preview

def tris_of(objs):
    return sum(len(f.vertices) - 2 for o in objs if o.type == 'MESH' for f in o.data.polygons)


def render(path, direction, shown, margin=1.14, hide=()):
    """Ortho preview seen from `direction`; the camera is centred on and scaled to the projected bounds of the
    `shown` meshes (+ margin), so no part of the model can be cropped."""
    scene = bpy.context.scene
    for o in hide:
        o.hide_render = True
    direction = Vector(direction).normalized()
    quat = (-direction).to_track_quat('-Z', 'Y')          # the camera looks along -direction
    inv = quat.inverted()
    pts = [inv @ (o.matrix_world @ v.co) for o in shown for v in o.data.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(2)]); hi = Vector([max(p[i] for p in pts) for i in range(2)])
    centre = quat @ Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, 0))
    scale = max(hi.x - lo.x, hi.y - lo.y) * margin
    say('preview', Path(path).name, 'projected size', round(hi.x - lo.x, 3), round(hi.y - lo.y, 3), 'ortho_scale', round(scale, 3))
    scene.render.engine = 'BLENDER_WORKBENCH'
    sh = scene.display.shading
    sh.color_type = 'MATERIAL'; sh.light = 'STUDIO'; sh.show_cavity = True; sh.cavity_type = 'WORLD'
    sh.show_shadows = True; sh.background_type = 'VIEWPORT'; sh.background_color = (.29, .36, .43)
    scene.view_settings.view_transform = 'Standard'
    bpy.ops.object.camera_add(location=centre + direction * 5)
    cam = bpy.context.object
    cam.rotation_euler = quat.to_euler()
    cam.data.type = 'ORTHO'; cam.data.ortho_scale = scale
    scene.camera = cam
    scene.render.resolution_x = scene.render.resolution_y = 768
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)


def build():
    begin()
    body = build_body()
    pay = build_payload()
    props = build_props()
    led = build_led()
    bpy.ops.object.select_all(action='DESELECT')
    for ob in nodes:
        ob.select_set(True)
    out = ROOT / 'game/assets/models'; prev = ROOT / 'blender/previews'
    out.mkdir(parents=True, exist_ok=True); prev.mkdir(parents=True, exist_ok=True)
    glb = out / (NAME + '.glb')
    tris = tris_of(nodes)
    for o in nodes:
        say(f'  {o.name:10s} {tris_of([o]):4d} tris')
    assert tris <= BUDGET, f'{NAME}: {tris} tris exceed the prop budget {BUDGET}'
    started = time.time() - 2
    result = bpy.ops.export_scene.gltf(filepath=str(glb), export_format='GLB', export_apply=True, export_yup=True,
                                       use_selection=True, export_cameras=False, export_lights=False)
    assert 'FINISHED' in result, result
    # a stale file of an earlier run must not pass the checks below (with the staging redirect the stat of
    # a path prefers the file staged by this run)
    assert glb.stat().st_mtime >= started, f'{glb} was not written by this run'
    raw = glb.read_bytes()
    magic, version, length, jsize, tag = struct.unpack_from('<4sIII4s', raw)
    assert (magic, version, length, tag) == (b'glTF', 2, len(raw), b'JSON')
    doc = json.loads(raw[20:20 + jsize])
    exported = {n['name']: n for n in doc['nodes']}
    expect = {o.name for o in nodes}
    assert set(exported) == expect, (set(exported) ^ expect)
    for i in range(4):
        assert f'Prop_{i}' in exported and f'Blur_{i}' in exported
        assert exported[f'Prop_{i}'].get('children'), f'Prop_{i} has no Blur child'
    assert 'Led' in exported
    for o in nodes:
        if o.parent is None:
            x, y, z = o.location
            t = exported[o.name].get('translation', [0, 0, 0])
            assert all(abs(a - b) < 1e-5 for a, b in zip(t, (x, z, -y))), (o.name, t)
    modes = {m['name']: m.get('alphaMode', 'OPAQUE') for m in doc['materials']}
    assert modes['Drone_PropBlur'] == 'BLEND' and modes['Drone_LedGlow'] == 'BLEND', modes
    led_mat = next(m for m in doc['materials'] if m['name'] == 'Drone_Led')
    strength = led_mat.get('extensions', {}).get('KHR_materials_emissive_strength', {}).get('emissiveStrength')
    assert strength and strength > 1, led_mat
    # size in Godot axes
    pts = [o.matrix_world @ v.co for o in nodes if o.type == 'MESH' and 'Blur' not in o.name and 'Glow' not in o.name for v in o.data.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)])
    say('AABB size (x, y-up, z-depth) =', round(hi.x - lo.x, 3), round(hi.z - lo.z, 3), round(hi.y - lo.y, 3),
        '| Godot y range', round(lo.z, 3), round(hi.z, 3))
    assert .45 <= hi.x - lo.x <= .56 and .45 <= hi.y - lo.y <= .56, (lo, hi)
    hidden = [o for o in nodes if o.name.startswith('Blur') or o.name == 'LedGlow']
    shown = [o for o in nodes if o.type == 'MESH' and o not in hidden]
    for png, direction in ((NAME + '.png', (.5, .9, .95)), (NAME + '_under.png', (-.7, .8, -.55))):
        render(prev / png, direction, shown, hide=hidden)
        assert (prev / png).stat().st_mtime >= started, f'{png} was not written by this run'
    say(f'ASSET_OK {NAME} tris={tris}')
    say([(o.name, tuple(round(v, 4) for v in o.location), o.parent.name if o.parent else None) for o in nodes])
    return tris


def run():
    # stdout of the Microsoft Store launcher is not captured, so keep our own log as well
    log = ROOT / 'logs' / 'blender-build_drone.log'

    def save():
        try:
            log.parent.mkdir(parents=True, exist_ok=True)
            log.write_text('\n'.join(LOG), encoding='utf-8')
        except OSError:
            pass  # Blender may not be allowed to write outside game/ (see tools/blender/redirect.py)
    try:
        build()
    except BaseException:
        import traceback
        say(traceback.format_exc())
        save()
        raise
    save()


if __name__ == '__main__':
    run()
