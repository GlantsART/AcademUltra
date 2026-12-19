"""Winter viburnum and three hand-shaped banks of wind-packed powder (metres)."""

from math import cos, sin, tau
from pathlib import Path
from random import Random
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common_nature import material


PALETTE = {
    'Snow': '#F4F8FF', 'SnowPearl': '#ECF3FB', 'SnowShade': '#DDEAF7',
    'SnowUndercut': '#CDDEEF', 'BarkRusset': '#874D42', 'BarkWine': '#713F42',
    'TwigCopper': '#A36752', 'ViburnumRed': '#BD3D38', 'ViburnumRose': '#D65046',
}


class Sculpture:
    def __init__(self):
        self.v, self.f, self.colors = [], [], []

    def loop(self, points):
        start = len(self.v)
        self.v.extend(points)
        return list(range(start, len(self.v)))

    def face(self, inds, color):
        self.f.append(tuple(inds))
        self.colors.append(color)

    def skin(self, lower, upper, color, triangulate=False):
        for j, a in enumerate(lower):
            k = (j + 1) % len(lower)
            if triangulate:
                self.face((a, lower[k], upper[k]), color)
                self.face((a, upper[k], upper[j]), color)
            else:
                self.face((a, lower[k], upper[k], upper[j]), color)

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.v, [], self.f)
        slots = {}
        for poly, color in zip(mesh.polygons, self.colors):
            if color not in slots:
                slots[color] = len(mesh.materials)
                mesh.materials.append(material(color, PALETTE[color]))
            poly.material_index = slots[color]
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def pillow(s, x, y, z, w, d, h, phase, n=8, berry=None):
    """Sagging rim with a flatter top; occasional warm fruit uses the same shell."""
    last = None
    for r, t, tone in ((.62, 0, 'SnowUndercut'), (1, .30, 'SnowUndercut'),
                       (.86, .72, 'SnowPearl'), (.48, .95, 'Snow')):
        pts = []
        for j in range(n):
            a = tau*j/n + phase
            wav = 1 + .09*cos(3*a+phase) + .05*sin(2*a-phase)
            pts.append((x + w*(r*wav*cos(a)+.10*t), y + d*r*wav*sin(a),
                        z+h*(t + .07*sin(2*a+.3)*r)))
        cur = s.loop(pts)
        if last is None:
            s.face(reversed(cur), berry or tone)
        else:
            s.skin(last, cur, berry or tone)
        last = cur
    peak, = s.loop([(x+.12*w, y, z+h)])
    for j, v in enumerate(last):
        s.face((v, last[(j+1)%n], peak), berry or 'Snow')


def cane(s, nodes, tone, phase):
    """Continuous tapered polyline with bark planes aligned at each bend."""
    last = None
    for x, y, z, r in nodes:
        cur = s.loop((x+r*cos(phase+tau*j/4), y+r*sin(phase+tau*j/4), z)
                     for j in range(4))
        if last is None:
            s.face(reversed(cur), tone)
        else:
            s.skin(last, cur, tone)
        last = cur
    s.face(last, tone)


def bush(s):
    rng = Random(1981)
    # Several canes spring from the same stool, then bow under snow.
    for i in range(8):
        a = tau*i/8 + rng.uniform(-.18, .18)
        reach = rng.uniform(.55, .98)
        h = rng.uniform(.88, 1.12) if i else 1.20

        def p(distance, side, height, radius):
            return (distance*cos(a)-side*sin(a), distance*sin(a)+side*cos(a), height, radius)

        main = [p(.07, 0, 0, .052), p(.17, -.025, .29, .049),
                p(.55*reach, .04, .72*h, .034), p(reach, 0, h, .018),
                p(reach+.13, .06, h+.18, .004)]
        cane(s, main, ('BarkRusset', 'BarkWine')[i%2], a)
        fork = p(.67*reach, -.17, h+.055, .018)
        tip = p(.73*reach, -.25, h+.26, .005)
        cane(s, [(*main[2][:3], .028), fork, tip], 'TwigCopper', a)
        cane(s, [fork, p(.81*reach, -.33, h+.18, .005)], 'BarkRusset', a+.3)
        if i%3 != 1:
            pillow(s, main[3][0]-.06*cos(a), main[3][1]-.06*sin(a), h-.09,
                   .31, .25, .21, a)
        if i%2 == 0:
            # An umbel of red fruit retained beneath the snow shelf.
            for j in range(3):
                b = a+tau*j/3
                x, y = main[3][0]+.105*cos(b), main[3][1]+.105*sin(b)
                z = h-.14-.024*(j%2)
                cane(s, [(x,y,z,.006), (*main[3][:3],.010)], 'BarkWine', b)
                pillow(s, x, y, z-.055, .041, .041, .081, b, 4,
                       ('ViburnumRed','ViburnumRose')[j%2])
    # Raised inner saddle links the pillows without concealing the forked silhouette.
    pillow(s, -.05, .03, 1.015, .45, .38, .26, .5)


def drift(s, index):
    # Sections run along the wind. (x, bend, half-width, crest height, crest offset).
    profiles = (
        [(-2.2,.48,.10,.045,.23), (-1.85,.19,.40,.32,.29), (-1.32,-.04,.64,.72,.30),
         (-.65,-.09,.68,.94,.31), (.05,-.07,.65,.80,.33), (.77,.01,.57,.56,.29),
         (1.5,.18,.40,.29,.21), (2.16,.49,.08,.036,.14)],
        [(-1.32,0,.09,.035,0), (-1.08,-.04,.57,.22,-.08), (-.62,-.05,.85,.49,-.18),
         (-.04,0,1.0,.62,-.21), (.52,.09,.85,.52,-.20), (1.0,.15,.54,.26,-.13), (1.36,.19,.09,.034,0)],
        [(-2.94,-.08,.10,.045,0), (-2.53,-.12,.65,.36,.10), (-2.05,-.2,.92,.73,.22),
         (-1.45,-.13,.98,.82,.26), (-.81,.03,.87,.66,.26), (-.25,.16,1.04,.78,.20),
         (.42,.25,1.20,1.12,.27), (1.04,.22,1.12,1.25,.31), (1.65,.09,.99,.93,.30),
         (2.25,-.13,.70,.46,.18), (2.90,-.36,.10,.04,0)],
    )
    last = None
    rng = Random(901 + index)
    # From +Y foot, over the lip toward -Y, down the lee face then across base.
    for i, (x, y, w, h, offset) in enumerate(profiles[index]):
        section = [(1,0), (.81,.24), (.46,.74), (offset,1),
                   (offset-.27,.94), (-.76,.52), (-.93,.17), (-1,0)]
        # Warp the subdivided surface grid, leaving a single plane at each end
        # and a flat sole. Jitter is smaller than the minimum column spacing.
        end = i in (0, len(profiles[index])-1)
        cur = s.loop((x if end else x + w*rng.uniform(-.07,.07),
                      y + w*(k + rng.uniform(-.024,.024)),
                      h*v*(1+rng.uniform(-.044,.044))) for k,v in section)
        if last is None:
            s.face(reversed(cur), 'SnowShade')
        else:
            for j, tone in enumerate(('SnowShade','Snow','Snow','Snow',
                                      'Snow','SnowShade','SnowShade','SnowShade')):
                k = (j+1)%len(cur)
                s.face((last[j],last[k],cur[k]),tone)
                s.face((last[j],cur[k],cur[j]),tone)
        last = cur
    s.face(last, 'SnowShade')


def build(name):
    sculpture = Sculpture()
    if name == 'bush_snow':
        bush(sculpture)
    elif name in ('snowdrift_1','snowdrift_2','snowdrift_3'):
        drift(sculpture, int(name[-1])-1)
    else:
        raise ValueError(name)
    return sculpture.finish(name)


if __name__ == '__main__':
    from common_nature import run
    run(build, ('bush_snow','snowdrift_1','snowdrift_2','snowdrift_3'))
