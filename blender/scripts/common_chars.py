"""Geometry, validation and presentation utilities for the four characters only."""
from pathlib import Path
from math import sin, cos, pi
import json
import struct

import bpy
import bmesh
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
MODELS = ROOT / 'game/assets/models'
PREVIEWS = ROOT / 'blender/previews'
PARTS = {'Head', 'Torso', 'Arm_L', 'Arm_R', 'Leg_L', 'Leg_R'}


def reset():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    bpy.data.orphans_purge(do_recursive=True)


def material(spec):
    name, color = spec
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        color = color.lstrip('#')
        rgb = [int(color[i:i+2], 16)/255 for i in (0, 2, 4)]
        rgba = tuple(v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4 for v in rgb)+(1.,)
        m.diffuse_color = rgba
        m.use_nodes = True
        p = m.node_tree.nodes.get('Principled BSDF')
        p.inputs['Base Color'].default_value = rgba
        p.inputs['Roughness'].default_value = .82
    return m


class Part:
    """Closed shells are authored in assembled coordinates then baked about a joint."""
    def __init__(self, name, pivot):
        self.name, self.pivot = name, Vector(pivot)
        self.v, self.f, self.mi, self.mats = [], [], [], []

    def poly(self, vertices, faces, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        k, idx = len(self.v), self.mats.index(mat)
        self.v.extend(tuple(Vector(v)-self.pivot) for v in vertices)
        for face in faces:
            self.f.append(tuple(k+j for j in face))
            self.mi.append(idx)

    def _rings(self, rings, mat):
        n, h = len(rings[0]), len(rings)
        faces = [tuple(reversed(range(n))), tuple(range((h-1)*n,h*n))]
        for j in range(h-1):
            for i in range(n):
                a, b = j*n+i, j*n+(i+1)%n
                faces.append((a,b,b+n,a+n))
        self.poly([v for ring in rings for v in ring], faces, mat)

    def loft(self, rows, mat, n=10):
        self._rings([[(x+rx*cos(2*pi*i/n), y+ry*sin(2*pi*i/n), z)
                      for i in range(n)] for x,y,z,rx,ry in rows], mat)

    def ball(self, center, radii, mat, n=8, rings=4):
        x,y,z = center
        rx,ry,rz = radii
        rings = max(2,rings)
        vs = [(x,y,z-rz)]
        faces = []
        for j in range(1,rings):
            t = -pi/2+pi*j/rings
            for i in range(n):
                s = 2*pi*i/n
                vs.append((x+rx*cos(s)*cos(t),y+ry*sin(s)*cos(t),z+rz*sin(t)))
        top = len(vs)
        vs.append((x,y,z+rz))
        for i in range(n):
            a,b = 1+i,1+(i+1)%n
            faces.extend([(0,b,a),(top,a+(rings-2)*n,b+(rings-2)*n)])
            for j in range(rings-2):
                faces.append((a+j*n,b+j*n,b+(j+1)*n,a+(j+1)*n))
        self.poly(vs,faces,mat)

    def rod(self,a,b,r1,r2,mat,n=6):
        a,b = Vector(a),Vector(b)
        d = (b-a).normalized()
        u = d.cross(Vector((0,0,1)) if abs(d.z)<.9 else Vector((0,1,0))).normalized()
        v = d.cross(u)
        circ = [cos(2*pi*i/n)*u+sin(2*pi*i/n)*v for i in range(n)]
        if min(r1,r2)>0:
            self._rings([[c+r*w for w in circ] for c,r in ((a,r1),(b,r2))],mat)
        else:
            base,tip,r = (a,b,r1) if r1 else (b,a,r2)
            self.poly([base+r*w for w in circ]+[tip], [tuple(range(n))]+[(i,(i+1)%n,n) for i in range(n)],mat)

    def finish(self):
        mesh = bpy.data.meshes.new(self.name+'Geometry')
        mesh.from_pydata(self.v, [], self.f)
        for m in self.mats:
            mesh.materials.append(material(m))
        for f,idx in zip(mesh.polygons,self.mi):
            f.material_index = idx
        bm = bmesh.new()
        bm.from_mesh(mesh)
        if any(not e.is_manifold for e in bm.edges):
            raise ValueError(f'{self.name}: open or non-manifold shell')
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        obj = bpy.data.objects.new(self.name,mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = self.pivot
        return obj


def preview(name, objs, direction=(.46,1,.19)):
    PREVIEWS.mkdir(parents=True,exist_ok=True)
    scene = bpy.context.scene
    bpy.context.view_layer.update()
    points = [o.matrix_world@v.co for o in objs for v in o.data.vertices]
    axis = Vector(direction).normalized()
    rot = (-axis).to_track_quat('-Z','Y')
    local = [rot.inverted()@p for p in points]
    lo,hi = [Vector([op(v[i] for v in local) for i in range(3)]) for op in (min,max)]
    target = rot@((hi+lo)*.5)
    bpy.ops.object.camera_add(location=target+axis*6,rotation=rot.to_euler())
    cam = bpy.context.object
    cam.data.type='ORTHO'
    cam.data.ortho_scale=max((hi-lo).x,(hi-lo).y)*1.09
    scene.camera=cam
    scene.render.engine='BLENDER_WORKBENCH'
    shade=scene.display.shading
    shade.light='STUDIO'
    shade.color_type='MATERIAL'
    shade.background_type='WORLD'
    if not scene.world:
        scene.world=bpy.data.worlds.new('Winter sky')
    scene.world.color=(.46,.57,.65)
    shade.show_cavity=True
    shade.cavity_type='WORLD'
    shade.cavity_ridge_factor=.65
    shade.cavity_valley_factor=.8
    shade.show_shadows=True
    shade.show_specular_highlight=False
    scene.view_settings.view_transform='Standard'
    scene.display.render_aa='16'
    scene.render.resolution_x=scene.render.resolution_y=768
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG'
    scene.render.film_transparent=False
    scene.render.filepath=str(PREVIEWS/(name+'.png'))
    bpy.ops.render.render(write_still=True)
    header=Path(scene.render.filepath).read_bytes()[:24]
    assert header[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack_from('>II',header,16)==(768,768)
    bpy.data.objects.remove(cam,do_unlink=True)


def deliver(name,objs):
    MODELS.mkdir(parents=True,exist_ok=True)
    bpy.context.view_layer.update()
    expected=PARTS|({'Weapon'} if name.startswith('granny') else set())
    assert {o.name for o in objs}==expected
    assert all(o.parent is None if o.name!='Weapon' else o.parent.name=='Arm_R' for o in objs)
    z=[(o.matrix_world@v.co).z for o in objs for v in o.data.vertices]
    low,high=(1.50,1.60) if name.startswith('granny') else (1.75,1.85)
    assert abs(min(z))<=.012 and low<=max(z)<=high,(name,min(z),max(z))
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    bpy.context.view_layer.update()
    # glTF stores node transforms relative to the parent, including Blender's
    # parent inverse. Snapshot the evaluated pivots before invoking the exporter.
    pivots={}
    for o in objs:
        local=(o.parent.matrix_world.inverted() @ o.matrix_world
               if o.parent is not None else o.matrix_world)
        x,y,z=local.translation
        pivots[o.name]=Vector((x,z,-y))
    path=MODELS/(name+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_apply=True,export_yup=True)
    blob=path.read_bytes()
    length=struct.unpack_from('<I',blob,12)[0]
    doc=json.loads(blob[20:20+length])
    nodes=doc['nodes']
    assert {n['name'] for n in nodes}==expected
    assert {nodes[i]['name'] for i in doc['scenes'][doc.get('scene',0)]['nodes']}==PARTS
    by_name={n['name']:n for n in nodes}
    if 'Weapon' in expected:
        assert [nodes[i]['name'] for i in by_name['Arm_R']['children']]==['Weapon']
        assert 'Blood' in {m['name'] for m in doc['materials']}
    tris=0
    for part,node in by_name.items():
        translation=Vector(node.get('translation',(0,0,0)))
        assert (translation-pivots[part]).length<.0001,(name,part,translation,pivots[part])
        primitives=doc['meshes'][node['mesh']]['primitives']
        assert primitives and all(p.get('mode',4)==4 for p in primitives),(name,part)
        part_tris=sum(doc['accessors'][p['indices']]['count']//3 for p in primitives)
        assert part_tris>0,(name,part)
        tris+=part_tris
    assert 1500<=tris<=4000,(name,tris)
    preview(name,objs)
    print(f'ASSET_OK {name} tris={tris}',flush=True)
    for o in objs:
        print(' ',o.name,tuple(round(v,4) for v in o.location))
