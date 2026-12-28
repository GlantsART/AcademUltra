"""Run from project root with blender -b --factory-startup -P this_file."""
import json
import pathlib
import struct
import sys

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
ROOT = HERE.parents[1]

import bpy
from mathutils import Vector
from common_buildings import prepare


def check_passage(objects):
    """Test proxy volumes in Blender coordinates, not just proxy names."""
    boxes = []
    for obj in objects:
        if not obj.name.endswith('-colonly'):
            continue
        pts = [obj.matrix_world @ Vector(p) for p in obj.bound_box]
        boxes.append((obj.name, [min(p[i] for p in pts) for i in range(3)],
                      [max(p[i] for p in pts) for i in range(3)]))
    # Find the actual walkable surface rather than presuming a foundation height.
    floor = max(hi[2] for _,lo,hi in boxes if lo[0] < -5 and hi[0] > 5
                and lo[1] < -4 and hi[1] > 4 and hi[2] < 1)
    button = next(obj for obj in objects if obj.name == 'RedButton')
    assert abs(button.location.x) < .3 and button.location.y < -4
    # Full doorway section; allow the roof lintel to touch the very top.
    for name,lo,hi in boxes:
        if hi[1] > 7 and lo[1] < 8.2 and hi[2] > floor+.005 and lo[2] < floor+2.495:
            assert hi[0] <= -1.495 or lo[0] >= 1.495, f'Doorway blocked: {name}'
    # Sweep an upright 0.8 m player down the middle aisle, stopping at arm's reach.
    for name,lo,hi in boxes:
        if hi[1] > button.location.y+1.25 and lo[1] < 7.9 and hi[2] > floor+.02 and lo[2] < floor+1.8:
            assert hi[0] <= -.4 or lo[0] >= .4, f'Centre aisle blocked: {name}'
    shelves = sorted((lo[0],hi[0]) for name,lo,hi in boxes if name.startswith('Shelving_'))
    assert len(shelves) >= 2
    for (_,right),(left,_) in zip(shelves, shelves[1:]):
        assert left-right >= 2.5-1.e-5, 'Insufficient clearance between shelves'


EXPECTED_COLONLY = {'Floor', 'Wall_W', 'Wall_E', 'Wall_Rear', 'Lintel', 'Window_W', 'Window_E', 'Porch', 'Roof',
                    'Shelving_00', 'Shelving_01', 'Shelving_02', 'Shelving_03', 'Till_00', 'Till_01',
                    'Fridge', 'Pedestal'}


def check_facade(objects):
    """Exact collision names; both sides of the doorway are solid from the floor to 2.6 m."""
    boxes = {}
    for obj in objects:
        if obj.name.endswith('-colonly'):
            pts = [obj.matrix_world @ Vector(p) for p in obj.bound_box]
            boxes[obj.name[:-len('-colonly')]] = ([min(p[i] for p in pts) for i in range(3)],
                                                  [max(p[i] for p in pts) for i in range(3)])
    assert set(boxes) == EXPECTED_COLONLY, f'Collision names differ: {sorted(set(boxes) ^ EXPECTED_COLONLY)}'
    for side in 'WE':
        lo, hi = boxes['Window_' + side]
        assert lo[0] * hi[0] > 0, f'Window_{side} crosses the doorway'
        near, far = min(abs(lo[0]), abs(hi[0])), max(abs(lo[0]), abs(hi[0]))
        assert near <= 1.5 + 1e-3 and far >= 10.7 - 1e-3, f'Window_{side} does not span x 1.5…10.7'
        assert lo[2] <= .13 and hi[2] >= 2.6, f'Window_{side} does not reach 2.6 m'
        assert lo[1] <= 7.75 and hi[1] >= 7.95, f'Window_{side} is off the facade plane'


def preview(name, objects, path):
    scene = bpy.context.scene
    visible = [obj for obj in objects if not obj.name.endswith('-colonly')]
    for obj in set(objects) - set(visible):
        obj.hide_render = True
    camera = bpy.data.cameras.new('BuildingsPreviewCamera')
    rig = bpy.data.objects.new('BuildingsPreviewCamera', camera)
    scene.collection.objects.link(rig)
    scene.camera = rig
    camera.type = 'ORTHO'
    camera.clip_end = 400
    direction = Vector((-.59, 1, .46) if name != 'yarche' else (-.53, 1, .43)).normalized()
    rotation = (-direction).to_track_quat('-Z', 'Y')
    rig.rotation_euler = rotation.to_euler()
    inv = rotation.inverted()
    corners = [inv @ (obj.matrix_world @ Vector(c)) for obj in visible for c in obj.bound_box]
    lo = Vector([min(c[j] for c in corners) for j in range(3)])
    hi = Vector([max(c[j] for c in corners) for j in range(3)])
    rig.location = rotation @ ((lo+hi)/2) + direction*120
    camera.ortho_scale = max(hi.x-lo.x, hi.y-lo.y)*1.10
    scene.render.engine = 'BLENDER_WORKBENCH'
    shade = scene.display.shading
    shade.light = 'STUDIO'
    shade.color_type = 'MATERIAL'
    shade.show_cavity = True
    shade.cavity_type = 'WORLD'
    shade.cavity_ridge_factor = .6
    shade.cavity_valley_factor = .8
    shade.show_shadows = True
    shade.show_specular_highlight = False
    shade.background_type = 'WORLD'
    scene.world.color = (.25,.33,.39)
    scene.view_settings.view_transform = 'Standard'
    scene.render.resolution_x = scene.render.resolution_y = 768
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    with path.open('rb') as stream:
        header = stream.read(24)
    assert header[:8] == b'\x89PNG\r\n\x1a\n' and struct.unpack('>II',header[16:24]) == (768,768)


def export(name):
    objects = list(bpy.context.scene.objects)
    assert objects and all(obj.type == 'MESH' for obj in objects)
    for obj in objects:
        prepare(obj)
    bpy.context.view_layer.update()
    if name == 'yarche':
        check_passage(objects)
        check_facade(objects)
    for obj in objects:
        obj.select_set(True)
    glb = ROOT / 'game/assets/models' / (name+'.glb')
    png = ROOT / 'blender/previews' / (name+'.png')
    for path in (glb, png):
        path.parent.mkdir(parents=True, exist_ok=True)
    result = bpy.ops.export_scene.gltf(filepath=str(glb), export_format='GLB', export_apply=True,
                                        export_yup=True, use_selection=True, export_cameras=False,
                                        export_lights=False, export_animations=False)
    assert 'FINISHED' in result
    with glb.open('rb') as stream:
        magic, version, size, length, chunk = struct.unpack('<4sIII4s', stream.read(20))
        assert (magic,version,size,chunk) == (b'glTF',2,glb.stat().st_size,b'JSON')
        doc = json.loads(stream.read(length))
    nodes = {node['name']: node for node in doc['nodes']}
    assert all(obj.name in nodes for obj in objects)
    names = set(nodes)
    if name == 'yarche':
        assert {'ButtonPedestal','RedButton'} <= names
        assert len([n for n in names if n.endswith('-colonly')]) >= 12
    else:
        assert {n for n in names if n.endswith('-colonly')} == {'Body-colonly'}
    tris = 0
    for node in nodes.values():
        if 'mesh' not in node:  # glTF allows grouping nodes without geometry.
            continue
        for p in doc['meshes'][node['mesh']]['primitives']:
            assert p.get('mode',4) == 4
            tris += doc['accessors'][p['indices']]['count']//3
    assert 0 < tris <= 8000, f'{name}: unexpected triangle count {tris}'
    preview(name, objects, png)
    print(f'ASSET_OK {name} tris={tris}', flush=True)
    for obj in objects:
        print(obj.name, tuple(round(v,3) for v in obj.location))


def run(group='all'):
    if group not in ('all', 'homes', 'store'):
        raise ValueError(group)
    if group != 'store':
        from bld_khrushchevka import build
        for size, entrances in [('long', 4), ('short', 2)]:
            for variant in 'abc':
                bpy.ops.wm.read_factory_settings(use_empty=True)
                bpy.context.scene.world = bpy.data.worlds.new('BuildingsStudio')
                build(entrances, variant)
                export(f'khrushchevka_{size}_{variant}')
    if group != 'homes':
        from bld_yarche import build
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.scene.world = bpy.data.worlds.new('BuildingsStudio')
        build()
        export('yarche')


if __name__ == '__main__':
    run()
