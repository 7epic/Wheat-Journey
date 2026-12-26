assert bpy.app.background and not bpy.data.filepath
sc=bpy.context.scene
for o in list(sc.objects):bpy.data.objects.remove(o,do_unlink=True)
sc.name='麦穗 · 双人动作'
sc.render.fps=60
sc.frame_start=1
# Use the same baked clips as Godot. Each cut is an independent pose demonstration.
cuts=[
 (1,180,'01  待机','Idle','Idle',.393,13.0,1),
 (181,308,'02  行路','Walk','Walk',.45,0.,2),
 (309,436,'03  牵手','HoldHands_Walk_R','HoldHands_Walk_L',.268,0.,2),
 (437,516,'04  交谈','Chat_Talk','Chat_Talk',.475,43.,1),
 (517,576,'05  拾取','Pickup_L','Pickup_R',.46,11.,1),
 (577,672,'06  相拥','Hug_A','Hug_B',.21,90.,1),
 (673,822,'07  席地休息','SitGround_Rest','SitGround_Rest',.337,-90.,1)]
sc.frame_end=cuts[-1][1]
for row in cuts:sc.timeline_markers.new(row[2],frame=row[0])
def key(ob,name,frame,val):
 setattr(ob,name,val);ob.keyframe_insert(data_path=name,frame=frame)
def animate_actor(is_hero):
 side=1 if is_hero else -1
 sex='m' if is_hero else 'f'
 r,bind,models=traveler(sc,sex,0 if is_hero else 15,5 if is_hero else 1,3 if is_hero else 14,0,0)
 skin=next(ob for ob in r.children if ob.type=='MESH')
 shades=[]
 for mat in skin.data.materials:
  bsdf=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
  mat.diffuse_color=bsdf.inputs[0].default_value
  shades.append(tuple(mat.diffuse_color))
 # Solid viewport uses the same warm leather palette as the linked materials.
 shades[1:]=[(*col(code),1.) for code in ('965934','573124','eaba81','bd8543')]
 rgba=np.ones((len(skin.data.vertices),4),dtype='f')
 for poly in skin.data.polygons:rgba[list(poly.vertices)]=shades[poly.material_index]
 paint=skin.data.color_attributes.new(name='Studio',type=identifier(bpy.types.Attribute,'data_type','FLOAT_COLOR'),domain=identifier(bpy.types.Attribute,'domain','POINT'))
 paint.data.foreach_set('color',rgba.ravel())
 skin.data.color_attributes.active_color=paint
 root=bpy.data.objects.new('行者' if is_hero else '同伴',None)
 sc.collection.objects.link(root)
 r.parent=root;bind.parent=root
 r.hide_set(True);bind.hide_set(True)
 face,clothes=[o.data.shape_keys.key_blocks for o in (models[0],models[2])]
 ad=r.animation_data
 lut={t.strips[0].action.name.split('.')[0]:t.strips[0].action for t in ad.nla_tracks if t.strips}
 ad.action=None;ad.use_nla=True
 for t in ad.nla_tracks:t.mute=True
 tr=ad.nla_tracks.new();tr.name='双人动作 · 60 fps'
 for start,end,title,act1,act2,offset,angle,repeats in cuts:
  nm=act1 if is_hero else act2
  action=lut[nm]
  st=tr.strips.new(title,start,action)
  st.action_slot=action.slots[0];st.repeat=float(repeats)
  st.extrapolation=identifier(bpy.types.NlaStrip,'extrapolation','NOTHING')
  for frame in [start,end]:
   key(root,'location',frame,(-side*offset,0,0))
   key(root,'rotation_euler',frame,(0,0,-side*radians(angle)))
  for f in sorted(set([start,end]+list(range(start,end,3)))):
   t=(f-start)/float(end-start);edge=min(t,1-t)
   wave=smooth(.0,.247,edge)
   k=smooth(.036,.26,t)*(1-smooth(.313,.545,t))
   step=sin((f-start)*TAU/64+.5*pi)
   for name,w in [('stride_L',max(0.,step) if 'Walk' in nm else 0.),('stride_R',max(0.,-step) if 'Walk' in nm else 0.),
                  ('ground',wave if 'Ground' in nm else 0.),('crouch',k if 'Pickup' in nm else 0.),('reach',wave if 'Hug' in nm else 0.)]:
    key(clothes[name],'value',f,w)
   glance=max(bell(f,v+(0 if is_hero else 14),3.4) for v in [107,281,417,528,752])
   if 'Hug' in nm:glance=smooth(.17,.31,edge)
   key(face['blink'],'value',f,glance)
   talking=max(0.,.45+.4*sin(t*25)+.15*sin(t*47))*smooth(.0,.13,edge) if nm=='Chat_Talk' and (t<.48)==is_hero else 0.
   key(face['speak'],'value',f,talking)
 return r,bind,models
hero=animate_actor(True)
friend=animate_actor(False)
for n in [32,225,340,472,535,625,748]:
 sc.frame_set(n)
 print('frame',n,[(r.animation_data.nla_tracks[-1].name,tuple(round(v,3) for v in (r.matrix_world @ r.pose.bones['Hips'].matrix.translation))) for r,_,_ in [hero,friend]])
 if n==340:
  points=[r.matrix_world @ r.pose.bones['Hand.'+sd].matrix @ V((0,.055,0)) for r,sd in [(hero[0],'R'),(friend[0],'L')]]
  print('palm contact',points,(points[1]-points[0]).length)
sc.frame_set(32)
for screen in bpy.data.screens:
 for a in screen.areas:
  if a.type=='VIEW_3D':
   view=a.spaces.active
   view.shading.type=identifier(bpy.types.View3DShading,'type','SOLID')
   view.shading.color_type=identifier(bpy.types.View3DShading,'color_type','VERTEX')
   view.overlay.show_overlays=False
   reg=view.region_3d;reg.view_location=(0,0,.92)
   reg.view_rotation=V((0,-1,-.035)).to_track_quat('-Z','Y')
   reg.view_distance=2.88
   view.shading.show_specular_highlight=False
sc.render.engine='CYCLES'
sc.cycles.samples=10;sc.cycles.use_denoising=True
sc.render.resolution_x=1536;sc.render.resolution_y=1080;sc.render.resolution_percentage=100
w=bpy.data.worlds.new('Day');w.use_nodes=True
bg=next(nd for nd in w.node_tree.nodes if nd.type=='BACKGROUND')
bg.inputs[0].default_value=(.72,.78,.88,1)
bg.inputs[1].default_value=.85;sc.world=w
for pt,energy,size,color in [((2.8,4,5),420,4,(1,.89,.74)),((-2,-3,4),370,3,(1,.97,.84))]:
 bpy.ops.object.light_add(type='AREA',location=pt)
 l=bpy.context.object;l.data.energy=energy;l.data.shape='DISK';l.data.size=size;l.data.color=color
 l.rotation_euler=(V((0,0,1))-l.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.mesh.primitive_plane_add(size=100,location=(0,0,-.002))
floor=bpy.context.object;floor.name='Linen'
mat=bpy.data.materials.new('Linen');mat.diffuse_color=(.49,.58,.55,1)
floor.data.materials.append(mat)
bpy.ops.object.camera_add(location=(0,8,1.54))
cam=bpy.context.object;sc.camera=cam;cam.data.type='ORTHO';cam.data.ortho_scale=2.88
cam.rotation_euler=(V((0,0,.91))-cam.location).to_track_quat('-Z','Y').to_euler()
cam.data.clip_end=200.
sc.render.image_settings.file_format='PNG'
sc.render.filepath='//travelers_studio.png'
bpy.ops.file.pack_all()
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(WORK/'rehearsal'/'Travelers.blend'),compress=True)
sc.render.filepath=str(WORK/'rehearsal'/'duo.png')
bpy.ops.render.render(write_still=True)
sc.render.resolution_percentage=52
sc.cycles.samples=5
for f in [340,625,748]:
 sc.frame_set(f)
 sc.render.filepath=str(WORK/('reel_'+str(f)+'.png'))
 bpy.ops.render.render(write_still=True)
