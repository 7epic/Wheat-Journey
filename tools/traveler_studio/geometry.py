# Blender 5.3 · 麦穗与爱情 · 旅行者新造型
import bpy, math, json, struct, os, sys, random, functools, time
import numpy as np
from math import sin, cos, atan2, pi, exp, sqrt, tanh, radians
from mathutils import Vector as V, Matrix
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
WORK=ROOT/'.dsh-tmp/traveler_studio'
SRC=ROOT/'assets/3d/sources/characters'
LIB=ROOT/'assets/3d/characters'
INDEX=json.loads((ROOT/'assets/3d/p2_character_index.json').read_text(encoding='utf-8-sig'))['assets']
TAU=2*pi
def clamp(x,l=0.,h=1.):return min(h,max(l,x))
def smooth(a,b,x):
 t=clamp((x-a)/(b-a));return t*t*(3-2*t)
def mix(a,b,u):return a*(1-u)+b*u
def bell(x,c,w):return exp(-((x-c)/w)**2)
@functools.lru_cache(maxsize=512)
def col(hexcode):
 c=np.array(bytes_to_rgb(hexcode),dtype=float)/255
 return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
def bytes_to_rgb(s):return list(bytes.fromhex(s.strip('#')))
def color(c):return col(c) if isinstance(c,str) else c
def spline(arr,t):
 t=clamp(t,0,len(arr)-1.00000001)
 i=int(t);u=t-i
 a,b,c,d=[arr[k] for k in (max(0,i-1),i,i+1,min(len(arr)-1,i+2))]
 return b+(.5*u)*((c-a)+u*((2*a-5*b+4*c-d)+u*(3*b-3*c+d-a)))
def axes(rows):
 ab=[i[0] for i in rows]
 vals=[np.array(i[1:]) for i in rows]
 def profile(z):
  j=0
  while j<len(ab)-2 and ab[j+1]<z:j+=1
  return spline(vals,j+clamp((z-ab[j])/(ab[j+1]-ab[j])))
 return profile
def blendbones(a,b,t):
 t=clamp(t)
 return {a:1-t,b:t} if a!=b else {a:1}
def nz(v,default=(1,0,0)):return v.normalized() if v.length>1e-8 else V(default)
def identifier(rna,prop,value):
 return next(e.identifier for e in rna.bl_rna.properties[prop].enum_items if e.identifier==value)
class Paint:
 def __init__(self,name,keys,mat,group='Head'):
  self.name=name; self.v=[];self.f=[];self.co=[];self.w=[];self.targets={k:[] for k in keys}
  self.mat=mat;self.group=group;self.regions=[]
 def pt(self,point,c,w=None,delta=None):
  n=len(self.v)
  p=tuple(point);self.v.append(p);self.co.append(color(c));w=w or self.group
  self.w.append({w:1} if isinstance(w,str) else w)
  for name,points in self.targets.items():points.append(delta.get(name,(0,0,0)) if delta else (0,0,0))
  return n
 def grid(self,n,m,fn,rev=False,loop=False):
  rows=[[fn(i/n,j/m) for i in range(n if loop else n+1)] for j in range(m+1)]
  for a,b in zip(rows,rows[1:]):
   for i in range(n):
    k=(i+1)%len(a)
    face=(a[i],b[i],b[k],a[k])
    self.f.append(face[::-1] if rev else face)
 def stroke(self,pts,width,c,depth=1.,steps=12,n=8,normal=(0,1,0),weights=None,shade=.0,ends=.035,twist=0,delta=None):
  pp=[V(x) for x in pts];L=len(pts)-1
  normal=V(normal)
  def build(t):
   v=spline(pp,t*L);tan=nz(spline(pp,(t+.001)*L)-spline(pp,(t-.001)*L))
   u=nz(tan.cross(normal));a=nz(u.cross(tan))
   theta=twist*t
   u,a=u*cos(theta)+a*sin(theta),a*cos(theta)-u*sin(theta)
   rad=width(t) if callable(width) else width*(ends+(1-ends)*max(0,sin(t*pi))**.53)
   return v,u,a,rad
  row=[build(t/steps) for t in range(steps+1)]
  def vert(u,t):
   v,b,a,rad=row[round(t*steps)]
   q=v+b*(rad*cos(TAU*u))+a*(rad*depth*sin(TAU*u))
   base=color(c(t,u) if callable(c) else c)
   return self.pt(q,base*(1+shade*(.85*sin(TAU*u)+.35*sin(3*TAU*u+t))),weights(q,t) if callable(weights) else weights,delta(q,t) if delta else None)
  self.grid(n,steps,vert,loop=True)
 def orb(self,center,radii,c,w=None,n=14,m=8,delta=None):
  h=V(center)
  def vertex(u,t):
   a=TAU*u;b=(t-.5)*(pi-.003)
   q=h+V((sin(a)*cos(b)*radii[0],cos(a)*cos(b)*radii[1],sin(b)*radii[2]))
   return self.pt(q,(color(c(u,t) if callable(c) else c))*(.84+.26*t),w,delta(q) if delta else None)
  self.grid(n,m,vertex,loop=True)
 def mesh(self,sc,rig):
  data=bpy.data.meshes.new(self.name);data.from_pydata(self.v,[],self.f);data.update()
  o=bpy.data.objects.new(self.name,data);sc.collection.objects.link(o)
  o.parent=rig
  data.polygons.foreach_set('use_smooth',np.ones(len(self.f),dtype=bool))
  co=data.color_attributes.new(name='Gouache',type=identifier(bpy.types.Attribute,'data_type','FLOAT_COLOR'),domain=identifier(bpy.types.Attribute,'domain','POINT'))
  rgba=np.ones((len(self.v),4),dtype='f');rgba[:,:3]=np.clip(self.co,0.,1.)
  co.data.foreach_set('color',rgba.ravel())
  material=bpy.data.materials.new(self.mat);material.use_nodes=True
  bsdf=next(n for n in material.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
  attr=material.node_tree.nodes.new('ShaderNodeVertexColor');attr.layer_name='Gouache';attr.location=(-600,280)
  material.node_tree.links.new(attr.outputs[0],bsdf.inputs[0]);bsdf.inputs['Roughness'].default_value=.83
  data.materials.append(material)
  groups={}
  for i,g in enumerate(self.w):
   for label,a in g.items():
    if a<.0001:continue
    if label not in groups:
     assert label in rig.data.bones,label
     rig.data.bones[label].use_deform=True
     groups[label]=o.vertex_groups.new(name=label)
    groups[label].add([i],float(a),'REPLACE')
  o.modifiers.new('Rig',identifier(bpy.types.Modifier,'type','ARMATURE')).object=rig
  if self.targets:o.shape_key_add(name='Basis')
  for k,ds in self.targets.items():
   key=o.shape_key_add(name=k,from_mix=False);key.value=0
   key.data.foreach_set('co',(np.array(self.v,dtype='f')+np.array(ds,dtype='f')).ravel())
  data.update()
  return o
def source(path,sc,body=False):
 with bpy.data.libraries.load(str(SRC/path),link=False) as (src,dst):dst.objects=[n for n in src.objects if body or n.startswith('Rig')]
 for o in dst.objects:sc.collection.objects.link(o)
 return next(o for o in dst.objects if o.type=='ARMATURE'),next((o for o in dst.objects if o.type=='MESH'),None)
