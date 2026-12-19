"""Shared mesh palette, silhouettes, viewmodel gloves and deliverables."""
from pathlib import Path
import json
import math
import struct
import bpy
import bmesh
from mathutils import Vector, Matrix

ROOT = Path(__file__).resolve().parents[2]
COLORS = dict(steel='455463', edge='708292', dark='273342', wood='BB683A',
              grain='87472E', bakelite='CA7542', rubber='34393D', silver='A6B8BA',
              brass='E5B660', glove='38454D', knuckle='526169', cloth='3B5C52', cuff='2A403B')
pending = []
nodes = []
mats = {}


def begin():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    pending.clear(); nodes.clear(); mats.clear()
    for key, h in COLORS.items():
        m = bpy.data.materials.new('Viewmodel_' + key.title())
        rgb = [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
        rgba = [((v+.055)/1.055)**2.4 if v>.04045 else v/12.92 for v in rgb] + [1]
        m.diffuse_color = rgba; m.use_nodes = True
        shader = m.node_tree.nodes.get('Principled BSDF')
        shader.inputs['Base Color'].default_value = rgba
        shader.inputs['Metallic'].default_value = .55 if key in ('steel','edge','silver','brass','dark') else 0
        shader.inputs['Roughness'].default_value = .72
        mats[key] = m


def mesh(verts, faces, mat, bevel=0):
    data = bpy.data.meshes.new('Facet'); data.from_pydata(verts, [], faces); data.update()
    ob = bpy.data.objects.new('Facet', data); bpy.context.collection.objects.link(ob)
    data.materials.append(mats[mat]); pending.append(ob)
    bm = bmesh.new(); bm.from_mesh(data); bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect='EDGES',clamp_overlap=True)
    bm.to_mesh(data); bm.free(); data.update(); return ob


def profile(points_yz, width, mat, x=0, bevel=0):
    n = len(points_yz)
    return mesh([(x+d,y,z) for d in (-width/2,width/2) for y,z in points_yz],
                [tuple(range(n)),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],mat,bevel)


def box(center,dims,mat,bevel=0):
    x,y,z=center; w,d,h=dims
    return profile([(y-d/2,z-h/2),(y+d/2,z-h/2),(y+d/2,z+h/2),(y-d/2,z+h/2)],w,mat,x,bevel)


def rod(a,b,r,mat,n=10,r2=None):
    a,b=Vector(a),Vector(b); q=(b-a).to_track_quat('Z','Y'); r2=r if r2 is None else r2
    verts=[p+q@Vector((rad*math.cos(i*math.tau/n),rad*math.sin(i*math.tau/n),0)) for p,rad in ((a,r),(b,r2)) for i in range(n)]
    return mesh(verts,[tuple(range(n)),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],mat)


def part(name,pivot=(0,0,0)):
    bpy.ops.object.select_all(action='DESELECT'); ob=pending[0]
    for item in pending: item.select_set(True)
    bpy.context.view_layer.objects.active=ob
    if len(pending)>1: bpy.ops.object.join()
    ob.data.transform(Matrix.Translation(-Vector(pivot)) @ ob.matrix_world); ob.matrix_world=Matrix.Translation(pivot)
    ob.name=name; ob.data.name=name; pending.clear(); nodes.append(ob); return ob


def hands(right,left):
    for pos,s,name in ((right,1,'Hand_R'),(left,-1,'Hand_L')):
        def pt(x,y,z): return Vector(pos)+Vector((s*x,y,z))
        wrist=pt(.043,-.043,-.035)
        rod(pt(.096,-.171,-.092),wrist,.049,'cloth',8,.035)
        rod(pt(.052,-.065,-.045),wrist,.038,'cuff',8,.036)
        rod(wrist,pt(.028,.014,.005),.033,'glove',8,.032)
        for i in range(4):
            if s==1:
                a=pt(.031,.009,.024-i*.014); b=pt(.016,.035,.024-i*.014); c=pt(-.013,.030,.023-i*.014)
            else:
                a=pt(.030,.025-i*.016,.003); b=pt(.010,.025-i*.016,-.020); c=pt(-.022,.025-i*.016,-.007)
            rod(a,b,.009,'knuckle',6,.0085); rod(b,c,.0085,'glove',6,.007)
        rod(pt(.03,-.018,.008),pt(.002,-.021,.031),.012,'knuckle',7,.010)
        rod(pt(.002,-.021,.031),pt(-.019,.004,.025),.010,'glove',7,.008)
        part(name,pos)


def finish(name,muzzle):
    e=bpy.data.objects.new('Muzzle',None); bpy.context.collection.objects.link(e); e.location=muzzle; e.empty_display_size=.015; nodes.append(e)
    bpy.ops.object.select_all(action='DESELECT')
    for ob in nodes: ob.select_set(True)
    out=ROOT/'game/assets/models'; prev=ROOT/'blender/previews'; out.mkdir(parents=True,exist_ok=True); prev.mkdir(parents=True,exist_ok=True)
    glb=out/(name+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',export_apply=True,export_yup=True,use_selection=True)
    binary=glb.read_bytes(); length=struct.unpack_from('<I',binary,12)[0]
    doc=json.loads(binary[20:20+length]); exported={n['name']:n for n in doc['nodes']}
    movable='Magazine' if name=='ak74' else 'Pump'
    assert set(exported)=={'Body','Muzzle',movable,'Hand_L','Hand_R'},exported.keys()
    assert 'mesh' not in exported['Muzzle']
    for ob in nodes:
        x,y,z=ob.location
        assert all(abs(a-b)<1e-5 for a,b in zip(exported[ob.name].get('translation',[0,0,0]),(x,z,-y))),ob.name
    verts=[v.co.y+ob.location.y for ob in nodes if ob.type=='MESH' for v in ob.data.vertices]
    assert abs((max(verts)-min(verts))-(.94 if name=='ak74' else 1.0))<.015
    scene=bpy.context.scene; scene.render.engine='BLENDER_WORKBENCH'; sh=scene.display.shading
    sh.color_type='MATERIAL'; sh.light='STUDIO'; sh.show_cavity=True; sh.cavity_type='WORLD'; sh.show_shadows=True
    sh.background_type='VIEWPORT'; sh.background_color=(.23,.29,.33); scene.view_settings.view_transform='Standard'
    center=Vector((0,.13,.002)); bpy.ops.object.camera_add(location=center+Vector((1.75,-.71,.80)))
    cam=bpy.context.object; cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler(); cam.data.type='ORTHO'; cam.data.ortho_scale=1.09; scene.camera=cam
    scene.render.resolution_x=scene.render.resolution_y=768; scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG'; scene.render.filepath=str(prev/(name+'.png')); bpy.ops.render.render(write_still=True)
    tris=sum(len(f.vertices)-2 for o in nodes if o.type=='MESH' for f in o.data.polygons)
    assert tris<=2000,(name,tris)
    print(f'ASSET_OK {name} tris={tris}'); print([(o.name,tuple(round(v,4) for v in o.location)) for o in nodes])
