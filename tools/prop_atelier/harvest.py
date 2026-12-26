"""Botanical specimens, forest finds and three harvesting stations."""
def fan(i,n):
    a=tau*i/n
    return V((cos(a),sin(a),0))
def acorn(o,s,turn):
    j=len(B.points)
    lathe((0,0,0),[(.016,0,'492228'),(.13,.045,'a84920'),(.217,.169),(.227,.285,'da8036'),(.186,.38)],'c0662b',16,wob=.037)
    lathe((0,0,0),[(.236,.28),(.247,.324,'804321'),(.191,.413,'ac723b'),(.069,.449)],'5d301e',16,wob=.042)
    ring((0,0,.295),.24,.24,.017,'663923')
    for r in range(3):
        for i in range(14):
            v=fan(i+r*.52,14)
            drop(v*(.239-r*.024)+Z*(.316+r*.038),v*(.221-r*.033)+Z*(.381+r*.039),.046,random.choice(['8d5128','aa7533','754830']),n=5,m=4)
    tube([(0,0,.426),(-.016,0,.497),(.037,.01,.548)],[.039,.026,.016],'62412b')
    tube([(-.091,-.092,.04),(-.12,-.18,.153),(-.111,-.193,.26)],[.003,.014,.004],'fbb057')
    B.transform(j,rot(Y,turn)@Matrix.Scale(s,3),delta=o)

def sack(c='c59356',grain=False):
    lathe((0,0,0),[(.24,.02,'654128'),(.319,.057),(.362,.165),(.361,.348),(.29,.548),(.215,.625),(.219,.706),(.287,.78)],c,23,.84,.118)
    for i in range(13):
        v=fan(i,13); v.y*=.83
        tube([v*.323+Z*.102,v*.364+Z*.348,v*.229+Z*.615,v*.211+Z*.68,v*.292+Z*.77],
             [.003,.021,.012,.03,.002],tint(c,U(.54,1.09)),6)
    ring((0,0,.78),.284,.242,.031,mix(c,'fff2ae',.37))
    tie(.601,.252,'783924')
    if grain:
        oval((0,0,.78),(.25,.214,.074),'cf8123')
        for i in range(64):
            v=fan(i,2.618)*(.231*sqrt(i/64)); v.y*=.88
            oval(v+Z*(.865-.063*i/64),(.02,.026,.046),random.choice(['ffd25d','f6aa39','ffe496']),fan(i,5)+Z*U(.2,.67),n=7,m=4,tip=.28)
        tube([(0,-.321,.123),(.0,-.342,.32),(.012,-.337,.439)],.009,'723320')
        for i in range(4):
            for s in (-1,1):
                drop((0,-.344,.226+i*.053),(s*.076,-.331,.29+i*.056),.02,'7c391e',n=6,m=4)

def porcini(o,s,lean):
    j=len(B.points)
    lathe((0,0,0),[(.13,.02,'b97941'),(.174,.079,'f4daa4'),(.152,.214),(.103,.342),(.093,.465,'b26a3d')],'fee3b9',16,wob=.084)
    for i in range(11):
        v=fan(i,11)
        tube([v*.146+Z*.041,v*.173+Z*.113,v*.109+Z*.33],[.002,.009,.001],'d59b69',5)
    lathe((0,0,0),[(.09,.368,'b98143'),(.244,.346,'ffe5ad'),(.335,.386,'fbc873'),(.349,.424,'a93c1c'),
         (.29,.535),(.182,.617,'ea7a2e'),(.068,.641,'f1a04b')],'bf481c',23,1,.068)
    for i in range(20):
        v=fan(i,20)
        tube([v*.131+Z*.357,v*.223+Z*.342,v*.31+Z*.377],[.012,.013,.003],'fff0be',5)
    for i in range(9):
        a=U(-2,2); v=fan(a,4)
        oval(v*.225+Z*.578,(U(.013,.034),.026,.023),'fdb765',Z+v*.6,n=7,m=4)
    B.transform(j,rot(Y,lean)@Matrix.Scale(s,3),delta=o)

def honey():
    lathe((0,0,0),[(.212,.024,'7c3518'),(.302,.046,'ffb923'),(.338,.129,'fb9322'),(.338,.417,'b94d09'),
        (.315,.516,'e47b0c'),(.243,.577,'ffc33d'),(.221,.647),(.266,.666),(.25,.712)],'a54a13',24)
    ring((0,0,.08),.317,.317,.015,'ffbe3e')
    for z in [.21,.42]: ring((0,0,z),.341,.341,.013,'532726')
    lathe((0,0,0),[(.345,.22),(.345,.413)],'ffeaaa',32)
    for x,z in [(-.074,.315),(.053,.315),(0,.39)]:
        tube([(x,-.337,z),(x,-.354,z)],.064,'af591d',6)
        tube([(x,-.352,z),(x,-.36,z)],.044,'ffb613',6)
    lathe((0,0,0),[(.337,.565,'ab3420'),(.269,.646,'f44630'),(.295,.704,'ce3921'),(.246,.742,'f36237')],'d34526',32,1,.057)
    ring((0,0,.652),.292,.292,.022,'ffe590')
    for i in range(16):
        v=fan(i,16)
        tube([v*.217+Z*.739,v*.291+Z*.696],[.006,.014],'ffc69a',5)
    for i in range(3):
        drop((.10+i*.051,-.297,.544),(.12+i*.045,-.279,.635),.034,'ffb815')
    tube([(-.29,-.171,.423),(-.289,-.175,.477),(-.211,-.181,.556)],[.003,.02,.005],'ffde78')

def blossom(p,r,c,normal=(0,-1,.63),petals=8):
    d=unit(normal); p=V(p); a=around(d); b=d.cross(a)
    for j in range(petals):
        t=tau*j/petals; v=cos(t)*a+sin(t)*b
        oval(p+v*r*.534+d*.065*r,(r*.243,r*.148,r*.493),[mix(c,'ea9134',.33),c],v+d*U(-.25,.29),n=7,m=5,tip=-.2,twist=.13)
    oval(p+d*r*.156,(r*.314,r*.31,r*.226),'ffb925',d,n=10,m=5,warp=.14)
    for j in range(6):
        v=cos(j*1.047)*a+sin(j*1.047)*b
        oval(p+(d*.312+v*.176)*r,(r*.052,)*3,'ffe886',n=5,m=3)
def bouquet(kind):
    stems=[(-.255,.031,.562),(.228,.102,.67),(-.06,.096,.839),(.052,-.027,.486)]
    for j,(x,y,z) in enumerate(stems):
        p=V((x,y,z))
        tube([(-x*.3,0,.01),(x*.157,y*.12,.247),(x*.75,y,.433),p],[.018,.014,.014,.01],['476532','729234','88ae48','447137'])
        for i in range(2 if kind!='P02' else 4):
            s=(-1)**(i+j)
            a=V((x*.157,y*.12,.247)).lerp(p,.15+i*.187)
            leaf(a,a+V((s*.172,-.014,.18)),.063 if kind!='P05' else .023,random.choice(['498546','739b40','97ad33']),.046,serrate=.118)
        if kind=='P01':
            blossom(p,[.151,.139,.139,.101][j],['fff7df','ff5453','fff8df','ffd64c'][j],(x,-1,.48+U(-.12,.43)))
        if kind=='P02':
            leaf(p-Z*.075,p+V((.046,-.025,.138)),.07,'65b960',.05,serrate=.24)
        if kind=='P05':
            for i in range(7):
                a=p+V((x*.23,0,.24))*(i/7)
                for k in range(3):
                    v=fan(k+i*.44,3)
                    drop(a-Z*.029,a+v*(.061-i*.005)+Z*.054,.026,['643c90',random.choice(['c1a0ef','895dbd','a481ef'])],n=6,m=4)
            drop(p+Z*.173,p+V((.04,0,.269)),.026,'cf9eff')
    tie(.193,.098,'ae4c30' if kind!='P05' else 'e9bf6f')

def pinecone():
    oval((0,0,.337),(.205,.205,.346),'583120',tip=.32)
    for j in range(8):
        r=.142+.144*sin((j+1)*pi/9)-j*.008
        for k in range(9):
            d=fan(k+j*.51,9)
            v=d.cross(Z)
            o=Z*(.033+j*.078)
            rows=[]
            for dist,z,w,c in [(.04,0,.036,'442220'),(r*.82,.056,r*.35,'723921'),(r,.122,r*.336,'b56030'),(r*.96,.154,r*.2,'f4b361'),(r*.717,.136,.027,'8a4c26')]:
                rows.append([B.pt(o+d*(dist-abs(t)*.014)+v*w*t+Z*(z-.022*abs(t)),c,1-.3*abs(t)) for t in (-1,0,1)])
            B.join(rows,False)
    tube([(0,0,0),(.01,0,.12)],[.044,.032],'78401e')
    oval((0,0,.696),(.067,.072,.068),'d28945',warp=.28)

def reeds():
    for i,(x,y,h) in enumerate([(-.122,.015,.92),(.016,.037,1.04),(.146,.012,.83),(-.067,-.052,.771)]):
        p=V((x,y,h)); d=unit((x*.84,0,1))
        tube([(x*.21,y,.006),(x*.44,y,.505),p,p+d*.09],[.014,.013,.011,.003],['697827','a7a032','ffca58','fee297'])
        drop(p-d*.245,p+d*.087,.039,['9e5828','ffe6ab'],n=10,m=7)
        for s in (-1,1):
            leaf((x*.21,y,.04),(x+s*.149,y+U(-.084,.085),U(.43,.756)),.024,['557632','e7be48'],U(.038,.13),vein=False,normal=(s,-.46,.4))
        for j in range(26):
            v=fan(j,2.618)
            a=p-d*(.009*j)
            q=a+d*U(.063,.168)+v*U(.037,.082)
            drop(a,q,.016,['c07932',random.choice(['ffe8ae','ffd784','ead19e'])],n=6,m=4)
            tube([q-d*.032,q+d*.027],[.003,.0006],'ffefc4',4)
def clover():
    tube(bez((-.231,0,.027),(-.05,-.073,.12),(-.115,.036,.31),(0,0,.385)),[.019]*15,'54941f')
    mid=V((0,0,.385)); d=unit((0,-1,.76))
    for i in range(3):
        a=i*tau/3
        v=rot(d,a)@unit((.01,.76,1)); u=d.cross(v)
        for s in [-1,1]:
            drop(mid+v*.355+u*.065*s,mid,.119,['84c544','247344'],n=12,m=7)
        tube([mid,mid+d*.122+v*.21,mid+v*.297],[.005,.008,.003],'d1e479',6)
        tube([mid+v*.201-u*.132+d*.086,mid+v*.16+d*.125,mid+v*.201+u*.132+d*.086],[.004,.014,.006],'e0e983',6)

def maple():
    mid=V((0,0,.266)); d=unit((0,-1,.51)); u=unit((0,.51,1))
    tube([(-.091,.012,.0),(-.024,-.018,.151),mid],[.013,.015,.023],'813321')
    row=[]
    for i,(angle,l) in enumerate([(-127,.255),(-79,.437),(-41,.459),(0,.557),(41,.459),(79,.437),(127,.255)]):
        v=rot(d,math.radians(angle))@u; a=d.cross(v)
        pts=[]
        for r,w in [(.34,-.15),(.58,-.26),(.54,-.155),(.804,-.174),(.724,-.083),(1,0),(.724,.083),(.804,.174),(.54,.155),(.58,.26),(.34,.15)]:
            pts.append(mid+l*(v*r+a*w)+d*(.032*sin(3*r)+.019*sin(i)))
        row+=pts
        tube([mid+d*.026,mid+v*l*.43+d*.057,mid+v*l*.916+d*.019],[.011,.007,.001],'ffb038',5)
    core=B.pt(mid+d*.026,'94212c'); rings=[]
    for t,c in [(.43,'c82b1c'),(.81,'f24313'),(1,'ff9421')]:
        rings.append([B.pt(mid.lerp(p,t)+d*(.034*(1-t)),c,U(.65,1.08)) for p in row])
    for k in range(len(row)):
        B.face([core,rings[0][k-1],rings[0][k]])
    B.join(rings)

def cotton():
    for j,(x,y,z,r) in enumerate([(-.198,.02,.474,.177),(.164,.052,.718,.216),(.197,-.128,.342,.172)]):
        p=V((x,y,z))
        tube([(-.071,.027,.01),(0,.01,.236),p-Z*.087],[.026,.022,.018],'784126')
        for i in range(5):
            v=fan(i+j*.44,5)
            leaf(p-Z*r*.71,p+v*r*1.32+Z*r*.251,r*.37,['66442b','8c6a2f'],.018,vein=False)
            oval(p+v*.46*r+Z*.185*r,(r*.61,r*.556,r*.692),['d3b995','fff9d8'],n=10,m=6,warp=.19)
        oval(p+Z*.52*r,(r*.66,r*.63,r*.56),'fffadf',n=11,m=6,warp=.2)
    leaf((0,0,.219),(-.306,.014,.141),.093,'829443')
def needles():
    for i,(x,y,z) in enumerate([(-.07,0,.809),(.302,.08,.56),(-.34,.04,.486)]):
        end=V((x,y,z))
        tube([(0,0,.0),(.004,.012,.266),end],[.027,.022,.013],'874524')
        for j in range(39):
            a=V((.004,.012,.266)).lerp(end,j/39)
            q=a+fan(j,2.618)*U(.091,.185)+Z*U(.088,.183)
            tube([a,(a+q)*.5+Z*.035,q],[.008,.013,.001],['214e39',random.choice(['368043','467333','6f8a29']),'a7bf4e'],4)


def fibers():
    for i in range(58):
        d=fan(i,2.618)*U(.04,.172)
        pts=[V((x,0,.22))+d*(.47+abs(x)*1.65)+Z*(.059*sin(x*6+i*.15)+U(-.021,.021)) for x in [-U(.37,.48),-.28,-.13,.02,.153,.289,U(.37,.471)]]
        tube(pts,[.003,.019,.024,.019,.022,.016,.001],random.choice(['cf9242','b58743','f4cc7c','e4a85b','ffe3a2','ad7935']),5)
    for x in [-.156,.151]:
        for dx in [-.017,.011]:
            ring((x+dx,0,.224),.149,.141,.019,'46784b',X)
def hide():
    # undulating cut leather and a turned-over lip
    rows=[]
    for i in range(12):
        u=i/11; y=(u-.5)*.644
        a=.441+.044*cos(5*pi*u)-.067*sin(pi*u)
        row=[]
        for j in range(14):
            v=j/13; x=(v*2-1)*a
            z=.051+.036*sin(x*13+u*2)+.026*cos(y*9)+.082*abs(x)+.216*max(0,u-.54)
            row.append(B.pt((x,y+.033*sin(x*16-u),z),'b45727',U(.75,1.14)))
        rows.append(row)
    B.join(rows,False)
    for row in [rows[0],rows[-1],[r[0] for r in rows],[r[-1] for r in rows]]:
        tube([B.points[k] for k in row],.015,'e69a46',5)
    for j in range(2):
        pts=[]
        for k in range(27):
            a=k*.431
            r=.137-.0038*k
            pts.append(V(((j-.5)*.944,.241+r*cos(a),.238+r*sin(a))))
        if not j:
            ends=pts
        else:
            B.join([[B.pt(p,'dd8141',.75+.19*cos(i*.47)),B.pt(q,'a74f2a')] for i,(p,q) in enumerate(zip(ends,pts))],False)
        tube(pts,.015,'f3ad62',5)
    for x in [-.253,.251]:
        ring((x,.218,.229),.16,.154,.019,'5c2b23',X)
    for row in rows[1:9]:
        for k in [1,-2]:
            p=B.points[row[k]]
            oval(p+Z*.002,(.018,.015,.008),'4a2920',n=6,m=4)
def feather(p=(0,0,.016),s=1,angle=-.32):
    j=len(B.points)
    def stem(t): return V((.133*t*t,-.067*sin(t*pi),t))
    tube([stem(i/20) for i in range(21)],[.019-.016*i/20 for i in range(21)],'ffe6b3',7)
    for side in (-1,1):
        rows=[]
        for i in range(37):
            t=i/36; w=max(.003,sin(t*pi)**.7)*(.135+.035*side)
            if i in ([10,11,26,31] if side==1 else [5,16,29]): w*=.32
            a=stem(.184+t*.816)
            v=V((side*w,w*.41,w*.873))
            c='365778' if i>=27 else ('ba8443' if i in [18,19,24,25] else 'f8e3b4')
            rows.append([B.pt(a+v*k,c,1.12-.35*k+.12*sin(i*3.142/2)) for k in [0,.42,1]])
            if i%3==0: tube([a-Y*.009,a+v*.897],[.005,.001],'fff6c6' if i<25 else '547c8a',4)
        B.join(rows,False)
    B.transform(j,rot(Y,angle)@rot(X,-.32)@Matrix.Scale(s,3),delta=p)
def shell():
    rows=[]
    for i in range(12):
        t=i/11; row=[]
        for j in range(53):
            a=(j/52-.5)*2.13
            r=.084+.696*t+.033*cos(j*pi/2)*t
            z=.029+.201*sin(t*2.62)*cos(a*1.27)+.027*t*cos(j*pi/2)
            c=['c26046','ec8b6b','ffc793','f3b795','ffedd4'][min(4,i//2)]
            row.append(B.pt((r*sin(a),r*cos(a),z),c,.9+.146*cos(j*pi/2)))
        rows.append(row)
    B.join(rows,False)
    for j in range(0,53,4):
        tube([B.points[r[j]] for r in rows],.011,'fff0c5',6)
    tube([B.points[k] for k in rows[-1]],.021,'ed936e')
    for s in [-1,1]:
        drop((s*.16,.025,.016),(0,.197,.102),.068,'da7857')

def fleece():
    for i in range(26):
        v=fan(i,2.618)
        p=v*(.322 if i<14 else .209)+Z*(.153 if i<14 else .319)
        p.y*=.73
        oval(p,(.163,.131,.134),random.choice(['e6cfa7','fff2d9','f7e1b9']),n=9,m=6,warp=.305)
        tube([p+v*.144*cos(t)+Z*.124*sin(t) for t in np.arange(-1.2,3.44,.28)],.021,'ffeecc',5)
    oval((0,0,.277),(.303,.248,.21),'fff6d5',warp=.22)
    for s in [-1,1]:
        ring((s*.047,0,.236),.25,.395,.027,'a24332',X)
def resin():
    for i,(x,y,z,r) in enumerate([(-.143,.079,.241,.3),(.198,-.038,.154,.189),(-.202,-.174,.083,.113)]):
        oval((x,y,z),(r,r*.91,r*1.09),['a7390d','ffcb2e'],(x,.121,1),n=8,m=6,tip=.255,warp=.35,flat=True)
        for j in range(3):
            oval((x-r*.41+j*r*.164,y-r*.851,z+r*.209+j*r*.158),(r*.076,r*.035,r*.099),'ffdc64',n=6,m=4,flat=True)
        drop((x-.042,y-r*.622,z+r*.614),(x+.035,y-r*.272,z+r*.95),r*.092,'fff19b',n=7,m=4)
def page():
    for k in range(5):
        first=len(B.points)
        rows=[]
        for i in range(9):
            t=i/8
            y=.703*(t-.5)
            row=[]
            for j in range(7):
                x=(j/6-.5)*.82
                row.append(B.pt((x,y,k*.026+.014+.064*(t**4)+.072*abs(x)+.023*cos(13*x+k*.454)),['f0b265','9c632c','ffe498','a15d28','ffefb4'][k]))
            rows.append(row)
        B.join(rows,False)
        for row in [rows[0],rows[-1],[r[0] for r in rows],[r[-1] for r in rows]]:
            tube([B.points[n] for n in row],.013,'e3ab54',5)
        if k==4:
            for i in range(6):
                j=2+i
                tube([B.points[n]+Z*.01 for n in rows[j][1:random.choice([4,6])]],.008,'a26947',5)
            oval((.237,-.182,.151),(.093,.097,.035),'b6281d',Z,n=17,m=5,warp=.13)
            ring((.237,-.182,.176),.064,.066,.012,'e8562a')
        B.transform(first,rot(Z,(k-2)*.064))

def woodpile():
    for i,(y,z) in enumerate([(-.144,.139),(.155,.137),(.011,.356)]):
        bark([(-.486,y,z),(-.048,y+.013,z),(.49-i*.034,y,z)],[.14,.133,.14],14)
    for x in [-.281,.28]:
        for dx in [0,.033]:
            tube([(x+dx,y,z) for y,z in [(0,.007),(-.208,.006),(-.293,.13),(-.133,.428),(0,.502),(.146,.431),(.291,.137),(.208,.004),(0,.007)]],.019,'f7ba5d')

def stump():
    for i in range(8):
        v=fan(i,8)
        bark([v*.144+Z*.293,v*.273+Z*.123,v*U(.413,.521)+Z*.032],[.094,.089,.042],8,False)
    bark([(0,0,.036),(.016,0,.138),(-.012,.018,.342),(0,.021,.499)],[.341,.293,.246,.233],21)
    for r in [.077,.159,.179]:
        ring((0,.021,.504),r,r*.966,.005,'a35a2e')
    bark([(-.141,.02,.276),(-.31,.041,.418),(-.358,.063,.563)],[.077,.046,.032])
    for i in range(4):
        leaf((-.319,.046,.441),(-.46+.09*i,.061,U(.547,.746)),.051,'75a235',.029)
    for a in [0,.94,2.062,3.46,4.86]:
        tube([(0,.02,.51),fan(a,6)*.111+Z*.513,fan(a+.31,6)*.189+Z*.506],[.003,.009,.003],'733925',5)

def animal_station():
    # Abandoned hide drying frame with crossed poles, patchwork and shed feathers.
    for x in [-.421,.421]:
        for s in [-1,1]: bark([(x,s*.231,.019),(x,s*.044,.641),(x,-s*.036,.902)],[.043,.033,.028],9,False)
        ring((x,0,.741),.048,.062,.023,'ffb853')
    bark([(-.526,0,.742),(0,0,.737),(.51,0,.744)],[.038,.043,.034])
    bark([(-.477,0,.132),(.477,0,.132)],[.031,.032],9)
    outline=[(-.297,.671),(-.112,.592),(.093,.601),(.293,.686),(.219,.503),(.233,.388),(.341,.209),(.112,.275),(.003,.179),(-.12,.261),(-.31,.217),(-.227,.421)]
    rings=[]
    for ratio,c in [(1,'fee3a2'),(.919,'ac5127'),(.771,'cc7540'),(.558,'773622'),(.106,'de9354')]:
        rings.append([B.pt((x*ratio,-.042-.068*(1-ratio),.44+(z-.44)*ratio),c,U(.7,1.21)) for x,z in outline])
    B.join(rings,caps=False)
    B.face(rings[-1])
    for x,z in outline:
        q=(x,.002,.735 if z>.46 else .13) if abs(x)<.185 else (math.copysign(.42,x),0,z)
        tube([(x,-.05,z),q],.011,'f2c172',6)
    feather((.27,-.086,.032),.422,.649)
    feather((.216,-.113,.029),.392,.322)

def clay_bank():
    for x,y,z,r in [(0,.127,-.07,1.16),(-.298,-.14,-.027,.631),(.236,-.271,-.03,.533),(.467,-.086,-.029,.446)]:
        rock((x,y,z),r,True)
    for i in range(7):
        x=U(-.57,-.32)
        leaf((x,.185,-.02),(x+U(-.23,.04),.177,U(.438,.77)),.033,'77802b',.072,vein=False)
    for i in range(5):
        x=U(-.41,.45)
        oval((x,-.443,.018),(.097,.061,.046),'c06a37',n=8,m=4,warp=.24,flat=True)

def harvest(k):
    if k=='W03':
        acorn((-.224,.048,0),1,.48)
        acorn((.251,-.106,0),.894,-.438)
        leaf((.051,.074,.393),(-.413,.06,.558),.129,'86963b',.064,serrate=.128)
        return .45,24,12
    if k=='W04': sack(grain=True); return .55,29,-13
    if k=='W08':
        oval((.006,.016,.051),(.47,.236,.064),'727e36',warp=.23,flat=True)
        porcini((-.168,.046,0),1,-.23)
        porcini((.251,-.06,0),.701,.18)
        porcini((.012,-.219,0),.422,-.045)
        for i in range(7):
            x=U(-.377,.341)
            leaf((x,-.102,.015),(x+U(-.163,.181),-.16,U(.107,.251)),.027,'829435',.022,vein=False)
        return .589,13,12
    if k=='W09': honey(); return .475,22,-15
    if k in ('P01','P02','P05'): bouquet(k); return (.645 if k!='P02' else .55),18,11
    if k=='P03': pinecone(); return .452,23,14
    if k=='P04': reeds(); return 1.03,18,-9
    if k=='P06': clover(); return .487,23,-12
    if k=='P07': maple(); return .487,21,8
    if k=='P08': cotton(); return .573,14,-11
    if k=='P10': needles(); return .531,22,-14
    if k=='M03': fibers(); return .561,29,-18
    if k=='M04': hide(); return .57,54,16
    if k=='M05':
        feather()
        B.transform(0,rot(X,-.76))
        return .63,46,13
    if k=='M06': woodpile(); return .79,31,-31
    if k=='M09':
        rock((-.067,.07,0),.8,True); rock((.253,-.164,0),.46,True)
        return .43,27,-12
    if k=='M10': shell(); return .444,56,15
    if k=='M11': fleece(); return .501,25,-22
    if k=='M12': resin(); return .383,27,11
    if k=='B01':
        page()
        B.transform(0,rot(X,.45))
        return .566,42,-16
    if k=='NODE_W': stump(); return 1.179,28,14
    if k=='NODE_A': animal_station(); return 1.204,20,12
    if k=='NODE_C': clay_bank(); return 1.268,29,-15
    return goods(k)
