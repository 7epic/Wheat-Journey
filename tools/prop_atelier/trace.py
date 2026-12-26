"""Trace opacity, close hairline cuts, keep finger holes and build compound convex resources.
Run after studio.py from project root. Requires numpy, Pillow and shapely >=2.1.
Generated files remain in the atelier until explicitly published.
"""
from pathlib import Path
import sys, json, shutil, struct
import numpy as np
from PIL import Image
import shapely as sh

root=Path(__file__).resolve().parents[2]
out=root/'.dsh-tmp/prop_atelier'
dest=root/'assets/field_items'
(out/'shapes').mkdir(exist_ok=True)
data=json.loads((root/'data/items_v12.json').read_text(encoding='utf-8-sig'))
first='W01 W02 M01 M02 P09'.split()
pilot='--pilot' in sys.argv
ids=first if pilot else list(data['items'])
road=set(first if pilot else [r['id'] for rows in data['drop_pools'].values() for r in rows]+['M06'])
def path(sub):
    return 'res://assets/field_items/'+sub
def split(poly):
    # Start with a constrained partition; combine adjacent triangles if the hull
    # adds less than a narrow shaving to the silhouette.
    parts=list(sh.constrained_delaunay_triangles(poly).geoms)
    while True:
        best=None
        pairs=sh.STRtree(parts).query(parts,predicate='intersects').T
        for a,b in pairs:
            if a>=b: continue
            one,two=parts[a],parts[b]
            edge=one.intersection(two).length
            if edge<.02: continue
            hull=sh.convex_hull(sh.GeometryCollection([one,two]))
            err=hull.area-one.area-two.area
            if err>min(1.9,edge*.33): continue
            score=edge/(1+err*8)
            if not best or best[0]<score: best=score,a,b,hull
        if not best: return parts
        _,a,b,hull=best
        parts[a]=hull; parts.pop(b)
def trace(k):
    img=Image.open(out/'icons'/(k+'.png'))
    assert img.mode=='RGBA'
    mask=np.asarray(img)[:,:,3]>=92
    assert not mask[[0,-1]].any() and not mask[:,[0,-1]].any()
    y,x=np.nonzero(mask)
    w=np.ptp(x)+1
    h=np.ptp(y)+1
    scale=max(data['items'][k]['size_cm'])*10/max(w,h)
    cx,cy=x.mean()+.5,y.mean()+.5
    # Vertical runs exactly reconstruct the thresholded silhouette, including holes.
    change=np.diff(np.pad(mask.astype('i1'),((0,0),(1,1))),axis=1)
    rows,l=np.where(change==1); _,r=np.where(change==-1)
    raw=sh.union_all(sh.box((l-cx)*scale,(rows-cy)*scale,(r-cx)*scale,(rows+1-cy)*scale))
    soft=raw.simplify(.52).buffer(1.6,quad_segs=2).buffer(-1.44,quad_segs=2)
    pieces=[]
    for p in sh.get_parts(soft):
        if p.area<5: continue
        outline=sh.Polygon(p.exterior,[hole for hole in p.interiors if sh.Polygon(hole).area>29])
        simple=outline.simplify(max(1.15,max(w,h)*scale*.009))
        pieces+=split(simple)
    pieces=[p for p in pieces if p.area>1.2]
    match=sh.union_all(pieces)
    iou=match.intersection(raw).area/match.union(raw).area
    print('%s   %5.1f x %5.1f   %2d convex   overlap %.3f'%(k,w*scale,h*scale,len(pieces),iou),flush=True)
    assert len(pieces)>0 and iou>.76
    text='[gd_resource type="Resource" script_class="FieldFootprint" format=3]\n\n'
    text+='[ext_resource type="Script" path="res://data/types/field_footprint.gd" id="1"]\n\n'
    refs=[]
    for i,p in enumerate(pieces):
        ref='hull_'+str(i)
        refs.append('SubResource("'+ref+'")')
        text+='[sub_resource type="ConvexPolygonShape2D" id="'+ref+'"]\n'
        text+='points = PackedVector2Array('+', '.join('%.3f, %.3f'%(x,y) for x,y in list(sh.orient_polygons(p,exterior_cw=False).exterior.coords)[:-1])+')\n\n'
    text+='[resource]\nscript = ExtResource("1")\nitem_id = "'+k+'"\nimage_path = "'+path('icons/'+k+'.png')+'"\n'
    text+='anchor_px = Vector2(%.3f, %.3f)\nvisible_size = Vector2(%.3f, %.3f)\nsprite_scale = %.8f\n'%(cx,cy,w*scale,h*scale,scale)
    text+='parts = Array[ConvexPolygonShape2D](['+', '.join(refs)+'])\n'
    (out/'shapes'/(k+'.tres')).write_text(text,encoding='utf-8')

def habitat(k):
    if k in 'W01 P04 M02 M09 M10 NODE_C'.split(): return 'bank'
    if k in 'W04 P01 P02 P05 P06 P08 P09 M03'.split(): return 'field'
    if k in 'W02 W03 W08 P03 P07 P10 M01 M05 M12 NODE_A NODE_W'.split(): return 'wood'
    return 'trail'

entries={}
for k in ids:
    if not ('--rest' in sys.argv and (out/'shapes'/(k+'.tres')).exists()): trace(k)
    entries[k]={'body_path':path('shapes/'+k+'.tres')}
for k in data['bags']:
    entries.setdefault(k,{})['bag_path']=path('bags/'+k+'.svg')
for k in sorted(road):
    buf=(out/'models'/(k+'.glb')).read_bytes()
    assert buf[:4]==b'glTF' and len(buf)==struct.unpack_from('<I',buf,8)[0]
    j=json.loads(buf[20:20+struct.unpack_from('<I',buf,12)[0]])
    assert j['images'] and j['accessors'][0]['count']>90
    entries.setdefault(k,{}).update(scene_path=path('models/'+k+'.glb'),habitat=habitat(k))
head='[gd_resource type="Resource" script_class="AssetManifest" format=3]\n\n[ext_resource type="Script" path="res://data/types/asset_manifest.gd" id="1"]\n\n[resource]\nscript = ExtResource("1")\nentries = '
(out/'field_art.tres').write_text(head+'{\n'+',\n'.join(json.dumps(k)+': '+json.dumps(e) for k,e in entries.items())+'\n}\n')
if '--publish' in sys.argv:
    for folder,ext in [('models','.glb'),('icons','.png'),('texture','.png'),('shapes','.tres'),('bags','.svg')]:
        (dest/folder).mkdir(parents=True,exist_ok=True)
        for src in (out/folder).glob('*'+ext):
            dst=dest/folder/src.name
            if not dst.exists(): shutil.copyfile(src,dst)
            elif dst.read_bytes()!=src.read_bytes(): print('Preserving existing',dst)
    shutil.copyfile(out/'field_art.tres',root/'data/field_art.tres')
