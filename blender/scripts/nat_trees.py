"""Winter trees, in metres. No operators, modifiers or external meshes."""
import math
import os
import random
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_nature import material


COLORS = {
    'PineBark': '#A36440', 'PineCopper': '#C98757', 'BarkCrevice': '#754C39',
    'PineNeedles': '#426F5A', 'PineShoots': '#63866A', 'NeedleShadow': '#365B50',
    'SpruceNeedles': '#416D66', 'SpruceShoots': '#578278',
    'Snow': '#F4F8FF', 'ColdSnow': '#D9E8F2',
    'BirchPaper': '#E9E6D9', 'BirchPeel': '#CFCAC1', 'BirchInk': '#463E40',
    'BirchTwig': '#685958',
}
LIMITS = {'pine_tall': 600, 'pine_mid': 600, 'spruce': 400, 'birch': 800}


class Tree:
    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.v, self.f, self.ids, self.slots = [], [], [], []

    def vertex(self, xyz):
        self.v.append(tuple(xyz))
        return len(self.v) - 1

    def face(self, indices, color):
        if color not in self.slots:
            self.slots.append(color)
        self.f.append(tuple(indices))
        self.ids.append(self.slots.index(color))

    def stem(self, points, radii, sides, color, accent=None, vertical=False, upper=None):
        # Parallel-transport a polygon section so crooked limbs don't twist.
        pts = list(map(Vector, points))
        rings = []
        axis = Vector((1, 0, 0))
        for i, (p, r) in enumerate(zip(pts, radii)):
            tangent = (Vector((0, 0, 1)) if vertical else
                       (pts[min(i+1, len(pts)-1)] - pts[max(i-1, 0)]).normalized())
            if abs(axis.dot(tangent)) > .98:
                axis = Vector((0, 1, 0))
            axis = (axis - tangent * axis.dot(tangent)).normalized()
            ortho = tangent.cross(axis)
            ring = [self.vertex(p + r*(axis*math.cos(j*math.tau/sides) +
                                       ortho*math.sin(j*math.tau/sides))) for j in range(sides)]
            if rings:
                for j in range(sides):
                    k = (j+1) % sides
                    base, secondary = upper if upper and i >= len(pts)//2 else (color, accent)
                    self.face((rings[-1][j], rings[-1][k], ring[k], ring[j]),
                              secondary if secondary and (j+2*i//3) % 5 == 2 else base)
            rings.append(ring)
        self.face(reversed(rings[0]), color)
        self.face(rings[-1], upper[0] if upper else color)
        return rings

    def finish(self, name):
        tris = sum(len(f)-2 for f in self.f)
        if tris > LIMITS[name]:
            raise ValueError(f'{name}: {tris} tris exceeds limit {LIMITS[name]}')
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v, [], self.f)
        for slot in self.slots:
            mesh.materials.append(material(slot, COLORS[slot]))
        for poly, idx in zip(mesh.polygons, self.ids):
            poly.material_index = idx
            poly.use_smooth = False
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def radial(angle, distance, height):
    return Vector((distance*math.cos(angle), distance*math.sin(angle), height))


def bough(t, center, angle, length, width, depth, rise, spruce=False):
    """A swept fan of needle tips, topped by an inset scallop of snow."""
    p = Vector(center)
    x, y = radial(angle, length, 0), radial(angle+math.pi/2, width, 0)
    # Clockwise in plan, then reverse to get CCW rings.
    outline = list(reversed([(-.58, 0), (-.24, .83), (.51, .76), (.34, .30),
                             (.81, -.08), (.38, -.73), (-.18, -.84)]))
    def at(u, v, z):
        return p + x*u + y*v + Vector((0, 0, z - rise*u))
    low, cap = [], []
    for u, v in outline:
        jitter = t.rng.uniform(.91, 1.09)
        u, v = u*jitter, v*jitter
        low.append(t.vertex(at(u, v, t.rng.uniform(-.12, .10)*depth)))
        s = t.rng.uniform(.65, .87)
        cap.append(t.vertex(at(u*s-.025, v*s, depth*t.rng.uniform(.38, .61))))
    peak = t.vertex(at(-.15, .05, depth*1.04))
    bottom = t.vertex(at(-.17, 0, -depth*.35))
    for j in range(len(low)):
        k = (j+1) % len(low)
        t.face((low[k], low[j], bottom), 'NeedleShadow')
        t.face((low[j], low[k], cap[k], cap[j]),
               ('SpruceShoots' if spruce else 'PineShoots') if j % 4 == 1 else
               ('SpruceNeedles' if spruce else 'PineNeedles'))
        t.face((cap[j], cap[k], peak), 'ColdSnow' if j in (3, 4) else 'Snow')


def pine(t, tall):
    h = 20 if tall else 12
    r = .40 if tall else .31
    centers = [Vector((x*h, y*h, z*h)) for x,y,z in
               [(0,0,0), (.001,0,.045), (.007,-.002,.34), (-.005,.005,.56),
                (.007,.014,.73), (.022,.001,.87), (.016,.008,.98)]]
    t.stem(centers, [r*k for k in (1.48,1,.86,.67,.48,.29,.07)], 6,
           'BarkCrevice', 'PineBark', vertical=True, upper=('PineCopper', 'PineBark'))
    def trunk(z):
        for a,b in zip(centers, centers[1:]):
            if z <= b.z:
                return a.lerp(b,(z-a.z)/(b.z-a.z))
        return centers[-1]
    levels = [(.55,2,.115), (.66,3,.149), (.77,3,.124), (.86,2,.09), (.938,1,.06)] if tall else [
        (.34,2,.18), (.49,3,.217), (.65,3,.193), (.79,2,.141), (.918,1,.096)]
    for i, (z,n,spread) in enumerate(levels):
        for j in range(n):
            a = i*2.41 + j*math.tau/n + t.rng.uniform(-.13,.13)
            p = trunk(h*(z+t.rng.uniform(-.015,.015)))
            d = spread*h*t.rng.uniform(.87,1.13)
            end = p + radial(a,d,h*(.055 if i < 3 else .027))
            elbow = p + radial(a+.16,d*.54,h*.009)
            t.stem([p,elbow,end], [r*.31,r*.21,r*.075], 3, 'PineCopper')
            bough(t,end,a,d*1.29,d*.95,h*.053,-h*.012)
    bough(t,centers[-1],.7,h*.064,h*.047,h*.021,0)
    # Dead branch spurs beneath the living crown.
    for i in range(2):
        p = trunk(h*((.28 if tall else .16)+i*(.062 if tall else .032)))
        a = 2.38*i+.55
        t.stem([p,p+radial(a,h*.032,h*.014),p+radial(a+.17,h*.048,h*.029)],
               [r*.29,r*.15,r*.035], 3, 'BarkCrevice')


def spruce(t):
    t.stem([(0,0,0),(.03,0,.45),(0,.03,4.7),(.07,0,9.12)], [.31,.23,.13,.023],
           7,'BarkCrevice','PineBark',vertical=True)
    # In each whorl the deep cuts extend back towards the axis. The long,
    # drooping shoulders carry thick shelf snow; every tier rotates the tips.
    for i,(z,r,n) in enumerate([(1.30,2.63,6),(2.76,2.39,6),(4.07,1.98,5),
                                (5.39,1.61,4),(6.67,1.16,3),(7.82,.76,3)]):
        low, cap = [], []
        for j in range(n):
            phase = (j+t.rng.uniform(-.047,.047))*math.tau/n+i*2.36
            variation = t.rng.uniform(.89,1.09)
            for da,reach,drop in [(0,.43,.50),(.42,1.0,-.19),(.67,.81,.01)]:
                a = phase+da*math.tau/n
                d = reach*r*variation
                height = z + drop*r+t.rng.uniform(-.075,.075)
                low.append(t.vertex(radial(a,d,height)))
                cap.append(t.vertex(radial(a+.018,d*.89,height+.22+.07*r)))
        bottom = t.vertex((0,0,z-.05))
        top = t.vertex((.03*i/6,0,9.52 if i==5 else z+1.56))
        for j in range(len(low)):
            k = (j+1)%len(low)
            t.face((low[k],low[j],bottom),'NeedleShadow')
            t.face((low[j],low[k],cap[k],cap[j]),'SpruceShoots' if j%3==1 else 'SpruceNeedles')
            t.face((cap[j],cap[k],top),'ColdSnow' if j%3==2 else 'Snow')


def birch(t):
    pts = list(map(Vector, [(0,0,0),(.015,0,.52),(.10,-.06,2.2),(.18,.05,3.5),
                            (-.02,.17,5.25),(-.20,.13,6.92),(.04,.25,8.38),
                            (.16,.53,9.42),(.31,.61,10)]))
    radii = [.335,.247,.21,.182,.15,.112,.072,.036,.009]
    rings = t.stem(pts,radii,6,'BirchPaper','BirchPeel',vertical=True)
    # Tapered bark dashes lie on actual facets; they are not black hoops.
    for seg in range(7):
        for j in range(6):
            k = (j+1)%6
            a,b,c,d = [Vector(t.v[idx]) for idx in (rings[seg][j],rings[seg][k],
                                                    rings[seg+1][j],rings[seg+1][k])]
            push = radial((j+.5)*math.tau/6,.0018,0)
            def mark(x,y):
                return t.vertex(a.lerp(b,x).lerp(c.lerp(d,x),y)+push)
            for h in ([.23,.7] if seg < 4 else [.47]):
                y = h+t.rng.uniform(-.12,.12)
                thick = t.rng.uniform(.021,.055)/(pts[seg+1].z-pts[seg].z)
                t.face([mark(.04,y),mark(.45,y-thick),mark(t.rng.uniform(.69,.98),y+thick*.3),
                        mark(.36,y+thick*.6)], 'BirchInk')
    for i in range(8):
        z = 3.03 + .80*i
        s = next(k for k in range(len(pts)-1) if pts[k+1].z>=z)
        p = pts[s].lerp(pts[s+1],(z-pts[s].z)/(pts[s+1].z-pts[s].z))
        a = i*2.40 + t.rng.uniform(-.14,.14)
        scale = min(1.,(10-z)/3.9)*t.rng.uniform(.87,1.04)
        def pt(ang,d,h): return p+radial(ang,d*scale,h*scale)
        knee, fork, crest = pt(a,.74,.95), pt(a+.21,1.50,1.95), pt(a+.10,2.05,2.6)
        tip = pt(a+.16,2.61,2.91)
        t.stem([p,knee,fork,crest,tip], [v*scale for v in (.103,.075,.056,.033,.009)],
               4,'BirchPaper','BirchPeel')
        # Fine russet terminal sprays fork and then bow under their own weight.
        side = 1 if i%2 else -1
        q = knee + radial(a+side*.82,1.04*scale,.71*scale)
        end = q+radial(a+side*.65,.55*scale,.14*scale)
        t.stem([knee,q,end,end+radial(a+side*.52,.36*scale,-.37*scale)],
               [r*scale for r in (.036,.026,.017,.004)],3,'BirchTwig')
        t.stem([fork,fork+radial(a-side*.92,.75*scale,.82*scale)],
               [.032*scale,.007*scale],3,'BirchTwig')
        if i < 5:
            # Four sloping facets bridge the two rising limbs inside the fork.
            e = (q-knee)*.24
            f = (fork-knee)*.19
            rim = [knee+f*.12-e*.09, knee+f*1.10, knee+(f+e)*.75, knee+e*1.05]
            if (rim[1]-rim[0]).cross(rim[2]-rim[0]).z < 0:
                rim.reverse()
            rim = [t.vertex(p+Vector((0,0,.045*scale))) for p in rim]
            peak = t.vertex(knee+(e+f)*.43+Vector((0,0,.12*scale)))
            for j in range(4):
                t.face((rim[j],rim[(j+1)%4],peak),'Snow')
        if i%2==0:
            t.stem([q,q+radial(a+side*1.48,.43*scale,.52*scale)],
                   [.020*scale,.004*scale],3,'BirchTwig')


def build(name):
    seeds = {'pine_tall':51,'pine_mid':121,'spruce':84,'birch':19}
    t = Tree(seeds[name])
    if name.startswith('pine_'):
        pine(t,name=='pine_tall')
    elif name=='spruce':
        spruce(t)
    else:
        birch(t)
    return t.finish(name)


if __name__ == '__main__':
    from common_nature import run
    run(build, ('pine_tall','pine_mid','spruce','birch'))
