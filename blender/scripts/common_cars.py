"""Code-only coachwork and wheel tooling; coordinates are metres, nose is +Y."""
import math
import bpy
from mathutils import Vector

__all__ = ['box','beam','poly','solid','cyl','snow','shell','reset','finish_body','wheels']

_PALETTE = dict(Cream='#F9EAC7', Chrome='#B9CDD2', Rubber='#303238', Glass='#355D72',
                GlassLight='#527C8D', Lamp='#FFF0C0', Amber='#F79833', Red='#C93C36',
                Snow='#F4F8FF', Interior='#363E43', Seat='#795F51', Plate='#FFF2D7',
                Rust='#854F3C', DarkMetal='#49545A', Hub='#889499', Scorch='#432F2D')

def _linear(v):
    v = int(v,16)/255
    return v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4

def _empty():
    global _v, _f, _m
    _v, _f, _m = [], [], []

def reset(paint_hex,stripe_hex,wreck):
    global _materials, _wreck
    _empty(); _wreck=wreck
    palette = dict(_PALETTE, Paint=paint_hex, Stripe=stripe_hex)
    if wreck:
        palette.update(Paint='#56403A', Stripe='#694738', Chrome='#665C56', Cream='#675347',
                       Rubber='#282628', Lamp='#59514A', Amber='#80503B', Red='#6A3D35', Plate='#76685A', Seat='#403735')
    _materials={}
    for name,h in palette.items():
        h=h.lstrip('#'); rgba=tuple(_linear(h[i:i+2]) for i in (0,2,4))+(1.,)
        m=bpy.data.materials.new(name); m.diffuse_color=rgba; m.use_nodes=True
        p=m.node_tree.nodes.get('Principled BSDF'); p.inputs['Base Color'].default_value=rgba
        p.inputs['Metallic'].default_value={'Chrome':.72,'Hub':.48,'DarkMetal':.35}.get(name,0)
        p.inputs['Roughness'].default_value={'Glass':.32,'GlassLight':.32,'Chrome':.36,'Paint':.56}.get(name,.8)
        _materials[name]=m

def _add(verts,faces,mat,orient):
    verts=[tuple(v) for v in verts]; off=len(_v); _v.extend(verts)
    cen=sum((Vector(v) for v in verts),Vector())/len(verts) if orient else None
    for f in faces:
        f=list(f)
        if orient:
            a,b,c=(Vector(verts[i]) for i in f[:3]); fc=sum((Vector(verts[i]) for i in f),Vector())/len(f)
            if (b-a).cross(c-a).dot(fc-cen)<0: f.reverse()
        _f.append(tuple(off+i for i in f)); _m.append(mat)

def solid(verts,faces,mat): _add(verts,faces,mat,True)
def poly(points,mat): _add(points,[range(len(points))],mat,False)
_cube=[(0,1,3,2),(4,6,7,5),(0,4,5,1),(2,3,7,6),(0,2,6,4),(1,5,7,3)]

def box(center,dims,mat):
    solid([tuple(c+s*d*.5 for c,s,d in zip(center,(i,j,k),dims)) for i in (-1,1) for j in (-1,1) for k in (-1,1)],_cube,mat)

def beam(a,b,width,depth,mat):
    a,b=Vector(a),Vector(b); n=(b-a).normalized(); ref=Vector((0,0,1)) if abs(n.z)<.98 else Vector((0,1,0)); u=n.cross(ref).normalized()*width*.5; v=n.cross(u).normalized()*depth*.5
    solid([end+i*u+j*v for end in (a,b) for i in (-1,1) for j in (-1,1)],_cube,mat)

def cyl(center,radius,length,axis,segments,mat):
    def coord(t,s):
        c=radius*math.cos(t); d=radius*math.sin(t); k=s*length*.5
        return Vector(center)+Vector({'X':(k,c,d),'Y':(c,k,d),'Z':(c,d,k)}[axis.upper()])
    n=segments; solid([coord(i*math.tau/n,s) for s in (-1,1) for i in range(n)], [tuple(range(n)),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],mat)

def snow(cx,cy,z,width,length,depth):
    # Stepped, irregular rolled edge with a softly wind-packed crown.
    outline=[(-.97,-.69),(-.78,-.96),(-.28,-.99),(.29,-.94),(.79,-1),(.98,-.72),(.94,-.18),(1,.43),(.87,.86),(.51,.98),(.08,.94),(-.55,1),(-.91,.85),(-1,.46),(-.95,-.08)]
    rings=[[(cx+width*.5*x*s+shift,cy+length*.5*y*s,z+depth*(h+(0 if h==0 else .065*math.sin(2*i)))) for i,(x,y) in enumerate(outline)] for s,h,shift in [(1,0,0),(.94,.44,0),(.62,.87,width*.014)]]
    n=len(outline); vs=sum(rings,[])+[(cx,cy,z+depth)]; fs=[tuple(reversed(range(n)))]+[(r*n+i,r*n+(i+1)%n,(r+1)*n+(i+1)%n,(r+1)*n+i) for r in range(2) for i in range(n)]+[(2*n+i,2*n+(i+1)%n,3*n) for i in range(n)]
    solid(vs,fs,'Snow')

def shell(stations,arches,mat):
    """Bevelled sill/shoulder sections, with sampled polygonal fender cutouts."""
    sts=sorted(stations); ys={s[0] for s in sts}
    for a,z,r in arches:
        ys.update(round(a+r*math.cos(i*math.pi/8),6) for i in range(9))
        ys.update((a-r-.026,a+r+.026))
    ys=sorted(y for y in ys if sts[0][0]<=y<=sts[-1][0]); rings=[]
    for y in ys:
        l,h=next((l,h) for l,h in zip(sts,sts[1:]) if l[0]<=y<=h[0]); t=(y-l[0])/(h[0]-l[0]); w,top,bottom=(l[i]+t*(h[i]-l[i]) for i in (1,2,3)); low=bottom
        for a,z,r in arches:
            dx=abs(y-a)
            if dx<=r+.000002: low=max(low,z+math.sqrt(max(0,r*r-dx*dx)))
        low=min(low,top-.046); bevel=min(.048,(top-low)*.33); inset=min(.30,w*.31)
        rings.append([(x,y,zz) for x,zz in [(-w+.045,top),(w-.045,top),(w,top-bevel),(w,low+.013),(w-.023,low),(w-inset,low),(w-inset,bottom-.025),(-w+inset,bottom-.025),(-w+inset,low),(-w+.023,low),(-w,low+.013),(-w,top-bevel)]])
    # Ring order travels clockwise when seen from the rear (-Y).
    for i,(a,b) in enumerate(zip(rings,rings[1:])):
        for j in range(len(a)):
            k=(j+1)%len(a); poly([a[j],a[k],b[k],b[j]],'DarkMetal' if 4<=j<=8 else mat)
    poly(rings[0][::-1],mat); poly(rings[-1],mat)
    if _wreck:
        # Oxidation bleeding out from the sill between the wheel arches. Follow
        # the real flank profile; vary marks by side, not with run-time noise.
        rear,front=sorted(arches)[:2]; a=rear[0]+rear[2]+.08; b=front[0]-front[2]-.08
        def flank(y):
            l,h=next((l,h) for l,h in zip(sts,sts[1:]) if l[0]<=y<=h[0]); f=(y-l[0])/(h[0]-l[0]); return tuple(l[j]+f*(h[j]-l[j]) for j in range(1,4))
        for side in (-1,1):
            for i,t in enumerate((.19,.39,.73,.83)):
                y=a+(b-a)*(t+.025*side); w,top,base=flank(y); z=base+(top-base)*(.23+.09*math.sin(i*2+side)); length=min(.18,(b-a)*.085)
                coords=[(-1,.02),(-.52,.044),(-.24,.032),(.12,.055),(1,.021),(.42,-.008),(.06,-.013),(-.14,-.09),(-.26,-.013),(-.78,-.022)]
                p=[(side*(flank(y+dy*length)[0]+.0015),y+dy*length,z+dz) for dy,dz in coords]
                poly(p if side<0 else p[::-1],'Rust' if i%3 else 'Scorch')

def _object(name,loc):
    mesh=bpy.data.meshes.new(name); mesh.from_pydata(_v,[],_f); mesh.update()
    used=list(dict.fromkeys(_m)); indexes={k:i for i,k in enumerate(used)}
    for k in used: mesh.materials.append(_materials[k])
    mesh.polygons.foreach_set('material_index',[indexes[k] for k in _m]); mesh.validate()
    obj=bpy.data.objects.new(name,mesh); bpy.context.collection.objects.link(obj); obj.location=loc; _empty(); return obj

def finish_body(wreck):
    if wreck:
        for i,(x,y,z) in enumerate(_v):
            # Localised crease shared across connected trim and sheet metal.
            hit=math.exp(-((x-.74)/.48)**2-((y-1.48)/.53)**2); sag=math.exp(-((x+.65)/.57)**2-((y+.80)/.57)**2)
            _v[i]=(x-.11*hit+.05*sag,y-.10*hit,z-.085*hit-.062*sag-.025)
        for i,f in enumerate(_f):
            if _m[i] not in ('Paint','Cream','Stripe'): continue
            x,y,z=tuple(sum(_v[k][j] for k in f)/len(f) for j in range(3)); blot=math.sin(y*3.7+x*2+z)+.48*math.cos(y*6.4-z*3.1)
            if blot>.64:_m[i]='Rust'
            elif blot<-.38:_m[i]='Scorch'
    return _object('Body',(0,0,0))

def wheels(frontY,rearY,absX,radius,width,wreck):
    for axle,y in [('F',frontY),('R',rearY)]:
        for side,sgn in [('L',-1),('R',1)]:
            # Revolved tyre with chamfered shoulders; steel rim bowl and domed hubcap.
            n=12; rings=[(-.48,.85),(-.34,1),(.34,1),(.50,.88),(.50,.59),(.46,.52),(.46,.39),(.55,.32),(.60,.18)]; surface=['Rubber']*4+['Chrome','DarkMetal','Hub','Chrome']
            if radius>.40:  # The PAZ uses a dished pressed-steel wheel, not a sedan hubcap.
                rings[-3:]=[(.34,.42),(.43,.27),(.47,.19)]; surface[-2:]=['Hub','DarkMetal']
            def point(ax,rad,i):
                t=math.tau*i/n; v=radius*rad*math.cos(t)
                if wreck:v=max(v,-.74*radius)
                return (sgn*width*ax,radius*rad*math.sin(t),v)
            vs=[point(ax,rad,i) for ax,rad in rings for i in range(n)]; faces=[tuple(reversed(range(n)))]; mats=['DarkMetal']
            for j,material in enumerate(surface):
                for i in range(n):
                    k=(i+1)%n; faces.append((j*n+i,j*n+k,(j+1)*n+k,(j+1)*n+i)); mats.append(material)
            faces.append(tuple(range((len(rings)-1)*n,len(rings)*n))); mats.append('Chrome'); start=len(_m); _add(vs,faces,'Rubber',False); _m[start:]=mats
            # Looking along +X the profile starts at +Z and travels towards +Y.
            if sgn>0:
                for i in range(start,len(_f)): _f[i]=_f[i][::-1]
            _object('Wheel_'+axle+side,(sgn*absX,y,radius*(.74 if wreck else 1)))
