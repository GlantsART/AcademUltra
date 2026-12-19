"""Shared export, framing and contract checks for winter vegetation only."""
import struct
import json
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
LIMIT = {'pine_tall': 600, 'pine_mid': 600, 'spruce': 400, 'birch': 800}
HEIGHT = {'pine_tall': (18, 22), 'pine_mid': (11.5, 12.5), 'spruce': (8, 10),
          'birch': (9.5, 10.5), 'bush_snow': (1.35, 1.65)}


def material(name, hex_string):
    old = bpy.data.materials.get(name)
    if old:
        return old
    digits = hex_string.lstrip('#')
    def linear(i):
        x = int(digits[i:i+2], 16) / 255
        return x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4
    rgba = tuple(linear(i) for i in (0, 2, 4)) + (1.,)
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = rgba
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = rgba
    bsdf.inputs['Roughness'].default_value = .84
    return mat


def render(obj, path):
    scene = bpy.context.scene
    cam = bpy.data.cameras.new('NaturePreview')
    camera = bpy.data.objects.new(cam.name, cam)
    scene.collection.objects.link(camera)
    scene.camera = camera
    cam.type = 'ORTHO'
    eye = Vector((.45, .89, .46 if obj.dimensions.z < 3 else .22)).normalized()
    q = (-eye).to_track_quat('-Z', 'Y')
    coords = [q.inverted() @ (obj.matrix_world @ v.co) for v in obj.data.vertices]
    lo = Vector(tuple(min(v[i] for v in coords) for i in range(3)))
    hi = Vector(tuple(max(v[i] for v in coords) for i in range(3)))
    cam.ortho_scale = max(hi.x-lo.x, hi.y-lo.y) * 1.16
    camera.location = q @ ((lo+hi)*.5) + eye*40
    camera.rotation_euler = q.to_euler()
    scene.render.engine = 'BLENDER_WORKBENCH'
    shade = scene.display.shading
    shade.light = 'STUDIO'
    shade.color_type = 'MATERIAL'
    shade.show_shadows = True
    shade.show_cavity = True
    shade.cavity_type = 'WORLD'
    shade.cavity_ridge_factor = .55
    shade.cavity_valley_factor = .75
    shade.background_type = 'VIEWPORT'
    shade.background_color = (.26, .34, .40)
    scene.render.resolution_x = scene.render.resolution_y = 768
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.view_settings.view_transform = 'Standard'
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    with path.open('rb') as f:
        header = f.read(24)
    assert header.startswith(b'\x89PNG\r\n\x1a\n') and struct.unpack_from('>II', header, 16) == (768, 768)


def run(build, names):
    models = ROOT / 'game/assets/models'
    previews = ROOT / 'blender/previews'
    for directory in (models, previews):
        directory.mkdir(exist_ok=True, parents=True)
    for name in names:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        obj = build(name)
        assert obj.type == 'MESH' and len(bpy.context.scene.objects) == 1
        assert obj.location.length < .00001
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        mesh = obj.data
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        for p in mesh.polygons:
            p.use_smooth = False
        mesh.update()
        mesh.calc_loop_triangles()
        tris = len(mesh.loop_triangles)
        assert 0 < tris <= LIMIT.get(name, 2000), (name, tris)
        assert abs(min(v.co.z for v in mesh.vertices)) < .001, name
        if name in HEIGHT:
            h = max(v.co.z for v in mesh.vertices)
            assert HEIGHT[name][0] <= h <= HEIGHT[name][1], (name, h)
        if name.startswith('snowdrift'):
            assert {m.name for m in mesh.materials} == {'Snow', 'SnowShade'}
        path = models / (name + '.glb')
        bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', export_apply=True,
                                  export_yup=True, use_selection=True)
        data = path.read_bytes()
        assert data[:4] == b'glTF' and struct.unpack_from('<I', data, 8)[0] == len(data)
        doc = json.loads(data[20:20+struct.unpack_from('<I', data, 12)[0]])
        assert len(doc['meshes']) == len(doc['nodes']) == 1
        assert sum(doc['accessors'][p['indices']]['count'] for p in doc['meshes'][0]['primitives']) == 3*tris
        render(obj, previews / (name + '.png'))
        print(f'ASSET_OK {name} tris={tris}', flush=True)
        print(f'  {obj.name} location={tuple(obj.location)}')
