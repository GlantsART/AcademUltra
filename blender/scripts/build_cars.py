"""Build the Soviet motor pool. Run from a clean background Blender session:

blender -b --factory-startup --python-exit-code 1 -P blender/scripts/build_cars.py
Optionally append e.g. `-- car_niva_a car_paz_wreck` to rebuild specific assets.
"""
import json
import struct
import sys
from pathlib import Path

sys.dont_write_bytecode = True
SCRIPTS = Path(__file__).resolve().parent
ROOT = SCRIPTS.parents[1]
sys.path.insert(0, str(SCRIPTS))

import bmesh
import bpy
from mathutils import Vector

import car_models
import common_cars


# Pairs are enamel and accent stripe, expressed in sRGB.
PALETTES = {
    'lada': (('#B93735', '#C6A771'), ('#CDB887', '#86644C'), ('#E8E4DB', '#847770')),
    'niva': (('#F67818', '#E3BD79'), ('#648355', '#ACC4A2'), ('#EBEDE6', '#8CA2A4')),
    'moskvich': (('#52999C', '#DAE3D0'), ('#A83E42', '#D1B5A2'), ('#E5CFAA', '#A27956')),
    'paz': (('#F1DFBB', '#DF9929'), ('#E8ECE8', '#467AA2'), ('#E6C899', '#9D6547')),
}
WRECK = ('#4A3934', '#773F2C')
PARTS = ('Body', 'Wheel_FL', 'Wheel_FR', 'Wheel_RL', 'Wheel_RR')
MODEL_DIR = ROOT / 'game/assets/models'
PREVIEW_DIR = ROOT / 'blender/previews'


def clean_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.orphans_purge(do_local_ids=True, do_linked_ids=False, do_recursive=True)
    bpy.context.scene.unit_settings.system = 'METRIC'


def recalc_closed_shells(mesh):
    # Body includes intentionally one-sided panels and decals. Their winding
    # is authored; unlike a closed shell they have no mathematically defined outside.
    bm = bmesh.new()
    try:
        bm.from_mesh(mesh)
        todo = set(bm.faces)
        closed = []
        while todo:
            stack = [todo.pop()]
            faces = []
            sealed = True
            while stack:
                face = stack.pop()
                faces.append(face)
                face.smooth = False
                for edge in face.edges:
                    sealed &= edge.is_manifold
                    for neighbour in edge.link_faces:
                        if neighbour in todo:
                            todo.remove(neighbour)
                            stack.append(neighbour)
            if sealed:
                closed.extend(faces)
        if closed:
            bmesh.ops.recalc_face_normals(bm, faces=closed)
        bm.to_mesh(mesh)
        mesh.update()
    finally:
        bm.free()


def triangle_count(mesh):
    mesh.calc_loop_triangles()
    return len(mesh.loop_triangles)


def fit_body_budget(body, target):
    if target <= 0:
        raise ValueError('The wheels alone exhaust the car budget')
    mesh = body.data
    bm = bmesh.new()
    try:
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.00001)
        bm.normal_update()
        bmesh.ops.dissolve_limit(bm, verts=list(bm.verts), edges=list(bm.edges),
                                 angle_limit=0.006, delimit={'MATERIAL', 'NORMAL'},
                                 use_dissolve_boundaries=False)
        bm.to_mesh(mesh)
        mesh.update()
    finally:
        bm.free()
    # Preserve every wheel exactly. Collapse body edges only as a last resort,
    # using a target measured in triangles (rather than source polygon count).
    for margin in (2, 12, 32):
        count = triangle_count(body.data)
        if count <= target:
            break
        bpy.context.view_layer.objects.active = body
        mod = body.modifiers.new('BodyTriangleBudget', 'DECIMATE')
        mod.decimate_type = 'COLLAPSE'
        mod.use_collapse_triangulate = True
        mod.ratio = max(1, target - margin) / count
        bpy.ops.object.modifier_apply(modifier=mod.name)
    recalc_closed_shells(body.data)
    return triangle_count(body.data)


def prepare(name):
    scene = bpy.context.scene
    if set(scene.objects.keys()) != set(PARTS):
        raise ValueError(f'{name}: expected {PARTS}, found {list(scene.objects.keys())}')
    parts = [scene.objects[key] for key in PARTS]
    if any(obj.type != 'MESH' for obj in parts):
        raise ValueError(f'{name}: every car part must be a mesh')
    bpy.ops.object.select_all(action='DESELECT')
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if parts[0].location.length > 0.001:
        raise ValueError(f'{name}: body origin must be at ground center')
    triangles = 0
    for obj in parts:
        mesh = obj.data
        recalc_closed_shells(mesh)
        mesh.calc_loop_triangles()
        if not mesh.loop_triangles or not mesh.materials:
            raise ValueError(f'{name}: missing faces or materials on {obj.name}')
        triangles += len(mesh.loop_triangles)
        if obj.name.startswith('Wheel_'):
            side = obj.name[-1]
            axle = obj.name[-2]
            x, y, z = obj.location
            if (x if side == 'R' else -x) <= 0 or (y if axle == 'F' else -y) <= 0 or z <= 0:
                raise ValueError(f'{name}: misplaced pivot on {obj.name}: {tuple(obj.location)}')
    if triangles > 4000:
        wheel_tris = triangles - triangle_count(parts[0].data)
        original = triangles
        triangles = wheel_tris + fit_body_budget(parts[0], 4000 - wheel_tris)
        print(f'{name}: optimized Body; total {original} -> {triangles} tris', flush=True)
        if triangles > 4000:
            raise ValueError(f'{name}: {triangles} tris exceeds the 4000-triangle budget')
    bpy.context.view_layer.update()
    return parts, triangles


def preview(name, parts):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.display.render_aa = '16'
    shade = scene.display.shading
    shade.light = 'STUDIO'
    shade.color_type = 'MATERIAL'
    shade.show_shadows = True
    shade.shadow_intensity = 0.28
    shade.show_specular_highlight = True
    shade.show_cavity = True
    shade.cavity_type = 'WORLD'
    shade.cavity_ridge_factor = 0.55
    shade.cavity_valley_factor = 0.8
    shade.show_object_outline = False
    scene.view_settings.view_transform = 'Standard'
    scene.render.film_transparent = False
    scene.render.resolution_x = scene.render.resolution_y = 768
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGB'

    # Fit *projected vertices* rather than the axis-aligned box: the short
    # off-roader and long coach get identical visual margins in the catalog.
    eye = Vector((1.35, 1.05, 0.75)).normalized()
    orientation = (-eye).to_track_quat('-Z', 'Y')
    right, up = (orientation @ Vector(v) for v in ((1, 0, 0), (0, 1, 0)))
    pts = [obj.matrix_world @ vert.co for obj in parts for vert in obj.data.vertices]
    left, rightmost = min(v.dot(right) for v in pts), max(v.dot(right) for v in pts)
    bottom, top = min(v.dot(up) for v in pts), max(v.dot(up) for v in pts)
    target = right * ((left + rightmost) / 2) + up * ((bottom + top) / 2)
    camera = bpy.data.cameras.new('CatalogCamera')
    cam_obj = bpy.data.objects.new('CatalogCamera', camera)
    scene.collection.objects.link(cam_obj)
    cam_obj.location = target + eye * 24
    cam_obj.rotation_euler = orientation.to_euler()
    camera.type = 'ORTHO'
    camera.ortho_scale = max(rightmost - left, top - bottom) * 1.16
    scene.camera = cam_obj

    # Studio cyclorama: added only after export. The subdued blue-gray is
    # dark enough to separate roof snow, light enough to reveal burnt rubber.
    bpy.ops.mesh.primitive_plane_add(size=160, location=(0, 0, min(v.z for v in pts) - 0.006))
    ground = bpy.context.object
    ground.name = 'CatalogFloor'
    floor_mat = bpy.data.materials.new('CatalogSlate')
    floor_mat.diffuse_color = (0.32, 0.41, 0.49, 1)
    ground.data.materials.append(floor_mat)
    scene.render.filepath = str(PREVIEW_DIR / f'{name}.png')
    if 'FINISHED' not in bpy.ops.render.render(write_still=True):
        raise RuntimeError(f'{name}: preview failed')


def validate_files(name):
    glb = (MODEL_DIR / f'{name}.glb').read_bytes()
    magic, version, size, n_json, chunk = struct.unpack_from('<4sIII4s', glb)
    if (magic, version, size, chunk) != (b'glTF', 2, len(glb), b'JSON'):
        raise ValueError(f'{name}: invalid GLB container')
    doc = json.loads(glb[20:20 + n_json])
    nodes = doc['nodes']
    if sorted(n['name'] for n in nodes) != sorted(PARTS):
        raise ValueError(f'{name}: incorrect exported node names')
    triangles = 0
    for node in nodes:
        prims = doc['meshes'][node['mesh']]['primitives']
        if not prims:
            raise ValueError(f'{name}: no geometry on {node["name"]}')
        for prim in prims:
            count = doc['accessors'][prim['indices']]['count']
            if prim.get('mode', 4) != 4 or count < 3 or count % 3:
                raise ValueError(f'{name}: invalid triangle primitive')
            triangles += count // 3
    if triangles > 4000:
        raise ValueError(f'{name}: exported {triangles} triangles')
    with (PREVIEW_DIR / f'{name}.png').open('rb') as f:
        sig, length, tag, w, h = struct.unpack('>8sI4sII', f.read(24))
    if (sig, length, tag, w, h) != (b'\x89PNG\r\n\x1a\n', 13, b'IHDR', 768, 768):
        raise ValueError(f'{name}: preview is not a 768x768 PNG')
    return triangles


def main():
    wanted = set(sys.argv[sys.argv.index('--') + 1:]) if '--' in sys.argv else set()
    names = {f'car_{kind}_{suffix}' for kind in PALETTES for suffix in ('a', 'b', 'c', 'wreck')}
    if wanted - names:
        raise ValueError(f'Unknown assets: {sorted(wanted - names)}')
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    PREVIEW_DIR.mkdir(parents=True, exist_ok=True)
    for kind, colors in PALETTES.items():
        for suffix, (paint, stripe) in zip(('a', 'b', 'c', 'wreck'), (*colors, WRECK)):
            name = f'car_{kind}_{suffix}'
            if wanted and name not in wanted:
                continue
            wreck = suffix == 'wreck'
            clean_scene()
            common_cars.reset(paint, stripe, wreck)
            axle_config = getattr(car_models, kind)('Paint', wreck)
            common_cars.finish_body(wreck)
            common_cars.wheels(*axle_config, wreck)
            parts, _ = prepare(name)
            result = bpy.ops.export_scene.gltf(
                filepath=str(MODEL_DIR / f'{name}.glb'), export_format='GLB',
                export_apply=True, export_yup=True, use_selection=True,
                export_cameras=False, export_lights=False, export_animations=False,
            )
            if 'FINISHED' not in result:
                raise RuntimeError(f'{name}: export failed')
            preview(name, parts)
            triangles = validate_files(name)
            print(f'ASSET_OK {name} tris={triangles}', flush=True)
            for part in parts:
                print('  %s location=(%.3f, %.3f, %.3f)' % (part.name, *part.location), flush=True)


if __name__ == '__main__':
    main()
