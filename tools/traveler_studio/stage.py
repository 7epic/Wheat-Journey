def shape_skin(co,rigdata):
 pts=co.copy()
 neck=(pts[:,2]>1.14)&(abs(pts[:,0])<.16)
 pts[neck,0]*=.65;pts[neck,1]*=.70
 for s in (-1,1):
  step=rigdata.bones['Shin.'+('R' if s==1 else 'L')]
  foot=np.array(step.tail_local)
  sock=(pts[:,2]>.177)&(pts[:,2]<.29)&(pts[:,0]*s>0)
  pts[sock,:2]=foot[:2]+(pts[sock,:2]-foot[:2])*.70
  bone=rigdata.bones['Forearm.'+('R' if s==1 else 'L')]
  a,b=np.array(bone.head_local),np.array(bone.tail_local)
  t=np.clip((pts-a)@(b-a)/np.sum((b-a)**2),0,1)
  center=a+(b-a)*t[:,None]
  u=np.clip((pts[:,2]-b[2]-.016)/.061,0,1)*(s*pts[:,0]>.20)
  pts+=(center-pts)*u[:,None]*.39
 return pts
def pose(sc,r,name,frame):
 ad=r.animation_data
 ad.use_nla=False
 ad.action=None
 for b in r.pose.bones:b.matrix_basis=Matrix.Identity(4)
 a=next(t.strips[0].action for t in ad.nla_tracks if t.strips and t.strips[0].action.name.split('.')[0]==name)
 ad.action=a;ad.action_slot=a.slots[0]
 sc.frame_set(frame)
def traveler(sc,g,face,hid,oid,x,ang,act='Idle',frame=30,body='med',smile=.64,seat=0):
 r,skin=source('bodies/char_body_'+g+'_'+body+'.blend',sc,True)
 r.location.x=x;r.rotation_euler.z=radians(ang)
 pose(sc,r,act,frame)
 with bpy.data.libraries.load(str(HERE/'Bind.blend'),link=False) as (src,dst):dst.objects=src.objects
 rig=dst.objects[0]
 sc.collection.objects.link(rig)
 rig.location.x=x;rig.rotation_euler.z=radians(ang)
 for b in rig.pose.bones:
  con=b.constraints.new(identifier(bpy.types.Constraint,'type','COPY_TRANSFORMS'));con.target=r;con.subtarget=b.name
  con.owner_space=identifier(bpy.types.Constraint,'owner_space','POSE')
  con.target_space=identifier(bpy.types.Constraint,'target_space','POSE')
 models=[portrait(face).mesh(sc,rig),hair(g,hid).mesh(sc,rig),jacket(oid).mesh(sc,rig)]
 for o in models:
  for k,value in {'fit_female':int(g=='f'),'smile_warm':smile,'fit_slim':int(body=='slim'),'fit_full':int(body=='full'),'sit':seat}.items():
   if k in o.data.shape_keys.key_blocks:o.data.shape_keys.key_blocks[k].value=value
 mat=skin.data.materials[0]
 node=next(n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
 node.inputs[0].default_value=(*col(INDEX['faces'][face]['skin_hex']),1)
 r.hide_render=True;rig.hide_render=True
 return r,rig,models
