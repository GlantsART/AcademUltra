"""Build the Bureau liaison, a full-body catalog render and his office caller ID."""
from pathlib import Path
from math import sin, cos, pi
import bpy
import bmesh
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]


def material(name, color, metal=0):
    def linear(n):
        x = int(n, 16) / 255
        return ((x + .055) / 1.055) ** 2.4 if x > .04045 else x / 12.92
    rgba = tuple(linear(color[i:i+2]) for i in (0, 2, 4)) + (1,)
    m = bpy.data.materials.new(name)
    m.diffuse_color = rgba
    m.use_nodes = True
    p = m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value = rgba
    p.inputs['Roughness'].default_value = .78 if not metal else .33
    p.inputs['Metallic'].default_value = metal
    return m


def mesh(name, verts, faces, mat):
    m = bpy.data.meshes.new(name)
    m.from_pydata(verts, [], faces)
    m.update()
    bm = bmesh.new(); bm.from_mesh(m)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(m); bm.free()
    o = bpy.data.objects.new(name, m); bpy.context.collection.objects.link(o)
    m.materials.append(mat)
    return o


def rings(name, rows, mat, n=12):
    # x,y,z and the two horizontal radii; a flat segment faces the lens.
    v = [(x+rx*sin((i+.5)*2*pi/n), y+ry*cos((i+.5)*2*pi/n), z)
         for x,y,z,rx,ry in rows for i in range(n)]
    f = [tuple(range(n)), tuple(range(len(v)-n,len(v)))]
    f += [(j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i)
          for j in range(len(rows)-1) for i in range(n)]
    return mesh(name,v,f,mat)


def plate(name, pts, mat, depth=.003):
    n=len(pts)
    return mesh(name,pts+[(x,y-depth,z) for x,y,z in pts],
                [tuple(range(n)),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],mat)


def box(name, xyz, dims, mat, bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=xyz)
    o=bpy.context.object; o.name=name; o.dimensions=dims
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.data.materials.append(mat)
    if bevel:
        b=o.modifiers.new('Edge facets','BEVEL'); b.width=bevel; b.segments=1
        bpy.ops.object.modifier_apply(modifier=b.name)
    return o


def orb(name,xyz,dims,mat,level=2):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=level,radius=1,location=xyz)
    o=bpy.context.object; o.name=name; o.scale=dims; o.data.materials.append(mat)
    return o


def link(name,a,b,r1,r2,mat,n=10):
    a,b=Vector(a),Vector(b); d=b-a
    bpy.ops.mesh.primitive_cone_add(vertices=n,radius1=r1,radius2=r2,depth=d.length,location=(a+b)*.5)
    o=bpy.context.object; o.name=name; o.rotation_euler=d.to_track_quat('Z','Y').to_euler(); o.data.materials.append(mat)
    return o


def aim(obj, target):
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    suit=material('Ink wool','252937'); lapel=material('Silk facing','384051'); pants=material('Pressed wool','303441')
    black=material('Black silk','191b24'); shirt=material('Porcelain poplin','f2eee6'); leather=material('Oxford leather','28272b')
    skin=material('Warm complexion','cc9474'); lip=material('Terra lips','a56857'); crease=material('Mouth crease','754d45')
    hair=material('Espresso crop','332e2d'); gray=material('Silver temples','76685c'); gold=material('Bureau brass','d1ae72',.65)
    lens=material('Petrol smoked lenses','192632',.32); glint=material('Window glint','607583',.4); phone=material('Handset graphite','323f48',.45)
    rings('Tailored coat',[(0,0,.85,.206,.122),(0,0,.91,.205,.134),(0,0,1.06,.178,.122),(0,0,1.30,.212,.14),(0,-.003,1.41,.256,.123),(0,0,1.46,.198,.101),(0,0,1.49,.073,.08)],suit)
    for s in (-1,1):
        rings('Creased trousers',[(s*.133,0,.106,.076,.077),(s*.132,0,.15,.082,.085),(s*.124,-.01,.38,.067,.073),(s*.121,.003,.50,.083,.081),(s*.101,-.003,.79,.102,.108),(s*.09,0,.943,.104,.106)],pants,10)
        box('Welted sole',(s*.132,.047,.025),(.162,.29,.05),black,.018)
        rings('Oxford',[(s*.132,.048,.042,.084,.147),(s*.132,.046,.072,.083,.144),(s*.132,.012,.103,.079,.103),(s*.132,-.012,.133,.07,.072)],leather)
    plate('Shirt front',[(-.113,.085,1.466),(0,.144,1.181),(.113,.085,1.466),(0,.106,1.502)],shirt)
    plate('Four in hand',[(-.024,.115,1.46),(0,.121,1.423),(-.021,.14,1.26),(0,.148,1.204),(.02,.14,1.26),(.009,.121,1.423),(.023,.115,1.46)],black)
    def flap(sign,name,pts,m,depth=.003):
        return plate(name,[(sign*x,y,z) for x,y,z in pts],m,depth)
    for s in (-1,1):
        flap(s,'Notch lapel',[(.096,.083,1.484),(.177,.085,1.434),(.129,.111,1.401),(.16,.107,1.39),(.008,.144,1.158)],lapel)
        flap(s,'Point collar',[(.068,.09,1.497),(.096,.09,1.467),(.047,.12,1.412),(.007,.12,1.462)],shirt)
    for z in (1.115,1.008): orb('Horn button',(.014,.123,z),(.012,.005,.012),black,1)
    plate('Breast welt',[(-.191,.081,1.326),(-.113,.124,1.313),(-.113,.124,1.322),(-.191,.081,1.335)],lapel)
    orb('Lapel insignia',(-.113,.123,1.386),(.011,.004,.012),gold,1)
    # One arm hangs loose, the other turns up to a vertical handset.
    link('Relaxed upper sleeve',(-.222,0,1.401),(-.273,-.002,1.157),.091,.069,suit)
    link('Relaxed sleeve',(-.273,-.002,1.159),(-.266,.045,.936),.072,.056,suit)
    link('Cuff',(-.266,.044,.943),(-.266,.046,.925),.054,.052,shirt)
    orb('Resting hand',(-.265,.047,.868),(.047,.046,.079),skin)
    orb('Thumb',(-.239,.079,.887),(.022,.023,.044),skin)
    link('Raised upper sleeve',(.215,0,1.40),(.308,.065,1.162),.09,.077,suit)
    orb('Elbow',(.308,.065,1.167),(.078,.078,.077),suit)
    link('Raised sleeve',(.309,.065,1.164),(.196,.115,1.52),.077,.052,suit)
    link('Raised cuff',(.199,.113,1.508),(.191,.116,1.536),.05,.048,shirt)
    rings('Neck',[(0,-.006,1.455,.067,.069),(0,-.006,1.561,.078,.078)],skin)
    rings('Angular jaw',[(0,.028,1.515,.059,.065),(0,.022,1.542,.091,.093),(0,.004,1.595,.116,.118),(0,.004,1.669,.126,.125),(0,-.003,1.75,.124,.126),(0,-.013,1.804,.098,.103),(0,-.015,1.823,.046,.066)],skin,14)
    for s in (-1,1):
        orb('Ear',(s*.123,-.005,1.651),(.023,.038,.052),skin)
        orb('Ear concha',(s*.14,-.005,1.652),(.006,.019,.028),lip,1)
    # The opposite ear carries a discreet radio receiver. Its coiled tube
    # emerges behind the jaw and dives into the shirt collar.
    rubber=material('Receiver rubber','494449'); tube=material('Acoustic tube','d8c8b6')
    orb('Ear receiver',(-.142,.001,1.649),(.01,.016,.017),rubber,1)
    wire=[(-.145,.002,1.65),(-.147,-.012,1.679),(-.14,-.038,1.681),(-.134,-.048,1.65)]
    for j in range(25):
        t=j/24; wire.append((-.134+.055*t+.004*sin(t*6*pi),-.048-.006*cos(t*6*pi),1.643-.13*t))
    wire.append((-.072,-.041,1.476))
    for a,b in zip(wire,wire[1:]): link('Radio tube',a,b,.0026,.0026,tube,5)
    rings('Short back and sides',[(0,-.025,1.737,.124,.115),(0,-.013,1.763,.128,.131),(0,-.018,1.808,.116,.122),(-.015,-.011,1.832,.087,.093),(-.025,-.011,1.842,.036,.049)],hair,14)
    for s in (-1,1):
        flap(s,'Temple fade',[(.093,.08,1.754),(.124,.009,1.763),(.126,-.052,1.754),(.125,-.037,1.685),(.123,.012,1.678),(.117,.048,1.711)],gray)
        flap(s,'Sunglass rim',[(.008,.137,1.699),(.085,.12,1.708),(.121,.077,1.698),(.114,.086,1.659),(.081,.116,1.643),(.026,.136,1.648),(.01,.139,1.664)],black,.007)
        flap(s,'Smoked glass',[(.018,.141,1.692),(.083,.125,1.699),(.112,.092,1.691),(.103,.101,1.664),(.078,.124,1.652),(.033,.14,1.656)],lens)
        flap(s,'Reflected strip',[(.059,.135,1.692),(.079,.129,1.694),(.045,.14,1.669),(.037,.141,1.669)],glint)
        link('Hinge', (s*.113,.086,1.692),(s*.132,-.042,1.682),.006,.004,black,6)
    link('Bridge',(-.018,.14,1.689),(.018,.14,1.689),.006,.006,black,8)
    mesh('Nose',[(-.014,.124,1.693),(.014,.124,1.693),(.029,.12,1.617),(0,.171,1.624),(-.029,.12,1.617),(0,.134,1.61)],[(0,1,3),(1,2,3),(0,3,4),(3,2,5),(4,3,5),(0,4,5,2,1)],skin)
    plate('Lower lip',[(-.046,.119,1.583),(.039,.119,1.582),(.021,.12,1.574),(-.017,.12,1.573)],lip)
    plate('Firm mouth',[(-.046,.121,1.583),(-.014,.124,1.586),(.042,.121,1.582),(.003,.124,1.581)],crease)
    box('Mobile phone',(.148,.037,1.632),(.022,.091,.171),phone,.009).rotation_euler.x=-.13
    box('Camera island',(.16,.019,1.68),(.004,.034,.044),black,.002)
    for z in (1.675,1.692): orb('Camera glass',(.164,.018,z),(.004,.007,.007),lens,1)
    orb('Raised palm',(.185,.081,1.566),(.039,.051,.061),skin)
    for i in range(4):
        a=(.193-i*.004,.049,1.583+i*.016); b=(.159,.007-i*.002,1.591+i*.016)
        link('Gripping finger',a,b,.011,.009,skin,8); orb('Finger tip',b,(.009,.01,.009),skin,1)
    link('Raised thumb',(.178,.113,1.553),(.145,.094,1.609),.017,.012,skin)
    # Bake geometry into one origin-at-ground mesh, independent of stage.
    bpy.ops.object.select_all(action='SELECT'); active=scene.objects.get('Tailored coat'); bpy.context.view_layer.objects.active=active
    bpy.ops.object.join(); actor=bpy.context.object; actor.name='Agent'; actor.data.name='Bureau liaison'
    actor.data.calc_loop_triangles(); tris=len(actor.data.loop_triangles)
    assert 1500<=tris<=4000, tris
    models=ROOT/'game/assets/models'; previews=ROOT/'blender/previews'; ui=ROOT/'game/assets/ui'
    for d in (models,previews,ui): d.mkdir(parents=True,exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(models/'agent.glb'),export_format='GLB',use_selection=True,export_apply=True,export_yup=True)
    # EEVEE was renamed between Blender releases.
    try: scene.render.engine='BLENDER_EEVEE'
    except TypeError: scene.render.engine='BLENDER_EEVEE_NEXT'
    if hasattr(getattr(scene,'eevee',None),'taa_render_samples'):
        scene.eevee.taa_render_samples=16
    scene.world=bpy.data.worlds.new('Office daylight'); scene.world.use_nodes=True
    scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.69,.79,.90,1)
    scene.world.node_tree.nodes['Background'].inputs[1].default_value=.42
    def light(name,loc,power,color,size):
        bpy.ops.object.light_add(type='AREA',location=loc); o=bpy.context.object; o.name=name
        o.data.energy=power; o.data.color=color; o.data.shape='DISK'; o.data.size=size; aim(o,(0,0,1.42))
    light('Daylight',(-2.3,2.2,3.3),185,(1,.9,.78),1.9); light('Cool bounce',(2.2,1.9,2.4),110,(.73,.84,1),2.4); light('Edge',(.6,-1.3,2.9),135,(.84,.92,1),1.3)
    office=material('Office sage','becbc5'); floor=box('Seamless floor',(0,0,-.06),(200,200,.12),office)
    bpy.ops.object.camera_add(); cam=bpy.context.object; scene.camera=cam; cam.data.type='ORTHO'; cam.data.ortho_scale=2.13
    cam.location=(1.67,3.85,2.03); aim(cam,(0,0,.92))
    scene.render.image_settings.file_format='PNG'; scene.render.resolution_percentage=100
    def render(size,path):
        scene.render.resolution_x=scene.render.resolution_y=size; scene.render.filepath=str(path); bpy.ops.render.render(write_still=True)
    render(768,previews/'agent.png')
    # Layered slats over a window and a folded office tricolour.
    pane=material('Frosted window','d6e6e6'); slat=material('Ivory blinds','dce0d5'); cord=material('Blind ladder','a5b2aa')
    box('Wall',(0,-.59,1.6),(3,.09,2.3),office); box('Glazing',(.42,-.51,1.7),(.99,.05,1.46),pane)
    for i in range(21):
        o=box('Blind slat',(.42,-.466,1.04+i*.066),(.99,.047,.021),slat,.002); o.rotation_euler.x=.39
    for x in (.12,.75): box('Ladder cord',(x,-.446,1.7),(.004,.003,1.45),cord)
    polex=-.378;link('Flagstaff',(polex,-.36,.45),(polex,-.36,2.025),.009,.009,gold)
    orb('Finial',(polex,-.36,2.038),(.016,.016,.023),gold)
    for k,col in enumerate(['eae5d7','405d8e','af4f4b']):
        v=[]; faces=[]
        for j in range(2):
            for i in range(11):
                t=i/10; v.append((polex+t*.219,-.36+.023*sin(t*pi*4),1.99-(k+j)*.115-.083*t-.019*sin(pi*t)))
        for i in range(10): faces.append((i,i+1,i+12,i+11))
        mesh('Folded flag',v,faces,material('Flag stripe '+str(k),col))
    cam.location=(.14,2.65,1.672); aim(cam,(.005,0,1.616)); cam.data.ortho_scale=.642
    render(512,ui/'agent_portrait.png')
    print(f'ASSET_OK agent tris={tris}\n{actor.name}: {tuple(actor.location)}')
    return actor


if __name__=='__main__':
    build()
