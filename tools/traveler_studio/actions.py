from mathutils import Quaternion
from copy import deepcopy
TO_BL=Matrix.Rotation(pi/2,3,'X')
def xyz(x,y,z):return V((x,z,-y))
class Clip:
 def __init__(self,j,b,a):
  self.a=a
  self.entries={};self.modified=set()
  self.parents={j['nodes'][idx]['name']:node['name'] for node in j['nodes'] for idx in node.get('children',[])}
  for ch in a['channels']:
   k=(j['nodes'][ch['target']['node']]['name'],ch['target']['path'])
   sa=a['samplers'][ch['sampler']]
   self.entries[k]=(sa,arr(j,b,sa['output']).copy())
  self.count=len(next(iter(self.entries.values()))[1])
 def start(self,i):
  self.i=i;self.cache={}
 def at(self,bone):
  if bone in self.cache:return self.cache[bone]
  if (bone,'rotation') not in self.entries:return Matrix.Identity(4)
  q=self.value(bone,'rotation');v=self.value(bone,'translation')
  mm=Matrix.LocRotScale(V(v),Quaternion((q[3],q[0],q[1],q[2])),None)
  self.cache[bone]=self.at(self.parents[bone]) @ mm
  return self.cache[bone]
 def value(self,name,key):
  return self.entries[name,key][1][self.i]
 def put(self,name,key,value):
  self.modified.add((name,key));self.value(name,key)[:]=value
  self.cache.clear()
 def pos(self,n):return self.at(n).translation
 def rot(self,n):return self.at(n).to_quaternion()
 def rotate(self,n,q):
  v=self.rot(self.parents[n]).inverted() @ q
  self.put(n,'rotation',(v.x,v.y,v.z,v.w))
 def translate(self,n,v):self.put(n,'translation',self.at(self.parents[n]).inverted()@v)
 def two(self,a,b,c,goal,pole,endrot=None):
  p=self.pos(a);e=self.pos(b);d=self.pos(c)
  q=self.rot(c) if endrot is None else endrot
  l1=(p-e).length;l2=(e-d).length
  aim=goal-p;v=nz(aim);dist=clamp(aim.length,abs(l1-l2)+.0001,l1+l2-.00035)
  bend=nz(pole-v*pole.dot(v))
  run=(l1*l1-l2*l2+dist*dist)/(2*dist)
  joint=p+v*run+bend*sqrt(max(0,l1*l1-run*run))
  self.rotate(a,(e-p).rotation_difference(joint-p)@self.rot(a))
  self.rotate(b,(self.pos(c)-self.pos(b)).rotation_difference(p+v*dist-joint)@self.rot(b))
  self.rotate(c,q)
 def flush(self,j,b):
  for k in sorted(self.modified):
   samp,v=self.entries[k]
   if k[1]=='rotation':
    for i in range(1,len(v)):
     if np.dot(v[i-1],v[i])<0:v[i]*=-1
   b.extend(bytes(-len(b)%4))
   a=deepcopy(j['accessors'][samp['output']]);a.pop('byteOffset',None)
   if 'min'in a:bounds(a,v)
   a['bufferView']=len(j['bufferViews']);j['bufferViews'].append({'buffer':0,'byteLength':v.nbytes,'byteOffset':len(b)})
   b.extend(v.tobytes());samp['output']=len(j['accessors']);j['accessors'].append(a)
def bake_actions(j,b,rig,sc,key):
 female=key.startswith('f')
 ibm=arr(j,b,j['skins'][0]['inverseBindMatrices']).copy().reshape(-1,4,4).transpose(0,2,1)
 names=[j['nodes'][i]['name'] for i in j['skins'][0]['joints']]
 # Prepare exact leather sole vertices for the support test.
 attr=j['meshes'][0]['primitives'][2]['attributes']
 pos=arr(j,b,attr['POSITION']).copy()
 pos=np.column_stack((pos,np.ones(len(pos))))
 bones=arr(j,b,attr['JOINTS_0']).copy();w=arr(j,b,attr['WEIGHTS_0']).copy()
 sole={}
 for idx in np.unique(bones[w>0]):
  sole[names[idx]]=(pos@ibm[idx].T)*((bones==idx)*w).sum(1)[:,None]
 def minheight(clip):
  return min(sum(co@np.array(clip.at(name)[1]) for name,co in sole.items()))
 def relax(clip,side,q):
  hand='Hand.'+side
  tip=clip.rot(hand)@V((0,1,0))
  return tip.rotation_difference(nz(q))@clip.rot(hand)
 def palm_frame(fingers,thumb):
  y=nz(fingers);x=nz(y.cross(thumb));z=x.cross(y)
  return Matrix((x,y,z)).transposed().to_quaternion()
 def grip(c,side,d,rot):
  # Fingers close on opposite sides of the common grip. Separate the two
  # thumb tips and keep a little variation in the knuckle angles.
  for j,finger in enumerate(['Index','Middle','Ring','Pinky','Thumb']):
   thumb=finger=='Thumb'
   for ph in [1,2]:
    bone=finger+'.0'+str(ph)+'.'+side
    q=c.rot(bone);y=q@V((0,1,0))
    a=(.28 if ph==1 else 1.25)+.034*j
    if thumb:
     v=V((d*(.48 if ph==1 else .82),.84,.34 if ph==1 else -.34))
    else:v=V((d*sin(a),cos(a),.038*(1-j)))
    c.rotate(bone,y.rotation_difference(rot@nz(v))@q)
 ground=deepcopy(next(a for a in j['animations'] if a['name']=='SitBack_Rest'))
 ground['name']='SitGround_Rest';j['animations'].append(ground)
 for a in j['animations']:
  name=a['name'];walk='Walk' in name;held=name.startswith('HoldHands')
  if not (walk or held or name in ('Idle','SitBack_Rest','SitGround_Rest','Hug_A','Hug_B','Pickup_R','Pickup_L')):continue
  c=Clip(j,b,a)
  for i in range(c.count):
   c.start(i);f=i/(c.count-1);hips=c.pos('Hips')
   if walk or 'Idle' in name:
    c.translate('Hips',hips+xyz(0,0,-minheight(c)+.0008))
   if held:
    s=name[-1];d=1 if s=='R' else -1
    dest=xyz(.249*d,.097-.008*d,.865+.006*d)
    wrist=palm_frame(xyz(.006*d,.30 if d==1 else .865,-.96 if d==1 else -.53),xyz(.05*d,1,.74))
    goal=dest-wrist@V((0,.055,0))
    c.two('UpperArm.'+s,'Forearm.'+s,'Hand.'+s,goal,xyz(d*.21,-.97,.05),wrist)
    grip(c,s,d,wrist)
   if name.startswith('Hug'):
    k=smooth(.035,.27,min(f,1-f))
    c.rotate('Neck.01',Quaternion((0,0,1),-.32*k)@c.rot('Neck.01'))
    c.rotate('Head',Quaternion((0,1,0),-.12*k)@c.rot('Head'))
    for side,d in [('L',-1),('R',1)]:
     hi=name=='Hug_A';wrist='Hand.'+side
     h=(1.275 if hi else 1.064)-.052*female
     goal=xyz(d*(.228 if hi else .209),.44 if hi else .437,h)
     q=relax(c,side,xyz(-.55*d,.83,-.25 if hi else .11))
     c.two('UpperArm.'+side,'Forearm.'+side,wrist,c.pos(wrist).lerp(goal,k),xyz(d,-.04,.27 if hi else -.3),c.rot(wrist).slerp(q,k))
   if name.startswith('Pickup') or name.startswith('Sit'):
    sit=name.startswith('Sit');floor=name.startswith('SitGround')
    k=smooth(0,.247,min(f,1-f)) if sit else smooth(.036,.26,f)*(1-smooth(.313,.545,f))
    if k<1e-5:continue
    feet={s:c.pos('Foot.'+s) for s in ['R','L']}
    if floor:
     c.translate('Hips',hips.lerp(xyz(0,.004,.102),k))
    elif sit:c.translate('Hips',hips.lerp(xyz(0,-.017,.512),k))
    else:
     c.translate('Hips',hips+xyz(0,-.046,-.19 if not female else -.218)*k)
     c.rotate('Spine.01',Quaternion((1,0,0),-.39*k)@c.rot('Spine.01'))
    for s,d in [('R',1),('L',-1)]:
     foot='Foot.'+s
     if floor:
      target=xyz(.123*d,.731 if s=='R' else .67,.095 if female else .103)
     elif sit:target=xyz(.14*d,.367,.094 if female else .097)
     else:target=feet[s]
     target=feet[s].lerp(target,k)
     c.two('Thigh.'+s,'Shin.'+s,foot,target,xyz(d*.23,1,.77 if floor else .13))
     if floor:c.rotate(foot,Quaternion((1,0,0),.47*k)@c.rot(foot))
     wrist='Hand.'+s
     if sit:
      goal=xyz(.146*d,.218,.644)
      if floor:goal=xyz(.270*d,.015,.121 if not female else .109)
      direction=xyz(.14*d,.83,-.57)
     elif name[-1]==s:
      goal=xyz(.368*d,.247,.167)
      direction=xyz(.02*d,.53,-.86)
     else:continue
     q=palm_frame(xyz(-.13*d,.95,-.26),xyz(-d,0,0)) if sit and not floor else relax(c,s,direction)
     c.two('UpperArm.'+s,'Forearm.'+s,wrist,c.pos(wrist).lerp(goal,k),xyz(d*.61,-.85,-.42),c.rot(wrist).slerp(q,k))
  c.flush(j,b)
