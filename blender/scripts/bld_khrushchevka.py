"""Five-storey panel housing, in metres. Entrance elevation faces Blender +Y."""
import os
import sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_buildings import Batch, collider, mat


# Wall fields, precast accent, balcony enamel and stairwell mosaic.
SCHEMES = {
    'a': ('#DFCCAE', '#EADBBD', '#A8C4B7', '#698F87'),
    'b': ('#CFDDE0', '#E7EAE5', '#9CBAD1', '#66869A'),
    'c': ('#E5C4B4', '#F0D2BF', '#D5AF97', '#A57564'),
}
DEPTH = 5.48
PITCH = 2.91
BASE = .69


def build(entrances, variant):
    if entrances not in (2, 4) or variant not in SCHEMES:
        raise ValueError('Expected 2/4 entrances and a/b/c colourway')
    wall, pale, enamel, tile = SCHEMES[variant]
    panel = mat('Panel' + variant.upper(), wall)
    accent = mat('PanelAccent' + variant.upper(), pale)
    parapet = mat('BalconyEnamel' + variant.upper(), enamel)
    mosaic = mat('StairTile' + variant.upper(), tile)
    seam = mat('PanelGrout', '#A49E95')
    stone = mat('PlinthStone', '#938E85')
    concrete = mat('CastConcrete', '#BCB9AD')
    snow = mat('Snow', '#F4F8FF')
    trim = mat('WindowIvory', '#F0EADA')
    metal = mat('GalvanizedSteel', '#666E70', metallic=.35)
    dark = mat('DeepReveal', '#46535A')
    glass = [mat('GlassBaltic', '#526D80', roughness=.44),
             mat('GlassSky', '#8195A1', roughness=.44),
             mat('GlassMidnight', '#40586C', roughness=.44),
             mat('WindowLamplight', '#F4CB85')]
    wood = mat('BalconyOldTimber', '#AB8366')
    door = mat('EntranceTeal', '#406B68')
    length = entrances * 16
    h = BASE + PITCH * 5
    b = Batch('PanelHouse')
    b.box((0, 0, h/2), (length, 2*(DEPTH-.21), h), seam)
    b.box((0, 0, BASE/2), (length+.08, 2*DEPTH+.08, BASE), stone)

    # Cheap flush facade quads: glazing, seams and painted fields need no back faces.
    def patch(x, y, z, w, height, material):
        verts = [(x-w/2, y, z), (x+w/2, y, z),
                 (x+w/2, y, z+height), (x-w/2, y, z+height)]
        b.face(verts[::-1] if y > 0 else verts, material)

    def window(x, side, floor, w, wh, key, field, stair=False):
        z = floor + (.12 if stair else .77)
        # Each precast panel has a real hole and four chamfered 18 cm returns.
        # Concentric rings use shared coordinates; no opaque wall behind the glass.
        def ring(y, width, low, high):
            return [(x-width/2,y*side,low),(x+width/2,y*side,low),
                    (x+width/2,y*side,high),(x-width/2,y*side,high)]
        rings = (ring(DEPTH+.018,3.2-.042,floor+.026,floor+PITCH-.026),
                 ring(DEPTH+.018,w+.13,z,z+wh+.12),
                 ring(DEPTH-.16,w,z+.06,z+wh+.06))
        for a, c, finish in ((rings[0],rings[1],field),(rings[1],rings[2],concrete)):
            for i in range(4):
                j = (i+1)%4
                pts = [a[i],a[j],c[j],c[i]]
                b.face(pts[::-1] if side>0 else pts, finish)
        y = side*(DEPTH-.16)
        patch(x, y, z+.06, w, wh, trim)
        # Unequal opening casement and a transom on its narrow side.
        left = x-w/2+.075
        span = w-.15
        major = span*.63
        tone = key % 3 if key % 8 else 3
        if stair:
            major = span*.48
            tone = 1
        py = y + side*.008
        patch(left+major/2, py, z+.13, major-.045, wh-.14, glass[tone])
        sub = span-major
        subx = left+major+sub/2
        patch(subx, py, z+.13, sub-.045, (wh-.14)*.66, glass[tone])
        patch(subx, py, z+.18+(wh-.14)*.66, sub-.045,
              (wh-.14)*.34-.05, glass[1 if tone != 3 else 3])
        if not stair and key % 6 == 1:
            # Tied-back curtain with a flared hem, seen through the left sash.
            cy=py+side*.005
            a=left+.025; low=z+.15; high=z+wh-.045
            pts=[(a,cy,low),(a+.14,cy,low),(a+.10,cy,low+.49),
                 (a+.38,cy,high),(a,cy,high)]
            fabric = (trim, mosaic, accent, parapet)[(key//6) % 4]
            b.face(pts[::-1] if side>0 else pts, fabric)

    def balcony(x, side, z, key):
        w, d = 2.75, .93
        def block(dx, dy, dz, sx, sy, sz, material):
            b.box((x+dx, side*(DEPTH+dy), z+dz), (sx,sy,sz), material)
        block(0, d/2, .065, w+.14, d+.12, .13, concrete)
        patch(x,side*(DEPTH+d+.045),z+.13,w,.98,parapet if key%5 else accent)
        for s in (-1, 1):
            endquad(x+s*w/2, side*(DEPTH+(d+.045)/2), z+.13,d+.045,.98,parapet,s)
        # Up-facing single snow lip, no invisible undersides on thin sheet walls.
        ya=side*(DEPTH+d)-.065; yb=ya+.13; zz=z+1.115
        b.face([(x-w/2,ya,zz),(x+w/2,ya,zz),(x+w/2,yb,zz),(x-w/2,yb,zz)],snow)
        if key % 4 != 0:
            # Some families glazed their balconies with timber, others with white PVC.
            fm = wood if key % 3 == 0 else trim
            patch(x, side*(DEPTH+d+.047), z+1.15, w, 1.34, fm)
            for p in range(4):
                px = x+(p-1.5)*w/4
                patch(px, side*(DEPTH+d+.063), z+1.22, w/4-.075, 1.19,
                      glass[(key+p//3) % 3])
            for s in (-1, 1):
                endquad(x+s*w/2, side*(DEPTH+d/2),z+1.15,d,1.34,fm,s)
                ex = x+s*(w/2+.006)
                endquad(ex, side*(DEPTH+d/2), z+1.22, d-.14, 1.19, glass[1], s)
            block(0, d/2, 2.52, w+.12, d+.11, .095, snow)
        else:
            # Classic painted sheet-steel balustrade with pressed vertical ribs.
            for i in (-1, 0, 1):
                patch(x+i*w/4, side*(DEPTH+d+.06), z+.23, .05, .75, accent)
            if key % 8 == 0:
                # Wooden cross-country skis propped against the inner wall.
                for i in (-.85,-.58):
                    cy=side*(DEPTH+.4); base=x+i
                    pts=[(base,cy,z+.18),(base+.12,cy,z+.18),
                         (base+.47,cy,z+2.10),(base+.41,cy,z+2.22),
                         (base+.33,cy,z+2.11)]
                    b.face(pts[::-1] if side>0 else pts,wood)
            else:
                block(0,.58,2.05,2.7,.035,.035,metal)
                for i, fabric in ((-.62,trim),(.18,mosaic),(.85,accent)):
                    patch(x+i,side*(DEPTH+.58),z+1.48,.47,.57,fabric)

    def endquad(x, yc, z, w, ht, material, normal):
        pts = [(x,yc-w/2,z),(x,yc+w/2,z),(x,yc+w/2,z+ht),(x,yc-w/2,z+ht)]
        b.face(pts if normal > 0 else pts[::-1], material)

    def entrance(x, n):
        def box(dx, out, zz, sx, sy, sz, material):
            b.box((x+dx, DEPTH+out, zz), (sx,sy,sz), material)
        box(0,.12,1.59,2.68,.22,2.45,concrete)
        patch(x, DEPTH+.24,.44,1.65,2.24,dark)
        patch(x-.18,DEPTH+.26,.48,1.14,2.12,door)
        patch(x+.61,DEPTH+.26,.48,.36,2.12,door)
        patch(x-.18,DEPTH+.28,1.73,.69,.52,glass[2])
        box(.23,.32,1.38,.065,.1,.28,trim)
        for step in range(3):
            run = 1.48-step*.30
            box(0,run/2,.075+.15*step,2.8,run,.15,concrete)
        box(0,.75,2.88,3.55,1.55,.19,stone)
        box(0,.77,3.01,3.6,1.61,.08,snow)
        box(-1.12,.25,2.24,.25,.11,.13,glass[3])
        # Cobalt entrance plaque with a geometric numeral, visible even without fonts.
        px=x+1.75
        patch(px,DEPTH+.055,1.96,.53,.52,dark)
        for seg in ('bc', 'abdeg', 'abcdg', 'bcfg')[n]:
            horiz=seg in 'adg'
            dx,zz={'a':(0,.31),'b':(.085,.24),'c':(.085,.095),'d':(0,.025),
                   'e':(-.085,.095),'f':(-.085,.24),'g':(0,.168)}[seg]
            patch(px+dx, DEPTH+.071,2.03+zz,.17 if horiz else .035,
                  .033 if horiz else .135,trim)

    for n in range(entrances):
        cx = -length/2+8+16*n
        entrance(cx, n)
        for side in (1,-1):
            for dx in (-4.9,4.9):
                patch(cx+dx,side*(DEPTH+.052),.17,1.16,.38,concrete)
                patch(cx+dx,side*(DEPTH+.060),.22,.98,.27,dark)
                patch(cx+dx,side*(DEPTH+.068),.22,.045,.27,metal)
        for f in range(5):
            z = BASE+f*PITCH
            for side in (1,-1):
                for k, xo in enumerate((-6.4,-3.2,0,3.2,6.4)):
                    x = cx+xo
                    key = 53*n+19*k+7*f+int(side < 0)*31+ord(variant)
                    stair = side == 1 and k == 2
                    field=mosaic if stair else accent if (k+n+int(side<0))%5==1 else panel
                    if stair and not f:
                        patch(x,side*(DEPTH+.018),z+.026,3.2-.042,PITCH-.052,field)
                        continue
                    window(x,side,z,
                           1.4 if stair else 1.86 if k%2 else 2.15,
                           1.70 if stair else 1.45,key,field,stair)
                    if f and k == ((1 if n%2==0 else 3) if side==1 else (4 if n%2==0 else 0)):
                        balcony(x,side,z+.10,key)
        # Low masonry kitchen exhaust clusters with overhanging concrete hoods.
        vx, vy = cx+3.3, -1.4 if n%2 else 1.6
        b.box((vx,vy,h+.54),(2.1,.9,.93),accent)
        b.box((vx,vy,h+1.04),(1.78,.68,.20),dark)
        b.box((vx,vy,h+1.20),(2.26,1.06,.14),snow)
        if n % 2 == 0:
            ax, ay = cx-4, -2
            b.box((ax,ay,h+.97),(.07,.07,1.65),metal)
            b.box((ax,ay,h+1.71),(1.82,.035,.045),metal)
            for i in range(5):
                b.box((ax+(i-2)*.34,ay,h+1.75),(.035,.75-i*.085,.035),metal)

    for direction in (-1,1):
        x=direction*(length/2+.012)
        for f in range(5):
            z=BASE+f*PITCH
            for k in range(4):
                w=DEPTH/2
                endquad(x,(k-1.5)*w,z+.026,w-.042,PITCH-.052,
                        accent if k in (1,2) else panel, direction)
    b.box((0,0,h+.065),(length+.27,2*DEPTH+.28,.13),concrete)
    b.box((0,0,h+.20),(length+.33,2*DEPTH+.34,.16),snow)
    # Raised parapet surrounding a recessed snowy flat roof, with four coping strips.
    for s in (-1,1):
        for zz,ht,extra,finish in ((.32,.37,0,accent),(.535,.06,.06,snow)):
            b.box((0,s*DEPTH,h+zz),(length+.24+extra,.24+extra,ht),finish)
            b.box((s*length/2,0,h+zz),(.24+extra,2*DEPTH-.24-extra,ht),finish)
    b.finish()
    # The porch projects farther toward +Y than the rear balconies toward -Y.
    # Take the actual envelope rather than centering a nominal 12 m box at Y=0.
    lo = tuple(min(p[i] for p in b.v) for i in range(3))
    hi = tuple(max(p[i] for p in b.v) for i in range(3))
    collider('Body-colonly', tuple((a+c)/2 for a,c in zip(lo,hi)),
             tuple(c-a for a,c in zip(lo,hi)))


if __name__ == '__main__':
    from build_buildings import run
    run('homes')
