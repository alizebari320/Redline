#!/usr/bin/env python3
"""Import already-authored real-car GLBs, with bounded triangle counts and independent wheel pivots.

Requires numpy, scipy, Pillow, and an official meshoptimizer shared library (compile its
src/*.cpp with c++ -O3 -shared -fPIC). Source files and hashes in docs/assets.json.
Decode meshopt-compressed files first using real-car-decode.mjs. Then run:
python3 scripts/import-real-cars.py DOWNLOAD_DIR LIBMESHOPT_SO
godot --headless --path . --script res://scripts/pack-cars.gd -- bmw_m4 bmw_e30 tesla_model3

Each car is aligned to the existing vehicle physics, preserving its external
shape, original mesh normals, parts and actual wheel design. No generated
body panels, rigged wheel substitutes or original texture files are distributed.
"""
import ctypes as C
import hashlib
import io
import json
import struct
import sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from glb import Glb

ROOT = Path(__file__).resolve().parents[1]
SOURCE = Path(sys.argv[1])
lib = C.CDLL(sys.argv[2])
ptr, size, real = C.c_void_p, C.c_size_t, C.c_float
lib.meshopt_simplifyWithAttributes.argtypes = [ptr,ptr,size,ptr,size,size,ptr,size,ptr,size,ptr,size,real,C.c_uint,ptr]
lib.meshopt_simplifyWithAttributes.restype = size
lib.meshopt_simplifySloppy.argtypes = [ptr,ptr,size,ptr,size,size,ptr,size,real,ptr]
lib.meshopt_simplifySloppy.restype = size
lib.meshopt_optimizeVertexCache.argtypes = [ptr,ptr,size,size]
OUT = ROOT / '.godot/cars'
OUT.mkdir(parents=True,exist_ok=True)

# Each tuple holds source front axle, rear axle, horizontal center, contact y,
# target wheelbase & radius. Source wheels determine x and actual ground.
RECIPES = {
    'bmw_m4': ('bmw-m4.glb', 'bmw-m4.glb', 5.66, -6.11, -.674, 0., 2.64, .34),
    'bmw_e30': ('bmw-e30.glb', 'bmw-e30-raw.glb', 1.35, -1.241, 0., -.000913, 2.44, .315),
    'tesla_model3': ('tesla-model3.glb', 'tesla-model3-raw.glb', -175.681, 144.72, .026, -75.155, 2.90, .36),
}
# UV.x is the game's finish; UV.y controls the garage's customization zones.
MATTE, PAINT, GLASS, METAL, TAIL, STOP, HEAD = range(7)
def col(s): return np.array([int(s[i:i+2],16) for i in (0,2,4)]+[255],np.uint8)

def look(group, tag, tint, zone=0):
    return group,tag,col(tint),zone

def classify(car,p):
    m=p['material']; n=p['path'][-2]; lc=n.lower()
    center=p['points'][p['faces']].mean((0,1))
    if car=='bmw_m4':
        if 'logo' in m or 'engine' in m: return None
        if 'livery' in m: return look('body',PAINT,'ffffff')
        if 'WHeelsandrims' in '/'.join(p['path']):
            if 'Caliper' in m: return None
            return look('wheel',METAL,'60666f',3) if 'm8rim1' in m else look('wheel',MATTE,'17191b')
        if 'windows' in m: return look('glass',GLASS,'283743')
        if 'headlight' in m: return None # under this outer lens are the actual lights
        if 'redlight' in m or 'tail7' in m: return look('body',TAIL,'f31326')
        if 'led111' in m or 'light51' in m: return look('body',HEAD,'b8d7fa',5)
        if 'interior' in m or 'dash11' in m or p['node']=='Object_12':
            return look('inside',MATTE,'30333a',2)
        if 'body151' in m or 'zx1' in m: return look('body',PAINT,'ffffff')
        if 'white41' in m: return look('body',MATTE,'eeeeee')
        if 'chrome' in m: return look('body',METAL,'a2abb8')
        if 'led11' in m: return look('body',METAL,'8f959c')
        return look('body',MATTE,'262b30')
    if car=='bmw_e30':
        if 'EMBLEMS' in m or 'Logo_Plane' in n or 'Caliper' in n: return None
        if 'RIM' in m: return look('wheel',METAL,'aab1bc',3)
        if 'TIRE' in m: return look('wheel',MATTE,'171a1e')
        if 'Brake_Disc' in m: return look('wheel',METAL,'505661')
        if 'PAINT' in m: return look('body',PAINT,'ffffff')
        if 'PaletteMaterial002'==m: return look('glass',GLASS,'293541')
        if 'LENS' in m or 'REFLECTOR' in m:
            # Both front and rear lenses share a material, classify per face below.
            return look('lamp',HEAD,'dbecfa',5)
        return look('palette',MATTE,'28313b')
    # Model 3: original cabin and steering wheel have named parts.
    if lc.startswith('hub_') or any(x in lc for x in ('platnomor','logo','emblem','suspensi','seatbelt','belt')): return None
    if lc.startswith('wheels'):
        if m in ('wheels.3','wheels.0','wheels.4'): return look('wheel',MATTE,'17191c')
        return look('wheel',METAL,'a6afb9',3)
    if m.startswith('glass') or ('glass' in lc and not 'mirror' in lc): return look('glass',GLASS,'23313e')
    if 'tembus' in lc or 'rear_light' in lc or 'light_breake' in lc or 'breake_int' in lc:
        return look('body',HEAD,'bfdbf5',5) if center[2]<0 else look('body',TAIL,'d6182e')
    if ('head' in lc or 'front_light' in lc or 'aluminium_light'==lc or 'foglight' in lc):
        return look('body',HEAD,'bfdbf5',5)
    if ('movsteer_1.0'==n): return look('steer',MATTE,'292d32')
    if 'primary' in p['node'] or 'primary' in m or lc in ('body','boot','bonnet'):
        return look('body',PAINT,'ffffff')
    if (lc in ('base','plastic','putih','whiteleather','lcds','texture_buttons','interiorlights','mirror_inside') or
        any(x in lc for x in ('leather','carpet','seat','interior','putih','texture_buttons','lcds','hitam.001','hitam.002'))):
        return look('inside',MATTE,'34383c',2)
    if 'door_' in lc: return look('inside',MATTE,'31343a',2)
    if 'chrome' in lc or 'pantulans' in lc or 'aluminium' in lc: return look('body',METAL,'9ca4ab')
    return look('body',MATTE,'252a2e')

def image_data(g,index):
    item=g.doc['textures'][index]
    source=item.get('source',item.get('extensions',{}).get('EXT_texture_webp',{}).get('source'))
    img=g.doc['images'][source]
    view=g.doc['bufferViews'][img['bufferView']]
    offset=view.get('byteOffset',0)
    return np.asarray(Image.open(io.BytesIO(g.blob[offset:offset+view['byteLength']])).convert('RGB'))

def colors(g,p,default):
    # Source palette: retain trim colors in vertex colors. Not source decals or a texture atlas.
    m=g.doc['materials'][p['material_index']]
    info=m.get('pbrMetallicRoughness',{}).get('baseColorTexture')
    if not info or p['uv'] is None: return np.tile(default,(len(p['points']),1))
    tex=image_data(g,info['index'])
    uv=p['uv'].copy()
    tr=info.get('extensions',{}).get('KHR_texture_transform',{})
    uv*=tr.get('scale',[1,1]); angle=tr.get('rotation',0)
    if angle: uv=uv@np.array([[np.cos(angle),np.sin(angle)],[-np.sin(angle),np.cos(angle)]])
    uv+=tr.get('offset',[0,0]); uv%=1
    px=np.clip((uv[:,0]*tex.shape[1]).astype(int),0,tex.shape[1]-1)
    py=np.clip((uv[:,1]*tex.shape[0]).astype(int),0,tex.shape[0]-1)
    return np.column_stack([tex[py,px],np.full(len(px),255,np.uint8)])

def merge(data):
    points=[]; normals=[]; cc=[]; tags=[]; faces=[]; off=0
    for p,n,c,t,f in data:
        if not len(f): continue
        used,rev=np.unique(f,return_inverse=True)
        points.append(p[used]); normals.append(n[used]); cc.append(c[used]); tags.append(t[used]); faces.append(rev.reshape(-1,3)+off);off+=len(used)
    if not faces: return (np.zeros((0,3)),np.zeros((0,3)),np.zeros((0,4),np.uint8),np.zeros((0,2)),np.zeros((0,3),int))
    return tuple(np.concatenate(x) for x in (points,normals,cc,tags,faces))
def subset(d,keep):
    return (*d[:4],d[4][keep])

def simplify(d,target):
    p,n,c,t,f=d
    if not len(f): return d
    # Weld true duplicate vertices, including normal & material tags.
    key=np.concatenate([np.round(p,5),np.round(n,3),c,t],1)
    _,first,rev=np.unique(key,axis=0,return_index=True,return_inverse=True)
    p,n,c,t=p[first],n[first],c[first],t[first]
    f=rev.reshape(-1)[f]
    f=f[(f[:,0]!=f[:,1])&(f[:,0]!=f[:,2])&(f[:,1]!=f[:,2])]
    if len(f)>target:
        ix=np.ascontiguousarray(f.reshape(-1),np.uint32); dst=np.zeros_like(ix); pos=np.ascontiguousarray(p,np.float32)
        attr=np.ascontiguousarray(np.column_stack([n,c[:,:3]/255]),np.float32)
        weights=np.array([.4,.4,.4,.15,.15,.15],np.float32)
        err=np.zeros(1,np.float32)
        count=lib.meshopt_simplifyWithAttributes(dst.ctypes.data,ix.ctypes.data,len(ix),pos.ctypes.data,len(pos),12,attr.ctypes.data,24,weights.ctypes.data,6,None,int(target)*3,.05,8|32,err.ctypes.data)
        if count>target*3*1.55:
            # Sloppy fallback only within a single finish, preserving lamps and paint boundaries.
            count=lib.meshopt_simplifySloppy(dst.ctypes.data,ix.ctypes.data,len(ix),pos.ctypes.data,len(pos),12,None,int(target)*3,.6,err.ctypes.data)
        if count: f=dst[:count].reshape(-1,3)
    return merge([(p,n,c,t,f)])

def reduce(d,target):
    p,n,c,t,f=d
    if len(f)<=target: return merge([d])
    parts=[]
    # Separate finish/zone groups so each retains a minimum detail allocation.
    keys=np.unique(t[f[:,0]],axis=0)
    groups=[subset(d,(t[f[:,0]]==k).all(1)) for k in keys]
    total=sum(len(x[4]) for x in groups)
    for g in groups:
        count=len(g[4])
        # A few small lamps and grille pieces must survive each LOD.
        budget=min(count,max(32,int(target*count/total)))
        parts.append(simplify(g,budget))
    return merge(parts)

def pack(path,surfaces):
    data=struct.pack('<I',len(surfaces))
    for p,n,c,t,f in surfaces:
        f=np.ascontiguousarray(f[:,[0,2,1]],np.uint32)
        if len(f):
            ordered=np.zeros_like(f); lib.meshopt_optimizeVertexCache(ordered.ctypes.data,f.ctypes.data,f.size,len(p)); f=ordered
        data+=struct.pack('<II',len(p),f.size)+p.astype('<f4').tobytes()+n.astype('<f4').tobytes()+t.astype('<f4').tobytes()+c.astype('u1').tobytes()+f.astype('<i4').tobytes()+struct.pack('<I',0)
    path.write_bytes(data)

def maps(d,half,height):
    # Height fields are sampled from real vertices and face centroids for optional body kits.
    p,n,c,t,f=d
    pts=np.concatenate([p,p[f].mean(1)]); pts[:,0]=abs(pts[:,0]); out={}
    for name,u,v,w,nu,nv,ru,rv in (
        ('top',pts[:,0],pts[:,2],pts[:,1],24,96,(0,1.3),(-half-.1,half+.1)),
        ('side',pts[:,1],pts[:,2],pts[:,0],32,96,(0,height),(-half-.1,half+.1)),
        ('front',pts[:,0],pts[:,1],-pts[:,2],24,32,(0,1.3),(0,height)),
        ('back',pts[:,0],pts[:,1],pts[:,2],24,32,(0,1.3),(0,height))):
        i=np.clip(((u-ru[0])/(ru[1]-ru[0])*nu).astype(int),0,nu-1); j=np.clip(((v-rv[0])/(rv[1]-rv[0])*nv).astype(int),0,nv-1)
        grid=np.full((nu,nv),-np.inf);np.maximum.at(grid,(i,j),w)
        for _ in range(nu+nv):
            missing=~np.isfinite(grid)
            if not missing.any(): break
            q=np.pad(grid,1,constant_values=-np.inf)
            best=np.maximum.reduce([q[:-2,1:-1],q[2:,1:-1],q[1:-1,:-2],q[1:-1,2:]])
            grid[missing]=best[missing]
        out[name]={'size':[nu,nv],'u':ru,'v':rv,'data':grid.reshape(-1).round(4).tolist()}
    return out

def m4_steering(d):
    # In this source file the BMW steering wheel is part of two cabin material
    # objects. Weld vertices for connectivity, then select connected original
    # components inside the measured wheel rim. No new wheel geometry is drawn.
    p,n,c,t,f=d
    _,first,rev=np.unique(np.round(p,5),axis=0,return_index=True,return_inverse=True)
    rev=rev.reshape(-1); edges=rev[f]
    rows=np.r_[edges[:,0],edges[:,1],edges[:,2]]
    cols=np.r_[edges[:,1],edges[:,2],edges[:,0]]
    _,label=connected_components(coo_matrix((np.ones(len(rows)),(rows,cols)),shape=(len(first),len(first))).tocsr(),directed=False)
    key=label[rev][f[:,0]]
    keep=np.zeros(len(f),bool)
    for k in np.unique(key):
        ix=key==k
        pts=p[np.unique(f[ix])]
        mid=(pts.min(0)+pts.max(0))*.5; span=np.ptp(pts,axis=0)
        if (-.53<mid[0]<-.17 and .68<mid[1]<1.02 and -.34<mid[2]<-.13
                and span[0]<.41 and span[1]<.38 and span[2]<.20):
            keep|=ix
    return keep


def process(car):
    src,raw,front,rear,x0,y0,base,radius=RECIPES[car]
    entry=next(e for e in json.loads((ROOT/'docs/assets.json').read_text())['used'] if e.get('file')==src)
    if hashlib.sha256((SOURCE/src).read_bytes()).hexdigest()!=entry['sha256']: raise ValueError('Source hash mismatch: '+src)
    g=Glb(SOURCE/raw)
    if g.doc.get('asset',{}).get('extras',{}).get('license','').split()[0] != 'CC-BY-4.0': raise ValueError('Missing embedded CC BY licence')
    orientation=-1 if front>rear else 1
    scale=base/abs(front-rear); mid=(front+rear)/2; groups={}
    for part in g.parts():
        result=classify(car,part)
        if result is None: continue
        group,tag,tint,zone=result
        p=part['points']; n=part['normals']; f=part['faces']
        if n is None or not len(f): continue
        p=(p-np.array([x0,y0,mid]))*scale*np.array([orientation,1,orientation])
        n=n*np.array([orientation,1,orientation])
        c=colors(g,part,tint) if group=='palette' else np.tile(tint,(len(p),1))
        t=np.tile([tag,zone],(len(p),1)); d=(p,n,c,t,f)
        if group=='lamp':
            for back in (False,True):
                fc=p[f].mean(1); keep=(fc[:,2]>0)==back
                co=np.tile(col('e21b30' if back else 'd6e8f9'),(len(p),1)); tg=np.tile([TAIL if back else HEAD,0 if back else 5],(len(p),1))
                groups.setdefault('body',[]).append((p,n,co,tg,f[keep]))
        elif car=='bmw_m4' and group=='inside' and part['node'] in ('Object_10','Object_19'):
            steer=m4_steering(d)
            groups.setdefault('steer',[]).append(subset(d,steer))
            groups.setdefault('inside',[]).append(subset(d,~steer))
        else:
            groups.setdefault('body' if group=='palette' else group,[]).append(d)
    groups={k:merge(v) for k,v in groups.items()}
    if car=='bmw_m4':
        # The lining of the bonnet touches the skin and shines through its seams: lower it a little,
        # and turn it up so that a seam shows the same paint.
        p,n,c,t,f=groups['body']; f=f.copy(); m=p[f].mean(1)
        g=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]]); g=g[:,1]/np.maximum(np.linalg.norm(g,axis=1),1e-12)
        low=(m[:,1]>.74)&(m[:,2]>-1.85)&(m[:,2]<-.78)&(np.abs(m[:,0])<.8)&(t[f[:,0],0]==COAT)&(n[f][:,:,1].mean(1)<.6)&(np.abs(g)>.6)
        ids=np.where((g[low]*np.sign(n[f][:,:,1].mean(1)[low]))[:,None]<0,f[low],f[low][:,[0,2,1]]).reshape(-1)
        f[low]=np.arange(len(p),len(p)+len(ids)).reshape(-1,3)
        p=np.concatenate([p,p[ids]-[0,.02,0]]); n=np.concatenate([n,np.tile([0,.995,-.1],(len(ids),1))]); c=np.concatenate([c,c[ids]]); t=np.concatenate([t,t[ids]])
        groups['body']=(p,n,c,t,f)
    # The original wheel geometry may be one node for four wheels. Split by
    # triangle centroids, then normalize the front-right wheel about its hub.
    w=groups['wheel']; p,n,c,t,f=w
    fr=p[f].mean(1); wheel=merge([subset(w,(fr[:,0]>0)&((fr[:,2]>0) if car=='bmw_e30' else (fr[:,2]<0)))])
    lo,hi=wheel[0].min(0),wheel[0].max(0)
    hub=(lo+hi)/2
    hub[2]=base/2 if car=='bmw_e30' else -base/2
    print(car,'source wheel',lo,hi, 'hub',hub,flush=True)
    q=wheel[0]-hub; radial=max(abs(q[:,1]).max(),abs(q[:,2]).max())
    q[:,1:]/=radial
    wheel=(q,wheel[1],wheel[2],wheel[3],wheel[4])
    track=float(hub[0]); body=groups['body']; glass=groups['glass']
    inside=groups.get('inside')
    if inside is not None: body=merge([body,inside,groups.get('steer',merge([]))])
    # Outside shape stays authentic. On mobile, trim triangle counts, not dimensions.
    print(car,'extents',body[0].min(0),body[0].max(0),'glass',glass[0].min(0),glass[0].max(0),flush=True)
    far_wheel=reduce(wheel,140)
    copies=[]
    for z in [-base/2,base/2]:
        for side in [-1,1]:
            pp,nn,cc,tt,ff=far_wheel
            copies.append((pp*np.array([side,radius,side*radius])+[side*track,radius,z],nn*np.array([side,1,side]),cc,tt,ff))
    for level,b,gc,wc in [('0',4400,300,500),('1',8500,600,950),('2',17000,1200,1800),('3',36000,2400,3000)]:
        bm=reduce(body,b); gm=reduce(glass,gc); wm=reduce(wheel,wc)
        print(car,level,'triangles',len(bm[4])+len(gm[4])+4*len(wm[4]),flush=True)
        pack(OUT/(car+'-body-'+level+'.bin'),[bm,gm])
        pack(OUT/(car+'-wheel-'+level+'.bin'),[wm])
    fg=reduce(glass,260); fg=(fg[0],fg[1],np.tile(col('19222d'),(len(fg[0]),1)),np.tile([GLASS,0],(len(fg[0]),1)),fg[4])
    pack(OUT/(car+'-body-far.bin'),[merge([reduce(body,2800),fg,*copies])])
    half=max(abs(body[0][:,2])); roof=max(body[0][:,1])
    meta={'gauge':maps(merge([body,glass]),half,roof),'rim':.72,'track':track,'high':[float(max(abs(body[0][:,0]))),float(roof),float(half)]}
    # Tesla has separately authored wheel and dashboard meshes. Use real interior
    # meshes in the dedicated cockpit scene, retaining the game instrument overlay.
    if car in ('bmw_m4','tesla_model3') and inside is not None and len(groups.get('steer',merge([]))[4]):
        st=groups['steer']; at=(st[0].min(0)+st[0].max(0))/2
        print(car,'steering',at,'inside extents',inside[0].min(0),inside[0].max(0),flush=True)
        # The cabin itself is cut from the finished body afterwards: scripts/bake-cabins.py.
        pack(OUT/(car+'-rim.bin'),[reduce((st[0]-at,*st[1:]),1400)])
        meta.update({'steering':{'at':at.tolist(),'axis':[0,.38,1]}})
    (OUT/(car+'.json')).write_text(json.dumps(meta))
    return meta

for car in (sys.argv[3:] or RECIPES): process(car)
