"""Winter neighbours. +Y is their front; coordinates in metres."""
import math
import os
import sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common_chars import Part, reset, deliver

SKIN = ('GrannySkin', '#D9AE91')
BLOOD = ('Blood', '#9A0F0F')
NAIL = ('HornIvory', '#D6BE94')
COAT = {1: ('MorelloWool', '#81334D'), 2: ('WinterSage', '#768479'), 3: ('CornflowerChintz', '#638CAC')}
TRIM = {1: ('MulberryVelvet', '#51273C'), 2: ('PineTwill', '#455C58'), 3: ('ForgetMeNotBinding', '#284F6D')}
FUR = ('SilverFox', '#B7AFA0')
BRASS = ('HoneyBrass', '#D5A75F')
SOLE = ('Rubber', '#383A42')


def lo(part, rows, mat, n=10):
    part.loft(rows, mat, n=n)


def patch(part, coords, mat, thickness=.005):
    """Closed, raised applique: a flat outline on a gently sloping front."""
    k = len(coords)
    vertices = list(coords) + [(x,y-thickness,z) for x,y,z in coords]
    part.poly(vertices, [tuple(range(k)),tuple(range(k,2*k))] +
              [(j,(j+1)%k,(j+1)%k+k,j+k) for j in range(k)], mat)


def torso(i):
    p = Part('Torso', (0,-.026,.85))
    cloth, trim = COAT[i], TRIM[i]
    hem = {1:.48, 2:.43, 3:.52}[i]
    lo(p,[(0,-.035,hem,.235,.165),(0,-.037,hem+.026,.241,.17),
          (0,-.048,.72,.209,.148),(0,-.049,.875,.192,.148),
          (0,-.028,1.005,.196,.16),(0,-.043,1.125,.212,.164),
          (0,-.046,1.19,.166,.13),(0,.013,1.234,.085,.075)], cloth,12)
    lo(p,[(0,-.036,hem+.015,.241,.171),(0,-.036,hem+.028,.242,.171)],trim,12)
    lo(p,[(0,.035,1.207,.08,.069),(0,.065,1.251,.061,.059)],SKIN)
    p.ball((0,.065,1.251),(.052,.049,.007),BLOOD,n=6,rings=2)
    for s in (-1,1):
        p.ball((s*.194,-.04,1.127),(.018,.061,.065),BLOOD,n=6,rings=3)
        for z in (hem+.001,.821):
            p.ball((s*.109,-.034,z),(.066,.064,.006),BLOOD,n=6,rings=2)
        # Deep sloping slit pockets with an inset welt.
        x=s*.127
        patch(p,[(x-s*.037,.10,.802),(x+s*.031,.069,.826),
                 (x+s*.038,.066,.846),(x-s*.043,.107,.819)],trim)
    if i != 2:
        for s in (-1,1):
            patch(p,[(s*.042,.105,1.247),(s*.142,.061,1.186),
                     (s*.078,.12,1.145),(s*.094,.12,1.125),
                     (s*.008,.14,1.06)], trim)
    else:
        for j in range(10):
            ang=math.tau*j/10
            p.ball((.107*math.cos(ang),.016+.076*math.sin(ang),1.209-.018*math.sin(ang)),
                   (.068,.05,.048),FUR,n=6,rings=3)
    if i in (1,2):
        for z,y in [(1.095,.126),(1.008,.134),(.917,.111),(.823,.106)]:
            for x in ((-.052,.052) if i==1 else (.016,)):
                p.ball((x,y-abs(x)*.16,z),(.014,.012,.014),BRASS,n=6,rings=2)
    else:
        lo(p,[(0,-.048,.863,.199,.154),(0,-.046,.891,.198,.156)],trim,12)
        patch(p,[(.026,.113,.884),(.059,.112,.882),(.088,.10,.755),(.068,.11,.77)],trim)
        # Block-print blossoms follow the front/back facets, not a billboard.
        for j in range(12):
            a=math.tau*(j+.5)/12
            for k in (j%2,):
                z=(.605 if k==0 else .75)+.032*(j%2)
                rx,ry=(.226,.16) if k==0 else (.209,.15)
                cx,cy=rx*math.cos(a)*.976,-.041+ry*math.sin(a)*.976
                verts=[]
                for t in range(8):
                    r=.024 if t%2==0 else .008
                    dx=r*math.cos(t*math.pi/4+.32)
                    verts.append((cx-dx*math.sin(a),cy+dx*math.cos(a),z+r*math.sin(t*math.pi/4+.32)))
                apex=(cx+.008*math.cos(a),cy+.008*math.sin(a),z)
                base=(cx-.008*math.cos(a),cy-.008*math.sin(a),z)
                p.poly(verts+[apex,base],[(t,(t+1)%8,v) for v in (8,9) for t in range(8)],
                       ('ChintzRose','#F2A7A4') if j%2==0 else ('ChintzCream','#F7D3A4'))
    return p.finish()


def leg(i,s):
    x=s*.107
    p=Part('Leg_'+('R' if s==1 else 'L'),(x,-.035,.821))
    y=.023 if s==-1 else -.020
    sock= [('OatStockings','#C3AC99'),('PeatStockings','#736B68'),('WoolGaiters','#B29E88')][i-1]
    lo(p,[(x,y-.017,.09,.038,.049),(x,y-.028,.265,.052,.054),
          (x,y+.007,.432,.054,.057),(x,-.039,.641,.073,.067),
          (x,-.035,.82,.076,.074)],sock,8)
    p.ball((x,-.035,.82),(.066,.062,.012),BLOOD,n=6,rings=3)
    shoe=[('Felt','#8D7774'),('BootLeather','#534A45'),('PlumSlippers','#AB6679')][i-1]
    foot=[(x,y+.042,0,.074,.129),(x,y+.042,.03,.076,.13)]
    lo(p,foot,SOLE)
    h=[.28,.335,.097][i-1]
    lo(p,[(x,y+.042,.027,.075,.13),(x,y+.041,.068,.075,.124),
          (x,y-.003,.093,.061,.083),(x,y-.022,h,.060,.063)],shoe)
    if i==3:
        for z in (.178,.31):
            lo(p,[(x,y-.019,z,.056,.058),(x,y-.019,z+.018,.057,.059)],('GaiterStripe','#855D67'),6)
        p.ball((x,y+.077,.082),(.059,.024,.02),('SlipperFleece','#E9CBC4'),n=8,rings=3)
    else:
        lo(p,[(x,y-.022,h-.029,.063,.066),(x,y-.022,h+.005,.063,.066)],
           ('FeltBinding','#B59A8A') if i==1 else ('BootBinding','#706152'))
    return p.finish()


def arm(i,s):
    shoulder=(s*.195,-.038,1.132)
    p=Part('Arm_'+('R' if s==1 else 'L'),shoulder)
    y=.091 if s==1 else .077
    lo(p,[(s*.31,y,.8,.048,.052),(s*.304,y-.008,.836,.058,.06),
          (s*.266,-.015,.952,.055,.061),(s*.23,-.039,1.09,.071,.078),
          (s*.207,-.039,1.16,.06,.06),(s*.195,-.039,1.169,.045,.047)],COAT[i],8)
    p.ball((s*.178,-.038,1.133),(.012,.049,.048),BLOOD,n=6,rings=3)
    lo(p,[(s*.314,y+.005,.787,.047,.052),(s*.304,y-.009,.834,.058,.062)],
       FUR if i==2 else TRIM[i],8)
    lo(p,[(s*.337,y+.052,.691,.039,.023),(s*.331,y+.041,.736,.043,.03),
          (s*.315,y+.01,.78,.027,.033),(s*.309,y,.804,.034,.034)],SKIN,7)
    for j in range(4):
        x=s*(.308+.018*j)
        k=.012*abs(j-1)
        mid=(x+s*.007,y+.07,.65+k)
        tip=(x+s*.004,y+.104,.631+k)
        p.rod((x,y+.054,.71+k),mid,.013,.01,SKIN,n=5)
        p.rod(mid,tip,.011,.007,SKIN,n=4)
        p.rod(tip,(x,y+.113,.643+k),.007,0,NAIL,n=4)
    p.rod((s*.3,y+.045,.741),(s*.291,y+.089,.699),.019,.013,SKIN,n=5)
    p.rod((s*.291,y+.089,.699),(s*.306,y+.111,.688),.014,.004,SKIN,n=5)
    return p.finish()


def weapon(i,hand):
    grip=(.333,.172,.695)
    p=Part('Weapon',grip)
    if i==1:
        # Turned handles, bead shoulders and barrel form a single rolling pin.
        wood=('HoneyBirch','#C99157')
        axis=(.75,.60,-.28)
        def pt(t):return tuple(v+t*d for v,d in zip(grip,axis))
        for a,b,ra,rb in [(-.08,-.072,.012,.02),(-.072,.047,.02,.014),(.047,.065,.014,.042),
                           (.065,.081,.042,.047),(.081,.342,.047,.047),(.342,.362,.047,.016),
                           (.362,.425,.016,.02),(.425,.436,.02,.012)]:
            p.rod(pt(a),pt(b),ra,rb,wood,n=10)
    elif i==2:
        wood=('WalkingStick','#81563D')
        pts=[(.307,.13,.664),(.321,.14,.702),(.335,.168,.71),(.353,.20,.701),
             (.359,.211,.676),(.37,.217,.485),(.404,.248,.025)]
        for a,b in zip(pts,pts[1:]):p.rod(a,b,.017,.015,wood,n=7)
        p.rod(pts[-1],(.405,.249,.006),.018,.019,SOLE,n=7)
        p.rod((.36,.211,.65),(.361,.212,.63),.018,.018,BRASS,n=7)
    else:
        cord=('Jute','#DDAD70');cx,cy=.365,.16
        for s in (-1,1):
            pts=[(cx-.104,cy+s*.032,.486),(.317,cy+s*.023,.619),(.333,.174+s*.012,.692),
                 (.361,.176+s*.012,.685),(cx+.104,cy+s*.032,.486)]
            for a,b in zip(pts,pts[1:]):p.rod(a,b,.007,.007,cord,n=4)
        rows=[(.246,.061,.052),(.315,.123,.098),(.41,.124,.097),(.487,.108,.079)]
        count=6
        def point(k,j):
            z,rx,ry=rows[k];a=math.tau*(j+.5*(k%2))/count
            return (cx+rx*math.cos(a),cy+ry*math.sin(a),z)
        for j in range(count):
            for sign in (-1,1):
                path=[point(k,j+((k//2) if sign==1 else -((k+1)//2))) for k in range(4)]
                lo(p,[(x,y,z,.005,.005) for x,y,z in path],cord,3)
            p.rod(point(3,j),point(3,j+1),.006,.006,cord,n=3)
        for j,(dx,dy,z,rx) in enumerate([(-.026,.002,.299,.072),(.054,-.009,.355,.063),
                                         (-.047,-.028,.389,.071),(-.008,.044,.4,.069),(.036,.002,.434,.069)]):
            p.ball((cx+dx,cy+dy,z),(rx,.054,.065),('OchrePotato','#BC8A4E') if j%2 else ('GoldPotato','#D3A866'),n=7,rings=3)
    obj=p.finish(); obj.parent=hand
    obj.location=tuple(v-h for v,h in zip(grip,hand.location))
    return obj


def build(i):
    arms=[arm(i,s) for s in (-1,1)]
    return [torso(i),make_head(i),*arms,leg(i,-1),leg(i,1),weapon(i,arms[1])]


def run():
    for i in (1,2,3):
        reset()
        deliver(f'granny_{i}',build(i))


# The three head sculpts share the clothing module so that standalone exports work.
def make_head(i):
    p = Part('Head',(0,.065,1.245))
    skin=SKIN; blush=('ColdNose','#CB907E'); hair=('SilverHair','#C3C2BB'); shadow=('AshBrow','#686469')
    sclera=('EyeIvory','#FFF0D8'); iris=('PinRed','#B01927'); mouth=('Gape','#351923'); tooth=('CrookedIvory','#E3BE70'); lip=('ChappedLip','#965B60')
    b=p.ball; r=p.rod; L=p.loft
    L([(0,.065,1.239,.038,.039),(0,.065,1.247,.047,.044)],BLOOD,7)
    L([(0,.065,1.246,.045,.042),(0,.073,1.303,.060,.054)],skin,8)
    w=(.103,.114,.100)[i-1]; q=(0,-.006,.005)[i-1]
    L([(q,.082,1.276,.044,.052),(q,.094,1.301,.077,.072),(0,.083,1.35,w,.089),(0,.070,1.418,w*1.06,.098),(0,.060,1.473,w,.089),(0,.055,1.505,.067,.057)],skin,12)
    for s in (-1,1):
        b((s*w,.059,1.367),(.021,.023,.036),blush,7,3)
        b((s*w*.68,.136,1.350),(.029,.020,.022),skin,7,3)
        for j in range(2):
            r((s*.071,.153,1.371-j*.009),(s*.097,.124,1.377-j*.011),.0036,0,blush,4)
        for j in range(2):
            r((s*(w-.008),.052+j*.025,1.457-j*.005),(s*(w+.024-j*.009),.064+j*.03,1.430-j*.015),.013,0,hair,5)
    mw=(.049,.042,.054)[i-1]; mh=(.023,.018,.027)[i-1]; mz=1.319
    b((q,.166,mz),(mw+.007,.014,mh+.006),lip,10,3)
    b((q,.178,mz),(mw,.011,mh),mouth,10,3)
    for j,u in enumerate((-.68,-.14,.42,.73)):
        z=mz+mh*(.70 if abs(u)<.5 else .52)
        r((q+mw*u,.186,z),(q+mw*u+.003*(-1)**j,.189,z-(.016 if j%2==0 else .010)),.0065,.004,tooth,4)
    r((q-.012,.187,mz-mh*.76),(q-.016,.190,mz-mh*.3),.007,.005,tooth,4)
    for s in (-1,1):
        x=s*.049; ez=1.410+(.005*s if i!=2 else 0); sz=(.033,.030,.036)[i-1]
        b((x,.157,ez),(.038,.032,sz),sclera,10,4)
        b((x+.005*(2-i),.187,ez+.003*s),(.008,.005,.009),iris,8,3)
        r((s*.015,.169,ez+.033),(s*.048,.162,ez+.047),.008,.010,shadow,6)
        r((s*.048,.162,ez+.047),(s*.088,.138,ez+.029),.010,.004,shadow,6)
    r((0,.155,1.409),(q*.6,.192,1.359),.013,.019,skin,7)
    b((q*.6,.196,1.358),(.024,.021,.017),blush,8,3)
    if i==1:
        cloth=('BerryKerchief','#A63647'); edge=('KerchiefPrint','#EAB772'); leaf=('PrintLeaf','#708458')
        L([(0,.028,1.307,.069,.045),(0,.027,1.385,.109,.068),(0,.044,1.467,.117,.091),(0,.049,1.491,.110,.099),(0,.045,1.529,.086,.072),(-.009,.040,1.543,.047,.043)],cloth,12)
        for s in (-1,1):
            r((s*.098,.104,1.476),(s*.094,.117,1.375),.021,.018,cloth,6)
            r((s*.094,.117,1.375),(s*.012,.141,1.288),.018,.011,cloth,6)
            for j in range(2):
                u=s*(.067-j*.044); y=.130+j*.012; z=1.493+j*.009
                for dx,dz in ((-.006,0),(.005,.004),(.001,-.006)):
                    b((u+dx,y,z+dz),(.006,.004,.006),edge,5,2)
                b((u+.010,y-.002,z-.008),(.007,.004,.004),leaf,5,2)
        b((.006,.142,1.288),(.019,.017,.015),cloth,7,3)
        for s in (-1,1):r((.006,.136,1.286),(.006+s*.038,.142,1.252+.008*s),.014,.003,cloth,5)
    elif i==2:
        felt=('AubergineBeret','#593E53'); band=('BeretWelt','#392D38'); frame=('Tortoiseshell','#63452C')
        L([(0,.055,1.467,.106,.091),(0,.055,1.484,.110,.094)],band,12)
        L([(0,.055,1.480,.108,.093),(-.017,.048,1.500,.131,.107),(-.024,.043,1.527,.121,.100),(-.030,.043,1.551,.079,.069),(-.034,.040,1.559,.037,.035)],felt,12)
        r((-.035,.041,1.556),(-.045,.039,1.571),.009,.006,band,6)
        for s in (-1,1):
            pts=[]; fs=[]; n=10
            for j in range(n):
                a=j*2*math.pi/n
                for rad,yy in ((1,.193),(1,.181),(.81,.181),(.81,.193)):
                    pts.append((s*.049+.046*rad*math.cos(a),yy,1.411+.040*rad*math.sin(a)))
            for j in range(n):
                for k in range(4):fs.append((4*j+k,4*j+(k+1)%4,4*((j+1)%n)+(k+1)%4,4*((j+1)%n)+k))
            faces=[tuple(reversed(f)) for f in fs]
            p.poly(pts,faces,frame)
            p.poly([(s*.049+(px-s*.049)*.86,py+.0005,1.411+(pz-1.411)*.86) for px,py,pz in pts],faces,('LensEdge','#B7D2CF'))
            r((s*.094,.186,1.410),(s*.117,.061,1.40),.0045,.004,frame,5)
        r((-.013,.186,1.418),(.013,.186,1.418),.005,.005,frame,6)
    else:
        curl=('FoamCoral','#D66668'); cap=('CurlerEnds','#F4AA93'); pin=('CurlerClasp','#815B64')
        b((0,.049,1.473),(.111,.095,.062),hair,10,3)
        for x,y,z,dx,dy,dz in ((0,.125,1.497,.033,0,.004),(-.061,.102,1.502,.025,.009,-.013),(.066,.095,1.500,.019,-.015,.015),(-.097,.043,1.471,0,.032,.011),(.104,.036,1.468,.004,.032,-.009),(-.039,-.013,1.504,.026,-.008,.014),(.042,-.019,1.499,.026,.01,-.014)):
            a=(x-dx,y-dy,z-dz); c=(x+dx,y+dy,z+dz)
            r(a,c,.023,.023,curl,6)
            for s in (-1,1):
                e=(x+s*dx,y+s*dy,z+s*dz); f=(x+s*dx*1.13,y+s*dy*1.13,z+s*dz*1.13)
                r(e,f,.027,.027,cap,6)
            r((a[0],a[1],a[2]+.021),(c[0],c[1],c[2]+.021),.003,.003,pin,4)
    return p.finish()


if __name__=='__main__':
    run()
