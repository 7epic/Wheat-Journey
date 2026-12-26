# glTF 2.0. Retain the project's exact node tree and inverse bind matrices.
def read_glb(path):
 raw=path.read_bytes(); n=int.from_bytes(raw[12:16],'little')
 return json.loads(raw[20:20+n]),bytearray(raw[28+n:])
def write_glb(path,j,b):
 b+=bytes(-len(b)%4)
 j['buffers']=[{'byteLength':len(b)}]
 for mat in j.get('materials',[]):mat['name']='Atelier_'+mat['name']
 j['asset']['generator']='Blender - Wheat Atelier'
 d=json.dumps(j,ensure_ascii=False,separators=(',',':')).encode()
 d+=b' '*(-len(d)%4)
 path.parent.mkdir(exist_ok=True,parents=True)
 path.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(d)+len(b),len(d),b'JSON')+d+struct.pack('<I4s',len(b),b'BIN\0')+b)
def arr(j,b,i):
 a=j['accessors'][i];view=j['bufferViews'][a['bufferView']]
 n={'VEC3':3,'VEC4':4,'VEC2':2,'MAT4':16,'SCALAR':1}[a['type']]
 dt={5121:'u1',5123:'u2',5125:'u4',5126:'f4'}[a['componentType']]
 return np.frombuffer(b,dtype=dt,offset=view.get('byteOffset',0)+a.get('byteOffset',0),count=n*a['count']).reshape(-1,n)
def axes3(v):
 u=np.array(v,dtype='<f4')[:,[0,2,1]]
 u[:,2]*=-1;return u
def bounds(a,v):
 a.update(min=v.min(axis=0).tolist(),max=v.max(axis=0).tolist())
def emit(m,mesh,dst):
 j,buf=read_glb(LIB/'faces/char_face_00.glb')
 bind=arr(j,buf,j['skins'][0]['inverseBindMatrices']).copy()
 j={k:j[k] for k in ('asset','scene','scenes','nodes','skins')}
 j['accessors']=[];j['bufferViews']=[];buf=bytearray()
 def write(x,kind='VEC3',limit=False,ctype=5126,norm=False):
  buf.extend(bytes(-len(buf)%4))
  data=np.asarray(x,dtype={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[ctype])
  a={'bufferView':len(j['bufferViews']),'componentType':ctype,'count':len(data),'type':kind}
  if norm:a['normalized']=True
  if limit:bounds(a,data)
  j['bufferViews'].append({'buffer':0,'byteLength':data.nbytes,'byteOffset':len(buf)})
  buf.extend(data.tobytes());j['accessors'].append(a)
  return len(j['accessors'])-1
 j['skins'][0]['inverseBindMatrices']=write(bind,'MAT4')
 j['nodes'][73]['name']=m.name;j['nodes'][74]['name']='Rig_'+m.name
 lookup={j['nodes'][node]['name']:idx for idx,node in enumerate(j['skins'][0]['joints'])}
 joints=np.zeros((len(m.v),4),dtype='u1');weights=np.zeros((len(m.v),4),'f')
 for k,group in enumerate(m.w):
  for slot,(key,value) in enumerate(group.items()):
   joints[k,slot]=lookup[key];weights[k,slot]=value
 assert np.max(abs(weights.sum(axis=1)-1))<1.e-5
 me=mesh.data;me.calc_loop_triangles()
 idx=np.empty(len(me.loop_triangles)*3,'i');me.loop_triangles.foreach_get('vertices',idx)
 n=np.empty(len(m.v)*3,'f');me.vertices.foreach_get('normal',n)
 rgba=np.ones((len(m.v),4),'f');rgba[:,:3]=np.clip(m.co,0,1)
 attributes={'POSITION':write(axes3(m.v),limit=True),'NORMAL':write(axes3(n.reshape(-1,3))),'COLOR_0':write(np.round(rgba*65535),'VEC4',ctype=5123,norm=True),'JOINTS_0':write(joints,'VEC4',ctype=5121),'WEIGHTS_0':write(weights,'VEC4')}
 uv=np.array(m.v)[:,[0,2]]
 uv=(uv-uv.min(0))/np.maximum(uv.max(0)-uv.min(0),1.e-5)
 attributes['TEXCOORD_0']=write(uv,'VEC2')
 prim={'attributes':attributes,'indices':write(idx,'SCALAR',ctype=5123),'material':0,'targets':[]}
 for key,morph in m.targets.items():
  prim['targets'].append({'POSITION':write(axes3(morph),limit=True)})
 j['meshes']=[{'name':m.name,'primitives':[prim],'weights':[0]*len(m.targets),'extras':{'targetNames':list(m.targets)}}]
 j['materials']=[{'name':m.mat,'doubleSided':True,'pbrMetallicRoughness':{'baseColorFactor':[1,1,1,1],'metallicFactor':0,'roughnessFactor':.85}}]
 if m.mat=='Mat_Coat':
  trousers=np.array([any(b.startswith(('Shin.','Thigh.')) for b in wt) for wt in m.w])
  tri=idx.reshape(-1,3);mask=trousers[tri[:,0]]
  other=dict(prim,material=1)
  prim['indices']=write(tri[~mask].ravel(),'SCALAR',ctype=5123)
  other['indices']=write(tri[mask].ravel(),'SCALAR',ctype=5123)
  j['materials'].append(dict(j['materials'][0],name='Mat_Pants'))
  j['meshes'][0]['primitives'].append(other)
 write_glb(dst/(m.name+'.glb'),j,buf)
def module(category,i,folder,src=True):
 if category=='faces':design=portrait(i)
 elif category=='hair':design=hair('m' if i<10 else 'f',i%10)
 elif category=='outfits':design=jacket(i)
 sc=bpy.data.scenes.new('Wheat_'+design.name)
 rig,_=source('faces/char_face_00.blend',sc)
 rig.name='Rig_'+design.name
 mesh=design.mesh(sc,rig)
 emit(design,mesh,folder/'models'/category)
 if src:
  path=folder/'source'/category/(design.name+'.blend')
  path.parent.mkdir(parents=True,exist_ok=True)
  bpy.data.libraries.write(str(path),{sc},compress=True)
 print(design.name,len(design.v),len(design.f)*2,flush=True)
 bpy.data.scenes.remove(sc)
 for ob in (mesh,rig):bpy.data.objects.remove(ob,do_unlink=True)
def bodyfile(key,folder,animate=True):
 name='char_body_'+key
 j,buf=read_glb(LIB/('bodies/'+name+'.glb'))
 sc=bpy.data.scenes.new('Wheat_'+name)
 rig,_=source('bodies/'+name+'.blend',sc)
 for pri in j['meshes'][0]['primitives']:
  if j['materials'][pri['material']]['name']in ('Mat_Skin','Mat_Cream'):
   k=pri['attributes']['POSITION']
   v=arr(j,buf,k)
   bl=v[:,[0,2,1]].copy();bl[:,1]*=-1
   v[:]=axes3(shape_skin(bl,rig.data));bounds(j['accessors'][k],v)
   del v
 j['meshes'][0]['primitives']=[p for p in j['meshes'][0]['primitives'] if j['materials'][p['material']]['name']!='Mat_Cream']
 if animate:bake_actions(j,buf,rig,sc,key)
 write_glb(folder/'models'/'bodies'/(name+'.glb'),j,buf)
 bpy.data.scenes.remove(sc);bpy.data.objects.remove(rig,do_unlink=True)
 print(name,len(j.get('animations',[])),flush=True)

def body_source(dest,key):
 assert bpy.app.background
 bpy.ops.wm.read_factory_settings(use_empty=True)
 sc=bpy.context.scene;sc.render.fps=60
 name='char_body_'+key
 path=dest/('models/bodies/'+name+'.glb')
 bpy.ops.import_scene.gltf(filepath=str(path),bone_heuristic='BLENDER',disable_bone_shape=True,import_pack_images=True)
 sc.name=name
 r=next(obj for obj in sc.objects if obj.type=='ARMATURE')
 assert len(r.data.bones)==73 and len(bpy.data.actions)==21
 r.animation_data.use_nla=False
 for t in r.animation_data.nla_tracks:t.mute=True
 for a in bpy.data.actions:a.use_fake_user=True
 idle=bpy.data.actions.get('Idle')
 r.animation_data.action=idle;r.animation_data.action_slot=idle.slots[0]
 sc.frame_start=1;sc.frame_end=int(idle.frame_range.y);sc.frame_set(1)
 for screen in bpy.data.screens:
  for a in screen.areas:
   if a.type=='VIEW_3D':
    v=a.spaces.active
    v.region_3d.view_location=(0,0,.85)
    v.region_3d.view_distance=4.13
    v.region_3d.view_rotation=V((0,-1,-.045)).to_track_quat('-Z','Y')
    v.overlay.show_overlays=False
    v.shading.color_type=identifier(bpy.types.View3DShading,'color_type','MATERIAL')
 bpy.ops.file.pack_all()
 out=dest/('source/bodies/'+name+'.blend')
 out.parent.mkdir(parents=True,exist_ok=True)
 bpy.context.preferences.filepaths.save_version=0
 bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True)
 print(name,'bones',len(r.data.bones),'actions',len(bpy.data.actions),[ob.name for ob in sc.objects],flush=True)
