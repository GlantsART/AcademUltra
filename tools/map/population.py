"""Seeded dressing pass; the shared world index owns all collision decisions."""
from bisect import bisect_right
from math import atan2, cos, degrees, dist, pi, sin


class Street:
    """A polyline sampled by distance, with a signed lateral offset."""
    def __init__(self, points):
        self.segs = []
        self.ends = []
        self.length = 0.
        for a, b in zip(points, points[1:]):
            d = dist(a, b)
            if d:
                dx, dz = (b[0]-a[0])/d, (b[1]-a[1])/d
                self.segs.append((a, dx, dz, self.length))
                self.length += d
                self.ends.append(self.length)
        assert self.segs, 'Empty street'

    def sample(self, s, side):
        i = min(len(self.segs)-1, bisect_right(self.ends, s))
        a, dx, dz, start = self.segs[i]
        t = max(0., min(s, self.length))-start
        return (a[0]+dx*t-dz*side, a[1]+dz*t+dx*side), degrees(atan2(-dx, -dz)) % 360


def populate(data, rng, world):
    """Mutate the JSON lists in place; random state is local to this seed."""
    put = world.put
    U, choice = rng.uniform, rng.choice
    roads = [Street(r['points']) for r in data['roads']]
    hwy = Street(data['highway']['points'])
    walk = Street([data['spawn']['pos']] + [w['pos'] for w in data['waypoints']])
    yards = [y['center'] for y in data['yards']]
    axes = [r.length for r in roads]

    def ring(c, lo, hi):
        a, r = U(0, 2*pi), U(lo, hi)
        return (c[0]+r*cos(a), c[1]+r*sin(a))

    def street(lo, hi):
        r = rng.choices(roads, axes)[0]
        return r.sample(U(0, r.length), choice((-1, 1))*U(lo, hi))

    def box(poly):
        xs, zs = zip(*poly)
        return min(xs), max(xs), min(zs), max(zs)

    town = box(data['town_polygon'])
    forest = box(data['forest_polygon'])

    def sample(bounds):
        l, r, t, b = bounds
        return U(l, r), U(t, b)

    def require(action, name, attempts=1000):
        for _ in range(attempts):
            if action():
                return
        raise AssertionError(f'No legal site for {name} after {attempts} samples')

    def drift(p):
        return put('snowdrifts', 'snowdrift_'+choice('123'), p, U(0,360), U(.65,1.55))

    def tree(p, woods=False):
        models = ['pine_tall','pine_mid','spruce','birch','bush_snow']
        weights = (49,39,9,3,0) if woods else (12,22,20,32,14)
        return put('trees', rng.choices(models,weights)[0], p, U(0,360), U(.8,1.22))

    for i, c in enumerate(yards):
        playground = rng.sample(['swing','slide','climber','carousel','sandbox'],3)
        # Keep equipment together in a preferred sector; move it elsewhere if occupied.
        sector = U(0,2*pi)
        for m in playground+['bench','bench','trash_container','laundry_pole','laundry_pole']+(['snowman'] if i%2==0 else []):
            def yard_prop():
                a = sector+U(-.48,.48) if m in playground and rng.random()<.9 else U(0,2*pi)
                r = U(31,43)
                p = c[0]+r*cos(a), c[1]+r*sin(a)
                return put('props',m,p,degrees(atan2(p[0]-c[0],p[1]-c[1]))%360)
            require(yard_prop, f'{m} in yard {i}')
        if i%2==0:
            # A short row tangent to the edge of the court, facing its centre.
            for _ in range(70):
                a = U(0,2*pi)
                p = c[0]+40*cos(a), c[1]+40*sin(a)
                yaw = degrees(atan2(cos(a),sin(a)))%360
                if put('props','garage',p,yaw):
                    for t in (-5.2,5.2,10.4):
                        put('props','garage',(p[0]-t*sin(a),p[1]+t*cos(a)),yaw)
                    break

    # Prefer a different section of the route for each encounter's flanks.
    for i in range(19):
        def zone():
            t = (i+U(-1.8, 2.8))/19 if rng.random()<.85 else rng.random()
            pos, _ = walk.sample(max(0, min(1, t))*walk.length, choice((-1,1))*U(36,80))
            return world.zone(pos, U(4,7))
        require(zone, f'spawn zone {i}', 2500)

    for i,c in enumerate(yards):
        for _ in range(4):
            require(lambda: drift(ring(c,32,44)), f'yard drift {i}')
            require(lambda: tree(ring(c,31,44)), f'yard tree {i}')

    for r in roads:
        s, n = 10., 0
        while s < r.length-4:
            for k in range(14):
                side = (1 if (k+n)%2 else -1)*U(6.8,10)
                p, yaw = r.sample(s+U(-3,3), side)
                if put('props','street_lamp',p,yaw):
                    break
            if n%2==0:
                p, yaw = r.sample(s+8,-10.8)
                put('props','power_pole',p,yaw)
            s, n = s+U(28,32), n+1
    for model in ['bus_stop','kiosk']*4:
        def stop():
            p,y = street(8,13)
            return put('props',model,p,y+90)
        require(stop,model)

    wrecks = [True]*23+[False]*34
    rng.shuffle(wrecks)
    for i, wreck in enumerate(wrecks):
        family = rng.choices(['lada','niva','moskvich','paz'],[42,18,34,6])[0]
        variant = 'wreck' if wreck else choice('bc' if family=='niva' else 'abc')
        model = f'car_{family}_{variant}'
        def car():
            if i<3:
                p,y = hwy.sample(hwy.length*U(.30,.97),choice((-1,1))*U(8,10.5))
                return put('cars',model,p,(y+U(-10,10))%360,highway=True)
            if i<12 and data['barricades']:
                p,y = ring(choice(data['barricades'])['pos'],5,13),U(0,360)
            elif i%5==0:
                p,y = ring(choice(yards),33,48),U(0,360)
            else:
                lo,hi = (0.,3.) if i%3==0 else (4.,8.)
                p,y = street(lo,hi)
                y += choice((0,180))+U(-27,27)
            return put('cars',model,p,y%360)
        require(car,model,2000)

    for i in range(len(data['snowdrifts']),215):
        def roadside_drift():
            p = street(7,14)[0] if rng.random()<.69 else sample(town)
            return world.inside_town(p) and drift(p)
        require(roadside_drift,'town snowdrift')
    for i in range(len(data['trees']),345):
        def town_tree():
            p = street(8,17)[0] if rng.random()<.36 else sample(town)
            return world.inside_town(p) and tree(p)
        require(town_tree,'town tree')
    for _ in range(3100):
        def forest_tree():
            p = sample(forest)
            return not world.inside_town(p) and world.inside_forest(p) and tree(p, True)
        require(forest_tree,'forest tree')
