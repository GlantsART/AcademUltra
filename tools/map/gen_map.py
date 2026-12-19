"""Generate the winter district. Usage: python tools/map/gen_map.py [--seed 1337]."""
import argparse
import json
import math
import random
import sys
from collections import defaultdict
from itertools import pairwise
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(HERE))
from district import PARK, layout
from population import populate
from render_map import render


def qr(p):
    return [round(float(v), 3) for v in p]


def inside(p, poly):
    x, z = p
    hit = False
    for (a, b), (c, d) in zip(poly, poly[1:] + poly[:1]):
        if (b > z) != (d > z) and x < a + (c-a)*(z-b)/(d-b):
            hit = not hit
    return hit


def segment_dist(p, a, b):
    dx, dz = b[0]-a[0], b[1]-a[1]
    length2 = dx*dx + dz*dz
    t = min(1., max(0., ((p[0]-a[0])*dx + (p[1]-a[1])*dz)/length2)) if length2 else 0.
    return math.hypot(p[0]-a[0]-t*dx, p[1]-a[1]-t*dz)


def boxdist(p, box):
    x,z = p
    a,b,c,d = box
    return math.hypot(max(a-x,0,x-c), max(b-z,0,z-d))


def crossbox(a, b, box, pad):
    """Clip a finite segment against an expanded axis-aligned footprint."""
    lo, hi = 0., 1.
    for i in (0, 1):
        mn, mx = box[i]-pad, box[i+2]+pad
        delta = b[i]-a[i]
        if abs(delta) < 1e-9:
            if not mn <= a[i] <= mx:
                return False
        else:
            s, t = (mn-a[i])/delta, (mx-a[i])/delta
            lo, hi = max(lo,min(s,t)), min(hi,max(s,t))
            if lo > hi:
                return False
    return True


def footprint(o, w, h):
    x,z = o['pos']
    assert o['yaw_deg'] % 90 == 0, 'Expected orthogonal house'
    if o['yaw_deg'] % 180:
        w,h = h,w
    return x-w/2,z-h/2,x+w/2,z+h/2


class Lines:
    """Fixed-size bins on buffered line segments; only local segments need testing."""
    def __init__(self, lines):
        self.bins = defaultdict(list)
        for line in lines:
            for a,b in pairwise(line['points']):
                for i in range(math.floor((min(a[0],b[0])-32)/32), math.floor((max(a[0],b[0])+32)/32)+1):
                    for j in range(math.floor((min(a[1],b[1])-32)/32), math.floor((max(a[1],b[1])+32)/32)+1):
                        self.bins[i,j].append((a,b,line['width']/2))

    def gap(self, p):
        return min((segment_dist(p,a,b)-half for a,b,half in self.bins.get((math.floor(p[0]/32), math.floor(p[1]/32)), ())), default=math.inf)


# Conservative collision circles around props, cars and scaled snow meshes.
RADII = {'swing':3.55,'slide':3.55,'climber':3.55,'carousel':2.5,'sandbox':3.55,
         'bench':1.05,'street_lamp':.6,'trash_container':1.25,'garage':2.92,
         'fence_section':1.01,'bus_stop':2.24,'kiosk':1.77,'power_pole':.7,
         'laundry_pole':2.01,'snowman':1.2}


def radius(key,model,scale):
    if key=='trees': return scale
    if key=='snowdrifts': return 3*scale
    if key=='cars': return 3.71 if '_paz_' in model else 2.27
    return RADII[model]*scale


class World:
    def __init__(self,data):
        self.data = data
        self.houses = [footprint(o,64 if '_long_' in o['model'] else 32,12) for o in data['buildings']]
        self.shop = footprint(data['yarche'],22,16)
        self.roads = Lines(data['roads'])
        self.paths = Lines(data['paths'])
        self.highway = Lines([data['highway']])
        self.walk = [data['spawn']['pos']] + [w['pos'] for w in data['waypoints']]
        self.route = Lines([{'width':0,'points':self.walk}])
        self.arenas = [q['pos'] for q in data['waypoints'] if q['arena_kills']]
        self.taken = defaultdict(list)
        for obj in data['barricades']:
            self.reserve(obj['pos'],3.1)
        self.reserve(data['spawn']['pos'],2.)
        self.reserve(data['getaway_car']['pos'],2.27)

    def inside_town(self,p): return inside(p,self.data['town_polygon'])
    def inside_forest(self,p): return inside(p,self.data['forest_polygon'])

    def cells(self,p,r):
        for i in range(math.floor((p[0]-r)/12), math.floor((p[0]+r)/12)+1):
            for j in range(math.floor((p[1]-r)/12), math.floor((p[1]+r)/12)+1):
                yield i,j

    def reserve(self,p,r):
        for cell in self.cells(p,r):
            self.taken[cell].append((p,r))

    def allows(self,key,p,r,shoulder=False,small=False):
        if shoulder:
            if key!='cars' or not 0 <= self.highway.gap(p) <= 6: return False
        else:
            if not self.inside_town(p) and (key!='trees' or not self.inside_forest(p)): return False
            if self.highway.gap(p) < r+(8 if key=='trees' else 1): return False
        if boxdist(p,PARK) <= r or boxdist(p,self.shop) < r+2: return False
        if any(boxdist(p,b) < r+(6 if key=='trees' else 2) for b in self.houses): return False
        if key!='cars' and not small and self.roads.gap(p) < r+0.25: return False
        if self.paths.gap(p) < r or self.route.gap(p) < r+(25 if key=='zones' else 1.6): return False
        if any(math.dist(p,c)<25+r for c in self.arenas): return False
        return all(math.dist(p,q) >= r+s for cell in self.cells(p,r) for q,s in self.taken.get(cell,()))

    def put(self,key,model,pos,yaw=0,scale=1,highway=False):
        p,scale = qr(pos),round(scale,3)
        r = radius(key,model,scale)
        if not self.allows(key,p,r,highway,key=='snowdrifts' and scale<=.8): return False
        obj = {'model':model,'pos':p,'yaw_deg':round(yaw%360,2)}
        if key!='cars': obj['scale']=scale
        self.data[key].append(obj)
        self.reserve(p,r)
        return True

    def zone(self,pos,radius):
        p = qr(pos)
        if not self.allows('zones',p,radius): return False
        self.data['spawn_zones'].append({'center':p,'radius':radius})
        self.reserve(p,radius)
        return True


def static_checks(d,w):
    length = lambda pts: sum(math.dist(a,b) for a,b in pairwise(pts))
    walk = w.walk
    assert 900 <= length(walk) <= 1300, ('route length',length(walk))
    assert 9 <= len(d['waypoints']) <= 11 and all(w.inside_town(p) for p in walk)
    waves = [wp['arena_kills'] for wp in d['waypoints'] if wp['arena_kills']]
    assert len(waves) in (4,5) and waves==sorted(set(waves))
    assert all(any(math.dist(p,y['center'])+25 <= y['radius'] for y in d['yards']) for p in w.arenas)
    assert math.dist(walk[0],d['yarche']['pos']) >= 550
    assert length(d['highway']['points']) >= 1400
    assert PARK[2]-PARK[0]>=50 and PARK[3]-PARK[1]>=40
    assert boxdist(d['getaway_car']['pos'],PARK)==0 and boxdist(d['highway']['points'][0],PARK)<=2
    assert 20 <= len(w.houses) <= 30
    solids = w.houses+[w.shop]
    for i,box in enumerate(solids):
        a,b,c,e=box
        assert all(w.inside_town(p) for p in ((a,b),(a,e),(c,b),(c,e)))
        for j,other in enumerate(solids[:i]):
            gap = math.hypot(max(a-other[2],other[0]-c,0),max(b-other[3],other[1]-e,0))
            assert gap >= (10 if i<len(w.houses) else 2), ('buildings',i,j,gap)
        for line in [*d['roads'],*d['paths'],d['highway']]:
            assert not any(crossbox(s,t,box,2+line['width']/2) for s,t in pairwise(line['points'])), ('street footprint',box,line)
        assert not any(crossbox(s,t,box,1.5) for s,t in pairwise(walk)), ('route footprint',box)
        assert all(boxdist(p,box)>=25 for p in w.arenas)
        for o in d['barricades']:
            assert boxdist(o['pos'],box)>=5.1
    for o in d['barricades']:
        p=o['pos']
        assert w.route.gap(p)>=4.6 and w.highway.gap(p)>=3.1 and boxdist(p,PARK)>=3.1
        assert all(math.dist(p,q)>=28.1 for q in w.arenas)
    return length(walk)


def audit(d):
    # Replay every serialized footprint against an initially empty occupancy index.
    w=World(d)
    route_len=static_checks(d,w)
    shoulder_count=0
    for key in ('props','cars','trees','snowdrifts'):
        for o in d[key]:
            model,p,scale=o['model'],o['pos'],o.get('scale',1.)
            r=radius(key,model,scale)
            shoulder = key=='cars' and not w.inside_town(p)
            assert w.allows(key,p,r,shoulder,key=='snowdrifts' and scale<=.8), (key,model,p)
            assert model!='car_niva_a'
            shoulder_count+=shoulder
            w.reserve(p,r)
    for z in d['spawn_zones']:
        p,r=z['center'],z['radius']
        assert w.allows('zones',p,r), ('spawn zone',p)
        w.reserve(p,r)
    nt=sum(w.inside_town(t['pos']) for t in d['trees'])
    nf=len(d['trees'])-nt
    assert 250<=nt<=450 and 2500<=nf<=4000, ('trees',nt,nf)
    assert 40<=len(d['cars'])<=70 and 2<=shoulder_count<=4
    assert 15<=len(d['spawn_zones'])<=25 and 150<=len(d['snowdrifts'])<=300
    return nt,nf,route_len


def generate(seed):
    seeds=random.Random(seed)
    for attempt in range(8):
        rng=random.Random(seeds.getrandbits(128))
        try:
            d=layout(rng)
            d={'version':1,'seed':seed,**d}
            world=World(d)
            static_checks(d,world)
            populate(d,rng,world)
            return d,audit(d)
        except AssertionError as exc:
            print(f'Attempt {attempt+1}/8: {exc!r}',file=sys.stderr)
            if attempt==7: raise


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--seed',type=int,default=1337)
    d,(nt,nf,length)=generate(parser.parse_args().seed)
    dest=ROOT/'game/data/map_layout.json'
    dest.parent.mkdir(parents=True,exist_ok=True)
    render(d,HERE/'preview.png')
    dest.write_text(json.dumps(d,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(f"MAP_OK buildings={len(d['buildings'])} trees_town={nt} trees_forest={nf} cars={len(d['cars'])} props={len(d['props'])} route_len={length:.1f}")


if __name__=='__main__':
    main()
