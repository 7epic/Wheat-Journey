"""Blender 5.3. One mesh, one dry-brush paint layer and a vertex glaze per prop.
Run from Blender (MCP) with ROOT set to the project root and IDS to a list of IDs.
Only the isolated temporary atelier under ROOT is written.
"""
import bpy, random, math, json, struct, traceback
import numpy as np
from math import sin, cos, pi, tau, sqrt
from mathutils import Vector as V, Matrix, Euler
from pathlib import Path

ROOT = Path(ROOT)
OUT = ROOT/'.dsh-tmp/prop_atelier'
for sub in ['models','icons','texture']:
    (OUT/sub).mkdir(exist_ok=True, parents=True)
TOOL = ROOT/'tools/prop_atelier'
U = random.uniform
Z = V((0,0,1))
X = V((1,0,0))
Y = V((0,1,0))
def srgb(hexcolor):
    return V([((int(hexcolor[i:i+2],16)/255+.055)/1.055)**2.4 for i in range(0,6,2)])
def tint(c, f):
    return (srgb(c) if isinstance(c,str) else V(c))*f
def mix(c,d,t):
    return tint(c,1).lerp(tint(d,1),t)
def rot(axis,angle):
    return Matrix.Rotation(angle,3,axis)
def unit(a):
    return V(a).normalized()
def around(d):
    return unit(d).cross(Y if abs(unit(d).y)<.92 else Z).normalized()

class Brush:
    def __init__(self):
        self.points=[]; self.faces=[]; self.paint=[]; self.flat=[]
    def pt(self,p,c,f=1):
        self.points.append(V(p))
        self.paint.append(tint(c,f*U(.949,1.051)))
        return len(self.points)-1
    def face(self,idx,flat=False):
        self.faces.append(tuple(idx)); self.flat.append(flat)
    def join(self,rows,loop=True,caps=False,flat=False):
        n=len(rows[0])
        for a,b in zip(rows,rows[1:]):
            for j in range(n if loop else n-1):
                k=(j+1)%n
                self.face([a[j],a[k],b[k],b[j]],flat)
        if caps:
            self.face(rows[0][::-1],True)
            self.face(rows[-1],True)
    def transform(self,start,mat,center=(0,0,0),delta=(0,0,0)):
        for i in range(start,len(self.points)):
            self.points[i]=V(center)+mat@(self.points[i]-V(center))+V(delta)

def tube(points,radii,c,n=8,flute=0,flat=False):
    pts=list(map(V,points)); rows=[]
    if isinstance(radii,(float,int)): radii=[radii]*len(pts)
    if not isinstance(c,list): c=[c]*len(pts)
    a=around(pts[1]-pts[0])
    for i,p in enumerate(pts):
        d=unit(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)])
        b=unit(d.cross(a)); a=b.cross(d); row=[]
        for j in range(n):
            t=tau*j/n
            v=cos(t)*a+sin(t)*b
            row.append(B.pt(p+v*radii[i]*(1+flute*cos(4*t+i*.61)),c[i],.91+.11*v.z-.06*v.x+.055*cos(3*t)))
        rows.append(row)
    B.join(rows,caps=True,flat=flat)

def lathe(o,profile,c,n=24,sy=1,wob=0,flat=False):
    rows=[]
    for i,rh in enumerate(profile):
        r,h=rh[:2]; row=[]
        for j in range(n):
            a=tau*j/n
            rr=r*(1+wob*(.63*sin(3*a+i*.3)+.37*cos(7*a-.33*i)))
            color=rh[2] if len(rh)>2 else c
            row.append(B.pt(V(o)+V((rr*cos(a),rr*sin(a)*sy,h)),color,.934-.095*cos(a)+.045*sin(3*a+i*.33)))
        rows.append(row)
    B.join(rows,caps=True,flat=flat)

def oval(o,r,c,axis=Z,n=12,m=8,warp=0,flat=False,tip=0,twist=0):
    d=unit(axis); a=rot(d,twist)@around(d); b=d.cross(a)
    rows=[]
    for i in range(m+1):
        v=pi*(i/m-.5)*.995
        row=[]
        for j in range(n):
            u=tau*j/n
            wob=1+warp*(.51*sin(3*u+4*v)+.33*cos(5*u-2*v)+.16*sin(7*u+v))
            w=cos(v)*(1-tip*sin(v))*wob
            off=(r[0]*w*cos(u)*a+r[1]*w*sin(u)*b+r[2]*sin(v)*d)
            col=mix(c[0],c[1],(sin(v)+1)*.5) if isinstance(c,list) else c
            row.append(B.pt(V(o)+off,col,.9+.12*sin(v)-.05*cos(u)+.05*cos(4*u+2*v)))
        rows.append(row)
    B.join(rows,caps=True,flat=flat)

def ring(o,rx,ry,r,c,axis=Z,n=24,sides=7):
    d=unit(axis); a=around(d); b=d.cross(a); rows=[]
    for i in range(n):
        t=tau*i/n; p=V(o)+rx*cos(t)*a+ry*sin(t)*b; normal=cos(t)*a+sin(t)*b
        rows.append([B.pt(p+r*(cos(tau*j/sides)*normal+sin(tau*j/sides)*d),c,.91+.12*sin(tau*j/sides)) for j in range(sides)])
    B.join(rows+rows[:1])

def leaf(p,q,width,c='729845',bend=.08,normal=(0,-1,.75),vein=True,serrate=0,shape=.84):
    p=V(p); q=V(q); d=unit(q-p); a=unit(d.cross(V(normal)))
    up=a.cross(d); rows=[]; mid=[]
    for i in range(11):
        t=i/10; w=width*max(.009,sin(pi*t)**shape)*(1-serrate*(i%2))
        ctr=p.lerp(q,t)+bend*sin(pi*t)*up+width*.08*sin(tau*t)*a
        mid.append(ctr+up*.002)
        col=mix(c,'f5db80',.03+.16*t) if isinstance(c,str) else mix(*c,t)
        rows.append([B.pt(ctr+a*w*x-up*(abs(x)*w*.28),col,f) for x,f in [(-1,.79),(-.43,1.06),(0,1.18),(.36,.96),(1,.68)]])
    B.join(rows,False)
    if vein: tube(mid,[min(.009,width*.09)*(1-.93*i/10) for i in range(11)],mix(col,'fce792',.4),5)

def drop(p,q,r,c,**kw):
    p=V(p); q=V(q)
    oval((p+q)*.5,(r,r*.84,(q-p).length*.5),c,q-p,tip=.28,**kw)

def bez(a,b,c,d,n=14):
    return [V(a)*(1-t)**3+V(b)*3*t*(1-t)**2+V(c)*3*t*t*(1-t)+V(d)*t**3 for t in (j/n for j in range(n+1))]

def stroke_texture():
    # Overlaid broken strokes. Each daub has a bristled edge, a dry centre and a warm or cool glaze.
    size=256; rng=np.random.default_rng(7731)
    paint=np.full((size,size,3),.845)
    for count,L,W,depth in [(205,26,8,.19),(510,13,2.8,.118),(960,6,1.3,.075)]:
        for _ in range(count):
            x0,y0=rng.integers(size,size=2)
            a=rng.normal(.51,.33)+.38*sin(tau*y0/size)
            h=int(L*1.35)
            y,x=np.mgrid[-h:h,-h:h]; u=(x*cos(a)+y*sin(a))/L
            v=(y*cos(a)-x*sin(a))/W+.42*u*u
            mask=np.clip((1-u*u-v*v)*4,0,1)*(.68+.23*np.cos(18*v)+.09*rng.random(u.shape))
            ix=((y+y0)%size,(x+x0)%size)
            paint[ix]+=mask[:,:,None]*rng.uniform(-depth,depth)*np.array([1.02,1,.82])
    paint+=rng.normal(0,.024,(size,size,1))
    rgba=np.ones((size,size,4),dtype='f')
    rgba[:,:,:3]=np.clip(paint,.42,1)**2.2
    img=bpy.data.images.new('Trail | Linen pigment',width=size,height=size,alpha=False,float_buffer=True)
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw=str(OUT/'texture/dry_brush.png')
    img.file_format='PNG'; img.save()
    tex=bpy.data.images.load(img.filepath_raw)
    bpy.data.images.remove(img)
    tex.pack()
    return tex

def setup():
    global studio,mat,cam
    studio=bpy.data.scenes.new('Field studies')
    try: studio.render.engine='CYCLES'
    except TypeError as err: raise RuntimeError(str(err))
    studio.cycles.samples=12
    studio.cycles.max_bounces=3
    studio.cycles.use_denoising=True
    studio.render.resolution_x=studio.render.resolution_y=512
    studio.render.resolution_percentage=100
    studio.render.film_transparent=True
    studio.render.image_settings.file_format='PNG'
    studio.render.image_settings.color_mode='RGBA'
    studio.view_settings.view_transform='Standard'
    studio.world=bpy.data.worlds.new('Apricot bounce')
    studio.world.color=(.49,.44,.46)
    for i,(pos,col,energy,sz) in enumerate([
        ((-3,-3,5),(1,.88,.72),530,4.0),
        ((3,-2,2),(.70,.85,1),130,3.2),
        ((1,2,3),(1,.82,.54),360,2.7)]):
        light=bpy.data.lights.new('Softbox '+str(i),'AREA')
        light.energy=energy; light.size=sz; light.color=col
        ob=bpy.data.objects.new(light.name,light)
        ob.location=pos; ob.rotation_euler=(-V(pos)).to_track_quat('-Z','Y').to_euler()
        studio.collection.objects.link(ob)
    cam=bpy.data.objects.new('Botanical plate',bpy.data.cameras.new('Orthographic'))
    cam.data.type='ORTHO'; studio.collection.objects.link(cam); studio.camera=cam
    mat=bpy.data.materials.new('Sienna | Dry brush on linen')
    mat.use_nodes=True; mat.use_backface_culling=False
    nodes=mat.node_tree.nodes; link=mat.node_tree.links.new
    bs=next(n for n in nodes if n.type=='BSDF_PRINCIPLED')
    bs.inputs['Roughness'].default_value=.85
    attr=nodes.new('ShaderNodeVertexColor'); attr.layer_name='Glaze'; attr.location=(-830,300)
    tex=nodes.new('ShaderNodeTexImage'); tex.image=stroke_texture(); tex.location=(-880,0)
    m=nodes.new('ShaderNodeMixRGB'); m.blend_type='MULTIPLY'; m.inputs[0].default_value=1; m.location=(-510,100)
    link(attr.outputs[0],m.inputs[1]); link(tex.outputs[0],m.inputs[2]); link(m.outputs[0],bs.inputs['Base Color'])


def export_glb(mesh,key,span):
    # Serialize the actual triangulated Blender mesh. Use one embedded PNG across
    # COLOR_0 * baseColorTexture so importers need no custom Blender node graph.
    buf=bytearray(); views=[]; access=[]
    def pack(data):
        offset=len(buf)
        buf.extend(data); buf.extend(bytes(-len(buf)%4))
        views.append(dict(buffer=0,byteOffset=offset,byteLength=len(data)))
        return len(views)-1
    def attr(data,kind='VEC3'):
        a=np.array(data,dtype='<u4' if kind=='SCALAR' else '<f4')
        access.append(dict(bufferView=pack(a.tobytes()),componentType=5125 if kind=='SCALAR' else 5126,count=len(a),type=kind,
                           min=np.atleast_1d(a.min(axis=0)).tolist(),max=np.atleast_1d(a.max(axis=0)).tolist()))
        return len(access)-1
    def godot(p): return (p[0],p[2],-p[1])
    # Split flat facets and UV seams at loop corners; Godot welds matching rows.
    mesh.calc_loop_triangles()
    corners=[j for tri in mesh.loop_triangles for j in tri.loops]
    normals=mesh.corner_normals
    data=[]; idx=[]; lut={}
    for j in corners:
        v=mesh.loops[j].vertex_index; normal=tuple(normals[j].vector)
        pair=(v,normal)
        if pair not in lut:
            lut[pair]=len(data)
            data.append((godot(mesh.vertices[v].co*span),godot(normal),tuple(mesh.color_attributes[0].data[v].color)[:3],
                         (UV[v][0],1-UV[v][1])))
        idx.append(lut[pair])
    p,n,c,t=zip(*data)
    primitive=dict(attributes=dict(POSITION=attr(p),NORMAL=attr(n),COLOR_0=attr(c),TEXCOORD_0=attr(t,'VEC2')),
                   indices=attr(idx,'SCALAR'),material=0)
    view=pack((OUT/'texture/dry_brush.png').read_bytes())
    g=dict(asset=dict(version='2.0',generator='Blender '+bpy.app.version_string+' | Field studies'),
           scene=0,scenes=[dict(nodes=[0])],nodes=[dict(mesh=0,name='Field_'+key)],
           meshes=[dict(name=key,primitives=[primitive])],buffers=[dict(byteLength=len(buf))],
           bufferViews=views,accessors=access,images=[dict(bufferView=view,mimeType='image/png',name='Linen_'+key)],
           textures=[dict(source=0)],materials=[dict(name='Sienna_'+key,doubleSided=True,
              pbrMetallicRoughness=dict(baseColorTexture=dict(index=0),metallicFactor=0,roughnessFactor=.85))])
    meta=json.dumps(g,separators=(',',':')).encode()
    meta+=b' '*(-len(meta)%4)
    with (OUT/'models'/(key+'.glb')).open('wb') as f:
        f.write(struct.pack('<4sIII4s',b'glTF',2,len(buf)+len(meta)+28,len(meta),b'JSON'))
        f.write(meta); f.write(struct.pack('<I4s',len(buf),b'BIN')); f.write(buf)

def build(key,render=True,export=True):
    global B,UV
    random.seed('autumn-light-'+key); B=Brush()
    span,elev,azim=make(key)
    xyz=np.array(B.points)
    mn=xyz.min(axis=0); mx=xyz.max(axis=0)
    xyz=(xyz-[(mn[0]+mx[0])/2,(mn[1]+mx[1])/2,mn[2]])/max(mx-mn)
    UV=np.array([(1.28*x+.87*y+.17*z,1.33*z+.84*y-.31*x) for x,y,z in xyz],dtype='f')
    mesh=bpy.data.meshes.new(key)
    mesh.from_pydata(xyz.tolist(),[],B.faces); mesh.update()
    paint=mesh.color_attributes.new(name='Glaze',type='FLOAT_COLOR',domain='POINT')
    paint.data.foreach_set('color',np.array([[min(1,max(0,a)) for a in c]+[1] for c in B.paint],dtype='f').ravel())
    uv=mesh.uv_layers.new(name='Pigment')
    uv.data.foreach_set('uv',UV[[l.vertex_index for l in mesh.loops]].ravel())
    mesh.polygons.foreach_set('use_smooth',np.logical_not(B.flat))
    mesh.materials.append(mat); mesh.update()
    ob=bpy.data.objects.new('Study_'+key,mesh); studio.collection.objects.link(ob)
    ob['display_metres']=span
    if export and span: export_glb(mesh,key,span)
    if render:
        studio.view_settings.exposure=-.52 if key in ('B01','M05','M10','M11','M12','P08') else 0
        for other in studio.objects:
            if other.type=='MESH': other.hide_render=(other!=ob)
        el,az=math.radians(elev),math.radians(azim)
        direction=V((sin(az)*cos(el),-cos(az)*cos(el),sin(el)))
        quat=(-direction).to_track_quat('-Z','Y')
        frame=xyz @ np.array(quat.to_matrix())
        center=(frame.min(axis=0)+frame.max(axis=0))*.5
        cam.location=quat@V(center)+direction*5
        cam.rotation_euler=quat.to_euler()
        cam.data.ortho_scale=max(np.ptp(frame,axis=0)[:2])*1.083
        studio.render.filepath=str(OUT/'icons'/(key+'.png'))
        bpy.ops.render.render(write_still=True,scene=studio.name)
    return ob

def batch(ids):
    setup()
    log=OUT/'batch.log'
    log.write_text('Blender '+bpy.app.version_string+'\n')
    obs=[]
    for key in ids:
        try:
            ob=build(key,not key.startswith('NODE_'))
            obs.append(ob)
            with log.open('a') as f: f.write(key+' '+str(len(ob.data.loop_triangles))+' triangles\n')
        except Exception:
            with log.open('a') as f: f.write(traceback.format_exc())
            return
    for i,ob in enumerate(obs):
        ob.hide_render=False; ob.location=((i%9)*1.45,(i//9)*1.65,0)
    bpy.data.libraries.write(str(OUT/'field_studies.blend'),{studio},compress=True)
    with log.open('a') as f: f.write('DONE\n')

def source_library():
    """Pack the 68 editable meshes in an isolated scene, without changing the open file."""
    setup()
    items=json.loads((ROOT/'data/items_v12.json').read_text(encoding='utf-8-sig'))
    keys=list(items['items'])+[p['id'] for p in items['drop_pools']['tool_node']]
    for i,key in enumerate(keys):
        ob=build(key,False,False)
        label=items['items'][key]['name'] if key in items['items'] else next(p['name'] for p in items['drop_pools']['tool_node'] if p['id']==key)
        ob.name=key+' · '+label
        ob.data.name='Mesh_'+key
        ob['catalog_id']=key
        ob.location=(1.39*(i%9),1.62*(i//9),0)
    cam.location=(5.6,-5.2,15)
    cam.rotation_euler=(V((5.6,5.8,.4))-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=13.45
    studio.world.color=(.76,.73,.68)
    bpy.data.libraries.write(str(OUT/'trail_library.blend'),{studio},compress=True)
    print('Packed source meshes',len(keys))

for module in ('samples.py','harvest.py','goods.py','outfitter.py'):
    source=TOOL/module
    if source.exists(): exec(compile(source.read_text(encoding='utf-8'),str(source),'exec'))
if 'IDS' in globals():
    batch(IDS)
