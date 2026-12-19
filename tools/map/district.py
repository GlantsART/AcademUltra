"""Authored block topology. All coordinates are metres in Godot's XZ plane."""
import math

PARK = (282, 14, 348, 64)


def strip(width, points):
    return {'width': width, 'points': [list(p) for p in points]}


def pose(x, z, yaw):
    return {'pos': [x, z], 'yaw_deg': yaw}


def layout(rng):
    # A wide central terrace with a southern tongue and a tapering eastern end.
    town = [(-355,-113),(-314,-179),(-240,-197),(-171,-185),(-92,-216),
            (-12,-226),(75,-199),(138,-199),(211,-216),(286,-182),
            (313,-129),(320,-75),(357,-37),(361,57),(341,109),
            (298,136),(282,183),(205,204),(138,187),(71,192),(24,222),
            (-49,229),(-131,193),(-196,202),(-282,180),(-324,141),
            (-321,74),(-347,42),(-339,-31)]
    # A rounded outline outside the terraces; no extra islands or holes.
    forest = [(-493,-146),(-410,-284),(-245,-339),(-166,-327),(-98,-353),
              (-12,-365),(91,-335),(216,-356),(374,-291),(442,-186),
              (452,-128),(495,-70),(502,81),(449,207),(384,280),
              (227,347),(131,328),(58,351),(-58,367),(-155,334),
              (-218,341),(-355,302),(-460,207),(-470,113),(-490,60)]
    road = [strip(8,[(-340,-4),(-267,-1),(-175,-3),(-109,1),(-14,1),
                      (102,-2),(192,1),(251,-1),(270,4),(284,12)]),
            strip(8,[(-117,-170),(-114,-108),(-111,-51),(-109,1),(-111,62),
                      (-108,109),(-113,170)]),
            strip(8,[(101,-175),(100,-100),(104,-52),(102,-2),(103,61),
                      (109,126),(105,171)]),
            strip(8,[(-279,166),(-205,172),(-113,170),(-43,176),(47,174),
                      (105,171),(179,167),(258,170)]),
            strip(8,[(-280,-169),(-204,-174),(-117,-170),(-49,-178),
                      (32,-176),(101,-175),(184,-171),(258,-173)])]
    buildings, yards, paths = [], [], []
    for i, x in enumerate((-220, 0, 210)):
        for j, z in enumerate((-88, 88)):
            yards.append({'center':[x,z], 'radius':31})
            for k, sign in enumerate((-1, 1)):
                # Stagger the entrance rows, leaving the axial pedestrian passage open.
                flip = 1 if (i+j+k) % 2 else -1
                for typ, dx in [('long',45*flip), ('short',-32*flip)]:
                    model = f'khrushchevka_{typ}_{rng.choice("abc")}'
                    buildings.append(dict(model=model, **pose(x+dx,z+sign*56,
                                                               180 if sign==-1 else 0)))
                paths.append(strip(3,[(x-60,z+sign*44),(x,z+sign*42),
                                      (x+61,z+sign*44)]))
            paths.append(strip(3,[(x,z-65),(x,z-42),(x,z+42),(x,z+65)]))
    for x,z,yaw in [(-305,88,270),(296,-88,90)]:
        buildings.append(dict(model=f'khrushchevka_short_{rng.choice("abc")}',
                              **pose(x,z,yaw)))
    # Links between courts remain pedestrian rather than a second street grid.
    paths.extend([strip(3,[(-337,-88),(-220,-88)]),
                  strip(3,[(-220,88),(-109,88),(0,88)]),
                  strip(3,[(0,-88),(103,-88),(210,-88)]),
                  strip(3,[(210,88),(268,88),(315,82),(315,65)])])
    route = [(-220,-88,12,'Отбейся у горки на Морском'),
             (-220,88,18,'Зачисти двор с бельевыми столбами'),
             (-109,88,0,'Пересеки улицу Ильича'),
             (0,88,25,'Выдержи волну у песочницы'),
             (0,-88,30,'Отбей Цветной двор'),
             (103,-88,0,'Перебеги улицу Пирогова'),
             (210,-88,40,'Удержи двор на Золотодолинской'),
             (210,88,0,'Пройди между пятиэтажками'),
             (315,82,0,'Выходи к парковке магазина'),
             (315,13.6,0,'Войди в «Ярче!» и нажми красную кнопку')]
    wps = [{'pos':[x,z],'radius':(3 if n==len(route)-1 else 12),
            'hint':s,'arena_kills':kills} for n,(x,z,kills,s) in enumerate(route)]
    highway = [(345+20*i,round(38+29*math.sin(i/11)**2 +
                                15*math.sin(i/7)**2,2)) for i in range(77)]
    return dict(town_polygon=list(map(list,town)),forest_polygon=list(map(list,forest)),
                spawn=pose(-337,-88,270),yarche=pose(315,4,180),
                getaway_car=pose(337,38,270),highway=strip(12,highway),roads=road,
                paths=paths,buildings=buildings,yards=yards,waypoints=wps,
                barricades=[pose(x,z,a) for x,z,a in [(-168,-3,85),(-50,1,91),
                            (150,0,87),(-112,-59,4),(105,43,-7)]],
                props=[],cars=[],snowdrifts=[],trees=[],spawn_zones=[])
