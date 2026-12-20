"""Ildar, Anton's friend: sits on the snow with his back to the dormitory wall, one hand pressed to a bleeding
wound, the other arm limp on the ground. Thick dark-brown hair with a fringe, heavy dark brows, light skin, stubble,
dark navy jacket, black jeans, white sneakers.

Run from the project root:
    powershell -File tools/blender/run_blender.ps1 blender/scripts/char_ildar.py
Parts as for the other characters (Head pivot at the neck, Torso at the pelvis, arms at the shoulders, legs at the
hips), so the game can let his head drop when he dies. Front is +Y, the wall is behind at y = -0.33, origin on the
ground under the pelvis. The figure is posed, not in an A-pose: about 1 m tall sitting.
"""
import json
import os
import struct
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
from common_chars import Part, reset, preview, MODELS, PARTS

JACKET = ('Ildar_NavyJacket', '#26344A')
JACKET_D = ('Ildar_NavySeam', '#1A2536')
HOOD = ('Ildar_GreyHoodie', '#6E7378')
JEANS = ('Ildar_BlackJeans', '#2E3440')
SHOE = ('Ildar_WhiteSneaker', '#E8E6E1')
SOLE = ('Ildar_GumSole', '#9A8E7E')
SKIN = ('Ildar_Skin', '#E6B8A0')
SKIN_D = ('Ildar_Stubble', '#C79F8A')
LIP = ('Ildar_Lip', '#A8706A')
HAIR = ('Ildar_DarkBrownHair', '#33241B')
BROW = ('Ildar_Brow', '#241912')
EYE = ('Ildar_Iris', '#4A2E1E')
WHITE = ('Ildar_Sclera', '#EFE6DA')
BLOOD = ('Blood', '#7B0D12')
BLOOD_D = ('Ildar_DriedBlood', '#5A080B')


def torso():
    p = Part('Torso', (0, -.11, .12))
    # leaning back against the wall: the higher, the further back
    p.loft([(0, -.10, .03, .17, .14), (0, -.11, .12, .185, .15), (0, -.13, .25, .185, .14),
            (0, -.155, .38, .18, .13), (0, -.18, .50, .195, .135), (0, -.20, .60, .205, .13),
            (0, -.215, .655, .16, .10), (0, -.22, .685, .075, .068)], JACKET, 12)
    # open hood bunched behind the neck and the grey hoodie at the collar
    p.loft([(0, -.27, .58, .13, .06), (0, -.27, .66, .15, .07), (0, -.25, .71, .12, .06)], HOOD, 10)
    p.loft([(0, -.17, .64, .09, .06), (0, -.17, .69, .08, .055)], HOOD, 8)
    p.rod((0, .03, .14), (0, -.06, .62), .008, .008, JACKET_D, 5)    # zip
    for s in (-1, 1):
        p.rod((s * .12, .035, .20), (s * .15, .02, .30), .012, .012, JACKET_D, 5)   # pocket welts
    # the wound: soaked jacket on his right side, drips down to the snow
    p.ball((.08, .03, .27), (.10, .035, .09), BLOOD, 10, 4)
    p.ball((.05, .02, .17), (.07, .03, .06), BLOOD_D, 8, 3)
    p.ball((.10, .0, .06), (.05, .05, .04), BLOOD, 8, 3)
    # pelvis in jeans, sitting on the snow
    p.loft([(0, -.06, .01, .17, .15), (0, -.07, .07, .18, .16), (0, -.08, .15, .17, .14)], JEANS, 12)
    return p.finish()


def head():
    p = Part('Head', (0, -.22, .685))
    p.loft([(0, -.215, .66, .052, .05), (0, -.205, .76, .054, .052)], SKIN, 10)
    # skull and face (face looks +Y, slightly down)
    p.loft([(0, -.185, .75, .062, .07), (0, -.180, .775, .085, .095), (0, -.183, .83, .098, .107),
            (0, -.186, .89, .100, .108), (0, -.19, .95, .092, .098), (0, -.195, .99, .062, .068)], SKIN, 12)
    p.ball((0, -.115, .765), (.055, .03, .03), SKIN_D, 8, 3)          # stubbled chin
    for s in (-1, 1):
        p.ball((s * .062, -.125, .795), (.03, .03, .035), SKIN_D, 7, 3)  # stubble on the jaw
        p.ball((s * .1, -.19, .86), (.018, .026, .034), SKIN, 7, 3)      # ears
        p.ball((s * .037, -.088, .878), (.021, .009, .011), WHITE, 8, 3)
        p.ball((s * .036, -.081, .877), (.009, .005, .009), EYE, 7, 3)
        p.rod((s * .014, -.086, .905), (s * .066, -.098, .908), .009, .007, BROW, 5)   # heavy brows
        p.ball((s * .088, -.16, .86), (.016, .03, .045), HAIR, 7, 3)    # sideburns
    p.loft([(0, -.072, .835, .014, .012), (0, -.071, .845, .022, .02), (0, -.085, .89, .012, .014)], SKIN, 6)
    p.rod((-.024, -.08, .805), (.024, -.08, .806), .004, .003, LIP, 5)
    # thick messy hair: a full cap, fringe falling onto the forehead, tufts sticking out
    p.ball((0, -.2, .945), (.112, .122, .078), HAIR, 12, 5)
    p.ball((0, -.24, .9), (.1, .07, .09), HAIR, 10, 4)
    for x, y, z, rx, ry, rz in ((-.05, -.1, .93, .045, .03, .035), (.0, -.095, .935, .045, .03, .035),
                                (.05, -.1, .928, .04, .03, .03), (-.075, -.12, .915, .03, .03, .035),
                                (.078, -.125, .91, .03, .03, .03)):
        p.ball((x, y, z), (rx, ry, rz), HAIR, 8, 3)
    for a, b in (((-.05, -.17, 1.0), (-.075, -.17, 1.025)), ((.04, -.14, .995), (.06, -.11, 1.012)),
                 ((.0, -.26, .975), (.0, -.295, .99)), ((-.095, -.21, .96), (-.125, -.22, .975)),
                 ((.095, -.21, .955), (.124, -.215, .968)), ((.02, -.22, 1.005), (.035, -.235, 1.03))):
        p.rod(a, b, .024, 0, HAIR, 5)
    # a cut at the hairline, blood run down the temple
    p.ball((.055, -.1, .925), (.014, .008, .01), BLOOD, 6, 3)
    p.rod((.058, -.096, .92), (.066, -.092, .86), .005, .003, BLOOD, 4)
    return p.finish()


def arm_r():
    """Right arm (+X): the hand pressed to the wound."""
    p = Part('Arm_R', (.205, -.21, .62))
    p.ball((.205, -.21, .62), (.07, .07, .07), JACKET, 8, 4)
    p.rod((.21, -.21, .6), (.25, -.12, .37), .062, .055, JACKET, 8)
    p.ball((.25, -.12, .37), (.055, .055, .055), JACKET, 8, 3)
    p.rod((.25, -.12, .37), (.12, .0, .29), .052, .045, JACKET, 8)
    p.rod((.13, -.01, .295), (.10, .015, .285), .05, .05, JACKET_D, 8)   # cuff
    p.ball((.075, .045, .28), (.045, .03, .055), SKIN, 8, 3)               # hand on the belly
    p.ball((.08, .06, .27), (.035, .015, .04), BLOOD, 7, 3)                 # blood through the fingers
    return p.finish()


def arm_l():
    """Left arm (-X): limp on the snow beside him."""
    p = Part('Arm_L', (-.205, -.21, .62))
    p.ball((-.205, -.21, .62), (.07, .07, .07), JACKET, 8, 4)
    p.rod((-.21, -.21, .6), (-.30, -.15, .34), .062, .055, JACKET, 8)
    p.ball((-.30, -.15, .34), (.055, .055, .055), JACKET, 8, 3)
    p.rod((-.30, -.15, .34), (-.36, .02, .08), .052, .045, JACKET, 8)
    p.rod((-.355, .01, .095), (-.365, .04, .06), .05, .05, JACKET_D, 8)
    p.ball((-.37, .09, .04), (.045, .06, .025), SKIN, 8, 3)                  # palm up on the snow
    p.ball((-.36, .07, .05), (.03, .03, .015), BLOOD_D, 6, 3)
    return p.finish()


def leg(s, suffix, knee, ankle):
    p = Part('Leg_' + suffix, (s * .1, -.07, .12))
    hip = (s * .1, -.07, .12)
    p.ball(hip, (.085, .085, .08), JEANS, 8, 4)
    p.rod(hip, knee, .082, .068, JEANS, 8)
    p.ball(knee, (.066, .066, .066), JEANS, 8, 3)
    p.rod(knee, ankle, .065, .052, JEANS, 8)
    ax, ay, az = ankle
    # sneaker lying toe-up: heel on the snow, sole facing forward
    p.loft([(ax, ay - .03, az - .055, .055, .05), (ax, ay + .01, az - .03, .058, .075),
            (ax, ay + .03, az + .07, .052, .07), (ax, ay + .02, az + .13, .04, .05)], SHOE, 10)
    p.loft([(ax, ay + .075, az - .045, .05, .012), (ax, ay + .08, az + .12, .045, .012)], SOLE, 8)
    return p.finish()


def build():
    # +Y forward: his anatomical left is -X. Left leg stretched out, right knee drawn up.
    return [torso(), head(), arm_l(), arm_r(),
            leg(-1, 'L', (-.13, .30, .10), (-.15, .70, .075)),
            leg(1, 'R', (.15, .26, .36), (.17, .52, .075))]


def deliver(name, objs):
    MODELS.mkdir(parents=True, exist_ok=True)
    assert {o.name for o in objs} == PARTS
    bpy.context.view_layer.update()
    z =[(o.matrix_world @ v.co).z for o in objs for v in o.data.vertices]
    assert min(z) > -.02 and .95 < max(z) < 1.1, (min(z), max(z))
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = MODELS / (name + '.glb')
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', use_selection=True, export_apply=True,
                              export_yup=True)
    blob = path.read_bytes()
    length = struct.unpack_from('<I', blob, 12)[0]
    doc = json.loads(blob[20:20 + length])
    assert {n['name'] for n in doc['nodes']} == PARTS
    tris = 0
    for node in doc['nodes']:
        tris += sum(doc['accessors'][p['indices']]['count'] // 3 for p in doc['meshes'][node['mesh']]['primitives'])
    assert 1500 <= tris <= 6000, tris
    preview(name, objs, (.55, 1, .3))
    print(f'ASSET_OK {name} tris={tris}', flush=True)


def run():
    reset()
    deliver('ildar', build())


if __name__ == '__main__':
    run()
