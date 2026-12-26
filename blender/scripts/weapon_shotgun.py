"""A walnut-and-blue-steel pump shotgun, exterior game mesh only."""
from pathlib import Path
import sys

sys.path.insert(0,str(Path(__file__).resolve().parent))
import common_weapons as w


def build():
    w.begin()
    # Sweeping comb, narrow wrist and flared shoulder pad.
    w.profile([(-.354,.034),(-.307,.044),(-.137,.041),(-.095,.024),(-.045,.047),(.017,.056),(.029,.019),(-.015,-.045),(-.057,-.047),(-.093,-.014),(-.150,-.023),(-.343,-.091)],.044,'wood',bevel=.005)
    w.profile([(-.367,.030),(-.352,.035),(-.340,-.090),(-.356,-.093)],.049,'rubber',bevel=.003)
    for sign in (-1,1):
        for y,z in ((-.326,.012),(-.299,-.013)):
            w.profile([(y,z),(y+.059,z+.010),(y+.131,z+.009),(y+.084,z+.004)],.001,'grain',x=sign*.0221)
    receiver=w.profile([(-.019,.084),(.153,.084),(.179,.070),(.177,.029),(.147,.014),(.026,.014),(-.019,.035)],.054,'steel',bevel=.004)
    # The loading port: the cartridge goes up into it and forward into the tube.
    w.pocket(receiver,.079,.1495,-.01,.046,.030)
    w.profile([(.066,.069),(.150,.069),(.159,.061),(.153,.044),(.066,.044),(.061,.051)],.002,'dark',x=.0273)
    w.profile([(.079,.064),(.144,.064),(.148,.060),(.142,.052),(.077,.052)],.002,'silver',x=.0285)
    w.rod((0,.15,.066),(0,.633,.066),.015,'steel',12,.0125)
    w.rod((0,.15,.032),(0,.470,.032),.0135,'dark',10)
    w.rod((0,.46,.032),(0,.478,.032),.0155,'edge',10)
    w.rod((0,.625,.066),(0,.633,.066),.013,'edge',12)
    w.rod((0,.633,.066),(0,.6334,.066),.009,'dark',12)
    w.box((0,.603,.081),(.007,.016,.007),'brass',.001)
    # Open negative space under the receiver.
    for a,b in [((.006,.016),(.023,-.020)),((.023,-.020),(.059,-.020)),((.059,-.020),(.073,.018))]:
        w.rod((0,*a),(0,*b),.004,'dark',6)
    w.part('Body')
    # Faceted fore-end, with a repeating scallop rather than applied stripes.
    ys=[(.205,.78),(.212,.96),(.220,1)]
    for i in range(7):
        y=.230+i*.019; ys.extend([(y,1),(y+.003,.91),(y+.007,.91),(y+.010,1)])
    ys.extend([(.369,.98),(.377,.79)])
    ring=[(-.024,.045),(-.017,.050),(.017,.050),(.024,.045),(.026,.023),(.021,.007),(.013,.001),(-.013,.001),(-.021,.007),(-.026,.023)]
    verts=[(x*k,y,.028+(z-.028)*k) for y,k in ys for x,z in ring]; n=len(ring); end=len(verts)-n
    faces=[tuple(range(n)),tuple(range(end,end+n))]+[(j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i) for j in range(len(ys)-1) for i in range(n)]
    w.mesh(verts,faces,'grain'); w.part('Pump',(0,.291,.026))
    # A 12-gauge cartridge, its brass at the origin, the nose along +Y.
    w.rod((0,0,0),(0,.0035,0),.0108,'brass',10); w.rod((0,.0035,0),(0,.018,0),.0098,'brass',10)
    w.rod((0,.018,0),(0,.058,0),.0094,'shell',10); w.rod((0,.058,0),(0,.062,0),.0094,'shell',10,.0062)
    w.part('Shell')
    w.hands((0,0,0),(0,.280,.020)); w.finish('shotgun',(0,.6334,.066))


if __name__=='__main__': build()
