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
              brass='E5B660', glove='38454D', knuckle='526169', cloth='3B5C52', cuff='2A403B', shell='B5382E',
               blade='7D8E9B', bladeedge='F4F9FC', grip='27432F')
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
        shader.inputs['Metallic'].default_value = .55 if key in ('steel','edge','silver','brass','dark','blade','bladeedge') else 0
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


def pocket(ob,y0,y1,z0,z1,width):
    """A real opening in the underside of a solid part, lined with dark steel."""
    cutter=box((0,(y0+y1)/2,(z0+z1)/2),(width,y1-y0,z1-z0),'dark'); pending.remove(cutter)
    m=ob.modifiers.new('Pocket','BOOLEAN'); m.operation='DIFFERENCE'; m.solver='EXACT'; m.object=cutter
    m.material_mode='TRANSFER'
    bpy.context.view_layer.update()
    data=bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    ob.modifiers.clear(); ob.data=data; bpy.data.objects.remove(cutter)


# The left glove, x outward from the palm. Every pose has the same facets, so the poses are shape keys:
# palm = wrist, knuckles, two radii; fingers = three joints each, from the index one; thumb = three joints.
# Grip: round the fore-end. Shell: a cartridge along +Y from the origin, the thumb on its brass. Push: the thumb
# up in the loading port, the fingers under the receiver. Mag: a fist round a magazine that runs along Y.
LEFT_POSES={
    'Grip': dict(palm=((.043,-.043,-.035),(.028,.014,.005),.033,.032),
        fingers=[((.030,.025-i*.016,.003),(.010,.025-i*.016,-.020),(-.022,.025-i*.016,-.007)) for i in range(4)],
        thumb=((.03,-.018,.008),(.002,-.021,.031),(-.019,.004,.025))),
    'Shell': dict(palm=((.046,-.066,-.050),(.030,-.004,-.022),.030,.026),
        fingers=[((.030,.008,-.010),(.025,.036,-.006),(.015,.056,-.006)),((.020,.012,-.024),(.012,.040,-.021),(.002,.057,-.017)),
                 ((.012,.006,-.034),(.002,.032,-.031),(-.010,.044,-.019)),((.008,-.006,-.040),(-.004,.014,-.040),(-.012,.022,-.028))],
        thumb=((.030,-.022,-.010),(.014,-.027,.002),(.001,-.009,.002))),
    'Push': dict(palm=((.050,-.062,-.072),(.032,-.008,-.047),.030,.026),
        fingers=[((.030,.006,-.037),(.018,.034,-.035),(.006,.054,-.032)),((.020,.010,-.045),(.008,.038,-.042),(-.004,.056,-.036)),
                 ((.012,.004,-.051),(.000,.030,-.048),(-.012,.044,-.040)),((.008,-.008,-.053),(-.002,.012,-.052),(-.012,.022,-.044))],
        thumb=((.030,-.024,-.032),(.012,-.029,-.018),(.000,-.008,.000))),
    'Mag': dict(palm=((.078,-.028,-.012),(.042,.006,-.010),.031,.028),
        fingers=[((.032,.026-i*.016,-.030),(-.016,.028-i*.016,-.048),(-.028,.026-i*.016,-.010)) for i in range(4)],
        thumb=((.042,-.010,.018),(.032,.004,.040),(.010,.012,.047))),
}


def glove(pose):
    def pt(p): return Vector((-p[0],p[1],p[2]))
    d=LEFT_POSES[pose]; wrist,knuckles,r1,r2=d['palm']
    rod(pt(wrist),pt(knuckles),r1,'glove',8,r2)
    for a,b,c in d['fingers']:
        rod(pt(a),pt(b),.009,'knuckle',6,.0085); rod(pt(b),pt(c),.0085,'glove',6,.007)
    a,b,c=d['thumb']; rod(pt(a),pt(b),.012,'knuckle',7,.010); rod(pt(b),pt(c),.010,'glove',7,.008)


def hands(right,left):
    # The right hand never leaves the pistol grip. The glove is Hand_R; the sleeve is a node of its own.
    def pt(x,y,z): return Vector(right)+Vector((x,y,z))
    wrist=pt(.043,-.043,-.035)
    rod(wrist,pt(.028,.014,.005),.033,'glove',8,.032)
    for i in range(4):
        a=pt(.031,.009,.024-i*.014); b=pt(.016,.035,.024-i*.014); c=pt(-.013,.030,.023-i*.014)
        rod(a,b,.009,'knuckle',6,.0085); rod(b,c,.0085,'glove',6,.007)
    rod(pt(.03,-.018,.008),pt(.002,-.021,.031),.012,'knuckle',7,.010)
    rod(pt(.002,-.021,.031),pt(-.019,.004,.025),.010,'glove',7,.008)
    part('Hand_R',right)
    # Sleeve_R as Sleeve_L: origin at the wrist, the arm along local -Y, turned to the same rest direction as before.
    rod((0,-.62,0),(0,-.014,0),.068,'cloth',8,.036); rod((0,-.050,0),(0,-.004,0),.041,'cuff',8,.037)
    arm_r=part('Sleeve_R'); arm_r.location=wrist
    arm_r.rotation_mode='QUATERNION'; arm_r.rotation_quaternion=Vector((.053,-.128,-.057)).to_track_quat('-Y','Z')
    # The left hand: shape keys for the fingers, and a sleeve of its own that the game turns to the elbow.
    glove('Grip'); hand=part('Hand_L'); hand.shape_key_add(name='Basis')
    for pose in ('Shell','Push','Mag'):
        glove(pose); other=part(pose); nodes.remove(other)
        key=hand.shape_key_add(name=pose)
        assert len(other.data.vertices)==len(hand.data.vertices)
        for i,v in enumerate(other.data.vertices): key.data[i].co=v.co
        bpy.data.objects.remove(other)
    hand.location=left
    # The elbow is towards -Y from the wrist.
    rod((0,-.62,0),(0,-.014,0),.068,'cloth',8,.036); rod((0,-.050,0),(0,-.004,0),.041,'cuff',8,.037)
    arm=part('Sleeve_L'); wrist=LEFT_POSES['Grip']['palm'][0]
    arm.location=Vector(left)+Vector((-wrist[0],wrist[1],wrist[2]))
    arm.rotation_mode='QUATERNION'; arm.rotation_quaternion=Vector((-.053,-.128,-.057)).to_track_quat('-Y','Z')


def finish(name,muzzle):
    e=bpy.data.objects.new('Muzzle',None); bpy.context.collection.objects.link(e); e.location=muzzle; e.empty_display_size=.015; nodes.append(e)
    bpy.ops.object.select_all(action='DESELECT')
    for ob in nodes: ob.select_set(True)
    out=ROOT/'game/assets/models'; prev=ROOT/'blender/previews'; out.mkdir(parents=True,exist_ok=True); prev.mkdir(parents=True,exist_ok=True)
    glb=out/(name+'.glb')
    bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',export_apply=False,export_morph=True,export_morph_normal=True,export_yup=True,use_selection=True)
    binary=glb.read_bytes(); length=struct.unpack_from('<I',binary,12)[0]
    doc=json.loads(binary[20:20+length]); exported={n['name']:n for n in doc['nodes']}
    movable={'Magazine','Round'} if name=='ak74' else {'Pump','Shell'}
    assert set(exported)=={'Body','Muzzle','Hand_L','Hand_R','Sleeve_L','Sleeve_R'}|movable,exported.keys()
    hand_mats={doc['materials'][p['material']].get('name') for p in doc['meshes'][exported['Hand_R']['mesh']]['primitives'] if 'material' in p}
    assert not hand_mats&{'Viewmodel_Cloth','Viewmodel_Cuff'},hand_mats   # the sleeve is not part of the glove
    assert all(len(p['targets'])==3 for p in doc['meshes'][exported['Hand_L']['mesh']]['primitives'])
    assert 'mesh' not in exported['Muzzle']
    for ob in nodes:
        x,y,z=ob.location
        assert all(abs(a-b)<1e-5 for a,b in zip(exported[ob.name].get('translation',[0,0,0]),(x,z,-y))),ob.name
    verts=[v.co.y+ob.location.y for ob in nodes if ob.type=='MESH' and not ob.name.startswith(('Sleeve','Hand')) for v in ob.data.vertices]
    assert abs((max(verts)-min(verts))-(.94 if name=='ak74' else 1.0))<.015
    scene=bpy.context.scene; scene.render.engine='BLENDER_WORKBENCH'; sh=scene.display.shading
    sh.color_type='MATERIAL'; sh.light='STUDIO'; sh.show_cavity=True; sh.cavity_type='WORLD'; sh.show_shadows=True
    sh.background_type='VIEWPORT'; sh.background_color=(.23,.29,.33); scene.view_settings.view_transform='Standard'
    center=Vector((0,.13,.002)); bpy.ops.object.camera_add(location=center+Vector((1.75,-.71,.80)))
    cam=bpy.context.object; cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler(); cam.data.type='ORTHO'; cam.data.ortho_scale=1.09; scene.camera=cam
    scene.render.resolution_x=scene.render.resolution_y=768; scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG'; scene.render.filepath=str(prev/(name+'.png')); bpy.ops.render.render(write_still=True)
    tris=sum(len(f.vertices)-2 for o in nodes if o.type=='MESH' for f in o.data.polygons)
    assert tris<=2400,(name,tris)
    print(f'ASSET_OK {name} tris={tris}'); print([(o.name,tuple(round(v,4) for v in o.location)) for o in nodes])
