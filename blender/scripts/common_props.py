"""Procedural winter props: geometry, export and framed material previews."""
import math
import sys
import json
import struct
from pathlib import Path
import bpy
import bmesh
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]

def paint(name, hex, metal=0):
    m = bpy.data.materials.get(name)
    if m is None:
        rgb = [int(hex.lstrip('#')[i:i+2], 16)/255 for i in (0,2,4)]
        rgba = tuple(c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4 for c in rgb)+(1,)
        m = bpy.data.materials.new(name); m.diffuse_color=rgba; m.use_nodes=True
        p=m.node_tree.nodes.get('Principled BSDF'); p.inputs['Base Color'].default_value=rgba
        p.inputs['Roughness'].default_value=.8; p.inputs['Metallic'].default_value=metal
    return m

def finish(o,name,mat):
    if isinstance(mat,str):
        if mat=='Snow': mat=paint('Snow','#F4F8FF')
        elif mat.startswith('#'): mat=paint('Enamel_'+mat[1:],mat)
        else: mat=bpy.data.materials[mat]
    o.name=name; o.data.materials.append(mat); return o

def mesh(name,verts,faces,mat):
    m=bpy.data.meshes.new(name); m.from_pydata(verts,[],faces); m.update(); o=bpy.data.objects.new(name,m); bpy.context.collection.objects.link(o); return finish(o,name,mat)

def box(name,center,size,mat):
    bpy.ops.mesh.primitive_cube_add(size=1,location=center); o=bpy.context.object
    for v in o.data.vertices:
        for i in range(3): v.co[i]*=size[i]
    return finish(o,name,mat)

def rod(name,a,b,r,mat,n=8,r2=None):
    a,b=Vector(a),Vector(b); d=b-a
    bpy.ops.mesh.primitive_cone_add(vertices=n,radius1=r,radius2=r if r2 is None else r2,depth=d.length,location=(a+b)/2)
    o=bpy.context.object; q=d.to_track_quat('Z','Y'); o.data.transform(q.to_matrix().to_4x4()); return finish(o,name,mat)

def ball(name,center,radii,mat,sub=1):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub,radius=1,location=center); o=bpy.context.object
    for v in o.data.vertices:
        for i in range(3): v.co[i]*=radii[i]
    return finish(o,name,mat)

def collider(name,center,size):
    return box(name.removesuffix('-colonly')+'-colonly',center,size,'#AAC0CC')

def run(assets):
    targets=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    unknown=set(targets)-assets.keys()
    if unknown: raise ValueError(f'Unknown props: {unknown}')
    models=ROOT/'game/assets/models'; previews=ROOT/'blender/previews'
    for p in (models,previews): p.mkdir(parents=True,exist_ok=True)
    for name in targets or assets:
        bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
        bpy.data.orphans_purge(do_recursive=True); assets[name]()
        parts=list(bpy.context.scene.objects); visible=[o for o in parts if not o.name.endswith('-colonly')]; cols=[o for o in parts if o not in visible]
        bpy.ops.object.select_all(action='DESELECT')
        for o in visible: o.select_set(True)
        bpy.context.view_layer.objects.active=visible[0]; bpy.ops.object.join(); body=bpy.context.object; body.name=name
        bpy.context.scene.cursor.location=(0,0,0); bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
        for o in [body]+cols: o.select_set(True)
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
        for o in [body]+cols:
            bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces)); bm.to_mesh(o.data); bm.free(); o.data.update()
        tris=sum(len(f.vertices)-2 for o in [body]+cols for f in o.data.polygons)
        if tris>2000: raise ValueError(f'{name} exceeds budget: {tris}')
        result=bpy.ops.export_scene.gltf(filepath=str(models/(name+'.glb')),export_format='GLB',export_apply=True,export_yup=True,use_selection=True,export_cameras=False,export_lights=False)
        assert 'FINISHED' in result
        raw=(models/(name+'.glb')).read_bytes()
        magic,version,length,jsize,tag=struct.unpack_from('<4sIII4s',raw)
        assert (magic,version,length,tag)==(b'glTF',2,len(raw),b'JSON')
        document=json.loads(raw[20:20+jsize]); nodes={node['name'] for node in document['nodes']}
        assert nodes=={o.name for o in [body]+cols}, (name,nodes)
        needs_collision=name in 'garage bus_stop kiosk barricade trash_container slide carousel climber sandbox swing'.split()
        assert not needs_collision or cols, f'Missing {name} collider'
        assert 'Snow' in {m['name'] for m in document['materials']}
        for o in cols: o.hide_render=True
        sc=bpy.context.scene; camdata=bpy.data.cameras.new('Preview'); cam=bpy.data.objects.new('Preview',camdata); sc.collection.objects.link(cam); sc.camera=cam
        direction=Vector((-.62,1,.52)).normalized(); cam.rotation_euler=(-direction).to_track_quat('-Z','Y').to_euler(); rot=cam.rotation_euler.to_quaternion(); pts=[rot.inverted()@(body.matrix_world@v.co) for v in body.data.vertices]; lo=Vector([min(p[i] for p in pts) for i in range(3)]); hi=Vector([max(p[i] for p in pts) for i in range(3)]); cam.location=rot@((lo+hi)*.5)+direction*25; camdata.type='ORTHO'; camdata.ortho_scale=max((hi-lo)[:2])*1.13
        sc.render.engine='BLENDER_WORKBENCH'; sh=sc.display.shading; sh.light='STUDIO'; sh.color_type='MATERIAL'; sh.show_shadows=True; sh.show_cavity=True; sh.cavity_type='WORLD'; sh.background_type='VIEWPORT'; sh.background_color=(.29,.36,.43); sc.view_settings.view_transform='Standard'
        sc.render.resolution_x=sc.render.resolution_y=768; sc.render.resolution_percentage=100; sc.render.image_settings.file_format='PNG'; sc.render.filepath=str(previews/(name+'.png')); bpy.ops.render.render(write_still=True)
        with (previews/(name+'.png')).open('rb') as png:
            header=png.read(24); assert header[:8]==b'\x89PNG\r\n\x1a\n' and struct.unpack('>II',header[16:])==(768,768)
        print(f'ASSET_OK {name} tris={tris}',flush=True)
        for o in [body]+cols: print(o.name,tuple(round(v,3) for v in o.location))

# BEGIN street winter props

def barricade():
    from math import sin, cos, tau
    rubber, wood, faded, iron = '#323437', '#705240', '#998066', '#5B5751'

    def tyre(x,y,z,r):
        profile = [(.89,0),(1,.04),(1,.19),(.89,.23),(.55,.22),(.51,.17),(.51,.04),(.56,.01)]
        v=[]; f=[]; n=14
        for k,(rr,h) in enumerate(profile):
            for i in range(n):
                a=tau*i/n; v.append((x+r*rr*cos(a),y+r*rr*sin(a),z+h))
                j=(i+1)%n; q=(k+1)%len(profile)
                f.append((k*n+i,k*n+j,q*n+j,q*n+i))
        mesh('Tyre casing',v,f,rubber)

    for x,y,z,r in [(-2.48,-.03,0,.50),(-2.45,-.04,.222,.49),(-2.42,-.08,.444,.48),(-1.53,.18,.01,.45)]:
        tyre(x,y,z,r)
    for x,y,z in [(-2.73,-.30,.67),(-2.32,-.45,.67),(-1.80,.28,.237)]:
        ball('Packed snow on sidewall',(x,y,z),(.16,.11,.04),'Snow')

    def crate(x,y,z,w,d,h):
        box('Crate body',(x,y,z+h/2),(w,d,h),wood)
        for side in (-1,1):
            for u in (-1,1):
                box('Corner batten',(x+u*(w/2-.07),y+side*(d/2+.012),z+h/2),(.095,.035,h),faded)
            box('Crate rim',(x,y+side*(d/2+.018),z+h-.05),(w,.04,.09),faded)
        box('Crate lid snow',(x+.015,y,z+h+.017),(w-.05,d-.04,.045),'Snow')
    crate(2.38,-.03,0,1.21,.90,.61); crate(2.54,-.08,.64,.83,.62,.48)
    crate(1.33,.12,0,.78,.70,.47)

    # All panels and hardware lie on the +Y face of the tilted slab.
    a,b=.36,.35; ca,sa,cb,sb=cos(a),sin(a),cos(b),sin(b)
    def panel(name,u,v,w,dims,mat):
        yy=ca*v-sa*w; zz=sa*v+ca*w
        obj=box(name,(-.28+cb*u+sb*zz,-.12+yy,1.01-sb*u+cb*zz),dims,mat)
        obj.rotation_euler=(a,b,0)
    panel('Salvaged door',0,0,0,(.84,.08,1.92),'#617766')
    for h in (-.48,.45):
        panel('Raised door panel',0,.047,h,(.63,.03,.66),'#77846D')
    panel('Latch plate',.32,.07,.03,(.075,.055,.19),iron)
    panel('Door handle',.27,.112,.07,(.15,.055,.03),iron)
    panel('Door top snow',0,0,.974,(.82,.10,.035),'Snow')
    for x,y,z,l,ang,col in [(-1.34,.12,.57,2.11,-.40,faded),(.49,.32,.53,2.46,.25,wood),(.71,-.04,.80,2.00,-.55,faded),(-.70,.39,.31,2.34,.18,wood)]:
        plank=box('Loose timber',(x,y,z),(l,.15,.17),col); plank.rotation_euler.y=ang
        cap=box('Snow on timber',(x+.098*sin(ang),y,z+.098*cos(ang)),(l*.89,.14,.035),'Snow'); cap.rotation_euler.y=ang
    collider('Barricade',(0,-.02,.47),(5.98,.94,.94))


def snowman():
    coal,twig,tin='#2D3030','#614B3C','#697778'
    ball('Lower snowball',(0,0,.50),(.55,.52,.50),'Snow',2)
    ball('Middle snowball',(.025,.01,1.03),(.41,.40,.39),'Snow',2)
    ball('Head',(.012,.045,1.52),(.29,.28,.28),'Snow',2)
    for x in (-.097,.115):
        ball('Coal eye',(x,.296,1.57),(.031,.027,.033),coal)
    rod('Carrot',(.012,.303,1.50),(.033,.532,1.47),.048,'#CF7739',8,.008)
    for x,z in [(-.095,1.435),(-.035,1.413),(.033,1.408),(.093,1.427)]:
        ball('Pebble smile',(x,.292,z),(.021,.028,.018),coal)
    for y,z in [(.378,1.17),(.408,1.02),(.365,.87)]:
        ball('Coal button',(.028,y,z),(.037,.031,.037),coal)
    for sign,h in ((-1,1.36),(1,1.26)):
        elbow=(.61*sign,-.015,h-.08)
        rod('Birch arm',(.30*sign,-.01,1.12),elbow,.032,twig,7,.023)
        rod('Birch arm tip',elbow,(.85*sign,-.045,h+.05),.024,twig,6,.012)
        rod('Forked twig',elbow,(.68*sign,.015,h+.10),.017,twig,6,.008)
    rod('Inverted bucket',(.01,.04,1.72),(.054,.027,2.01),.222,tin,12,.163)
    rod('Rolled bucket lip',(.006,.041,1.708),(.010,.04,1.738),.234,'#505F60',12)
    ball('Snow on pail',(.054,.027,2.008),(.162,.157,.032),'Snow')


def laundry_pole():
    tube,wire,foot='#62796C','#756D59','#89867C'
    for x in (-2.05,2.05):
        rod('Concrete footing',(x,0,0),(x,0,.18),.145,foot,8,.13)
        ball('Footing drift',(x+.035,.018,.13),(.18,.16,.08),'Snow')
        rod('Laundry upright',(x,0,.12),(x,0,2.22),.058,tube,10)
        rod('Crosspiece',(x,-.86,2.22),(x,.86,2.22),.049,tube,8)
        for s in (-1,1):
            rod('Knee brace',(x,0,1.84),(x,s*.59,2.21),.026,tube,7)
        rod('Crosspiece snow',(x,-.82,2.257),(x,.82,2.257),.023,'Snow',7)
    for idx,y in enumerate((-.72,-.24,.24,.72)):
        sag=(.13,.18,.10,.15)[idx]
        prev=None
        for k in range(7):
            t=k/6; pt=(-2.05+4.10*t,y,2.234-4*sag*t*(1-t))
            if prev is not None: rod('Sagging clothesline',prev,pt,.009,wire,5)
            prev=pt
        if idx in (0,2):
            t=2/6 if idx==0 else 4/6
            peg=box('Wooden clothespeg',(-2.05+4.10*t,y,2.21-4*sag*t*(1-t)),(.026,.024,.083),'#AE9069'); peg.rotation_euler.y=.16

# END street winter props
