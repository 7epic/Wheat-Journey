# Structural seams are separate loops with explicit bone weights.
def jacket(i):
 arch=INDEX['outfits'][i]['arch']
 dress=arch in ('vest_skirt','apron_skirt')
 coat=arch=='open_coat'
 cape=arch=='poncho'
 tunic=arch=='tunic_pants'
 hood=coat or i in (3,4,7,10,15,16,17,18)
 base=col(['436b59','b65038','798043','c25332','b58a55','ad653d','314f69','713f55','657d60','90613f','49898b','894445','8d6d5d','385677','285755','784738','536f87','54767d','825251','646e4d'][i])
 accent=col(['b14b30','547668','994c2d','285861','36554c','5d3433','8f392a','d79856','9e542e','416254','bd673a','354554','664338','b94d30','b95133','476a64','8e342b','8f462e','e4b572','7f392b'][i])
 cream=col('f0dcaa' if i in (0,3,5,9,15) else 'f1e1bf')
 gold=col('efb966');dark=col('583729');leather=col('875333')
 pants=col(['41434a','584339','493936','3a414a','404439'][i%5])
 m=Paint('char_outfit_%02d'%i,['fit_slim','fit_full','fit_female','sit','stride_L','stride_R','ground','reach','crouch'],'Mat_Coat','Spine.02')
 def torso(z):
  if z<1.07:return blendbones('Hips','Spine.01',smooth(.943,1.07,z))
  if z<1.20:return blendbones('Spine.01','Spine.02',smooth(1.075,1.20,z))
  return blendbones('Spine.02','Spine.03',smooth(1.215,1.32,z))
 def lay(q,c,b=None,extra=None,arm=False):
  x,y,z=q;w=1.
  if arm:w=.19
  dst={'fit_slim':(-x*.072*w,-y*.085,0),'fit_full':(x*.127*w,y*.18,0),'fit_female':(-x*(.07+.059*bell(z,1.05,.19))*w,y*(-.023+.077*bell(z,1.245,.08)),.026*bell(z,1.312,.091) if arm else 0)}
  if extra:dst.update(extra)
  return m.pt(q,c,b or torso(z),dst)
 def clothslot(t,a):
  return .81+.19*t+.07*sin(5*a+.56*t)+.043*cos(14*a+t*5)+.042*sin(2*a-t*13)
 # High-waisted bodice, folded placket, woven piping
 outline=axes([(.863,.171,.132),(.943,.165,.126),(1.029,.148,.109),(1.087,.153,.119),(1.175,.169,.132),(1.235,.185,.135),(1.31,.199,.123),(1.348,.167,.108),(1.39,.095,.092),(1.409,.068,.067)])
 def surface(a,z,add=0.):
  rx,ry=outline(z);d=(.0045*cos(9*a+z*5)+.002*sin(17*a-z*7))*(.6+.9*bell(z,1.072,.064))+add
  return V(((rx+d)*sin(a),.004+(ry+d)*cos(a),z))
 def yoke(u,t):
  a=u*TAU;z=1.022+.356*t
  q=surface(a,z);q.x*=1-.26*smooth(1.275,1.38,z);q.y*=1-.24*smooth(1.267,1.38,z);panel=abs(atan2(sin(a),cos(a)))
  cut=.13+.42*smooth(1.16,1.375,z)
  c=base*clothslot(t,a)
  if panel<cut:c=cream*.86 if i%4 else accent
  elif abs(panel-cut)<.08:c=base*.56
  c*=1-.27*bell(z,1.04,.027)-.18*smooth(1.25,1.378,z)
  return lay(q,c)
 m.grid(72,30,yoke,loop=True)
 for s in [-1,1]:
  def edging(u,t):
   z=1.027+.348*t;a=s*(.126+.42*smooth(1.16,1.375,z)+.09*u)
   return lay(surface(a,z,.003),gold*(.75+.3*u) if u<.5 else base*1.2)
  m.grid(4,20,edging,rev=s==-1)
 for z in (1.092,1.153,1.214):
  m.orb(surface(0,z,.005),(.010,.006,.010),gold,torso(z),n=10,m=5)
 # Pleated hem. Fold the front panel across the thighs while seated.
 length=([.526,.577,.5,.563][i%4] if dress else (.455 if coat else (.304 if tunic else .228)))
 bottom=1.028-length
 def skirt(u,t,layer=0):
  a=u*TAU;fr=cos(a);sd=sin(a);e=1-t
  pleat=(.011*cos(12*a+e*.52)+.006*sin(7*a+e*1.9)+.004*cos(22*a))*(.26+.74*e)
  if not (dress or coat):pleat*=.51
  r=.154+.032*smooth(1.02,.906,1.031-e*length)+(.142 if dress else .104 if coat else .073)*e**.82+pleat
  ry=.118+.022*smooth(1.027,.92,1.031-e*length)+(.12 if dress else .107 if coat else .077)*e**1.23+pleat
  z=1.031-e*length+e**3*(.012*sin(6*a)+.009*sin(3*a+1)+(.034 if coat else .013)*fr)
  if layer:z=.925-.315*e+.025*abs(sd)-.05*fr*e
  x=(r+layer)*sd;y=.008+(ry+layer)*fr
  c=base*(.88+.16*cos(a*12+e*.52)+.07*sin(7*a+e*1.9)+.04*sin(22*a)+.08*cos(t*6+a))
  if coat and abs(atan2(sd,fr))<.406:c=accent*.66
  if arch=='apron_skirt' and fr>.62:c=cream*(.84+pleat*9)
  stripe=e*length
  if t<.022:c=base*.44
  elif .026<t<.078:c=gold if i%3 else cream
  elif .093<t<.119:c=accent*1.22
  elif (dress or coat) and .138<t<.197 and cos(a*36)>.22:c=gold*.92
  elif i==18 and .37<t<.44:c=cream
  c*=1-.23*bell(t,.94,.073)
  b=torso(z)
  side='R' if sd>=0 else 'L'
  fwd=smooth(-.5,.34,fr)
  # Authored local corrections for each raised thigh and a seated drape.
  weight=smooth(1.01,.806,z)
  shift=weight*(.122+max(.0,.79-z)*.425)
  left=shift*smooth(.32,-.57,sd)*fwd
  right=shift*smooth(-.32,.57,sd)*fwd
  drape=smooth(1.027,.87,z)
  lap=smooth(-.48,.60,fr)
  l=min(1.,length/.43)
  zfront=.985-.075*e-.19*l*smooth(.72,1,e)*smooth(.31,.49,length)
  ty=.125+(.36*l+.062)*pow(e,.87)
  dz=drape*lap*(zfront-z)
  rest=(sd*drape*(.058+.024*e),drape*lap*(ty-y)*(.59+.41*fr),dz)
  # Knees sit above the waistband when the pelvis rests on the road.
  hem=clamp(length/.48)
  forward=smooth(-.43,.43,fr)
  fwd_y=.126+.315*hem*(e**.74)
  fwd_z=1.032+.195*hem*e-.115*hem*(e**4)+.022*bell(e,.382,.165)
  reach=smooth(0,.38,e)
  ground_y=mix(-.164+.048*e,fwd_y,forward)
  ground_z=mix(.815+.056*(1.-e),fwd_z,forward)
  floor=(sd*reach*(.212+.026*e-r),reach*(ground_y-y),reach*(ground_z-z))
  depth=smooth(-.48,.56,fr)
  tuck=(sd*reach*(.305-r),reach*depth*(.146+e*.309-y),reach*depth*(1.043-.127*e-z))
  return lay((x,y,z),c,b,{'sit':rest,'ground':floor,'crouch':tuck,'stride_L':(0,left,.37*left),'stride_R':(0,right,.37*right)})
 m.grid(84,38,skirt,loop=True)
 # Belt, inlaid buckle, keeper loops
 def belt(u,t):
  a=u*TAU;z=1.01+t*.068-.013*cos(a-.52)
  r=.169+.0035*sin(t*pi)
  return lay((r*sin(a),.004+(r*.764)*cos(a),z),[dark,leather*1.3,leather*.91,leather,leather*1.26,dark][round(t*5)])
 m.grid(56,5,belt,loop=True)
 def badge(u,t):
  a=u*TAU;rx=.042-.009*t;rz=.028-.009*t
  return lay((rx*math.copysign(abs(sin(a))**.53,sin(a)),.145+.002*sin(t*pi),1.033+rz*math.copysign(abs(cos(a))**.53,cos(a))),gold*(.85+.25*t))
 m.grid(24,3,badge,rev=True,loop=True)
 m.orb((-.007,.146,1.033),(.022,.004,.0037),gold,torso(1.033),n=10,m=5)
 for s in [-1,1]:
  for aa in (.74,1.85,2.54):
   def keeper(u,t):
    a=s*(aa+(u-.5)*.145);z=1.003+.08*t-.013*cos(a-.52)
    return lay((.178*sin(a),.004+.135*cos(a),z),leather*(.64+.47*sin(pi*t)))
   m.grid(3,4,keeper,rev=s==-1)
 # Scalloped wool collar and alternating highlights along rolled edge
 def collar(u,t):
  a=u*TAU;fr=cos(a);mid=sin(a)
  v=1-t
  rr=.112+v*(.138 if hood else .107)+.065*sin(pi*v)**.84
  ry=.112+v*.053+.037*sin(pi*v)**.87+.013*max(0,-fr)
  z=1.402-v*(.133+.068*fr**4+.041*max(-fr,0)**3)-.006*sin(a*4)+.01*fr*sin(pi*t)
  if cape:
   rr+=.012*v;ry+=.006*v;z-=v*.02
  c=accent*(.9+.23*cos(7*a+2*t)+.08*sin(15*a)+.13*sin(3*a-t*5))
  if not hood:c=mix(base,cream,.18)*(.87+.17*sin(2*a+7*t))
  if fr<0:c=mix(c,gold,.062*bell(mid,0,.48)*bell(t,.3,.34))
  if t>.61:c*=1-.36*smooth(.61,1,t)
  if not hood:z+=.026*v
  if i%3==1:z-=.027*v*max(0,-fr)
  rr+=.006*cos(a*9+2*t)*v
  ry+=.005*cos(a*9+2*t)*v
  if t<.04:c=dark if i!=12 else cream
  elif t<.119:c=gold
  elif t<.18:c=accent*.57
  elif i==12:c=cream
  elif t>.95:c=accent*.64
  if u>1:return V((mid*rr,.005+ry*fr,z))
  return lay((mid*rr,.005+ry*fr,z),c,torso(max(z,1.27)),{'reach':(-.025*mid*v,0,.048*v*max(0.,fr)**.6*abs(mid))})
 m.grid(76,21,collar,loop=True)
 for s in [-1,1]:
  def braid(t,b=0):
   q=collar(1.5+s*(.028+.102*t),.198+.069*t+b)
   return q+V((q.x*.012,-.0035,.001))
  m.stroke([braid(t) for t in [.0,.25,.5,.75,1]],.0021,gold,steps=15,n=5,normal=(0,-1,0),weights=lambda q,t:torso(max(q.z,1.27)))
  for j in range(5):
   h=.04+.161*j
   for side in [-1,1]:
    m.stroke([braid(h),braid(h+.065,.046*side),braid(h+.124,.087*side)],.0045,gold*.93,steps=5,n=5,normal=(0,-1,0),weights=lambda q,t:torso(max(q.z,1.27)))
 
 def neck(u,t):
  a=u*TAU
  rr=.099+.023*sin(t*pi)**.65+.007*cos(2*a+4*t)
  z=1.354+.068*t-.014*cos(a)+.009*sin(a*2+t*3)
  return lay((rr*sin(a),.01+rr*cos(a),z),accent*(.85+.29*sin(pi*t)+.15*sin(4*pi*t+2*a)),{'Spine.03':.68,'Neck.01':.32})
 m.grid(48,13,neck,loop=True)
 for s in (-1,1):
  # cloth arms in bind pose
  hand='R' if s==1 else 'L'
  a=V((.161*s,-.022,1.306));b=V((.309*s,-.031,1.111));c=V((.399*s,-.002,.900))
  top='UpperArm.'+hand;low='Forearm.'+hand
  def sleeve(u,t):
   # paths from rolled forearm up to armhole
   a0=u*TAU
   h,rad=(.56-1.84*t,0.)
   center=b+(c-b)*h if h>=0 else b+(b-a)*h
   tangent=(c-b).lerp(b-a,smooth(.16,-.2,h)).normalized()
   normal=V((.0,1.,0));right=normal.cross(-tangent).normalized();fr=(-tangent).cross(right)
   radius=.063+.013*bell(h,-.55,.42)+.008*bell(h,.218,.19)+.009*bell(h,-.192,.12)
   radius*=1-.97*smooth(-.88,-1.20,h)
   radius+=.0035*sin(7*a0+h)*(.36+bell(h,.12,.5))
   cuff=t<.15
   if cuff:radius=.061+.006*sin(t/.15*pi)
   q=center+(sin(a0)*right+cos(a0)*fr)*radius
   q.z-=.019*smooth(-.76,-1.25,h)
   if h<-.96:q.x-=s*.041*smooth(-.96,-1.24,h)
   dye=cream if (dress or i in (0,2,4,9,12,14,15)) else base
   tint=dye*(.93+.13*cos(a0*5+4*t)+.065*sin(a0*7-7*t)-.16*bell(h,.02,.072))
   if cuff:tint=accent if t<.025 else gold if t<.056 else cream if t<.117 else cream*.77
   wt=blendbones(top,low,smooth(-.245,.24,h))
   if h<-.78:wt=blendbones(top,'Spine.03',smooth(-.78,-1.23,h))
   return lay(q,tint,wt,arm=True)
  m.grid(26,36,sleeve,loop=True)
  # A recessed warm lining closes the cuff around the forearm when seen from below.
  def lining(u,t):
   a0=u*TAU
   axis=(c-b).normalized()
   right=V((0.,1.,0.)).cross(-axis).normalized()
   fr=(-axis).cross(right)
   center=b+(c-b)*(.56-.084*t)
   radius=.061*(1.-.98*t**.6)
   q=center+(sin(a0)*right+cos(a0)*fr)*radius
   shade=mix(accent*.75,col('49202a'),smooth(.0,.56,t))
   return lay(q,shade,low,arm=True)
  m.grid(26,6,lining,rev=True,loop=True)
  # Trousers with a separate crotch and knee for each leg.
  def leg(u,t):
   a0=u*TAU
   z=.143+.776*t
   h=smooth(.35,.6,z)
   x=s*(.097-.015*smooth(.46,.88,z))
   y=-.004+.027*bell(z,.51,.2)
   r=(.062+.015*bell(z,.34,.105)+.013*bell(z,.48,.075)+.025*smooth(.46,.71,z)-.021*smooth(.724,.92,z))
   r+=.0026*sin(a0*8+t*16)*(.12+bell(z,.33,.17))+.003*sin(t*67+a0*.6)*bell(z,.40,.136)
   c=pants*(.88+.16*sin(a0*4+z*3)+.08*cos(a0*8+t*12)-.16*bell(z,.458,.018))
   if z<.28:c=cream*.8 if z>.243 else leather
   if z<.28:r=.069+.004*cos(z*127)
   r*=1-.12*smooth(.35,.20,z)
   q=(x+r*sin(a0),y+(r+.015*smooth(.52,.84,z))*cos(a0),z)
   return lay(q,c,blendbones('Shin.'+hand,'Thigh.'+hand,h))
  m.grid(24,32,leg,loop=True)
 def bridge(u,t):
  a=u*TAU
  return m.pt((.058*sin(a),.014+.066*cos(a),1.38+t*.136),col('db9e78')*(.70+.18*t),blendbones('Neck.01','Head',t))
 m.grid(28,6,bridge,loop=True)
 # Bronze brooch and wheat embroidery
 m.orb((0,.194,1.255),(.029,.017,.03),gold,torso(1.285),n=18,m=9)
 m.orb((0,.208,1.255),(.021,.010,.022),col('28655b') if i%2 else col('b04a28'),torso(1.285),n=15,m=8)
 m.orb((.006,.217,1.263),(.005,.002,.005),cream,torso(1.285),n=8,m=4)
 # Keep embroidery flush to the cut of the waistcoat
 for s in [-1,1]:
  def stalk(t,off=0):
   z=1.099+t*.119;return surface(s*(.49+.11*t+.093*t*t+off),z,.0038)
  m.stroke([stalk(t) for t in (0,.3,.7,1)],.0019,gold,steps=9,n=5,weights=lambda q,t:torso(q.z))
  for j in range(4):
   for dr in [-1,1]:
    t=.12+j*.17+.047*dr
    m.stroke([stalk(t),stalk(t+.083,dr*.049),stalk(t+.183,dr*.089)],.0046,gold*(.81+.19*dr),depth=.45,steps=5,n=6,weights=lambda q,t:torso(q.z))
 return m
