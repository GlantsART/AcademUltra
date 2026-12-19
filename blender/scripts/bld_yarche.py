"""Neighbourhood grocery. The short route down the centre is always clear."""
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
from common_buildings import Batch, collider, mat


def _letter_mesh(char, font=None):
    curve = bpy.data.curves.new('SignType', 'FONT')
    if font is not None:
        curve.font = font
    curve.body = char
    curve.resolution_u = 4
    curve.extrude = .014
    obj = bpy.data.objects.new('TypeProof', curve)
    bpy.context.collection.objects.link(obj)
    graph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(graph))
    verts = [tuple(v.co) for v in mesh.vertices]
    faces = [tuple(p.vertices) for p in mesh.polygons]
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.curves.remove(curve)
    bpy.data.meshes.remove(mesh)
    return verts, faces


def _masthead(batch, ink):
    # Sign faces +Y, so typographic right points toward world -X.
    missing, _ = _letter_mesh('\u0378')
    proofs = [_letter_mesh(c) for c in 'ЯРЧЕ!']
    if any(not faces or pts == missing for pts,faces in proofs):
        # Bfont coverage varies by Blender version. Keep typeface consistent
        # across the entire word when the Windows bold face is available.
        path = os.path.join(os.environ.get('WINDIR', r'C:\Windows'),'Fonts','arialbd.ttf')
        if os.path.isfile(path):
            font = bpy.data.fonts.load(path, check_existing=True)
            missing, _ = _letter_mesh('\u0378', font)
            proofs = [_letter_mesh(c, font) for c in 'ЯРЧЕ!']
    glyphs = []
    for char, (pts, faces) in zip('ЯРЧЕ!', proofs):
        if not faces or pts == missing:
            if char == 'Ч':
                # Polygonal Ч, split at its junction so all caps are convex.
                p = [(0,.70),(.14,.70),(.14,.48),(.20,.42),(.42,.42),
                     (.42,.70),(.56,.70),(.56,0),(.42,0),(.42,.28),
                     (.18,.28),(0,.40)]
                pts = [(x,y,z) for z in (-.014,.014) for x,y in p]
                caps = [(0,1,2,11),(2,3,10,11),(3,4,9,10),
                        (5,6,7,8,9,4)]
                n = len(p)
                faces = caps + [tuple(n+i for i in reversed(f)) for f in caps]
                faces += [(i,n+i,n+(i+1)%n,(i+1)%n) for i in range(n)]
            else:
                pts, faces = _letter_mesh({'Я':'R','Р':'P','Е':'E','!':'!'}[char])
                if char == 'Я':
                    pts = [(-x,y,z) for x,y,z in pts]
                    faces = [tuple(reversed(f)) for f in faces]
        assert pts and faces, 'Missing shop sign glyph: ' + char
        lo = min(v[0] for v in pts)
        w = max(v[0] for v in pts) - lo
        glyphs.append(([(x-lo,y,z) for x,y,z in pts], faces, w))
    advance = (sum(g[2] for g in glyphs) + .11*(len(glyphs)-1))/2
    for pts, faces, width in glyphs:
        world = [(3.1*(advance-x), 8.385+z*1.6, 2.99+1.90*y) for x,y,z in pts]
        for f in faces:
            batch.face([world[i] for i in f], ink)
        advance -= width+.11


def build():
    plaster = mat('Yarche_IvoryEnamel', '#E9E1CE')
    cream = mat('Yarche_CeramicCream', '#EEE9DC')
    tile = mat('Yarche_CeramicSage', '#C6D9CE')
    grout = mat('Yarche_Grout', '#9FAEA8')
    metal = mat('Yarche_AnodisedAluminium', '#ABBBC0', metallic=.38)
    trim = mat('Yarche_PetrolFrame', '#315052', metallic=.17)
    green = mat('Yarche_GroceryGreen', '#398449')
    lime = mat('Yarche_AppleGreen', '#A7CA44')
    yellow = mat('Yarche_Sunflower', '#FFD53B')
    ink = mat('Yarche_CherryType', '#911D32')
    roofmat = mat('Yarche_RoofFlashing', '#687C81', metallic=.25)
    snow = mat('Snow', '#F4F8FF')
    pane = mat('Yarche_AquaDisplayGlass', '#91CECD', roughness=.27)
    rgba = (*pane.diffuse_color[:3], .38)
    pane.diffuse_color = rgba
    pane.node_tree.nodes.get('Principled BSDF').inputs['Alpha'].default_value = .38
    button = mat('Yarche_SignalRed', '#FF292A', roughness=.32)
    goods = [mat('Yarche_'+n,c) for n,c in (
        ('Mandarin','#F48B36'),('Tomato','#C9483D'),('Milk','#F8EFE0'),
        ('Tea','#80AB5E'),('Blueberry','#576FBA'),('Honey','#F9CA54'))]

    shell = Batch('ShopShell')
    def solid(batch,name,center,size,material):
        batch.box(center,size,material)
        collider(name+'-colonly',center,size)

    solid(shell,'Floor',(0,0,.06),(22,16,.12),grout)
    solid(shell,'Wall_W',(-10.86,0,2.39),(.28,16,4.54),plaster)
    solid(shell,'Wall_E',(10.86,0,2.39),(.28,16,4.54),plaster)
    solid(shell,'Wall_Rear',(0,-7.86,2.39),(21.44,.28,4.54),plaster)
    solid(shell,'Lintel',(0,7.86,3.64),(21.44,.28,2.04),plaster)
    # Display windows are single sheets with two-sided material, not solid walls.
    for sign,side in ((-1,'W'),(1,'E')):
        x = 6.11*sign
        collider('Window_'+side+'-colonly',(x,7.86,1.37),(9.22,.28,2.50))
        shell.box((x,7.86,.36),(9.22,.28,.48),green)
        shell.box((x,7.86,.62),(9.22,.33,.07),metal)
        for i in range(5):
            shell.box((sign*(1.55+2.276*i),7.86,1.61),(.10,.23,2.02),trim)
        for i in range(4):
            a,b = sorted((sign*(1.55+2.276*i),sign*(1.55+2.276*(i+1))))
            shell.face([(a,7.87,.65),(a,7.87,2.62),(b,7.87,2.62),(b,7.87,.65)],pane)
        shell.box((x,7.90,2.14),(9.18,.11,.045),metal)
        # Open automatic sliding leaves parked just behind the nearest displays.
        dx = sign*2.26
        shell.box((dx,7.60,.16),(1.52,.10,.08),trim)
        shell.box((dx,7.60,2.55),(1.52,.10,.14),trim)
        for sx in (-.72,.72):
            shell.box((dx+sx,7.60,1.35),(.08,.10,2.40),metal)
        shell.face([(dx-.72,7.60,.20),(dx-.72,7.60,2.49),
                    (dx+.72,7.60,2.49),(dx+.72,7.60,.20)],pane)
        shell.box((dx,7.65,1.2),(1.44,.02,.055),yellow)
    solid(shell,'Porch',(0,8.76,.05),(5.2,1.52,.10),roofmat)
    shell.box((0,8.62,.108),(3.3,.85,.016),trim)
    for i in range(9):
        shell.box(((i-4)*.34,8.62,.12),(.035,.72,.009),metal)
    shell.finish()

    facade = Batch('GroceryFascia')
    facade.box((0,8.035,3.61),(22,.17,1.9),green)
    facade.box((0,8.13,2.76),(22,.18,.15),lime)
    facade.box((0,8.20,3.64),(22.04,.29,1.78),ink)
    facade.box((0,8.32,3.67),(22,.10,1.68),yellow)
    _masthead(facade,ink)
    for s in (-1,1):
        for k in range(3):
            x = s*(8.2+k*.65)
            facade.face([(x-.23,8.375,3.09),(x+.13,8.375,4.18),
                         (x+.39,8.375,4.18),(x+.03,8.375,3.09)],lime)
        facade.box((s*10.99,0,.42),(.10,16,.58),green)
        facade.box((s*11.025,0,4.26),(.14,16,.57),green)
        facade.box((s*11.095,0,3.99),(.04,16,.09),lime)
        for y in (-6,-3,0,3,6):
            facade.box((s*11.015,y,2.33),(.05,.05,3.24),metal)
    facade.finish()

    roof = Batch('SnowRoof')
    solid(roof,'Roof',(0,0,4.74),(22.28,16.22,.25),roofmat)
    roof.box((0,0,4.92),(22.36,16.30,.13),snow)
    # Compact refrigeration plant with a snow lip and louvred front.
    for x in (-5.25,-2.95):
        roof.box((x,-3.9,5.17),(2.04,1.26,.45),metal)
        roof.box((x,-3.9,5.41),(2.17,1.40,.09),snow)
        for k in range(3):
            roof.box((x,-3.256,5.03+.102*k),(1.71,.035,.048),trim)
    roof.finish()

    floor = Batch('CeramicTiles')
    for ix in range(16):
        for iy in range(12):
            x = -10.72 + ix*1.34
            y = -7.72 + iy*1.30
            floor.face([(x+.01,y+.01,.122),(x+1.33,y+.01,.122),
                        (x+1.33,y+1.29,.122),(x+.01,y+1.29,.122)],
                       tile if (ix+iy)%2 else cream)
    floor.finish()

    lights = Batch('CeilingStripLights')
    lamp = mat('Yarche_Fluorescent', '#FFF8D8')
    shader = lamp.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Emission Color'].default_value = (1,.91,.68,1)
    shader.inputs['Emission Strength'].default_value = 1.4
    for x in (-5.6,0,5.6):
        for y in (-4.8,0,4.8):
            lights.box((x,y,4.54),(.43,2.36,.16),metal)
            lights.box((x,y,4.45),(.35,2.22,.06),lamp)
    lights.finish()

    for index,x in enumerate((-7.55,-3.7,3.7,7.55)):
        shelf = Batch('Gondola_%02d'%index)
        cy = -.65
        collider('Shelving_%02d-colonly'%index,(x,cy,.99),(1.15,5.4,1.74))
        shelf.box((x,cy,.98),(.13,5.35,1.70),metal)
        for j in range(3):
            z = .35+j*.55
            shelf.box((x,cy,z),(1.15,5.4,.10),cream)
            for s in (-1,1):
                shelf.box((x+s*.57,cy,z+.016),(.04,5.41,.075),green)
                for k in range(5):
                    h = (.31,.38,.42)[(index+j+k)%3]
                    sy = cy+(k-2)*1.03
                    mx = x+s*.32
                    shelf.box((mx,sy,z+.05+h/2),(.38,.80,h),
                              goods[(index*2+j+k//2+(s>0))%len(goods)])
                    lx,lz = mx+s*.195,z+.06+h*.52
                    label = [(lx,sy-.275,lz-.037),(lx,sy+.275,lz-.037),
                             (lx,sy+.275,lz+.037),(lx,sy-.275,lz+.037)]
                    shelf.face(label if s>0 else label[::-1],cream)
        shelf.finish()

    for i,x in enumerate((-4.8,4.8)):
        till = Batch('Checkout_%02d'%i)
        solid(till,'Till_%02d'%i,(x,4.51,.60),(2.90,1.04,.96),green)
        till.box((x,4.51,1.10),(2.99,1.13,.12),metal)
        till.box((x-.49,4.51,1.17),(1.6,.84,.04),trim)
        till.box((x+.78,4.55,1.24),(.58,.47,.19),cream)
        till.box((x+.78,4.55,1.40),(.15,.16,.30),trim)
        till.box((x+.78,4.55,1.64),(.68,.13,.43),trim)
        till.box((x+.78,4.623,1.64),(.55,.02,.30),lime)
        till.finish()

    cold = Batch('Refrigerator')
    solid(cold,'Fridge',(-7.75,-6.96,1.28),(4.7,1.27,2.32),cream)
    cold.box((-7.75,-6.30,2.27),(4.73,.14,.32),green)
    for j in range(3):
        x = -9.29+j*1.54
        cold.box((x,-6.30,1.23),(1.48,.10,1.75),trim)
        cold.box((x,-6.234,1.23),(1.36,.05,1.62),tile)
        for k in range(3):
            z=.59+.50*k
            cold.box((x,-6.19,z),(1.32,.07,.045),metal)
            for col in (-1,0,1):
                bx = x+col*.36
                silhouette = [(-.112,0),(-.112,.215),(-.055,.264),(-.055,.323),
                              (.055,.323),(.055,.264),(.112,.215),(.112,0)]
                cold.face([(bx+a,-6.135,z+.026+b) for a,b in silhouette],goods[(j+k)%6])
                cold.box((bx,-6.155,z+.359),(.132,.06,.033),cream)
        cold.box((x+.60,-6.13,1.22),(.045,.12,.43),trim)
    cold.finish()

    # Concentric octagonal signal cap. Origin of the interactable is its centre.
    ped = Batch('ButtonPedestal')
    ped.box((0,-6.21,.23),(1.35,1.25,.22),trim)
    ped.box((0,-6.21,.75),(.86,.83,.97),green)
    ped.box((0,-6.21,1.26),(1.15,1.06,.14),yellow)
    ped.box((0,-6.21,1.36),(.64,.64,.10),trim)
    ped.finish()
    notice = Batch('ButtonHazardMarker')
    black = mat('Yarche_SafetyCharcoal', '#282C2B')
    notice.box((0,-7.64,2.21),(2.28,.15,.72),black)
    notice.box((0,-7.55,2.21),(2.18,.06,.62),yellow)
    for j in range(5):
        x = -.99+j*.405
        notice.face([(x,-7.512,1.91),(x+.26,-7.512,2.51),
                     (x+.44,-7.512,2.51),(x+.18,-7.512,1.91)],black)
    notice.finish()
    collider('Pedestal-colonly',(0,-6.21,.78),(1.15,1.06,1.31))
    cap = Batch('RedButton')
    def ring(r,z):
        return [(r*math.cos(i*math.tau/12),-6.21+r*math.sin(i*math.tau/12),z)
                for i in range(12)]
    low,mid,top = ring(.285,1.40),ring(.285,1.55),ring(.225,1.60)
    cap.face(low[::-1],button)
    cap.face(top,button)
    for a,b in ((low,mid),(mid,top)):
        for i in range(12):
            j=(i+1)%12
            cap.face([a[i],a[j],b[j],b[i]],button)
    cap.finish(origin=(0,-6.21,1.50))


if __name__ == '__main__':
    from build_buildings import run
    run('store')
