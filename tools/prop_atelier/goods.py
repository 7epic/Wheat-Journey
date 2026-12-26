"""Caravan goods and travel equipment. Models used for orthographic bag renders only."""
def cutout(outline,c,thick=.052,y=0,trim=None):
    # Sewn panels, metal forgings, blades. Round over the rim and tint the edge.
    ctr=V((sum(x for x,z in outline)/len(outline),0,sum(z for x,z in outline)/len(outline)))
    rows=[]
    for dist,scale,f in [(thick,.94,.48),(thick*.68,1,.75),(-thick*.58,1,.92),(-thick,.928,1.08)]:
        rows.append([B.pt(ctr.lerp(V((x,0,z)),scale)+Y*(dist+y),c,f) for x,z in outline])
    B.join(rows,caps=True)
    if trim:
        ps=[B.points[k]-Y*.004 for k in rows[-1]]
        tube(ps+[ps[0]],min(.013,thick*.19),trim,6)

def trim_panel(o,w,h,thick,c,trim=None):
    x,y,z=o
    prof=[]
    for sx,sz,start in [(1,-1,-pi/2),(1,1,0),(-1,1,pi/2),(-1,-1,pi)]:
        for k in range(5):
            a=start+k*pi/8
            r=min(w,h)*.107
            prof.append((x+sx*(w*.5-r)+r*cos(a),z+sz*(h*.5-r)+r*sin(a)))
    cutout(prof,c,thick,y,trim)

def disc(x,y,z,r,c):
    tube([(x,y+.013,z),(x,y-.01,z)],r,c,18)
def stud(x,y,z,r=.029):
    disc(x,y,z,r*1.18,'5d2922')
    oval((x,y-.014,z),(r,.015,r),'ffbc56',n=12,m=5)
    oval((x-r*.34,y-.024,z+.31*r),(r*.29,.007,r*.23),'ffe4a5',n=6,m=4)
def buckle(x,y,z,size=1):
    w=.087*size; h=.057*size
    tube([(x+w*s,y,z+h*t) for s,t in [(1,1),(-1,1),(-1,-1),(1,-1),(1,1)]],.015*size,'ffca61')
    tube([(x,y,z-h),(x,y-.012,z+.011)],.011,'ffdd7a')
def knot(o,s=1,clr='b64c28'):
    x,y,z=o
    for j in [-1,1]:
        tube(bez(o,(x+j*s*.235,y,z+.174*s),(x+j*s*.299,y-.079,z-.029*s),o),.025*s,clr)
        tube([o,(x+s*j*.071,y-.016,z-.077*s),(x+j*s*.153,y-.028,z-s*.194)],.026*s,clr)
    oval(o,(.051*s,.043*s,.042*s),clr)
def wooden_bowl():
    lathe((0,0,0),[(.231,0,'784421'),(.245,.028),(.236,.06),(.352,.106),(.469,.241),(.496,.326),(.494,.37,'ffc77f'),(.45,.366,'f5aa52'),(.417,.256),(.2,.086)],'aa552a',32)
    for z,r,c in [(.033,.242,'f9af58'),(.261,.474,'6d3825'),(.334,.492,'6e381e')]:
        ring((0,0,z),r,r,.014,c)
def dried_fruit():
    wooden_bowl()
    for i in range(18):
        v=fan(i,2.618)
        p=v*.318*sqrt((18-i)/18)+Z*(.312+i*.012)
        if i%3==0:
            ring(p,.147,.118,.047,'ea7621',Z+v*U(.1,1.22),16)
            ring(p+Z*.023,.14,.121,.035,'ffca61',Z+v*.431,16)
        else:
            oval(p,(.118,.097,.105),random.choice(['7a3a55','b14334','9e3828']),Z+v,n=12,m=7,warp=.323,tip=.31)
def bread(p,r,axis=Z):
    d=unit(axis); v=around(d); a=d.cross(v); p=V(p)
    oval(p,(r,r*.665,r*.532),['ad5229','f3a235'],d,n=23,m=10,warp=.06)
    for i in range(-1,2):
        m=p+i*.413*r*v
        tube([m+a*r*t+v*r*t*.364+d*r*(.549-.049*abs(i)-t*t*.716) for t in [-.412,-.217,0,.182,.423]],
            [r*.012,r*.056,r*.071,r*.052,r*.004],'ffe2a1')
def picnic():
    wooden_bowl()
    for i in range(10):
        v=fan(i,10)
        leaf((0,0,.233),v*.502+Z*U(.319,.462),.121,random.choice(['779b34','5a9134']),.138,normal=Z)
    bread((-.074,.09,.428),.392,(.011,-.36,1))
    for i in range(3):
        berry((.262-i*.183,-.181,.401-i*.032),.121,['cb3120','e24022','f47d24'][i])

def cake():
    for z in [.097,.219,.345]:
        oval((0,0,z),(.421,.398,.106),['9b4723','fcc064'],n=23,m=8,warp=.047)
        ring((0,0,z+.014),.412,.392,.015,'ffdd88')
    for i in range(26):
        v=fan(i,2.618)
        oval(v*(.318*sqrt(i/26))+Z*(.445-.03*i/26),(.016,.012,.032),'a05720',v,n=6,m=4)
    for j in range(4):
        for s in (-1,1):
            drop((.09*s,j*.105-.179,.436),(.0,j*.105-.246,.446),.029,'ffed8e')
def soup():
    lathe((0,0,0),[(.261,.01),(.304,.05),(.42,.242),(.412,.39),(.359,.464),(.386,.512,'ffd477'),(.32,.512),(.32,.433)],'ac4925',28)
    for h in [.327,.356,.479]: ring((0,0,h),.416 if h<.46 else .374,.416 if h<.46 else .374,.015,'f2bf61')
    for s in [-1,1]:
        ring((s*.411,0,.381),.111,.094,.046,'b65b31',Y)
    oval((0,0,.463),(.351,.351,.034),'f39d35',n=26,m=6)
    for i in range(12):
        v=fan(i,2.618)
        p=v*.277*sqrt(i/12)+Z*.507
        if i%3==0:
            oval(p,(.11,.08,.061),'a74118',n=12,m=6)
            tube([p,p+v*.072+Z*.078],[.039,.029],'ffe9b0')
        else:
            oval(p,(.041,.029,.054),random.choice(['6b9631','ee5520','528337']),v,n=6,m=5,flat=True)
    tube([(.123,.137,.411),(.362,.324,.773),(.471,.43,.947)],[.023,.034,.049],'a4531d')
    oval((.138,.161,.51),(.117,.116,.043),'804420',(-.351,-.14,1))
def tart():
    lathe((0,0,0),[(.339,.02,'8d3f22'),(.371,.061),(.423,.196),(.409,.237,'ffe89b'),(.332,.196)],'db761d',27,wob=.076)
    for i in range(20):
        v=fan(i,20)
        drop(v*.41+Z*.248,v*.371+Z*.057,.053,'faaf43',n=7,m=5)
    oval((0,0,.229),(.352,.339,.076),'fff0c0')
    for i in range(7):
        v=fan(i,7)
        berry(v*.207+Z*.316,.112,['cf1926','eb3f37','f6940e'][i%3])
    for s in [-1,1]:
        leaf((0,0,.38),(.157*s,.037,.539),.078,'67a735',.029)
    for j in range(2):
        tube([(-.329+.66*i/15,.109*cos(1.47*i)+j*.133-.122,.444-.042*((i-8)/8)**2) for i in range(16)],.013,'ffbd30',6)
def cloth():
    for i,(z,c) in enumerate([(.125,'234763'),(.293,'3b8190'),(.46,'83bbba')]):
        j=len(B.points)
        trim_panel((0,0,z),.87,.205,.242,c,mix(c,'ffed9c',.533))
        for x in range(19):
            tube([(-.36+x*.04,-.246,z-.052),(-.34+x*.04,-.246,z-.052)],.005,'ffe9bc',4)
        B.transform(j,rot(Z,(i-1)*.06))
    for x in [-.044,0,.044]:
        tube([(x,y,z) for y,z in [(.207,.006),(-.212,.006),(-.272,.087),(-.265,.496),(-.21,.582),(.207,.582),(.269,.497),(.258,.084),(.204,.012)]],.024,'ba663c')
    knot((0,-.266,.388),.85,'ffbc6e')
def twine():
    for i in range(8):
        r=.321-.054*cos(i*.902)
        ring((0,0,.042+i*.056),r,r,.046,['cea05a','ddac67'][i%2],n=34)
        for j in range(33):
            v=fan(j+i*.167,33); q=v*r+Z*(.04+i*.056)
            tube([q+v*.042-(Z+v.cross(Z)*.59)*.028,q+v*.047+(Z+v.cross(Z)*.59)*.031],.006,'9f582d',5)
    for i in range(4):
        x=i*.043-.066
        ring((x,-.307,.249),.123,.279,.022,'85502d',X)
    tube(bez((.31,.177,.08),(.476,-.324,.021),(.266,-.533,.055),(.097,-.46,.043)),.031,'edbc79')

def book(k):
    c={'B02':'398487','B03':'593324','C07':'a63b24'}[k]
    trim_panel((0,0,.506),.706,.913,.093,'f5d187')
    for i in range(7):
        y=-.084+i*.027
        tube([(.346,y,.098),(.351,y,.932)],.006,'c3874c',5)
    for y in [-.104,.107]:
        trim_panel((0,y,.512),.776,.997,.029,c,'df9b46')
    tube([(-.362,0,.018),(-.362,0,1.012)],.132,c,18)
    for h in [.108,.191,.822,.916]:
        ring((-.362,0,h),.131,.131,.019,'e8a647')
    trim_panel((.058,-.138,.512),.482,.663,.009,tint(c,.67),'fad77f')
    if k=='C07':
        j=len(B.points); maple()
        B.transform(j,rot(X,.46)@Matrix.Scale(.556,3),delta=(.064,-.171,.277))
    elif k=='B03':
        j=len(B.points); feather((.226,0,.136),.622,-.56)
        B.transform(j,rot(X,.327),delta=(0,-.18,.139))
        tube([(.233,0,.209),(.233,0,.002),(.211,-.03,-.166)],[.029,.031,.018],'bf291b')
    else:
        stud(.065,-.169,.51,.087)
        ring((.066,-.157,.511),.152,.152,.012,'f5c674',Y)
    if k!='C07':
        trim_panel((.338,-.141,.504),.183,.12,.029,'8d4228')
        stud(.306,-.176,.501,.031)
def carved():
    # Small carved owl with layered wooden wing feathers.
    lathe((0,0,0),[(.262,.01),(.299,.041,'b46a32'),(.283,.092)],'6b3021')
    oval((0,0,.398),(.299,.212,.341),['764321','d6863b'],n=15,m=9,flat=True)
    oval((0,0,.712),(.317,.246,.223),'b4672b',n=16,m=10,flat=True)
    for s in [-1,1]:
        drop((s*.147,0,.734),(s*.286,0,.998),.104,'89401d',flat=True)
        for i in range(4):
            drop((s*(.192+.023*i),-.141,.491),(s*.207,-.071+i*.041,.127),.068,['ad5525','683422'],flat=True,n=7,m=4)
        disc(s*.117,-.222,.747,.124,'ffd887')
        ring((s*.117,-.246,.747),.107,.104,.017,'77341b',Y)
        disc(s*.117,-.251,.748,.063,'331b1d')
        disc(s*.117-.02,-.276,.767,.016,'ffdf99')
        oval((s*.092,-.123,.127),(.081,.078,.047),'f3a135',flat=True)
    drop((0,-.217,.702),(0,-.301,.544),.056,'ffb82b',flat=True,n=6,m=4)
    for i in range(3):
        h=.47-i*.096
        tube([(-.093,-.212,h),(0,-.218,h-.058),(.093,-.212,h)],.017,'f1aa53',5)

def wreath():
    for i in range(3): ring((0,0,i*.033),.359-i*.022,.363-i*.021,.031,'725128',n=36)
    for i in range(28):
        v=fan(i,28); p=v*.337+Z*.086
        leaf(p,p+v.cross(Z)*.155+v*(.08 if i%2 else -.084),.052,random.choice(['477230','83a131','588445']),.029,Z,False)
        if i%2==0:
            blossom(p+Z*.06,U(.069,.107),random.choice(['ff6371','ffe892','fffce1','fb7251']),Z+v*.38,7)

def woven(basket=False):
    if basket:
        lathe((0,0,0),[(.231,.0),(.374,.292),(.376,.402),(.321,.393),(.234,.084)],'b66b2c',24)
        tube([(.347*cos(pi*j/32),0,.341+.486*sin(pi*j/32)) for j in range(33)],.041,'ce9043')
        tube([(.327*cos(pi*j/32),-.027,.341+.459*sin(pi*j/32)) for j in range(33)],.015,'844328')
    for i in range(11):
        r=(.267+.011*i) if basket else (.303-.072*cos(i*.596))
        for h in [0,.014]:
            pts=[fan(j,48)*(r+.015*cos(j*pi/2+i*pi))+Z*(.031+.034*i+h) for j in range(49)]
            tube(pts,.019,['df973d','eeb657','c5853b'][i%3],5)
    for i in range(12):
        v=fan(i,12)
        tube([v*((.267+.011*j) if basket else (.303-.072*cos(j*.596)))+Z*(.026+.034*j) for j in range(12)],.021,'88532a',6)
    if not basket:
        oval((0,0,.336),(.227,.227,.111),'a45928')
        for j in range(6): ring((0,0,.391+j*.014),.249-.035*j,.249-.035*j,.024,'dda251')
        blossom((0,-.361,.23),.173,'f47947')
    else:
        ring((0,0,.406),.379,.379,.03,'e7bd5e')
        knot((0,-.396,.401),.702,'467560')
def ceramic():
    lathe((0,0,0),[(.216,0,'6c251a'),(.26,.042,'a74925'),(.27,.098),(.31,.524),(.316,.586,'ffc983'),(.28,.59,'784135'),(.265,.522,'34706b'),(.228,.118,'1f5052')],'47938c',28)
    ring((.306,0,.331),.174,.188,.049,'90412b',Y)
    for z in [.132,.168,.505]: ring((0,0,z),.263+.084*z,.263+.084*z,.012,'ffe299')
    for i in range(12):
        v=fan(i,12)
        drop(v*.289+Z*.211,v*.301+v.cross(Z)*.078+Z*.386,.028,'ffe4a2',n=7,m=4)
def rabbit():
    oval((0,0,.359),(.217,.169,.246),'cc9267',warp=.063)
    oval((0,0,.661),(.248,.211,.194),'f5d797',warp=.086)
    for s in [-1,1]:
        oval((s*.159,.047,.926),(.083,.069,.212),'edca8e',(.27*s,0,1))
        oval((s*.157,-.013,.926),(.046,.027,.152),'ee8975',(.27*s,0,1))
        oval((s*.138,-.051,.149),(.111,.127,.142),'e7b980',warp=.096)
        oval((s*.229,-.069,.372),(.075,.082,.147),'f3c68f',(-.536*s,0,1))
        disc(s*.088,-.195,.677,.027,'362123')
        disc(s*.092-.005,-.204,.686,.008,'fff2bc')
        tube([(0,-.222,.619),(s*.028,-.214,.591),(s*.049,-.21,.607)],.006,'7d3525',5)
    oval((0,-.214,.632),(.033,.018,.022),'975042')
    ring((0,0,.498),.173,.149,.042,'af3432')
    knot((0,-.189,.489),.667,'d94739')
    stud(0,-.176,.309,.028)


def goods(k):
    if k=='W05': dried_fruit(); return 0,42,-19
    if k=='W06': picnic(); return 0,39,11
    if k=='W07': flask(True); return 0,21,-16
    if k=='W10': cake(); return 0,29,9
    if k=='W11': soup(); return 0,26,-6
    if k=='W12': tart(); return 0,31,16
    if k=='M07': cloth(); return 0,23,21
    if k=='M08': twine(); return 0,32,-21
    if k in ('B02','B03','C07'): book(k); return 0,23,26
    if k=='C01': carved(); return 0,14,14
    if k=='C02': wreath(); return 0,65,-16
    if k=='C03': woven(); return 0,21,12
    if k=='C04': woven(True); return 0,22,17
    if k=='C05':
        sack('796095')
        for i in range(3):
            end=V((.13*(i-1),-.279,.486))
            tube([(0,-.318,.137),end],.011,'83ad68')
            for j in range(4):
                for f in [1,-1]:
                    a=end-Z*.046*j
                    drop(a,a+V((.041*f,-.029,.047)),.018,'f6c4ff')
        knot((0,-.232,.644),.68,'ffbd71')
        return 0,12,8
    if k=='C06':
        trim_panel((0,0,.488),.376,.876,.019,'e7be79','a9512c')
        ring((0,-.019,.859),.035,.035,.014,'ad5622',Y)
        tube(bez((0,-.019,.862),(-.3,-.01,1.243),(.364,.044,1.151),(.381,.029,.922)),.019,'cc3d28')
        for i in range(6):
            drop((.381,.029,.927),(.377+U(-.076,.074),0,.759),.021,'b22922')
        tube([(-.06,-.038,.164),(.07,-.038,.624)],.012,'557837')
        blossom((.041,-.064,.624),.131,'d34237',-Y)
        leaf((-.007,-.043,.333),(-.137,-.045,.496),.05,'739043',.014)
        return 0,15,-8
    if k=='C08':
        ears()
        for x in [-.243,.214]:
            tube([(0,0,.216),(x,-.1,.512)],.014,'56753b')
            blossom((x,-.105,.51),.125,'ffedc1')
        cutout([(-.07,.133),(-.23,.523),(-.03,.406),(.27,.482),(.074,.125)],'c58147',.015,-.113,'f2ca75')
        knot((0,-.17,.229),.815,'b32e31')
        return 0,16,-9
    if k=='C09': ceramic(); return 0,27,14
    if k=='C10':
        shell()
        B.transform(0,rot(X,-1.52)@Matrix.Scale(.637,3),delta=(0,0,.634))
        ring((0,0,.81),.162,.214,.022,'96582a',Y)
        for i in range(7):
            a=4.71+(i-3)*.418
            oval((.162*cos(a),-.017,.805+.214*sin(a)),(.041,)*3,['1b7f86','f0a749'][i%2])
        return 0,12,-17
    if k=='C11':
        ring((0,0,.78),.261,.261,.029,'daa550')
        for i in range(6):
            v=fan(i,6)*.247
            tube([Z*1.106,v+Z*.779,v+Z*.55],.009,'7f4823',5)
            n=3+i%3
            a=v+Z*.667; b=v+Z*(.013*n+.13*sin(1.166*i)+.14)
            tube([b,a],.043,['bd7134','edac58'][i%2],12)
            for p in [a-Z*.044,b+Z*.05]: ring(p,.044,.044,.009,'674022')
        tube([(0,0,.179),(0,0,1.13)],.014,'6c2a23')
        oval((0,0,.224),(.078,.071,.087),'3a8d7a')
        drop((0,0,.196),(.041,0,-.107),.033,'d1322a')
        return 0,12,-8
    if k=='C12': rabbit(); return 0,13,12
    return outfitter(k)
