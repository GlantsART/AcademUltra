"""Arkady Parovozov, the faceted superhero of the rescue. Metres, feet at zero, front +Y.

The asset key is arkady. Each moving part is a rigid mesh in its joint's
coordinates. No skeleton, textures, camera or lighting are needed at runtime.
"""
import json
import struct
import time
import traceback

import bpy
from mathutils import Vector
from common_chars import ROOT, MODELS, PREVIEWS, Part, preview, reset

NAME = 'arkady'
LOG = []
BLUE = ('Arkady_Cobalt', '1359DD')
LIGHT = ('Arkady_Azure', '2584F5')
INK = ('Arkady_Midnight', '102B68')
ICE = ('Arkady_Glacier', '68DEFA')
RED = ('Arkady_Signal', 'F5243B')
RUBY = ('Arkady_Crimson', 'C21135')
DARK = ('Arkady_Wine', '791534')
GOLD = ('Arkady_Sun', 'FFCF21')
OCHRE = ('Arkady_Brass', 'ED890C')
SKIN = ('Arkady_Sand', 'F4B580')
TAN = ('Arkady_Terracotta', 'CD7352')
HAIR = ('Arkady_Walnut', '512A23')
BROW = ('Arkady_Espresso', '301C21')
SILVER = ('Arkady_Silver', 'DCE6ED')


def say(*args):
    line = ' '.join(map(str, args))
    print(line, flush=True)
    LOG.append(line)


def block(p, mat, rows, cut=.32):
    """Loft chamfered rectangular sections (height, x, y, half-width, half-depth)."""
    c = 1 - cut
    plan = [(-c, -1), (c, -1), (1, -c), (1, c), (c, 1), (-c, 1), (-1, c), (-1, -c)]
    p._rings([[(x + w*i, y + d*j, z) for i, j in plan] for z, x, y, w, d in rows], mat)


def plate(p, mat, outline, y, depth=.008):
    """Extrude a graphic drawn in the XZ plane, e.g. the engine on the shield."""
    p._rings([[(x, level, z) for x, z in outline] for level in (y-depth, y)], mat)


def mirror(points, sign):
    return [(x*sign, z) for x, z in points]


def torso():
    p = Part('Body', (0, 0, 1.20))
    block(p, INK, [(.82, 0, 0, .135, .094), (.92, 0, 0, .195, .13),
                   (1.04, 0, 0, .165, .11)])
    block(p, BLUE, [(.995, 0, 0, .156, .107), (1.11, 0, 0, .174, .127),
                    (1.34, 0, -.008, .281, .175), (1.456, 0, -.015, .309, .173),
                    (1.515, 0, 0, .225, .137), (1.565, 0, 0, .115, .101)])
    for s in (-1, 1):
        block(p, LIGHT, [(1.257, s*.114, .106, .092, .063),
                         (1.319, s*.137, .12, .122, .089),
                         (1.438, s*.139, .108, .147, .081),
                         (1.495, s*.122, .072, .106, .067)])
        for i in range(3):
            z = 1.05 + .069*i
            y = .118 + .012*i
            x = s*(.053 + .006*i)
            w = .048 + .006*i
            block(p, BLUE, [(z, x, y, w*.83, .025), (z+.046, x, y, w, .046),
                            (z+.068, x, y, w*.94, .029)])
        # Ice-blue shoulder flash and two swept gold wings.
        plate(p, ICE, mirror([(.069, 1.479), (.225, 1.494), (.278, 1.46),
                              (.104, 1.436)], s), .176, .043)
        for i in range(2):
            z = 1.404 - i*.046
            plate(p, GOLD, mirror([(.086, z), (.25-.022*i, z+.03),
                                   (.206-.022*i, z-.009), (.086, z-.03)], s), .213, .03)
    # Winged shield with a head-on locomotive, two cab windows and a headlamp.
    shield = [(-.136, 1.459), (0, 1.492), (.136, 1.459), (.116, 1.314),
              (0, 1.223), (-.116, 1.314)]
    plate(p, INK, shield, .218, .056)
    plate(p, GOLD, [(x*.91, 1.36+(z-1.36)*.91) for x, z in shield], .223)
    plate(p, RUBY, [(-.077, 1.432), (0, 1.45), (.077, 1.432), (.069, 1.334),
                    (.087, 1.312), (.033, 1.312), (0, 1.285), (-.033, 1.312),
                    (-.087, 1.312), (-.069, 1.334)], .229)
    for s in (-1, 1):
        plate(p, GOLD, mirror([(.009, 1.418), (.055, 1.411), (.051, 1.378),
                               (.009, 1.378)], s), .232, .005)
    p.rod((0, .227, 1.347), (0, .234, 1.347), .017, .017, GOLD, 8)
    block(p, OCHRE, [(.953, 0, 0, .188, .137), (1.049, 0, 0, .181, .13)])
    for s in (-1, 1):
        for i in range(2):
            x = s*(.092+i*.059)
            y = .126-i*.025
            block(p, GOLD, [(.958, x, y, .028, .022), (1.044, x, y, .028, .022)])
    plate(p, GOLD, [(-.067, 1.055), (.067, 1.055), (.067, .98), (0, .943),
                    (-.067, .98)], .162, .04)
    plate(p, RUBY, [(-.049, 1.033), (0, 1.012), (.049, 1.033), (.049, 1.008),
                    (0, .98), (-.049, 1.008)], .168)
    block(p, RUBY, [(1.479, 0, 0, .145, .128), (1.548, 0, -.02, .15, .136)])
    block(p, SKIN, [(1.51, 0, .006, .102, .091), (1.64, 0, .006, .105, .099)])
    return p.finish()


def head():
    p = Part('Head', (0, .005, 1.545))
    block(p, SKIN, [(1.54, 0, .057, .093, .095), (1.574, 0, .041, .135, .124),
                    (1.676, 0, .024, .146, .129), (1.781, 0, .009, .145, .143),
                    (1.852, 0, 0, .127, .126)])
    for s in (-1, 1):
        block(p, TAN, [(1.65, s*.145, .009, .013, .02), (1.72, s*.149, .01, .023, .033),
                       (1.742, s*.145, .01, .015, .023)])
        plate(p, BROW, mirror([(.024, 1.727), (.092, 1.735), (.08, 1.705),
                               (.04, 1.704)], s), .159, .011)
        plate(p, SILVER, mirror([(.045, 1.723), (.056, 1.724), (.056, 1.715),
                                 (.045, 1.715)], s), .161, .003)
        plate(p, HAIR, mirror([(.011, 1.758), (.107, 1.784), (.12, 1.757),
                               (.016, 1.732)], s), .17, .036)
        # One slanted triangular prism per side, broad at the nose.
        plate(p, BROW, mirror([(.018, 1.691), (.128, 1.617), (.001, 1.635)], s), .193, .05)
    p.poly([(-.032, .15, 1.671), (.032, .15, 1.671), (0, .216, 1.676),
            (0, .151, 1.752)], [(0, 1, 2), (0, 3, 1), (1, 3, 2), (2, 3, 0)], SKIN)
    plate(p, BROW, [(-.05, 1.611), (.024, 1.616), (.045, 1.604), (-.033, 1.602)], .17)
    # Swept crest, saw-tooth hairline and a silver lightning streak.
    block(p, HAIR, [(1.73, 0, -.068, .153, .109), (1.819, 0, -.009, .166, .17),
                    (1.881, -.017, .003, .149, .145), (1.923, -.045, .045, .085, .089)])
    plate(p, HAIR, [(-.15, 1.829), (-.123, 1.763), (-.084, 1.815), (-.041, 1.781),
                    (.02, 1.826), (.091, 1.786), (.15, 1.82), (.097, 1.865),
                    (-.117, 1.887)], .166, .074)
    for s in (-1, 1):
        plate(p, HAIR, mirror([(.113, 1.821), (.157, 1.83), (.145, 1.694),
                               (.122, 1.738)], s), .113, .121)
    plate(p, SILVER, [(-.125, 1.808), (-.064, 1.866), (-.023, 1.853), (.056, 1.862),
                      (-.035, 1.826), (-.057, 1.84)], .17)
    return p.finish()


def arm(s, side):
    x = s*.352
    p = Part('Arm_'+side, (x, 0, 1.414))
    block(p, BLUE, [(1.066, x, 0, .088, .083), (1.225, x, .016, .115, .133),
                    (1.39, x, 0, .104, .105)])
    block(p, LIGHT, [(1.274, x, 0, .109, .126), (1.38, x, 0, .143, .147),
                     (1.46, x, 0, .124, .139), (1.531, x-s*.035, 0, .074, .081)], .44)
    block(p, INK, [(1.25, x, 0, .116, .125), (1.283, x, 0, .121, .135)])
    block(p, ICE, [(1.277, x, 0, .121, .132), (1.296, x, 0, .122, .135)])
    block(p, RUBY, [(.875, x, .018, .071, .079), (1.059, x, 0, .11, .119),
                    (1.115, x, 0, .098, .1)])
    block(p, RED, [(.904, x, .018, .076, .083), (1.046, x, 0, .119, .122),
                   (1.088, x, 0, .122, .125)])
    block(p, GOLD, [(1.061, x, 0, .123, .126), (1.084, x, 0, .125, .128)])
    shoulder = p.finish()
    hand = Part('Glove_'+side, (x, .038, .82))
    block(hand, RED, [(.729, x, .049, .061, .067), (.766, x, .04, .09, .091),
                      (.851, x, .036, .091, .092), (.911, x, .018, .068, .069)])
    block(hand, RUBY, [(.787, x-s*.071, .098, .033, .04),
                       (.862, x-s*.069, .09, .044, .047)])
    glove = hand.finish()
    glove.parent = shoulder
    glove.location -= shoulder.location
    return [shoulder, glove]


def leg(s, side):
    x = s*.113
    p = Part('Leg_'+side, (x, 0, .88))
    block(p, BLUE, [(.316, x, 0, .076, .079), (.479, x, 0, .087, .096),
                    (.713, x, .014, .112, .13), (.846, x, 0, .104, .122),
                    (.919, x, 0, .074, .102)])
    block(p, INK, [(.42, x, .073, .064, .034), (.509, x, .081, .086, .051),
                   (.56, x, .071, .065, .042)])
    block(p, RED, [(.089, x, 0, .087, .097), (.215, x, -.009, .085, .094),
                   (.368, x, -.012, .104, .111), (.441, x, 0, .104, .116)])
    block(p, RUBY, [(.395, x, 0, .108, .12), (.463, x, 0, .111, .125)])
    plate(p, GOLD, [(x-.086, .464), (x, .437), (x+.086, .464), (x+.086, .439),
                    (x, .406), (x-.086, .439)], .129, .028)
    block(p, DARK, [(0, x, .057, .099, .166), (.047, x, .057, .107, .177)])
    block(p, RED, [(.043, x, .057, .107, .177), (.099, x, .054, .106, .171),
                   (.14, x, .039, .09, .146), (.175, x, 0, .077, .078)])
    return p.finish()


def cape():
    """Fold a continuous hem across nine pleats. The two shells meet at the hinge."""
    def row(z, half, depth, hem=False):
        return [(half*i/4, -depth + (.036 if i % 2 else 0),
                 z - (.103 if i % 2 == 0 else 0) - abs(i)*.023 if hem else z)
                for i in range(-4, 5)]

    def panel(p, a, b):
        for i in range(8):
            face = [a[i], a[i+1], b[i+1], b[i]]
            p._rings([face, [(x, y-.014, z) for x, y, z in face]],
                     RED if i in (0, 2, 5, 7) else RUBY)

    upper = Part('Cape', (0, -.194, 1.498))
    seam = row(1.021, .395, .246)
    # A solid folded yoke carries the pleats over the shoulder blades.
    block(upper, RED, [(1.449, 0, -.15, .248, .074),
                       (1.512, 0, -.12, .27, .096), (1.545, 0, -.093, .147, .053)])
    panel(upper, row(1.49, .258, .231), seam)
    for s in (-1, 1):
        plate(upper, GOLD, mirror([(0, 1.21), (.214, 1.37), (.158, 1.276),
                                   (0, 1.16)], s), -.24, .019)
    neck = upper.finish()
    lower = Part('CapeTail', (0, -.236, 1.021))
    panel(lower, seam, row(.527, .505, .297, True))
    tail = lower.finish()
    tail.parent = neck
    tail.location -= neck.location
    return [neck, tail]


def export(parts):
    MODELS.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for ob in parts:
        ob.data.shade_flat()
        ob.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.context.view_layer.update()
    pivots = {}
    for ob in parts:
        local = ob.parent.matrix_world.inverted() @ ob.matrix_world if ob.parent else ob.matrix_world
        x, y, z = local.translation
        pivots[ob.name] = Vector((x, z, -y))
    heights = [(ob.matrix_world @ v.co).z for ob in parts for v in ob.data.vertices]
    assert abs(min(heights)) < .001 and 1.85 <= max(heights) <= 1.95
    say('Height:', round(max(heights), 3))
    path = MODELS / (NAME+'.glb')
    started = time.time()-2
    result = bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', use_selection=True,
                                       export_apply=True, export_yup=True, export_normals=True,
                                       export_lights=False, export_cameras=False)
    assert 'FINISHED' in result and path.stat().st_mtime >= started
    raw = path.read_bytes()
    magic, version, length, size, tag = struct.unpack_from('<4sIII4s', raw)
    assert (magic, version, length, tag) == (b'glTF', 2, len(raw), b'JSON')
    doc = json.loads(raw[20:20+size])
    nodes = {n['name']: n for n in doc['nodes']}
    assert set(nodes) == {'Body', 'Head', 'Leg_L', 'Leg_R', 'Arm_L', 'Arm_R',
                          'Glove_L', 'Glove_R', 'Cape', 'CapeTail'}
    tris = 0
    for ob in parts:
        node = nodes[ob.name]
        assert not any(f.use_smooth for f in ob.data.polygons)
        assert {doc['nodes'][i]['name'] for i in node.get('children', [])} == {o.name for o in ob.children}
        pos = Vector(node['translation'])
        assert (pos - pivots[ob.name]).length < .0001, (ob.name, pos)
        primitives = doc['meshes'][node['mesh']]['primitives']
        assert all('NORMAL' in p['attributes'] and p.get('mode', 4) == 4 for p in primitives)
        count = sum(doc['accessors'][p['indices']]['count']//3 for p in primitives)
        assert count > 0
        tris += count
        say(ob.name, count, 'tris, local Godot pivot', tuple(round(a, 4) for a in pos))
    assert 1500 <= tris <= 4000, tris
    bpy.context.scene.view_settings.exposure = .85
    for suffix, axis in [('_front', (0, 1, 0)), ('', (.64, 1, .25)), ('_back', (0, -1, .1))]:
        preview(NAME+suffix, parts, axis)
        assert (PREVIEWS/(NAME+suffix+'.png')).stat().st_mtime >= started
    say(f'ASSET_OK {NAME} tris={tris}')


def run():
    try:
        reset()
        parts = [torso(), head()]
        for s, side in [(-1, 'L'), (1, 'R')]:
            parts.extend(arm(s, side))
            parts.append(leg(s, side))
        export(parts + cape())
    except BaseException:
        say(traceback.format_exc())
        raise
    finally:
        try:
            log = ROOT / 'logs' / 'blender-build_arkady.log'
            log.parent.mkdir(parents=True, exist_ok=True)
            log.write_text('\n'.join(LOG), encoding='utf-8')
        except OSError:
            pass  # Low-integrity Blender may only write into the stage directory.
