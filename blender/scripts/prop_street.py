from math import cos, sin, pi
import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))

from common_props import *


def _front_tiles(name, tiles, y, material):
    """Flat enamel inlays; coordinates are sign-reader's right and height."""
    vs, fs = [], []
    for left, bottom, right, top in tiles:
        start = len(vs)
        vs.extend([(-left, y, bottom), (-right, y, bottom),
                   (-right, y, top), (-left, y, top)])
        fs.append(tuple(range(start, start + 4)))
    if vs:
        mesh(name, vs, fs, material)


def _taiga_mural():
    # Smalt panorama: low apricot sun, folded blue ridges, pine silhouettes.
    colors = ['#81CBCC', '#B1DED2', '#FFE4A3', '#F9AD63', '#DB7660',
              '#86AEBB', '#576F99', '#498F94', '#326C76', '#245B65', '#CEE5CA']
    groups = [[] for _ in colors]
    nx, nz = 44, 14
    for j in range(nz):
        for i in range(nx):
            x, z = i + .5, j + .5
            c = 0 if j >= 9 else 1
            if (x - 28)**2 + (z - 8.8)**2 < 4.7**2:
                c = 2 if j >= 10 else (3 if j >= 8 else 4)
            ridge = max(7.1 - abs(x-6)*.38, 9.6-abs(x-17)*.58, 7.8-abs(x-40)*.42)
            if z < ridge:
                c = 10 if ridge-z < .85 else 5
            if z < 4.2 + 1.7*cos(x*.21+.3):
                c = 6
            if z < 2.2 + 1.3*sin(x*.19+.2):
                c = 7 if j > 0 else 8
            for trunk, height in [(4.5,9), (8.5,6), (36.5,6), (40.5,10)]:
                drop = height-z
                if 0 < drop < height and abs(x-trunk) < .52 + drop*.23 - .18*(int(drop)%3):
                    c = 9
            left, b = -2.31+i*.105, .78+j*.105
            groups[c].append((left+.002, b+.002, left+.103, b+.103))
    for i, g in enumerate(groups):
        _front_tiles('Smalt_%02d' % i, g, -.727, colors[i])


def bus_stop():
    frame, ochre = '#497A82', '#BC7950'
    box('Platform', (0,0,.07), (5.3,2.12,.14), '#A9B7B9')
    box('MosaicGrout', (0,-.81,1.37), (4.92,.16,2.46), '#A9BAB1')
    _taiga_mural()
    for x in (-2.44,2.44):
        box('EndPier', (x,-.78,1.44), (.15,.24,2.60), frame)
        rod('CanopyPost', (x,.76,.14), (x,.76,2.68), .052, frame)
        rod('SideRail', (x,-.74,.87), (x,.76,.87), .04, frame)
    for x in (-1.6,1.6):
        box('SeatStandard', (x,-.43,.34), (.08,.36,.40), frame)
    for y in (-.60,-.45,-.30):
        box('LarchSeat', (0,y,.55), (3.98,.138,.075), ochre)
    box('SeatFrost', (-1.48,-.57,.593), (.88,.19,.012), 'Snow')
    box('Canopy', (0,0,2.70), (5.34,2.20,.17), frame)
    box('CanopyLip', (0,1.103,2.70), (5.34,.025,.043), '#E9B472')
    box('CanopySnow', (0,0,2.83), (5.37,2.23,.10), 'Snow')
    collider('PavilionBack', (0,-.81,1.37), (4.93,.18,2.46))
    collider('PavilionSeat', (0,-.45,.34), (3.98,.46,.48))
    collider('PavilionRoof', (0,0,2.76), (5.34,2.20,.27))
    for side, x in [('L',-2.44),('R',2.44)]:
        collider('PavilionEnd'+side, (x,0,.49), (.12,1.62,.98))


def _press_letters():
    glyphs = {'С':['0111','1000','1000','1000','0111'],
              'О':['0110','1001','1001','1001','0110'],
              'Ю':['10110','11001','11001','11001','10110'],
              'З':['1110','0001','0110','0001','1110'],
              'П':['1111','1001','1001','1001','1001'],
              'Е':['1111','1000','1110','1000','1111'],
              'Ч':['1001','1001','0111','0001','0001'],
              'А':['0110','1001','1111','1001','1001'],
              'Т':['11111','00100','00100','00100','00100'],
              'Ь':['1000','1000','1110','1001','1110']}
    word = 'СОЮЗПЕЧАТЬ'
    unit = .055
    l = -(sum(len(glyphs[c][0])+1 for c in word)-1)*unit*.5
    tiles = []
    for c in word:
        for j, row in enumerate(glyphs[c]):
            i = 0
            while i < len(row):
                if row[i] == '0':
                    i += 1
                    continue
                end = i+1
                while end < len(row) and row[end]=='1':
                    end += 1
                b = 2.28+(4-j)*unit
                tiles.append((l+i*unit,b,l+end*unit,b+unit))
                i = end
        l += (len(glyphs[c][0])+1)*unit
    _front_tiles('SoyuzpechatEnamel', tiles, 1.099, '#FFECBA')


def kiosk():
    blue, trim, glass = '#72B7CD', '#256282', '#365970'
    box('Plinth', (0,0,.11), (3.35,2.02,.22), '#84969F')
    box('KioskBody', (0,0,1.36), (3.28,1.98,2.34), blue)
    for x in (-1.60,1.60):
        box('CornerTrim', (x,1,1.26), (.09,.055,2.09), trim)
    box('DisplayFrame', (0,1.005,1.55), (3.04,.07,1.16), '#DADEE0')
    box('DisplayGlass', (0,1.047,1.55), (2.91,.025,1.03), glass)
    for x in (-.49,.49):
        box('WindowMullion', (x,1.068,1.55), (.052,.025,1.06), '#D0D9D7')
    # Printed covers in the flanking display cases; contrasting mastheads.
    for sign in (-1,1):
        for j in range(2):
            for i, col in enumerate(('#F3D294','#DE8270','#A8D5CB')):
                x, z = sign*(.68+i*.29),1.27+j*.37
                box('Magazine', (x,1.069,z), (.23,.015,.29), col)
                box('Masthead', (x,1.081,z+.079), (.17,.008,.035), trim)
                box('PrintRule', (x,1.082,z-.081), (.14,.008,.015), glass)
    box('Counter', (0,1.11,1.05), (1.08,.33,.09), '#A77752')
    box('CounterFrost', (.40,1.14,1.10), (.21,.25,.016), 'Snow')
    box('Fascia', (0,1.024,2.42), (3.38,.14,.46), trim)
    _press_letters()
    for x in (-1.65,1.65):
        box('SideDisplayFrame', (x,0,1.55), (.055,1.64,1.12), '#C2D9D9')
        box('SideDisplay', (x*1.018,0,1.55), (.025,1.52,.99), glass)
        box('SideMullion', (x*1.025,0,1.55), (.03,.05,1.01), blue)
    box('Roof', (0,0,2.66), (3.57,2.32,.13), trim)
    box('RoofSnow', (0,0,2.77), (3.59,2.34,.11), 'Snow')
    collider('Newsstand', (0,0,1.34), (3.32,2.04,2.68))


def _vault(name, profile, y0, y1, mat):
    n = len(profile)
    vs = [(x,y,z) for y in (y0,y1) for x,z in profile]
    fs = [tuple(range(n)), tuple(reversed(range(n,2*n)))]
    fs.extend((i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n))
    mesh(name, vs, fs, mat)


def garage():
    zinc, ribs = '#9CAEA9', '#71878A'
    def arch(dx=0, dz=0):
        return [(1.48+dx,.10)]+[((1.48+dx)*cos(pi*i/12),
                                   .88+(1.41+dz)*sin(pi*i/12)) for i in range(13)]+[(-1.48-dx,.10)]
    box('Sill', (0,0,.09), (3.04,5.00,.18), ribs)
    _vault('GalvanizedShell', arch(), -2.48,2.48,zinc)
    for y in (-2.44,-1.62,-.81,0,.81,1.62,2.44):
        _vault('RolledSeam', arch(.027,.036), y-.027,y+.027,ribs)
    for i in range(1,12):
        x = (i-6)*.22
        z = .88+1.36*(1-(x/1.49)**2)**.5
        box('DoorFlute', (x,2.494,(z+.16)/2), (.021,.028,z-.16), ribs)
    box('DoorMeetingRail', (0,2.518,1.16), (.05,.033,2.14), ribs)
    box('Latch', (.13,2.548,.91), (.28,.047,.054), '#616963')
    # Thin cap tracks the curved zinc roof instead of floating above the arch.
    top = [(1.48*cos(pi*i/12), .88+1.41*sin(pi*i/12)+.08) for i in range(2,11)]
    _vault('VaultSnow', top+[(x,z-.065) for x,z in reversed(top)],-2.46,2.46,'Snow')
    collider('ShellLower', (0,0,.64), (2.97,4.99,1.28))
    collider('ShellCrown', (0,0,1.74), (2.25,4.99,.92))


def trash_container():
    green, rim, dark = '#598A69','#356B59','#48575A'
    for x in (-.51,.51):
        for y in (-.32,.32):
            rod('Castor', (x-.053,y,.105), (x+.053,y,.105), .105,dark,10)
            box('CastorFork', (x,y,.208), (.074,.095,.14), rim)
    verts = [(x*w,y*d,z) for w,d,z in ((.515,.345,.25),(.69,.48,1.13))
             for x,y in ((-1,-1),(1,-1),(1,1),(-1,1))]
    mesh('WeldedHopper', verts, [(3,2,1,0),(4,5,6,7)]+
         [(i,(i+1)%4,(i+1)%4+4,i+4) for i in range(4)],green)
    box('AngleIronRim', (0,0,1.13), (1.42,1,.068),rim)
    for x in (-.349,.349):
        box('SplitLid', (x,0,1.182), (.68,.97,.05),green)
        box('LidSnow', (x,-.06,1.223), (.665,.84,.035),'Snow')
        for dx in (-.068,.068):
            rod('PullFoot', (x+dx,.28,1.21), (x+dx,.28,1.29),.017,dark)
        rod('LidPull', (x-.068,.28,1.29), (x+.068,.28,1.29),.018,dark)
    for s in (-1,1):
        rod('LiftTrunnion', (s*.62,0,.91),(s*.77,0,.91),.062,rim)
    collider('Bin', (0,0,.62), (1.36,.96,1.24))


def bench():
    iron=paint('BenchCastIron','#41696C',.50)
    wood=['#C98250','#CC8958','#D49762','#C48252']
    for x in (-.76,.76):
        for s in (-1,1):
            rod('SplayedFoot',(x,s*.29,.023),(x,s*.14,.42),.041,iron)
            box('Shoe',(x,s*.29,.019),(.14,.11,.038),iron)
        rod('SeatSaddle',(x,-.24,.418),(x,.27,.418),.04,iron)
        rod('BackStandard',(x,-.19,.39),(x,-.31,.91),.037,iron)
        for a,b in zip([(-.20,.58),(-.17,.655),(.15,.655)], [(-.17,.655),(.15,.655),(.21,.47)]):
            rod('ArmRest',(x,*a),(x,*b),.024,iron)
    for i in range(4):
        y=-.188+.127*i
        box('LarchSeat',(0,y,.466),(2.03,.112,.057),wood[i]); box('SeatSnow',(-.16+i*.05,y,.502),(1.61,.098,.017),'Snow')
    for i in range(3):
        z=.60+.129*i; y=-.227-i*.031
        box('BackLath',(0,y,z),(2.03,.056,.11),wood[2-i]).rotation_euler.x=.23
        box('BackLathFrost',(0,y-.012,z+.057),(2.01,.045,.012),'Snow')
        for x in (-.76,.76): rod('Bolt',(x,y+.025,z),(x,y+.038,z),.012,iron)


def street_lamp():
    pole=paint('SpunConcrete','#B9B9AE'); steel=paint('GalvanizedBracket','#7F949C',.62)
    rod('LampColumn',(0,-.66,0),(0,-.66,5.43),.144,pole,12,.079)
    rod('WhitewashedBase',(0,-.66,.04),(0,-.66,.95),.147,'#D9D5C6',12,.136)
    for z in (4.95,5.27): rod('Clamp',(0,-.66,z),(0,-.66,z+.065),.096,steel,12)
    pts=[(0,-.66,5.10),(0,-.51,5.47),(0,-.26,5.76),(0,.06,5.94),(0,.41,5.96),(0,.69,5.88)]
    for a,b in zip(pts,pts[1:]): rod('SwanNeck',a,b,.043,steel)
    rod('Brace',(0,-.66,4.98),(0,-.25,5.77),.023,steel)
    ball('Reflector',(0,.74,5.82),(.206,.352,.115),steel,2)
    ball('OpalLens',(0,.74,5.756),(.179,.315,.078),'#FFE8AC',2)
    ball('ShadeSnow',(0,.73,5.90),(.171,.27,.06),'Snow',2)


def fence_section():
    frame=paint('MintFence','#5DA59A',.35); cream=paint('CreamFinials','#F4CA76',.22)
    for x in (-.948,.948):
        rod('EndPost',(x,0,0),(x,0,.78),.05,frame); ball('Acorn',(x,0,.795),(.053,.053,.063),cream)
        ball('AcornFrost',(x,0,.838),(.041,.041,.018),'Snow')
    for z in (.17,.59):
        rod('Rail',(-.95,0,z),(.95,0,z),.029,frame); rod('RailFrost',(-.94,0,z+.023),(.94,0,z+.023),.016,'Snow',6)
    for i in range(7):
        x=-.78+i*.26
        for a,b in [((x-.118,0,.41),(x,0,.19)),((x,0,.19),(x+.118,0,.41)),((x+.118,0,.41),(x,0,.68)),((x,0,.68),(x-.118,0,.41))]: rod('Lozenge',a,b,.014,frame,6)
        ball('Rivet',(x,.012,.68),(.027,.025,.032),cream)


def power_pole():
    wood=paint('CreosotedLarch','#956E52'); steel=paint('CrossarmIron','#627982',.58); ceramic=paint('CeladonPorcelain','#B9DAD2')
    rod('Timber',(0,0,.04),(.025,0,7.86),.164,wood,12,.10)
    rod('ConcreteSpur',(0,-.14,0),(0,-.14,1.69),.136,'#B4B8AE',8)
    for z in (.63,1.44): box('SpurBand',(0,-.057,z),(.31,.425,.061),steel)
    for z,w in [(7.14,1.96),(7.66,1.37)]:
        box('CrossArm',(0,.025,z),(w,.15,.136),wood); box('CrossArmFrost',(0,.025,z+.08),(w,.147,.033),'Snow')
        for side in (-1,1):
            x=side*(w/2-.13); rod('DiagonalStrut',(0,.114,z-.40),(x,.114,z),.022,steel)
            rod('InsulatorPin',(x,0,z+.04),(x,0,z+.30),.027,steel)
            for j in range(3):
                h=z+.101+j*.061; rod('PorcelainSkirt',(x,0,h),(x,0,h+.058),.084-j*.006,ceramic,10,.043)
            rod('InsulatorCrown',(x,0,z+.274),(x,0,z+.318),.056,ceramic,10,.049)
            rod('CrownFrost',(x,0,z+.316),(x,0,z+.333),.049,'Snow',10,.034)
    box('PoleTag',(0,.137,2.06),(.135,.017,.194),'#E3B865')
    rod('PoleSnow',(.025,0,7.855),(.025,0,7.897),.101,'Snow',12,.079)


if __name__=='__main__':
    run({f.__name__:f for f in (bench,street_lamp,trash_container,garage,fence_section,bus_stop,kiosk,power_pole,laundry_pole,snowman,barricade)})
