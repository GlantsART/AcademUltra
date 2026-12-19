"""Печатная схема района: координаты мира [X, Z], север сверху."""
from functools import lru_cache
from math import cos, sin, radians, dist
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


INK = '#203b4a'
PAGE, PANEL, FIELD = '#f4f4ed', '#fdfcf6', '#e2ece8'
FOREST, TOWN, YARD = '#c6dace', '#eef1e8', '#dbe9d5'
ROAD, HIGHWAY, ROUTE = '#a2afb0', '#db964f', '#ae3651'
HOUSE, SHOP, CAR, HERO, PLAY = '#748ea3', '#dfa432', '#444c60', '#145f78', '#a268aa'
TREE = {'pine_tall': '#669079', 'pine_mid': '#739b7f', 'spruce': '#517c74', 'birch': '#91a58b', 'bush_snow': '#a3b49a'}


@lru_cache(None)
def font(size, bold=False):
    for family in ('DejaVuSans-Bold.ttf' if bold else 'DejaVuSans.ttf',
                   'C:/Windows/Fonts/arialbd.ttf' if bold else 'C:/Windows/Fonts/arial.ttf',
                   'LiberationSans-Bold.ttf' if bold else 'LiberationSans-Regular.ttf'):
        try:
            return ImageFont.truetype(family, size)
        except OSError:
            continue
    raise RuntimeError('Для русских подписей нужен шрифт DejaVu Sans, Arial или Liberation Sans')


def txt(d, xy, s, size, color=INK, bold=False, anchor='la'):
    d.text(xy, s, font=font(size, bold), fill=color, anchor=anchor)


def frame(points, w, h, margin):
    xs, zs = zip(*points)
    cx, cz = (min(xs)+max(xs))/2, (min(zs)+max(zs))/2
    k = min((w-2*margin)/max(1,max(xs)-min(xs)), (h-2*margin)/max(1,max(zs)-min(zs)))
    return lambda p: (round(w/2+(p[0]-cx)*k), round(h/2+(p[1]-cz)*k)), k


def footprint(d, proj, obj, width, depth, fill, outline=None):
    a = radians(obj['yaw_deg'])
    x, z = obj['pos']
    d.polygon([proj((x+i*width*cos(a)/2+j*depth*sin(a)/2,
                     z-i*width*sin(a)/2+j*depth*cos(a)/2))
               for i,j in ((-1,-1),(1,-1),(1,1),(-1,1))], fill=fill, outline=outline)


def dot(d, pt, r, color, outline=None):
    x,y = pt
    d.ellipse((x-r,y-r,x+r,y+r), fill=color, outline=outline)


def draw_corridor(d, proj, k, road, color, casing):
    p = list(map(proj, road['points']))
    w = max(2, round(road['width']*k))
    for c, n in ((casing,w+2),(color,w)):
        d.line(p, fill=c, width=n, joint='curve')


def diamond(d, pos, r, fill):
    x,y = pos
    d.polygon([(x,y-r),(x+r,y),(x,y+r),(x-r,y)], fill=fill, outline=INK)


def district(data, w, h):
    im = Image.new('RGB', (w,h), FIELD)
    d = ImageDraw.Draw(im)
    proj, k = frame(data['town_polygon'],w,h,46)
    for key,col,edge in [('forest_polygon',FOREST,'#a5c3b7'),('town_polygon',TOWN,'#9db4a9')]:
        d.polygon(list(map(proj,data[key])),fill=col,outline=edge)
    for yard in data['yards']:
        dot(d,proj(yard['center']),round(yard['radius']*k),YARD)
    for p in data['paths']:
        d.line(list(map(proj,p['points'])),fill='#c9c8bc',width=max(2,round(p['width']*k)),joint='curve')
    for r in data['roads']:
        draw_corridor(d,proj,k,r,ROAD,'#879b9c')
    draw_corridor(d,proj,k,data['highway'],HIGHWAY,'#ad703f')
    for o in data['snowdrifts']:
        dot(d,proj(o['pos']),max(1,round(k*o.get('scale',1))), '#fafcf7')
    for t in data['trees']:
        dot(d,proj(t['pos']),max(1,min(4,round(k*t.get('scale',1)*1.5))),TREE.get(t['model'],TREE['pine_mid']))
    for b in data['buildings']:
        footprint(d,proj,b,64 if '_long_' in b['model'] else 32,12,HOUSE,INK)
    for p in data['props']:
        if p['model'] in {'slide','swing','climber','carousel','sandbox'}:
            dot(d,proj(p['pos']),3,PLAY,'#784d7d')
        elif p['model']=='garage':
            footprint(d,proj,p,3,5,'#a3a296')
    for c in data['cars']:
        footprint(d,proj,c,2.4 if 'paz' in c['model'] else 1.7,7 if 'paz' in c['model'] else 4.2,CAR)
    for b in data['barricades']:
        footprint(d,proj,b,6,1.5,'#874839')
    wp = data['waypoints']
    route = list(map(proj,[data['spawn']['pos']]+[v['pos'] for v in wp]))
    d.line(route,fill=PANEL,width=6,joint='curve')
    d.line(route,fill=ROUTE,width=3,joint='curve')
    footprint(d,proj,data['yarche'],22,16,SHOP,'#885c22')
    diamond(d,proj(data['getaway_car']['pos']),6,HERO)
    x,y = route[0]
    d.polygon([(x,y-11),(x-9,y+8),(x+10,y+8)], fill='#168878',outline=INK)
    occupied = [route[0],proj(data['yarche']['pos']),proj(data['getaway_car']['pos'])]
    for i,(q,v) in enumerate(zip(route[1:],wp),1):
        x,y=q
        mark = next(((x+dx,y+dy) for dx,dy in [(0,0),(0,-22),(21,0),(-21,0),(0,22),(22,-22),(-22,22)]
                     if all(dist((x+dx,y+dy),s)>18 for s in occupied)),q)
        if mark!=q:
            d.line((q,mark),fill=INK,width=2)
        occupied.append(mark)
        fill = ROUTE if v.get('arena_kills') else PANEL
        dot(d,mark,10,fill,ROUTE)
        txt(d,mark,str(i),12,PANEL if fill==ROUTE else ROUTE,True,'mm')
    d.rounded_rectangle((12,12,166,47),radius=4,fill=PANEL)
    txt(d,(23,30),'01   /   РАЙОН',17,bold=True,anchor='lm')
    d.rounded_rectangle((w-66,12,w-13,73),radius=4,fill=PANEL)
    txt(d,(w-40,24),'С',14,bold=True,anchor='mm')
    d.polygon([(w-40,36),(w-48,61),(w-40,56),(w-32,61)],fill=INK)
    n = round(100*k)
    d.rectangle((12,h-44,36+n,h-10),fill=PANEL)
    d.line([(24,h-22),(24+n,h-22)],fill=INK,width=3)
    txt(d,(24+n/2,h-32),'100 м',12,anchor='mm')
    return im


def render(data, path):
    """Сохранить в path PNG шириной 1600 пикселей без изменения data."""
    im = Image.new('RGB',(1600,1100),PAGE)
    d = ImageDraw.Draw(im)
    d.rectangle((0,0,1600,104),fill=INK)
    txt(d,(33,19),'АКАДЕМ УЛЬТРА     /     АТЛАС УРОВНЯ',15,'#9dd1c3',True)
    txt(d,(31,42),'Академгородок',42,PANEL,True)
    txt(d,(1566,62),f"ЗИМНИЙ РАЙОН     /     СИД {data['seed']}",18,PANEL,True,'rm')
    im.paste(district(data,1196,720),(28,124))
    d.rectangle((1244,124,1572,844),fill=PANEL)
    txt(d,(1268,150),'Условные знаки',26,bold=True)
    entries=[('road','Улица',ROAD),('highway','Выездное шоссе',HIGHWAY),('box','Жилой дом',HOUSE),('box','Магазин «Ярче!»',SHOP),('yard','Двор',YARD),('dot','Детская площадка',PLAY),('dot','Деревья',TREE['pine_tall']),('car','Брошенный транспорт',CAR),('hero','Машина героя',HERO),('start','Точка старта','#168878'),('route','Пеший маршрут',ROUTE),('way','Путевая точка',PANEL),('arena','Двор-арена',ROUTE)]
    for i,(kind,name,col) in enumerate(entries):
        x,y=1290,218+i*35
        if kind in ('road','highway','route'):
            d.line((x-15,y,x+15,y),fill=col,width=4 if kind=='route' else 9)
        elif kind in ('way','arena'):
            dot(d,(x,y),10,col,ROUTE); txt(d,(x,y),'1',13,ROUTE if kind=='way' else PANEL,True,'mm')
        elif kind in ('box','car'):
            a,b=(13,6) if kind=='box' else (8,3)
            d.rectangle((x-a,y-b,x+a,y+b),fill=col,outline=INK)
        elif kind=='hero': diamond(d,(x,y),7,col)
        elif kind=='start': d.polygon([(x,y-9),(x-8,y+6),(x+8,y+6)],fill=col,outline=INK)
        else: dot(d,(x,y),9 if kind=='yard' else 4,col)
        txt(d,(1320,y),name,17,anchor='lm')
    d.line((1268,678,1546,678),fill='#c6d4cf')
    route = [data['spawn']['pos']]+[v['pos'] for v in data['waypoints']]
    length = lambda pts: sum(dist(a,b) for a,b in zip(pts,pts[1:]))
    txt(d,(1268,701),'ПЕШКОМ ДО МАГАЗИНА',14,bold=True)
    txt(d,(1266,729),f'{length(route):,.0f} м'.replace(',',' '),35,ROUTE,True)
    txt(d,(1268,789),f"Домов: {len(data['buildings'])}     Дворов: {len(data['yards'])}",16)
    hi = data['highway']['points']
    txt(d,(29,868),'02   /   Лесное шоссе',24,bold=True)
    txt(d,(1569,882),f"ВЕСЬ ВЫЕЗД     /     {length(hi)/1000:.2f} км".replace('.',','),16,bold=True,anchor='rm')
    strip = Image.new('RGB',(1544,164),FIELD); sd = ImageDraw.Draw(strip)
    # Fit the actual highway in detail, including the district as context.
    proj,k = frame(data['town_polygon']+hi,1544,164,12)
    for key,c in [('forest_polygon',FOREST),('town_polygon',TOWN)]:
        sd.polygon(list(map(proj,data[key])),fill=c)
    for r in data['roads']: sd.line(list(map(proj,r['points'])),fill=ROAD,width=1)
    sd.line(list(map(proj,hi)),fill=HIGHWAY,width=max(3,round(12*k)),joint='curve')
    dot(sd,proj(data['yarche']['pos']),5,SHOP,INK)
    dot(sd,proj(hi[-1]),4,INK)
    im.paste(strip,(28,908))
    Path(path).parent.mkdir(parents=True,exist_ok=True)
    im.save(path,format='PNG',optimize=True)
