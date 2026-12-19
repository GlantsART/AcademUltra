"""Winter courtyard play equipment. All dimensions in metres, Z up."""
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_props import *

RED = '#CE4642'
BLUE = '#327DAB'
YELLOW = '#E9B33B'
GREEN = '#489378'
STEEL = '#96ACB8'
SNOW = 'Snow'


def _dust(name,a,b,r):
    # Three creases form a shallow strip of settled snow along a level rail.
    dx,dy=b[0]-a[0],b[1]-a[1]; length=math.hypot(dx,dy)
    nx,ny=-dy/length,dx/length
    vs=[(x+s*nx*r,y+s*ny*r,z+h*r) for x,y,z in (a,b) for s,h in ((-.6,.80),(0,1.19),(.6,.80))]
    mesh(name,vs,[(0,3,4,1),(1,4,5,2)],SNOW)


def swing():
    for i, x in enumerate((-1.55, 1.55)):
        for j, y in enumerate((-.92, .92)):
            rod(f'Leg{i}{j}', (x, y, .02), (x, 0, 2.52), .065, BLUE)
            rod(f'Foot{i}{j}', (x, y, 0), (x, y, .08), .13, STEEL)
        rod(f'Brace{i}', (x, -.6, .88), (x, .6, .88), .043, RED)
        _dust(f'BraceFrost{i}', (x,-.58,.88),(x,.58,.88),.043)
        collider(f'Frame{i}', (x, 0, 1.25), (.16, 1.5, 2.5))
    rod('Crossbeam', (-1.68, 0, 2.51), (1.68, 0, 2.51), .085, RED)
    box('CrossbeamSnow', (0, 0, 2.59), (3.27, .068, .026), SNOW)
    for i, x in enumerate((-.73, .73)):
        for j, dx in enumerate((-.29, .29)):
            xx = x + dx
            rod(f'Pivot{i}{j}', (xx-.055, 0, 2.51), (xx+.055, 0, 2.51), .106, YELLOW)
            rod(f'Hanger{i}{j}', (xx, 0, 2.46), (xx, 0, .79), .018, STEEL, 6)
            for k, y in enumerate((-.15, .15)):
                rod(f'Bridle{i}{j}{k}', (xx, 0, .8), (xx, y, .53), .015, STEEL, 6)
        box(f'Seat{i}', (x, 0, .5), (.67, .39, .066), YELLOW)
        box(f'SeatSnow{i}', (x-.045, .025, .542), (.55, .30, .022), SNOW)
        collider(f'SeatBody{i}', (x, 0, .5), (.67, .39, .09))


def slide():
    # Open rocket gantry: entry from the ladder at the rear, chute forward.
    for i, x in enumerate((-.51, .51)):
        for j, y in enumerate((-1.28, -.39)):
            rod(f'Stanchion{i}{j}', (x, y, 0), (x, y, 2.65), .055, BLUE)
        box(f'Fuselage{i}', (x, -.835, 1.95), (.09, .96, .79), RED)
        for k, (radius, color, dx) in enumerate(((.235, YELLOW, .057), (.173, '#275371', .074))):
            sign = 1 if x > 0 else -1
            rod(f'Porthole{i}{k}', (x + sign*(dx-.018), -.835, 2.01),
                (x + sign*dx, -.835, 2.01), radius, color, 12)
        rod(f'LadderRail{i}', (x, -2.04, .04), (x, -1.28, 1.65), .043, BLUE)
    for j in range(1, 7):
        t = j / 7
        y, z = -2.04+.76*t, .04+1.61*t
        rod(f'LadderRung{j}', (-.51, y, z), (.51, y, z), .035, YELLOW)
        _dust(f'RungFrost{j}',(-.49,y,z),(.48,y,z),.035)
    box('Deck', (0, -.83, 1.56), (1.11, 1.06, .12), YELLOW)
    box('DeckSnow', (0, -.84, 1.63), (.99, .97, .022), SNOW)
    rod('RocketEaves', (0, -.835, 2.60), (0, -.835, 2.74), .82, YELLOW, 12)
    rod('RocketNose', (0, -.835, 2.74), (0, -.835, 3.61), .82, RED, 12, .045)
    rod('NoseSnow', (0, -.835, 3.31), (0, -.835, 3.66), .322, SNOW, 12, .018)
    profile = [(-.34, 1.63), (.02, 1.60), (.35, 1.44), (1.83, .38), (2.14, .23), (2.48, .22)]
    # Continuous folded sheet, with raised red rolled edges.
    v = [(x, y, z+dz) for y, z in profile for x, dz in
         ((-.46,.105),(-.37,0),(.37,0),(.46,.105),(.46,.068),(.37,-.035),(-.37,-.035),(-.46,.068))]
    faces = [(8*i+j, 8*i+(j+1)%8, 8*i+8+(j+1)%8, 8*i+8+j)
             for i in range(len(profile)-1) for j in range(8)]
    faces.extend([tuple(reversed(range(8))), tuple(range(len(v)-8, len(v)))])
    mesh('Chute', v, faces, STEEL)
    for i, x in enumerate((-.46,.46)):
        for j, ((y,z),(yy,zz)) in enumerate(zip(profile, profile[1:])):
            rod(f'Lip{i}{j}', (x,y,z+.105), (x,yy,zz+.105), .031, RED)
    collider('Tower', (0,-.835,.81), (1.07,1,1.62))
    for j in range(5):
        y = -.3+(j+.5)*.55
        z = next(z0+(y-y0)*(z1-z0)/(y1-y0) for (y0,z0),(y1,z1) in zip(profile,profile[1:]) if y0<=y<=y1)
        collider(f'ChuteStep{j}', (0,y,z/2), (.86,.55,z))


def climber():
    # Staggered rings form welded triangular bays under the crown.
    rings = []
    for j, (radius,z,offset) in enumerate(((1.63,.07,0),(1.46,.74,.5),(.94,1.34,0))):
        ring = [(radius*math.cos((i+offset)*math.tau/8), radius*math.sin((i+offset)*math.tau/8), z) for i in range(8)]
        rings.append(ring)
        for i in range(8):
            rod(f'Hoop{j}_{i}', ring[i], ring[(i+1)%8], .042, (GREEN,BLUE,YELLOW)[j], 6)
            _dust(f'HoopFrost{j}_{i}',ring[i],ring[(i+1)%8],.042)
        if j:
            for i in range(8):
                for k, n in enumerate((i,i+(1 if offset else -1))):
                    rod(f'Diagonal{j}_{i}_{k}', rings[j-1][n%8], ring[i], .036, RED if j==2 else GREEN, 6)
    for i, a in enumerate(rings[-1]):
        rod(f'Crown{i}', a, (0,0,1.65), .039, BLUE, 6)
    ball('CrownSnow', (0,0,1.675), (.14,.14,.047), SNOW)
    collider('Base', (0,0,.35), (2.52,2.52,.7))
    collider('Upper', (0,0,1.04), (1.68,1.68,.68))


def carousel():
    rod('Bearing', (0,0,0), (0,0,.29), .30, BLUE, 12)
    rod('DeckRim', (0,0,.23), (0,0,.32), 1.38, RED, 24)
    for j in range(8):
        arc = [(1.35*math.cos((3*j+i)*math.tau/24),1.35*math.sin((3*j+i)*math.tau/24),.323) for i in range(4)]
        mesh(f'DeckPanel{j}', [(0,0,.323)]+arc, [(0,1,2,3,4)], (YELLOW,BLUE)[j%2])
    rod('Axle', (0,0,.32), (0,0,1.03), .11, RED)
    for i in range(4):
        a = i*math.pi/2
        dx,dy=math.cos(a),math.sin(a)
        for j, side in enumerate((-.25,.25)):
            x,y = dx*1.02-dy*side, dy*1.02+dx*side
            rod(f'RailFoot{i}{j}', (x,y,.32), (x,y,.93), .04, GREEN)
            rod(f'Rail{i}{j}', (x,y,.93), (dx*.15-dy*side*.25,dy*.15+dx*side*.25,1.01), .037, GREEN)
        rod(f'Grip{i}', (dx*1.02+dy*.25,dy*1.02-dx*.25,.93), (dx*1.02-dy*.25,dy*1.02+dx*.25,.93), .043,YELLOW)
        _dust(f'GripFrost{i}',(dx*1.02+dy*.24,dy*1.02-dx*.24,.93),(dx*1.02-dy*.24,dy*1.02+dx*.24,.93),.043)
        ball(f'DeckSnow{i}', (.72*math.cos(a+.41),.72*math.sin(a+.41),.326), (.21,.13,.022), SNOW)
    ball('AxleSnow',(0,0,1.046),(.12,.12,.035),SNOW)
    collider('DeckBody',(0,0,.165),(2.25,2.25,.33))
    collider('CentralPost',(0,0,.68),(.22,.22,.71))


def sandbox():
    box('WinterSand',(0,0,.12),(2.96,2.96,.22),'#D9BE8F')
    for j in range(4):
        horizontal = j%2==0
        s = 1 if j<2 else -1
        x,y = (0,s*1.51) if horizontal else (s*1.51,0)
        box(f'Side{j}',(x,y,.2),(3.12,.12,.4) if horizontal else (.12,2.9,.4),(BLUE,GREEN)[j%2])
        box(f'SeatRim{j}',(x,y,.42),(3.30,.28,.065) if horizontal else (.28,2.74,.065),YELLOW)
        box(f'RimSnow{j}',(x,y,.464),(3.19,.23,.028) if horizontal else (.22,2.65,.028),SNOW)
    for i,(x,y,rx,ry) in enumerate(((-1,.77,.45,.49),(-.64,1.1,.65,.29),(.91,-1.07,.54,.33))):
        ball(f'SnowInSand{i}',(x,y,.23),(rx,ry,.058),SNOW)
    rod('Stalk',(0,0,.21),(0,0,2.04),.105,YELLOW,10)
    rod('CanopyLip',(0,0,1.97),(0,0,2.03),1.1,RED,16)
    rod('MushroomCap',(0,0,2.03),(0,0,2.54),1.1,RED,16,.10)
    rod('CanopySnow',(0,0,2.16),(0,0,2.57),.87,SNOW,16,.095)
    collider('TimberBox',(0,0,.22),(3.2,3.2,.44))
    collider('Stem',(0,0,1.22),(.21,.21,1.58))
    collider('Cap',(0,0,2.10),(1.70,1.70,.24))


if __name__ == '__main__':
    run(dict(swing=swing, slide=slide, climber=climber, carousel=carousel, sandbox=sandbox))
