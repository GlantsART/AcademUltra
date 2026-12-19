"""Coachwork in metres; +Y is the nose, +X the vehicle's right side."""
from common_cars import *


def _lerp(a, b, t):
    return tuple(x+(y-x)*t for x,y in zip(a,b))


def _uv(q, u, v):
    return _lerp(_lerp(q[0],q[1],u),_lerp(q[3],q[2],u),v)


def _ring(q, inner, mat):
    for i in range(4):
        j=(i+1)%4
        poly([q[i], q[j], inner[j], inner[i]],mat)


def _window(q, mat, wreck, margins=(.06,.06,.06,.07), vent=False):
    # The rings are real sheet metal and rubber surrounding an actual aperture.
    def inset(q,l,r,b,t):
        return [_uv(q,l,b),_uv(q,1-r,b),_uv(q,1-r,1-t),_uv(q,l,1-t)]
    outer=inset(q,*margins)
    _ring(q,outer,mat)
    inner=inset(outer,.014,.014,.024,.027)
    _ring(outer,inner,'Rubber')
    if not wreck:
        if vent:
            a,b=_uv(inner,.68,0),_uv(inner,.68,1)
            c,d=_uv(inner,.695,0),_uv(inner,.695,1)
            poly([inner[0],a,b,inner[3]],'Glass')
            poly([a,c,d,b],'Chrome')
            poly([c,inner[1],inner[2],d],'GlassLight')
        else:
            poly(inner,'Glass')


def _roof(w, rear, front, z, rise, mat):
    # Narrow chamfer at the gutters, then a slightly crowned central roof skin.
    def corners(w,r,f,z,ch):
        return [(-w+ch,r,z),(w-ch,r,z),(w,r+ch,z),(w,f-ch,z),
                (w-ch,f,z),(-w+ch,f,z),(-w,f-ch,z),(-w,r+ch,z)]
    lo=corners(w,rear,front,z,.038)
    hi=corners(w-.045,rear+.052,front-.052,z+rise,.095)
    solid(lo+hi,[tuple(reversed(range(8))),tuple(range(8,16))]+
          [(i,(i+1)%8,(i+1)%8+8,i+8) for i in range(8)],mat)


def _cabin(w,topw,z,h,rear,front,toprear,topfront,divs,color,wreck):
    def end(sign,r,t):
        return [(sign*w,r,z),(-sign*w,r,z),(-sign*topw,t,h),(sign*topw,t,h)]
    _window(end(1,front,topfront),color,wreck,(.055,.055,.045,.05))
    _window(end(-1,rear,toprear),color,wreck,(.09,.09,.06,.08))
    breaks=[(rear,toprear)]+divs+[(front,topfront)]
    for s in [-1,1]:
        for i,((a,b),(c,d)) in enumerate(zip(breaks,breaks[1:])):
            q=[(s*w,a,z),(s*w,c,z),(s*topw,d,h),(s*topw,b,h)]
            if s<0: q=[q[1],q[0],q[3],q[2]]
            mr=.12 if (s>0 and i==0) or (s<0 and i==len(breaks)-2) else .047
            _window(q,color,wreck,(mr,.055,.055,.06))
        beam((s*topw,toprear+.02,h),(s*topw,topfront-.02,h),.023,.023,'Chrome')
    _roof(topw+.018,toprear-.025,topfront+.025,h,.052,color)
    # In the burnt cars this dark sill and the seat backs can be seen through.
    box((0,(front+rear)/2,z+.009),(w*1.90,front-rear-.08,.015),'Interior')
    for sy in [rear*.56,front*.08]:
        for sx in [-1,1]:
            box((sx*w*.47,sy,z+.105),(.39,.14,.21),'Seat' if not wreck else 'DarkMetal')
    box((0,front-.16,z+.062),(w*1.77,.23,.10),'Interior')
    if wreck: snow(-.04,(topfront+toprear)/2,h+.049,1.88*topw,(topfront-toprear)*.96,.18)
    else: snow(-.085,(topfront+toprear)/2-.04,h+.052,1.40*topw,(topfront-toprear)*.76,.041)


def _plate(y,z,w=.43):
    sign=1 if y>0 else -1
    box((0,y,z),(w,.015,w*.255),'Plate')
    # Abstract registration strokes, readable without fonts or textures.
    for i in range(6):
        box(((i-2.65)*w*.114,y+sign*.009,z),(.013,.004,.046),'Interior')


def _roundlamp(x,y,z,r,wreck):
    cyl((x,y,z),r,.034,'Y',12,'Chrome' if not wreck else 'DarkMetal')
    cyl((x,y+.022,z),r*.83,.016,'Y',12,'Lamp' if not wreck else 'Interior')


def _bumper(y,w,z,chrome=True,guards=False):
    s=1 if y>0 else -1
    mat='Chrome' if chrome else 'DarkMetal'
    box((0,y,z),(w*2,.105,.10),mat)
    for x in [-w,w]:
        box((x,y-s*.062,z),(.07,.20,.105),'Rubber' if not chrome else mat)
        if guards: box((x*.64,y+s*.032,z+.018),(.07,.118,.16),'Rubber')


def _hardware(w,doors,z,wreck,mirror_y):
    for s in [-1,1]:
        for y in doors:
            box((s*(w+.006),y,z),(.032,.13,.032),'Chrome' if not wreck else 'DarkMetal')
            box((s*(w+.007),y-.105,z-.003),(.010,.013,.021),'Interior')
        a=(s*w,mirror_y,z+.13); b=(s*(w+.084),mirror_y+.026,z+.20)
        beam(a,b,.028,.028,'DarkMetal')
        box((s*(w+.107),mirror_y+.04,z+.21),(.115,.068,.09),'DarkMetal')
        box((s*(w+.107),mirror_y+.003,z+.21),(.095,.009,.071),'Chrome')


def lada(color,wreck):
    shell([(-2.00,.757,.85,.33),(-1.85,.795,.91,.29),(-1.25,.81,.946,.28),
           (1.11,.81,.946,.28),(1.89,.795,.886,.31),(2.015,.763,.85,.37)],
          [(-1.21,.292,.338),(1.215,.292,.338)],color)
    _cabin(.783,.663,.947,1.386,-1.29,.945,-.874,.48,[(-.19,-.19)],color,wreck)
    # Raised central radiator surround; twin round optics in rectangular pods.
    box((0,2.028,.714),(.773,.066,.262),'Chrome')
    box((0,2.066,.712),(.711,.018,.21),'Interior')
    for i in range(5): box((0,2.080,.638+i*.036),(.685,.011,.012),'Chrome')
    box((0,2.088,.72),(.059,.014,.084),'Red' if not wreck else 'Rust')
    for s in [-1,1]:
        box((s*.563,2.022,.708),(.333,.046,.176),'Rubber')
        for dx in [-.076,.076]: _roundlamp(s*(.555+dx),2.053,.71,.070,wreck)
        box((s*.711,2.050,.71),(.025,.017,.121),'Amber')
        box((s*.563,-2.01,.713),(.327,.027,.157),'Rubber')
        box((s*.533,-2.029,.716),(.23,.016,.123),'Red')
        box((s*.685,-2.029,.716),(.066,.016,.123),'Amber')
        box((s*.811,-.08,.58),(.016,1.50,.023),'Rubber')
        box((s*.811,-.19,.745),(.008,.012,.33),'Interior')
        beam((s*.388,1.96,.864),(s*.409,1.03,.945),.014,.014,color)
    _hardware(.81,[-.86,-.085],.862,wreck,.68)
    _bumper(2.07,.774,.479,False); _bumper(-2.044,.77,.48,False)
    snow(-.09,1.38,.925,.75,.55,.043 if not wreck else .078)
    _plate(2.13,.48); _plate(-2.025,.692)
    return 1.215,-1.21,.727,.292,.172


def niva(color,wreck):
    shell([(-1.735,.732,1.15,.45),(-1.62,.811,1.17,.395),(-1.21,.82,1.182,.382),
           (.72,.82,1.182,.382),(1.53,.796,1.125,.42),(1.732,.738,1.06,.48)],
          [(-1.115,.348,.406),(1.085,.348,.406)],color)
    _cabin(.789,.684,1.183,1.596,-1.689,.745,-1.42,.30,[(-.36,-.36)],color,wreck)
    # Narrow stamped upper indicators above circular headlights, nearly vertical tailgate.
    box((0,1.743,.876),(1.403,.036,.244),'Rubber')
    for i in range(4): box((0,1.766,.81+i*.043),(.825,.017,.016),'DarkMetal')
    for s in [-1,1]:
        _roundlamp(s*.552,1.765,.866,.105,wreck)
        box((s*.56,1.744,1.033),(.214,.033,.073),'Rubber')
        box((s*.604,1.764,1.033),(.10,.013,.051),'Amber')
        box((s*.507,1.764,1.033),(.077,.013,.051),'Lamp' if not wreck else 'Rust')
        box((s*.603,-1.747,.91),(.20,.031,.127),'Red')
        box((s*.659,-1.767,.91),(.077,.012,.117),'Amber')
        box((s*.823,-.36,.914),(.009,.013,.48),'DarkMetal')
        box((s*.826,-.02,.64),(.023,1.12,.043),'Rubber')
        # Lugged roof basket with gutter mounts, lower runners and raised rail.
        for y in [-1.25,-.55,.12]:
            box((s*.609,y,1.675),(.046,.072,.135),'DarkMetal')
            box((s*.635,y,1.77),(.026,.034,.14),'DarkMetal')
        for h in [1.719,1.832]: box((s*.635,-.56,h),(.032,1.58,.031),'DarkMetal')
    for y in [-1.33,-.99,-.62,-.24,.21]: box((0,y,1.719),(1.30,.035,.033),'DarkMetal')
    for y in [-1.33,.21]: box((0,y,1.832),(1.30,.032,.031),'DarkMetal')
    _hardware(.82,[-.244],1.087,wreck,.49)
    _bumper(1.797,.762,.625); _bumper(-1.79,.762,.60)
    snow(-.12,1.07,1.155,.74,.52,.047 if not wreck else .09)
    _plate(1.854,.625); _plate(-1.755,.91)
    return 1.085,-1.115,.726,.348,.191


def moskvich(color,wreck):
    shell([(-2.027,.705,.842,.363),(-1.91,.762,.932,.315),(-1.25,.777,.954,.299),
           (.96,.777,.952,.299),(1.75,.749,.902,.322),(2.027,.685,.824,.382)],
          [(-1.19,.291,.336),(1.21,.291,.336)],color)
    _cabin(.742,.608,.953,1.418,-1.30,.878,-.846,.476,[(-.17,-.205)],color,wreck)
    # Export-era 412: broad egg-crate grille, inset rectangular optics, pointed tail fins.
    box((0,2.035,.682),(1.342,.037,.22),'Chrome')
    box((0,2.06,.685),(.761,.021,.174),'Interior')
    for i in range(-7,8): box((i*.048,2.075,.685),(.011,.008,.152),'Chrome')
    for h in [.638,.688,.738]: box((0,2.083,h),(.744,.012,.009),'Chrome')
    box((0,2.093,.707),(.078,.014,.073),'Red')
    for s in [-1,1]:
        box((s*.518,2.059,.685),(.252,.025,.156),'DarkMetal')
        box((s*.518,2.076,.685),(.231,.012,.132),'Lamp' if not wreck else 'Interior')
        box((s*.573,2.047,.533),(.129,.024,.048),'Amber')
        # Sculpted fins rise over the trunk and terminate in tapered rear lamp blades.
        a=s*.625; b=s*.726
        v=[(a,-2.028,.804),(b,-2.028,.804),(b,-1.19,.946),(a,-1.19,.946),
           (a,-2.028,.987),(b,-2.028,.99),(b,-1.19,.958),(a,-1.19,.958)]
        solid(v,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],color)
        box((s*.666,-2.04,.839),(.107,.041,.236),'Chrome')
        box((s*.666,-2.066,.822),(.079,.014,.164),'Red')
        box((s*.666,-2.066,.925),(.079,.014,.036),'Amber')
        box((s*.779,-.13,.819),(.018,2.15,.018),'Chrome')
        box((s*.778,-.17,.68),(.009,.011,.252),'DarkMetal')
        beam((s*.731,-1.91,.938),(s*.762,-1.20,.955),.019,.019,'Chrome')
    _hardware(.777,[-.86,-.06],.87,wreck,.65)
    _bumper(2.092,.727,.457,True,True); _bumper(-2.078,.727,.457,True,True)
    snow(-.11,1.37,.922,.73,.59,.047 if not wreck else .09)
    _plate(2.153,.467); _plate(-2.045,.692)
    return 1.21,-1.19,.688,.291,.166


def _sign_42(y,z):
    # Route number painted on the destination blind, not text objects.
    box((0,y,z),(.59,.036,.225),'Rubber')
    for ox,segments in [(-.09,'bcfg'),(.09,'abged')]:
        bars={'a':(0,.077,.096,.016),'b':(.043,.041,.014,.074),
              'c':(.043,-.041,.014,.074),'d':(0,-.077,.096,.016),
              'e':(-.043,-.041,.014,.074),'f':(-.043,.041,.014,.074),
              'g':(0,0,.096,.016)}
        for k in segments:
            dx,dz,w,h=bars[k]; x=dx+ox; a=y+.019; b=z+dz
            poly([(x+w/2,a,b-h/2),(x-w/2,a,b-h/2),
                  (x-w/2,a,b+h/2),(x+w/2,a,b+h/2)],'Cream')


def paz(color,wreck):
    # PAZ-672 silhouette: short wheelbase, long overhangs and a barrel roof
    # with a row of small skylights in its curved shoulders.
    low=1.484; high=2.416; w=1.205; side=3.22; end=3.455; fw=.985
    shell([(-end,fw,low,.506),(-side,w,low,.447),(side,w,low,.447),
           (end,fw,low,.506)],[(-1.83,.463,.535),(1.77,.463,.535)],color)
    breaks=[-side,-2.35,-1.34,-.28,.78,1.78,2.16,side]
    for s in [-1,1]:
        def panel(x,a,b,z,h):
            q=[(s*x,a,z),(s*x,b,z),(s*x,b,h),(s*x,a,h)]
            return q if s>0 else [q[1],q[0],q[3],q[2]]
        for i,(a,b) in enumerate(zip(breaks,breaks[1:])):
            door=s==1 and i in (0,6)
            if door:
                # Double folding passenger leaves with individual glass, bottom
                # stampings and black hinge channels. Overlay only below the sill.
                for p in range(2):
                    l=a+(b-a)*p/2; r=a+(b-a)*(p+1)/2
                    q=panel(w,l,r,low,high)
                    _window(q,'Cream',wreck,(.092,.092,.06,.12))
                    q=panel(w+.007,l,r,.466,low)
                    poly(q,'Rubber'); q=panel(w+.009,l,r,.466,low)
                    poly([_uv(q,u,v) for u,v in
                         [(.054,.035),(.946,.035),(.946,1),(.054,1)]],color)
                box((w+.027,(a+b)/2,.459),(.11,b-a,.044),'DarkMetal')
            else:
                _window(panel(w,a,b,low,high),'Cream',wreck,(.036,.036,.058,.047),vent=i not in (5,))
                poly(panel(w+.0018,a,b,low-.124,low-.055),'Stripe')
                poly(panel(w+.0018,a,b,low-.167,low-.141),'Cream')
            # Transom/radius windows set into the sloping roof cove.
            q=[(s*w,a,high),(s*w,b,high),(s*(w-.145),b,high+.218),
               (s*(w-.145),a,high+.218)]
            if s<0:q=[q[1],q[0],q[3],q[2]]
            if i in (1,2,3,4): _window(q,'Cream',wreck,(.085,.085,.145,.14))
            else: poly(q,'Cream')
    for ey in [-1,1]:
        # Faceted wraparound front and rear panes, split at the centre.
        outline=[(-w,ey*side),(-fw,ey*end),(0,ey*end),(fw,ey*end),(w,ey*side)]
        for (ax,ay),(bx,by) in zip(outline,outline[1:]):
            q=[(bx,by,low),(ax,ay,low),(ax,ay,high),(bx,by,high)]
            if ey<0:q=[q[1],q[0],q[3],q[2]]
            _window(q,'Cream',wreck,(.045,.045,.055,.07))
            a,b=[(x*(w-.145)/w,y-ey*.115,high+.218) for x,y in [(ax,ay),(bx,by)]]
            q=[(bx,by,high),(ax,ay,high),a,b]
            if ey<0:q.reverse()
            poly(q,'Cream')
        _bumper(ey*(end+.055),1.056,.609,True,True)
        for s in [-1,1]:
            if ey>0:
                _roundlamp(s*.792,end+.031,.993,.137,wreck)
                box((s*.79,end+.022,1.249),(.175,.038,.069),'Amber')
            else:
                box((s*.825,-end-.018,1.10),(.122,.03,.258),'Rubber')
                box((s*.825,-end-.039,1.062),(.089,.017,.136),'Red')
                box((s*.825,-end-.039,1.175),(.089,.017,.062),'Amber')
    # Close the roof shoulders and front facets with one crowned octagonal cap.
    a=w-.145; b=fw*a/w; c=side-.115; d=end-.115; z=high+.218
    loop=[(-b,-d),(b,-d),(a,-c),(a,c),(b,d),(-b,d),(-a,c),(-a,-c)]
    # The side cove endpoints stay at +/-side; fill the four swept corners.
    for s in [-1,1]:
        for ey in [-1,1]:
            # End cap upper vertex is 0.115 m inboard. Side endpoints to
            # end cap upper vertex form small triangular end gutters.
            p=[(s*w,ey*side,high),(s*a,ey*side,z),(s*a,ey*c,z)]
            if s*ey<0:p.reverse()
            poly(p,'Cream')
    lo=[(x,y,z) for x,y in loop]; hi=[(x*.904,y*.977,z+.115) for x,y in loop]
    solid(lo+hi,[tuple(reversed(range(8))),tuple(range(8,16))]+
          [(i,(i+1)%8,(i+1)%8+8,i+8) for i in range(8)],'Cream')
    # Period two-piece pressed radiator mask, dark horizontal louvres.
    box((0,end+.022,1.007),(1.016,.052,.493),'Cream')
    for n in range(6):
        for s in [-1,1]:
            x=s*.244; y=end+.05; z=.824+n*.065; l=.40-abs(n-2.5)*.019
            poly([(x+l/2,y,z),(x-l/2,y,z),(x-l/2,y,z+.029),(x+l/2,y,z+.029)],'Interior')
    _sign_42(end+.018,2.511)
    for sx in [-1,1]:
        # Mirrors projected on stalks, plus windscreen wiper arms.
        beam((sx*1.12,3.27,2.26),(sx*1.339,3.39,2.19),.037,.031,'DarkMetal')
        box((sx*1.346,3.39,2.106),(.102,.066,.216),'DarkMetal')
        if not wreck:beam((sx*.18,end+.008,1.564),(sx*.654,end+.013,1.83),.019,.019,'Rubber')
    for y in [-1.10,1.20]:
        box((0,y,2.769),(.84,.65,.044),'DarkMetal')
        box((0,y,2.799),(.80,.61,.041),'Cream')
    if wreck:
        snow(-.045,-.33,2.745,1.96,5.02,.36)
        box((0,0,low+.013),(2.21,6.48,.024),'Interior')
        for y in [-2.5,-1.53,-.56,.41,1.38]:
            for sx in [-1,1]:box((sx*.62,y,1.62),(.72,.135,.29),'DarkMetal')
    else: snow(-.11,-.11,2.749,1.41,4.47,.102)
    _plate(end+.119,.612,.50); _plate(-end-.021,.987,.50)
    return 1.77,-1.83,1.068,.463,.245
