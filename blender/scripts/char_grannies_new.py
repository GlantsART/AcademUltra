"""Special winter neighbours. Run separately from build_characters.py."""
from math import cos, sin, tau
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

from common_chars import Part, reset, deliver, preview
from char_grannies import SKIN, BLOOD, NAIL, SOLE, BRASS, leg, patch

WHITE = ('Enamel', '#FFF9E9')
LINEN = ('Linen', '#E2E7EF')
GOLD = ('Marigold', '#FFBF16')
HONEY = ('GoldenRib', '#BB6413')
OCHRE = ('QuiltedCanvas','#AF713A')
SEAM = ('QuiltSeam','#704326')
FLEECE = ('Sheepskin','#D8B781')
NAVY = ('Admiralty','#243968')
LAPEL = ('CadetBlue','#48649A')
RED = ('SignalRed','#F92B23')
WINE = ('Bordeaux','#922443')
STRIPE = ('DoveGrey','#ACA2AA')
GREEN = ('MoonshineGlass','#6FE04A')
GRIP = (.333, .172, .695)


def bands(p, rows, colors, n=10):
    """Change cloth or trim at a ring without stacking cylinders."""
    assert len(colors) == len(rows)-1
    start = len(p.mi)
    p.loft(rows, colors[0], n)
    paint_rings(p,start,colors,n)


def paint_rings(p,start,colors,n):
    for j, color in enumerate(colors):
        if color not in p.mats:
            p.mats.append(color)
        k = start + 2 + j*n
        p.mi[k:k+n] = [p.mats.index(color)]*n
    p.mi[start+1] = p.mi[-1]


def joints(p, hem):
    p.loft([(0,.035,1.207,.08,.069), (0,.065,1.251,.061,.059)], SKIN, 8)
    p.ball((0,.065,1.251), (.052,.049,.007), BLOOD, 6, 2)
    for s in (-1,1):
        p.ball((s*.194,-.04,1.127), (.017,.055,.046), BLOOD, 6, 3)
        for z in (hem+.001,.821):
            p.ball((s*.109,-.034,z), (.066,.064,.006), BLOOD, 6, 2)


def arm(i, s):
    p = Part('Arm_R' if s == 1 else 'Arm_L', (s*.195,-.038,1.132))
    y = .091 if s == 1 else .077
    if i == 7:
        bands(p, [(s*.309,y,.79,.034,.036), (s*.266,-.015,.946,.056,.06),
                  (s*.271,-.019,.948,.085,.085), (s*.268,-.028,1.012,.086,.094),
                  (s*.253,-.029,1.022,.074,.078), (s*.24,-.039,1.11,.084,.093),
                  (s*.216,-.039,1.182,.061,.068)],
              [SKIN,STRIPE,STRIPE,STRIPE,WINE,WINE], 8)
    else:
        cloth, cuff = {4:(GOLD,HONEY), 5:(OCHRE,FLEECE), 6:(NAVY,LAPEL)}[i]
        band = RED if i == 6 and s == -1 else cloth
        bands(p, [(s*.314,y+.006,.786,.045,.05), (s*.305,y-.008,.837,.064,.067),
                  (s*.264,-.015,.951,.066,.072), (s*.228,-.039,1.09,.076,.083),
                  (s*.207,-.039,1.16,.065,.065), (s*.195,-.039,1.178,.046,.047)],
              [cuff,cloth,band,cloth,cloth], 8)
        if band == RED:
            for side in (-1,1):
                patch(p,[(-.254,.057,.991),(-.254+side*.038,.04,.991),
                         (-.237+side*.038,.035,1.055),(-.237,.052,1.055)], WHITE, .01)
        if i == 5:
            for x,cy,z in ((.264,-.015,.951),(.244,-.028,1.026)):
                p.loft([(s*x,cy,z,.074,.082),(s*x,cy,z+.012,.074,.082)], SEAM, 8)
    p.ball((s*.178,-.038,1.133), (.012,.049,.048), BLOOD, 6, 3)
    p.loft([(s*.337,y+.052,.691,.039,.023), (s*.331,y+.041,.736,.043,.03),
            (s*.315,y+.01,.78,.027,.033), (s*.309,y,.804,.034,.034)], SKIN, 7)
    for j in range(4):
        x = s*(.308+.018*j)
        k = .012*abs(j-1)
        mid = (x+s*.007,y+.07,.65+k)
        tip = (x+s*.004,y+.104,.631+k)
        if s == 1:
            mid = (x+.012,.164,.675+k*.45)
            tip = (x+.009,.197,.674+k*.45)
            if i == 4:
                mid = (x+.014,.156,.676+k*.45)
                tip = (x+.027,.168+j*.009,.661+k*.45)
        p.rod((x,y+.054,.71+k),mid,.013,.01,SKIN,5)
        p.rod(mid,tip,.011,.007,SKIN,4)
        p.rod(tip,(tip[0]-.006,tip[1]+.009,tip[2]+.012),.007,0,NAIL,4)
    p.rod((s*.3,y+.045,.741),(s*.291,y+.089,.699),.019,.013,SKIN,5)
    p.rod((s*.291,y+.089,.699),(s*.306,y+.111,.688),.014,.004,SKIN,5)
    return p.finish()


def face(i):
    p = Part('Head', (0,.065,1.245))
    blush = ('ColdNose','#CB907E')
    hair = ('SilverHair','#C3C2BB')
    teeth = ('CrookedIvory','#E3BE70')
    brow = ('AshBrow','#686469')
    w, q, mw, mh = {
        4: (.110, .006,.050,.024),
        5: (.118,-.008,.056,.019),
        6: (.098, .000,.037,.029),
        7: (.121, .005,.061,.025),
    }[i]
    bands(p, [(0,.065,1.239,.038,.039), (0,.065,1.247,.047,.044),
              (0,.073,1.303,.060,.054)], [BLOOD,SKIN], 8)
    p.loft([(q,.082,1.275,.046,.052), (q,.094,1.301,w*.73,.072),
            (0,.083,1.35,w,.089), (0,.070,1.418,w*1.06,.098),
            (0,.060,1.473,w,.089), (0,.055,1.500,.067,.057)], SKIN, 12)
    p.ball((q,.165,1.319),(mw+.008,.016,mh+.007),('ChappedLip','#965B60'),10,3)
    p.ball((q,.178,1.319),(mw,.012,mh),('Gape','#351923'),10,3)
    for j,u in enumerate((-.67,-.23,.36,.68)):
        z = 1.319 + mh*(.73 if abs(u)<.5 else .52)
        x = q + mw*u
        p.rod((x,.186,z),(x+.004*(-1)**j,.191,z-(.016 if (j+i)%2 else .010)),
              .0068,.004,teeth,4)
    p.rod((q-.011,.186,1.319-mh*.76),(q-.015,.192,1.319-mh*.24),.007,.005,teeth,4)
    for s in (-1,1):
        p.ball((s*w,.059,1.367),(.021,.023,.036),blush,6,3)
        p.ball((s*w*.68,.136,1.351),(.03,.019,.024),SKIN,7,3)
        for j in range(2):
            p.rod((s*.071,.151,1.371-j*.009),(s*w*.83,.109,1.378-j*.011),.004,0,blush,4)
            p.rod((s*(w-.008),.052+j*.025,1.457-j*.005),
                  (s*(w+.024-j*.009),.064+j*.03,1.430-j*.015),.014,0,hair,5)
        x = s*.049
        z = 1.410 + s*(0 if i==6 else .005*(-1)**i)
        p.ball((x,.157,z),(.038,.032,.035),('EyeIvory','#FFF0D8'),10,4)
        p.ball((x-.004*s,.187,z+.004*s),(.008,.005,.009),('PinRed','#B01927'),7,3)
        p.rod((s*.014,.166,z+.029),(s*.052,.16,z+.047),.009,.011,brow,5)
        p.rod((s*.052,.16,z+.047),(s*.092,.112,z+.030),.011,.003,brow,5)
    p.rod((0,.155,1.409),(q*.6,.192,1.36),.013,.019,SKIN,7)
    if i == 5:
        p.ball((q*.6,.197,1.364),(.035,.029,.026),('Frostbite','#F33E39'),9,4)
    else:
        p.ball((q*.6,.196,1.36),(.024,.021,.017),blush,8,3)
    return p


def bonnet(p):
    p.loft([(0,.015,1.332,.073,.056), (0,.023,1.41,.119,.081),
            (0,.045,1.482,.133,.112), (0,.042,1.529,.108,.097),
            (-.014,.034,1.549,.06,.059)], LINEN, 10)
    p.loft([(0,.049,1.463,.123,.104),(0,.045,1.49,.135,.119)],WHITE,10)
    for s in (-1,1):
        p.loft([(.018,.155,1.476,.009,.012), (.019+s*.051,.158,1.511,.043,.02),
                (.018+s*.089,.149,1.568+s*.013,.009,.008)], WHITE, 6)
    p.ball((.018,.159,1.492),(.033,.023,.028),LINEN,7,3)


def jar(p, x, y, z, tomato=False, hand=False):
    glass = ('BottleGlass','#89C9B4')
    brine = ('TomatoBrine','#F27437') if tomato else ('DillBrine','#CBCD52')
    lid = ('TinLid','#FFCE61')
    bands(p, [(x,y,z+h,r,r) for h,r in ((0,.071),(.012,.079),(.179,.079),
              (.201,.052),(.22,.056),(.238,.056))],
          [glass,brine,glass,glass,lid], 10 if hand else 8)
    # Opaque glass: relief pickles and a narrow reflection on the outside.
    count = 6 if hand else 4
    for j in range(count):
        a = tau*j/count + .36
        dx,dy = cos(a),sin(a)
        cx,cy = x+.068*dx,y+.068*dy
        if tomato:
            p.ball((x+.060*dx,y+.060*dy,z+.092+.036*(-1)**j),(.035,.035,.047),
                   ('Tomato','#EC3820'),5,3)
        else:
            p.rod((cx+.018*dy,cy-.018*dx,z+.031),(cx-.018*dy,cy+.018*dx,z+.16),
                  .022,.021,('Pickle','#508334') if j%2 else ('Dill','#78AA38'),4)
    for s in (-1,1):
        dy = .075 if hand else .068
        p.rod((x+.028*s,y+dy*s,z+.17),(x+.028*s,y+dy*s,z+.069),
              .008,.002,WHITE,4)


def apron(p):
    skirt = ('CharcoalSkirt','#403747')
    bands(p, [(0,-.035,.476,.235,.165), (0,-.037,.503,.245,.174),
              (0,-.048,.72,.214,.15), (0,-.049,.865,.192,.148),
              (0,-.028,1.005,.204,.164), (0,-.043,1.125,.217,.168),
              (0,-.046,1.19,.17,.13), (0,.013,1.234,.085,.075)],
          [SOLE,skirt,skirt,GOLD,GOLD,GOLD,GOLD], 12)
    joints(p,.476)
    p.loft([(0,-.048,.846,.2,.156),(0,-.047,.886,.2,.157)],WHITE,12)
    for s in (-1,1):
        patch(p, [(s*.061,.131,1.104),(s*.096,.112,1.104),
                  (s*.132,.051,1.202),(s*.099,.073,1.217)], LINEN, .023)
    # Curved bib and skirt, scalloped hem.
    rows = [(.542,.184,.145),(.858,.126,.12),(1.015,.094,.145),(1.124,.112,.138)]
    for j in range(-2,2):
        p._rings([[(w*t,y-.064*t*t-d,z) for t,d in
                   ((j/2,0),((j+1)/2,0),((j+1)/2,.016),(j/2,.016))]
                  for z,w,y in rows], LINEN)
    for j in range(-4,4):
        t = (j+.5)/4
        x,y,z = .184*t,.145-.064*t*t,.542
        p.ball((x,y,z),(.028,.014,.026),WHITE,6,2)
    patch(p, [(-.072,.143,.763),(.072,.143,.763),(.056,.148,.668),
              (0,.15,.647),(-.056,.148,.668)], WHITE, .026)
    wood = ('PicklingRack','#844829')
    cord = ('Hemp','#DEAE67')
    for s in (-1,1):
        p.rod((s*.145,-.225,.878),(s*.145,-.225,1.408),.023,.02,wood,4)
        p.rod((s*.145,-.226,1.135),(s*.118,.054,1.193),.029,.027,wood,5)
        p.rod((s*.145,-.225,.904),(s*.141,-.112,.87),.024,.024,wood,4)
    for k,z in enumerate((.898,1.166)):
        span = .19+.089*k
        p.rod((-span,-.3,z-.009),(span,-.3,z-.009),.022,.022,wood,4)
        for s in (-1,1):
            x = (span-.083)*s
            jar(p,x,-.303,z,s==(-1)**k)
            p.rod((s*.145,-.225,z-.009),(s*.145,-.309,z-.009),.018,.018,wood,4)
            p.rod((x,-.387,z+.073),(x,-.39,z+.18),.008,.008,cord,4)
            p.rod((x,-.39,z+.18),(s*.145,-.225,z+.216),.008,.008,cord,4)
        p.rod((-span,-.384,z+.073),(span,-.384,z+.073),.012,.012,cord,4)


def ushanka(p):
    fur = ('Mink','#633E32')
    leather = ('Hide','#372834')
    p.loft([(0,.044,1.447,.133,.104), (.012,.042,1.51,.146,.113),
            (.036,.031,1.552,.114,.096), (.041,.028,1.565,.076,.071)], leather, 10)
    patch(p,[(-.115,.153,1.447),(-.066,.171,1.458),(.083,.169,1.483),
             (.124,.153,1.482),(.093,.159,1.565),(-.074,.16,1.539)],fur,.065)
    for s in (-1,1):
        z = 1.451+.019*s
        p.rod((s*.106,.038,z),(s*.205,.025,z-.043+.044*s),.068,.053,fur,6)
        p.rod((s*.117,.041,z+.018),(s*.206,.029,z-.023+.044*s),.06,.051,leather,6)
        p.rod((s*.196,.015,z-.047+.044*s),(s*.232,.025,z-.138+.045*s),
              .01,.006,leather,4)
    p.ball((.017,.17,1.511),(.025,.014,.024),BRASS,8,2)


def padded_coat(p):
    skirt = ('BrownWool','#503537')
    rows = [(0,-.035,.51,.232,.168),(0,-.035,.759,.21,.16),(0,-.035,.76,.24,.186)]
    colors = [skirt,SEAM]
    for j in range(5):
        z = .76+j*.082
        rx = [.24,.223,.228,.238,.238][j]
        rows.extend([(0,-.035,z+.037,rx+.009,.196),(0,-.035,z+.074,rx,.183),
                     (0,-.035,z+.082,rx-.003,.181)])
        colors.extend([OCHRE,OCHRE,SEAM])
    rows.extend([(0,-.044,1.19,.169,.134),(0,.013,1.234,.085,.075)])
    bands(p,rows,colors+[OCHRE,OCHRE],10)
    joints(p,.51)
    for s in (-1,1):
        p.rod((s*.016,.153,1.103),(s*.141,.035,1.191),.043,.054,FLEECE,7)
        p.rod((s*.141,.035,1.191),(s*.038,-.085,1.218),.055,.049,FLEECE,7)
    patch(p,[(-.018,.165,.765),(.019,.165,.765),(.019,.165,1.12),
             (-.018,.165,1.12)],SEAM,.038)
    for z in (.802,.885,1.049,1.13):
        p.ball((0,.166,z),(.016,.011,.015),BRASS,6,2)
    # Diagonal leather bandolier and corked flasks.
    pts = [(-.146,.047,1.19),(-.109,.146,1.126),(0,.172,.973),
           (.129,.142,.811),(.203,.024,.775)]
    for a,b in zip(pts,pts[1:]):
        p.rod(a,b,.035,.035,SEAM,5)
    for j in range(5):
        x,y,z = -.103+.054*j,.199-.009*abs(2-j),1.116-j*.07
        bands(p, [(x+dx,y,z+dz,r,r) for dx,dz,r in
                  ((-.036,-.064,.022),(-.007,-.016,.024),(.001,-.006,.011),
                   (.014,.016,.011),(.019,.025,.012))],
              [('Absinthe','#358662'),GREEN,GREEN,FLEECE], 6)


def moonshine(p):
    dark = ('GreenGlassBase','#319C39')
    x,y = .333,.186
    bands(p, [(x,y,z,r,r) for z,r in ((.384,.083),(.402,.108),(.466,.128),
              (.546,.116),(.61,.068),(.636,.033),(.719,.027),(.723,.036),(.745,.035))],
          [dark,GREEN,GREEN,GREEN,GREEN,GREEN,dark,dark],12)
    p.rod((x+.072,y+.096,.514),(x+.048,y+.064,.604),.016,.006,
          ('GlassGlint','#DFFFA0'),5)
    p.rod((x+.086,y+.098,.472),(x+.083,y+.096,.49),.009,.01,WHITE,5)
    # Folded rag. Last ring centre is the flame attachment point.
    p.loft([(x,y,.736,.021,.019),(.354,.207,.768,.021,.014),
            (.41,.21,.791,.019,.012),(.438,.212,.831,.012,.009)], FLEECE, 6)


def hoop(p,x,y,z,rx,rz,r,mat,n):
    """Flat oval frame in the frontal plane."""
    points = []
    faces = []
    for j in range(n):
        a = tau*j/n
        for dr,dy in ((r,0),(0,r),(-r,0),(0,-r)):
            points.append((x+(rx+dr)*cos(a), y+dy, z+(rz+dr)*sin(a)))
        for k in range(4):
            a,b = 4*j+k,4*j+(k+1)%4
            faces.append((a,b,(b+4)%(4*n),(a+4)%(4*n)))
    p.poly(points,faces,mat)


def beehive(p):
    lilac = ('RinsedLilac','#9288B4')
    mauve = ('MauveHair','#716590')
    frame = ('HornRim','#2D1936')
    p.loft([(0,.018,1.333,.075,.047),(0,.016,1.419,.113,.084),
            (0,.042,1.471,.122,.108),(0,.027,1.504,.106,.091)],mauve,10)
    for j in range(3):
        r = .129-.019*j
        p.ball((.009*(-1)**j,.019-j*.011,1.476+j*.037),(r,r*.88,.049),
               lilac if j!=1 else mauve,10,4)
    for s in (-1,1):
        p.rod((s*.08,.086,1.45),(s*.025,.148,1.484),.027,.032,lilac,6)
        hoop(p,s*.05,.192,1.411,.046,.041,.007,frame,10)
        p.rod((s*.096,.192,1.416),(s*.113,.058,1.39),.006,.005,frame,5)
        p.rod((s*.089,.193,1.432),(s*.114,.183,1.455),.011,.003,frame,5)
        p.ball((s*.101,.068,1.333),(.013,.012,.02),BRASS,6,2)
    p.rod((-.011,.193,1.418),(.011,.193,1.418),.006,.006,BRASS,5)


def uniform(p):
    belt = ('InkBelt','#171C32')
    bands(p, [(0,-.035,.377,.224,.159), (0,-.035,.402,.225,.16),
              (0,-.046,.702,.207,.153),(0,-.046,.838,.188,.147),
              (0,-.046,.888,.188,.147),(0,-.026,1.005,.202,.16),
              (0,-.043,1.125,.218,.164),(0,-.046,1.188,.177,.133),
              (0,.013,1.234,.085,.075)],
          [LAPEL,NAVY,NAVY,belt,NAVY,NAVY,NAVY,NAVY],12)
    joints(p,.377)
    p.loft([(0,.008,1.18,.139,.124),(0,.008,1.251,.15,.129)],LAPEL,10)
    for s in (-1,1):
        patch(p,[(s*.059,.128,1.247),(s*.178,.044,1.2),(s*.108,.123,1.15),
                 (s*.151,.091,1.143),(s*.009,.151,1.012)],LAPEL,.039)
        for z,y in ((.619,.115),(.742,.104),(.951,.126),(1.036,.133)):
            p.ball((s*.049,y-.009,z),(.014,.012,.014),BRASS,6,2)
        patch(p, [(s*.082,.095,.809),(s*.089,.094,.783),
                  (s*.171,.039,.741),(s*.17,.042,.774)],LAPEL,.014)
    patch(p,[(-.035,.111,.838),(.035,.111,.838),(.035,.111,.888),
             (-.035,.111,.888)],BRASS,.02)
    hoop(p,-.105,.103,.824,.034,.035,.006,BRASS,8)
    p.rod((-.106,.064,.868),(-.106,.11,.848),.012,.01,belt,5)
    for j in (-1,0,1):
        x,y,z = -.105+.022*j,.115+.002*abs(j),.793+.009*abs(j)
        key = BRASS if j else ('KeySteel','#CAD2D6')
        hoop(p,x,y-.007,z,.012,.015,.005,key,6)
        end = x+.024*j
        p.rod((x,y,z-.012),(end,y,z-.097),.005,.006,key,5)
        for k in range(2):
            h = z-.09+k*.016
            p.rod((end-.004*j*k,y,h),(end+.019-.004*j*k,y,h),.006,.006,key,4)


def megaphone(p):
    # The shoulder lifts around X; the downward bell then faces forward.
    x,y = .333,.272
    p.rod((x,.126,.687),(x,y,.7),.024,.026,NAVY,7)
    p.rod((x,.192,.695),(x,.209,.696),.029,.028,RED,7)
    bands(p,[(x,y,z,r,r) for z,r in ((.8,.035),(.782,.049),(.76,.049),
             (.748,.071),(.656,.071),(.644,.06),(.625,.06),(.473,.123),
             (.472,.133),(.44,.133),(.44,.116),(.468,.116),(.625,.045))],
          [NAVY,NAVY,RED,WHITE,LINEN,NAVY,WHITE,RED,RED,RED,RED,LINEN],14)
    p.rod((x,y,.627),(x,y,.535),.035,.027,RED,10)


def turban(p):
    towel = ('BathTowel','#BDE3DF')
    fold = ('TerryFold','#599E9D')
    bands(p,[(0,.02,1.342,.092,.058),(0,.038,1.432,.139,.116),
             (0,.041,1.485,.152,.119),(-.012,.028,1.532,.133,.109),
             (-.031,.026,1.571,.098,.083),(-.042,.024,1.584,.053,.044)],
          [fold,towel,fold,towel,towel],12)
    for s in (-1,1):
        p.rod((s*.124,.037,1.447),(-s*.032,.14,1.513+s*.019),.041,.042,towel,7)
    p.rod((-.073,.137,1.487),(.071,.107,1.555),.034,.039,fold,7)
    p.ball((.078,.101,1.553),(.052,.048,.041),towel,8,3)


def robe(p):
    dark = ('WineBelt','#52192C')
    rows = [(0,-.035,.498,.255,.184),(0,-.035,.521,.254,.183)]
    colors = [dark]
    for j,rx in enumerate((.247,.236,.224,.216,.237,.259,.254)):
        z = .55+j*.092
        for dz in (0,.031):
            rows.append((0,-.037,z+dz,rx,.18))
        colors.extend([WINE,STRIPE])
    rows.extend([(0,-.043,1.184,.217,.161),(0,.013,1.234,.085,.075)])
    bands(p,rows,colors+[WINE,WINE],12)
    joints(p,.498)
    for s in (-1,1):
        patch(p,[(s*.071,.133,1.224),(s*.131,.119,1.185),
                 (s*.01,.158,1.026),(-s*.016,.157,1.084)],dark,.049)
    p.loft([(0,-.037,.849,.229,.188),(0,-.037,.902,.236,.189)],dark,12)
    p.ball((-.06,.149,.875),(.048,.031,.038),dark,8,3)
    for s in (-1,1):
        patch(p,[(-.084,.163,.875),(-.04,.163,.875),
                 (-.05+s*.071,.151,.74+s*.021),(-.088+s*.071,.15,.727+s*.021)],dark,.018)


def wellies(s):
    x,y = s*.107, .023 if s==-1 else -.02
    p = Part('Leg_R' if s==1 else 'Leg_L',(x,-.035,.821))
    p.loft([(x,y-.017,.306,.052,.055),(x,y+.007,.432,.055,.059),
            (x,-.039,.641,.073,.067),(x,-.035,.82,.076,.074)],STRIPE,8)
    p.ball((x,-.035,.82),(.066,.062,.012),BLOOD,6,3)
    yellow = ('CanaryRubber','#FFE51B')
    bands(p,[(x,y+.042,0,.078,.138),(x,y+.042,.037,.08,.14),
             (x,y+.042,.081,.078,.135),(x,y-.003,.112,.068,.095),
             (x,y-.022,.157,.061,.069),(x,y-.022,.344,.073,.079),
             (x,y-.022,.35,.078,.083),(x,y-.022,.383,.078,.083)],
          [SOLE,yellow,yellow,yellow,yellow,GOLD,GOLD],10)
    return p.finish()


def basin(p):
    iron = ('CastIron','#242631')
    edge = ('IronRim','#575967')
    soot = ('Soot','#12151D')
    x,y,z = p.pivot
    n = 24
    rings = []
    # Cross section runs from the outside of the base over the lip and back in.
    for h,r in ((.07,.229),(.07,.252),(.056,.265),(.054,.286),(.024,.325),
                (-.051,.37),(-.052,.385),(-.07,.385),(-.07,.36),(.012,.311),(.04,.268)):
        ring = []
        for j in range(n):
            a = tau*j/n
            dent = {1:.021,8:.013,15:.023,19:.018}.get(j,0) if r>.27 else 0
            ring.append((x+h,y+(r-dent)*cos(a),z+(r-dent)*sin(a)))
        rings.append(ring)
    p._rings(rings,iron)
    paint_rings(p,0,[soot,edge,soot,iron,iron,edge,edge,edge,iron,soot],n)
    for s in (-1,1):
        path = [(x-.062,y+s*.8*r-.6*t,z+s*.6*r+.8*t)
                for r,t in ((.353,-.078),(.44,-.059),(.44,.059),(.353,.078))]
        for a,b in zip(path,path[1:]):
            p.rod(a,b,.016,.016,edge,6)
        for c in path[1:3]:
            p.ball(c,(.018,.018,.018),edge,6,3)


def weapon(i, hand):
    p = Part('Weapon', (.395,-.18,.431) if i==7 else GRIP)
    if i == 7:
        basin(p)
    elif i == 6:
        megaphone(p)
    elif i == 5:
        moonshine(p)
    else:
        jar(p,.333,.211,.475,hand=True)
    obj = p.finish()
    obj.parent = hand
    obj.location = p.pivot - hand.location
    return obj


def build(i):
    torso = Part('Torso', (0,-.026,.85))
    head = face(i)
    if i == 4:
        apron(torso)
        bonnet(head)
    elif i == 5:
        padded_coat(torso)
        ushanka(head)
    elif i == 6:
        uniform(torso)
        beehive(head)
    elif i == 7:
        robe(torso)
        turban(head)
    arms = [arm(i,s) for s in (-1,1)]
    legs = [wellies(s) if i==7 else leg(1 if i==4 else 2,s) for s in (-1,1)]
    return [torso.finish(),head.finish(),*arms,*legs,weapon(i,arms[1])]


def run():
    for i in range(4,8):
        reset()
        deliver(f'granny_{i}', build(i))
    reset()
    group = []
    for i in range(4,8):
        pieces = build(i)
        for o in pieces:
            if not o.parent:
                o.location.x += (5.5-i)*.95
            o.name = f'Lineup{i}_{o.name}'
        group.extend(pieces)
    preview('grannies_new',group,(.21,1,.14))


if __name__ == '__main__':
    run()
