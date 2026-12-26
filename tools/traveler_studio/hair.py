def sprig(m,pt,up,side,k,w,seed='e7ac48'):
 pt=V(pt);up=V(up).normalized();side=V(side).normalized()
 gold=col(seed)
 def p(t,h):return pt+k*(up*t+side*(h+.11*t*t))
 m.stroke([p(t,0) for t in [0,.3,.7,1.16]],k*.017,gold*.78,.86,steps=7,n=5,weights=w)
 for i in range(4):
  for s in [-1,1]:
   a=.13+.193*i+.06*s
   m.stroke([p(a,0),p(a+.08,s*.093),p(a+.27,s*(.165-.02*i))],k*(.061-.004*i),gold*(1.14+.105*s-.075*i),depth=.83,steps=5,n=6,weights=w,shade=.24)
 m.stroke([p(.89,0),p(1.1,.014),p(1.25,0)],k*.052,gold*1.17,steps=5,n=6,weights=w)
def hair(g,i):
 f=g=='f'
 m=Paint('char_hair_%s_%02d'%(g,i),['hat_fit'],'Mat_Hair')
 rnd=random.Random(i+int(f)*23)
 base=col(['743f2a','663520','964e2e','563027','6c3928','804629','6c3e2c','7a492d','543029','976039'][i])
 mirror=-1 if i in (2,4,6,7) else 1
 part=[-.048,.031,.066,-.022,.035,-.048,.0,.034,-.054,.032][i]*mirror
 long=f and i in [1,3,4,6,7,9]
 loose=f and i in [3,7]
 short=not f and i in [2,6,8]
 def cap(u,t):
  a=u*TAU
  front=smooth(-.48,.84,cos(a))
  end=2.66-1.57*front+.054*cos(a*5+.7)
  v=.004+(end-.004)*t; d=sin(v);b=a+.23*sin(v+1.6*a)*d
  ridge=1+.018*sin(16*b)+.009*sin(31*b)+.008*cos(8*a)
  x=.148*d*sin(a)*ridge; y=-.013+.17*d*cos(a)*ridge;z=1.588+.182*cos(v)
  c=base*(.52+.35*cos(v)+.15*sin(16*b)+.045*sin(53*b)+.36*bell(t,.52,.1))
  return m.pt((x,y,z),c)
 m.grid(80,22,cap,rev=True,loop=True)
 def lock(path,wd,normal=(0,1,0),dep=.46,scale=1,w='Head',bend=.1,st=13):
  phase=rnd.uniform(.0,6.28)
  cross=wd if callable(wd) else lambda t:wd*(.014+max(0,sin(t*pi))**.65)*(1.28-.60*t)
  def paint(t,u):
   v=TAU*u
   crest=max(0,sin(v))
   glint=bell(t,.42+.078*cos(v)+.087*sin(phase),.092)
   return base*scale*max(.19,.36+.50*crest+.23*sin(pi*t)+.086*sin(v*5+phase+t)+.38*glint+.12*cos(2*v+2*t))
  m.stroke(path,cross,paint,dep,steps=st,n=12,normal=normal,weights=w,twist=bend)
  if not callable(wd) and wd>.016:
   a=[V(p) for p in path];line=[]
   for k in range(8):
    t=.14+.68*k/7;u=t*(len(a)-1)
    tan=nz(spline(a,u+.003)-spline(a,u-.003))
    side=nz(tan.cross(V(normal)));fr=nz(side.cross(tan))
    line.append(spline(a,u)+cross(t)*(fr*dep*.991+side*(.16*sin(phase)-bend*t)))
   m.stroke(line,.00091,base*scale*1.57,normal=normal,n=5,steps=11,weights=w)
 for j in range(15):
  a=(j/14-.5)*3.12+pi
  s,c=sin(a),cos(a)
  l=(.20 if loose else (.022 if long else .007))*(.68+.32*cos(j*3.)**2)+(.011 if short else .03)
  lane=[]
  for h in range(7):
   t=h/6;v=.28+(2.37 if loose else (2.48 if long else 2.29))*t
   aa=a+.28*sin(t*pi)+.055*sin(6*t+j)
   lane.append((.146*sin(aa)*sin(v)*(1+.15*t**4),-.013+.171*cos(aa)*sin(v)*(1+.18*t**4),1.59+.178*cos(v)-l*t**4+.014*sin(j*3.7)*t))
  for k in range(4,7):
   u=(k-3)/3;x,y,z=lane[k]
   if loose:
    lane[k]=(x*(1+.75*u*u)+.018*sin(j*1.56+u*6)*u,y-(.018+.033*abs(c))*u,z+.048*cos(2*j)*u)
   elif long:
    lane[k]=(x*(1-.80*u*u),y*(1-.70*u*u)-.143*u*u,z+.075*u)
   else:
    lane[k]=(x*(1-.27*u*u)+.015*s*u*sin(j),y-.013*u,z+.076*u*(1-abs(c))+.027*cos(j*3.1)*u+(.032 if short else .008)*u)
  lock(lane,.029+.008*sin(j*2.5),normal=(s,c,.045),scale=.89+.18*rnd.random(),w='HairBack.01' if loose and abs(c)>.52 else 'Head')
 for s in (-1,1):
  for j in range(4):
   u=j/3; outer=s*(.133+.014*u)
   lock([(part*.54,.022-.028*u,1.754),(s*.076,.109-.076*u,1.737+.02*u),(outer*.91,.107-.067*u,1.68),(outer,.059-.072*u,1.604),(s*(.139+.01*u),.018-.09*u,1.55-.075*u)],.030+.008*u,(s*.7,.68,.15),scale=.89+.16*u)
  sz=.10 if f else .036
  if short:sz=.014
  for j in range(2):
   yy=j*.02
   lock([(s*.094,.102,1.687),(s*.134,.091-yy,1.633),(s*.135,.064-yy,1.563),(s*(.117+.018*j),.064-yy,1.55-sz*.68),(s*(.122+.012*j),.081-yy,1.545-sz+.024*j)],.018-.006*j,(s*.63,.79,.05),w=lambda q,t:blendbones('Head','HairSide.'+('R' if s==1 else 'L'),.25*smooth(.32,.94,t)),scale=1.09-.28*j)
 for sign in [-1,1]:
  s=sign*mirror;big=s*part<0
  length=5 if big else 3
  for j in reversed(range(length)):
   u=j/(length-1);rise=.012*sin(i*2)+(.013 if not f else -.007)
   ztip=1.619+.028*sin(j*1.7+i*.45)+.010*u-.014*big
   if f:ztip+=.005
   if short:ztip+=.014
   p=part-s*.016*u
   xend=s*(.016+.113*u) if big else s*(.083+.056*u)
   path=[(p,.022+.044*u,1.752-.008*u),(p+s*.012,.111,1.733+rise+.011*u),(mix(p,xend,.50),.157-.018*u,1.689+rise+.02*u),(mix(p,xend,.84),.154-.052*u,1.644+.011*u),(xend,.146-.073*u,ztip)]
   if big and not f:
    path[2]=(mix(p,xend,.63),.16-.018*u,1.694+rise+.018*u)
    path[3]=(xend+s*.014,.156-.059*u,1.651+.005*u)
    path[4]=(xend,.151-.064*u,ztip)
   if not big:path[2]=(mix(p,xend,.45),.135-.02*u,1.692+.018*u)
   lock(path,.028+.004*u,(s*.22,1,.1),dep=.58,bend=s*.66,scale=1.06+.21*sin(.6+j*1.72))
  if f or not short:
   x=s*(.069 if big else .11)
   path=[(part,.12,1.72),(mix(part,x,.57),.165-.025*(not big),1.66),(x,.137-.044*(not big),1.616),(x+s*.008,.132-.041*(not big),1.583 if f else 1.60)]
   lock(path,.006,(s*.25,1,0),dep=.57,scale=1.2)
 for j in range(3 if not f else 1):
  h=.014*j
  lock([(part,.05,1.726),(part+.034*mirror,.044,1.774),(part+.096*mirror,.02-h,1.784-h),(part+.142*mirror,.017-h,1.755-h)],.0075-.002*j,(.2,1,.1),dep=.42,scale=1+j*.07)
 if f and i in [0,1,5,6,9] or not f and i==9:
  braid=i in [1,6,9]
  height=1.55 if braid else 1.63
  def snake(t):return V((.015*sin(t*4+i),-.166-.042*sin(pi*t),height-(.246 if braid else .14)*t))
  if braid:
   for j in range(3):
    def path(t):
     a=TAU*(1.66*t+j/3);r=.037*(1-.45*t)
     return snake(t)+V((r*sin(a),r*.62*sin(2*a),0))
    lock([path(k/26) for k in range(27)],lambda t:.027-.014*t,(0,-1,0),dep=.9,w=lambda q,t:blendbones('HairBack.01','HairBack.02',smooth(.4,.69,t)),scale=.96+.16*j,st=36)
   knot=snake(.93)
   for j in [-1,0,1]:
    lock([knot,knot+V((.012*j,-.02,-.042)),knot+V((.038*j,-.011,-.093))],.017,(0,-1,0),w='HairBack.02')
  else:
   knot=V((0,-.172,height-.052))
   for j in range(9):
    a=TAU*j/9
    lock([(.02*cos(a),-.128,height+.02),(.067*cos(a),-.18,height+.064*sin(a)),(.048*cos(a+.62),-.22,height+.045*sin(a+.62)),(.003,-.226,height)],.028,(0,-1,0),dep=.73,scale=.95+.12*sin(2*a))
  ww='HairBack.02' if braid else 'Head'
  ribbon=col(['a94128','b64932','ab4924','29716f','526b36','ae3b2e','275862','802f3a','893e2c','338780'][i])
  m.orb(knot,(.024,.028,.014),ribbon,ww)
  for s in [-1,1]:
   m.stroke([knot+V(d) for d in [(0,-.018,0),(.039*s,-.03,.016),(.055*s,-.023,.01),(.049*s,-.024,-.008),(.003,-.018,-.004)]],.011,ribbon,.41,normal=(0,-1,0),weights=ww,shade=.3)
   m.stroke([knot+V(d) for d in [(0,-.018,0),(.038*s,-.018,-.03),(.032*s,-.012,-.069),(.054*s,-.014,-.081)]],.012,ribbon,.24,normal=(0,-1,0),weights=ww,shade=.32,ends=.56)
 if not f:
  for s in [-1,1]:
   for j in range(3):
    lock([(s*.086,.032,1.705),(s*.137,.015,1.645),(s*(.145+.003*j),-.033*j,1.598),(s*(.164-.008*j),-.054-.032*j,1.584-.024*j)],.018,(s,0,.2),scale=1.14-.11*j)
 if f and i not in (2,6,8):
  s=mirror
  sprig(m,(s*.161,.044,1.589),(.0,-.79,.62),(0,.62,.79),.071,'Head')
  for j in range(5):
   a=j*TAU/5
   m.orb((s*.161,.039+.009*cos(a),1.599+.009*sin(a)),(.0045,.0066,.0066),'fff0ce',n=8,m=5)
  m.orb((s*.168,.039,1.599),(.004,.006,.006),'d98929',n=9,m=6)
 m.targets['hat_fit']=[(-x*.068*smooth(1.60,1.73,z),-y*.11*smooth(1.61,1.74,z),-.079*smooth(1.602,1.78,z)) for x,y,z in m.v]
 return m
