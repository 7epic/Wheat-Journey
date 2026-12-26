def portrait(fid):
 meta=INDEX['faces'][fid]
 skin=col(meta['skin_hex'])
 brow=col('54312a')
 m=Paint('char_face_%02d'%fid,['age_teen','age_middle','age_elder','blink','smile_warm','fit_female','speak','concern'],'Mat_FaceGouache')
 jaw=[1.10,.95,1.15,.99,1,.95,1.15,.94,1.1,1.04,.92,.93,1.16,1.09,.9,1.01,1.08,1.09,.99,.92][fid]
 width=1+.032*sin(fid*4)
 eye=[.97,1.06,.9,1.04,.95,1.1,.98,1.0,.93,1.07,.96,1.05,.96,1.09,1,1.05,.93,1.,1.12,.97][fid]
 iris=col(['965129','966039','646f4a','779080','66523d','b77437','5c806f','6b777e','a4673a','839351','6e8278','937858','804424','9b6636','617678','658a75','834226','86552b','b98148','85804f'][fid])
 pr=axes([(1.427,.002,.064,.004),(1.431,.029,.061,.046),(1.444,.061,.046,.078),(1.473,.092,.027,.105),(1.507,.113,.011,.122),(1.548,.125,.005,.131),(1.595,.126,.002,.134),(1.64,.121,0,.136),(1.686,.109,-.004,.122),(1.723,.075,-.007,.086),(1.744,.026,-.009,.036),(1.748,.002,-.01,.003)])
 def prof(z):
  w,cy,h=pr(z)
  return w*mix(width,jaw,1-smooth(1.45,1.55,z)),cy,h
 def relief(x,z):
  a=abs(x)
  return (.006*bell(a,.062,.032)*bell(z,1.532,.03)-.004*bell(a,.051,.034)*bell(z,1.574,.024)+.005*bell(a,.052,.048)*bell(z,1.6,.019)+
     (.011*bell(z,1.55,.044)+.020*bell(z,1.532,.012))*bell(x,0,.014+.002*cos(fid))+.008*bell(z,1.527,.008)*bell(a,.014,.007)+.003*bell(x,0,.04)*bell(z,1.49,.02))
 def front(x,z):
  w,cy,h=prof(z)
  return cy+h*sqrt(max(.001,1-(x/w)**2))+relief(x,z)
 def changes(q,special=None):
  x,y,z=q;side=abs(x); fore=smooth(.048,.1,y)
  cheek=bell(side,.060,.034)*bell(z,1.53,.023)*fore
  lips=bell(x,0,.042)*bell(z,1.488,.016)*fore
  d={'age_teen':(.028*x*bell(z,1.51,.062),.004*cheek,.009*max(0,1-smooth(1.44,1.54,z))),
    'age_middle':(.019*x*bell(z,1.48,.06),0,-.0016*cheek),
    'age_elder':(.02*x*bell(z,1.48,.055),-.004*cheek,-.006*cheek-.002*lips),
    'fit_female':(-x*(.017+.065*bell(z,1.475,.052)),-.003*bell(x,0,.024)*bell(z,1.53,.025)*fore,.004*bell(z,1.442,.044)),
    'smile_warm':(.030*x*cheek+.09*x*lips,.003*cheek,.005*cheek+.003*lips),
    'speak':(0,-.0008*lips,-.005*(1-smooth(1.472,1.5,z))*fore)}
  if special:d.update(special)
  return d
 def pt(q,c,d=None,w='Head'):return m.pt(q,c,w,changes(q,d))
 def head(u,t):
  z=1.427+.321*t
  w,cy,h=prof(z);x=w*sin(TAU*u);k=cos(TAU*u)
  y=cy+h*k+relief(x,z)*smooth(.36,.83,k)
  a=abs(x);c=skin*(.77+.26*smooth(-.2,.8,k)+.045*cos(u*15+t*9))
  c=mix(c,col('b46954'),.36*bell(z,1.438,.029))
  if k>0:
   c=mix(c,col('ea7961'),.66*bell(a,.074,.033)*bell(z,1.537,.019)+.54*bell(a,0,.020)*bell(z,1.528,.014))
   c=mix(c,col('a85948'),.39*bell(a,.052,.035)*bell(z,1.588,.015)+.45*bell(a,0,.013)*bell(z,1.520,.005))
   c=mix(c,col('fff0c9'),.30*bell(a,0,.010)*bell(z,1.54,.006)+.14*bell(a,.051,.032)*bell(z,1.547,.01))
   c=mix(c,col('ba6049'),.22*bell(a,0,.028)*bell(z,1.475,.006))
   c=mix(c,col('85422f'),.28*smooth(1.609,1.69,z))
  return pt((x,y,z),c)
 m.grid(92,72,head,loop=True)
 rnd=random.Random(2600+fid)
 for side in [-1,1]:
  s=side
  cs=(.122*s,.006,1.536)
  m.orb(cs,(.026,.022,.038),mix(skin,col('ef8b6d'),.38),delta=changes)
  m.orb((s*.131,.022,1.537),(.014,.008,.023),mix(skin,col('b3503e'),.61),delta=changes)
  pts=[(s*x,y,z) for x,y,z in [(.133,.026,1.513),(.144,.024,1.537),(.14,.025,1.556),(.129,.024,1.563),(.118,.023,1.55)]]
  m.stroke(pts,.0047,skin*1.04,steps=13,delta=lambda q,t:changes(q))
  m.orb((s*.012,front(s*.012,1.523)+.0006,1.523),(.0037,.0018,.00155),mix(skin,col('793627'),.85),n=10,m=5,delta=changes)
  for j in range(12 if fid in [3,8,9,15,18] else 4):
   x=s*rnd.uniform(.029,.089);z=1.535+rnd.uniform(-.007,.009);r=rnd.uniform(.0006,.0016)
   m.orb((x,front(x,z)+.0003,z),(r,r*.65,r*.88),mix(skin,col('8b4023'),rnd.uniform(.35,.76)),n=7,m=4,delta=changes)
  cx=(.050+.003*sin(3*fid));zc=1.57+.0025*cos(fid)
  rx=.029*eye; ht=.0167*eye
  def eyept(a,b,d,c,w='Head',eyelid=False):
   x=s*(cx+rx*a);u=max(0,1-a*a)
   z0=zc+(.0019+.0012*sin(fid))*a
   z=z0+ht*b
   y=front(x,z)+d+.0082*max(0,1-a*a-b*b*.82)
   zb=z0-.0054*u
   yb=front(x,zb)+.0012+(.004 if eyelid else .0001)
   delta={'blink':(0,yb-y,zb-z),'smile_warm':(0,0,.004*u*(.55-.54*b)+.0014*a)}
   return pt((x,y,z),c,delta,w)
  def sclera(u,t):
   a=2*u-1;h=max(.001,1-a*a)**.65
   return eyept(a,h*mix(-.82,1.1,t),.0018,mix(col('ffe8c9'),col('fff7e7'),.65)*(.68+.30*sin(t*pi)+.1*(1-t)))
  m.grid(24,10,sclera,rev=(s==-1))
  def pupil(u,t):
   a=cos(TAU*u);b=sin(TAU*u)
   radius=t*.97+.001
   x=-.06+radius*a*.514;z=.097+radius*b
   z=clamp(z,-.81*max(.001,1-x*x)**.65,1.088*max(.001,1-x*x)**.65)
   c=mix(iris,col('ffb847'),.40*max(0,-b)*radius)
   c*=.65+.52*(-b)+.12*sin(u*TAU*16)
   c=mix(col('24171c'),c,smooth(.43,.57,t)*(1-smooth(.82,.96,t)))
   return eyept(x,z,.0026,c)
  m.grid(40,12,pupil,rev=(s==1),loop=True)
  for ax,az,rd in [(.004*s/rx-.06,.46,.0042),(-.006*s/rx-.06,-.33,.00155)]:
   def gloss(u,t):
    return eyept(ax+t*rd*cos(TAU*u)/rx,az+t*rd*sin(TAU*u)/ht,.0039,col('fff6d7'))
   m.grid(12,2,gloss,rev=(s==1),loop=True)
  def line(upper):
   def lid(u,t):
    a=-1+u*(2.21 if upper else 2.)
    h=max(.001,1-a*a)**.65
    b=h*(1.07 if upper else -.813)+(.8*(a-1) if a>1 else 0)
    r=(.0043 if upper else .0019)*max(.025,sin(pi*u)**.62)*(.7+.6*u)
    qx=s*(cx+rx*a);z0=zc+(.0019+.0012*sin(fid))*a;z=z0+b*ht+(t-.34)*r
    y=front(qx,z)+.0033+.0082*max(0,1-a*a-b*b*.82)
    zb=z0-.0054*max(0,1-a*a)+(t-.34)*r
    return pt((qx,y,z),col('361e22' if upper else '904e42'),{'blink':(0,front(qx,zb)+.0065-y,zb-z),'smile_warm':(0,0,.004*max(0,1-a*a)*(.55-.54*b)+.0014*a)})
   m.grid(26,2,lid,rev=(s==-1))
  line(True);line(False)
  def eb(u,t):
   x=s*(.022+u*.068)
   z=1.599+(.006+.002*sin(fid))*sin(u*pi)+.004*cos(fid)*u+(t-.5)*(.0105+.002*cos(3*fid))*(1-u**3)*(.48+.52*smooth(0,.15,u))
   return pt((x,front(x,z)+.003,z),mix(brow,col('874832'),.17+.24*t),{'concern':(0,0,.012*(1-u)-.004*u),'smile_warm':(0,0,.003*sin(pi*u))})
  m.grid(17,3,eb,rev=(s==-1))
 def mouth(u,t):
  a=u*2-1;x=a*(.034+.002*cos(fid))
  f=1-a*a;z=1.488+.0025*a*a
  profile=[(-.0062,'cd785a'),(-.003,'ea9578'),(-.0009,'7a352e'),(.0007,'652823'),(.0022,'ae5142'),(.0045,'cd6e5a')]
  idx=round(t*5);dh,cc=profile[idx]
  z+=(dh+.0017*bell(abs(a),.29,.20)*(t>.9))*f
  y=front(x,z)+.002+.0026*f*sin(t*pi)
  return pt((x,y,z),mix(col(cc),skin,.36 if idx in (0,1,4,5) else .04),{'smile_warm':(a*.005,0,.0086*a*a+.0004-.0014*f*(t<.5)),'speak':(-.003*a,-.0006*f,-.011*f*(t<.5)+.001*f),'concern':(0,0,-.005*a*a)})
 m.grid(30,5,mouth)
 return m
