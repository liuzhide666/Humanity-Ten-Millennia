"""Blender 4.3: blender -b -t 6 -P tools/sculpt_shanhe.py
Rebuild original settlement assemblages, matching near meshes and mid-distance reliefs.
All in metres for modelling only. The map locations, building counts and fields are illustrative.
"""
import bpy
import math
import random
from pathlib import Path
from mathutils import Vector

PACKS=Path(__file__).resolve().parents[1]/"godot-pre/assets/packs"
OUT=PACKS/"shanhe"
TAU=math.tau
tones={
    'thatch':'c59955','aged_timber':'664021','pale_plank':'be935f','rammed_earth':'e1bb7e',
    'timber':'6b4628','terracotta':'b65632','dark_loam':'593e30','stone':'958570',
    'dirt':'695b4a','grass':'949249','leafsDark':'26483e','leafsGreen':'688436',
    'woodBark':'5b3b27','woodBarkDark':'583620','foliage_willow':'889744',
    'fired_clay':'b96031','loam':'99743f','bank':'ad904f','crop':'d7ad4f','crop2':'999c3d',
    'bund':'755134','pine':'245445','oak':'496734','reed':'bea763','glaze':'714129',
    'clay':'d78c5e','ridge':'efd891','soil':'c29862','cord':'894128','rock':'938270',
    'white':'ffeac6','straw':'edbc6c','scarlet':'ad3821','water':'528e86'
}


def color(hexcode):
    return tuple((int(hexcode[t:t+2],16)/255)**2.2 for t in [0,2,4])+(1.,)


def material(key):
    if key in mats:return mats[key]
    m=bpy.data.materials.new('earth_'+key)
    m.use_nodes=True
    m.diffuse_color=color(tones.get(key,'8d6948'))
    bs=m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value=m.diffuse_color
    bs.inputs['Roughness'].default_value=.86
    mats[key]=m
    return m


def mesh(points,faces,mat):
    data=bpy.data.meshes.new(mat)
    data.from_pydata(points,[],faces)
    data.update()
    obj=bpy.data.objects.new(mat,data)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(material(mat))
    return obj


def drum(x,y,z,r1,r2,h,key,n=12,squash=1):
    verts=[(x+r*math.cos(i*TAU/n),y+r*squash*math.sin(i*TAU/n),alt)
           for alt,r in [(z,r1),(z+h,r2)] for i in range(n)]
    faces=[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    faces+=[tuple(reversed(range(n))),tuple(range(n,2*n))]
    return mesh(verts,faces,key)


def model(key,x,y,z,width,yaw=0,leaf=None):
    if key not in sources:
        p=next(p for p in [OUT,PACKS/'valley_012/models',PACKS/'v3_models'] if (p/(key+'.glb')).exists())
        bpy.ops.import_scene.gltf(filepath=str(p/(key+'.glb')))
        obj=next(o for o in bpy.context.selected_objects if o.type=='MESH')
        data=obj.data.copy()
        data.transform(obj.matrix_world)
        bpy.data.objects.remove(obj,do_unlink=True)
        sources[key]=data
    m=sources[key].copy()
    for i,old in enumerate(m.materials):
        name=old.name.split('.')[0]
        m.materials[i]=material(leaf if leaf and name.startswith('leafs') else name)
    v=[p.co for p in m.vertices]
    low=Vector([min(p[i] for p in v) for i in range(3)])
    high=Vector([max(p[i] for p in v) for i in range(3)])
    scale=width/max(high.x-low.x,high.y-low.y)
    offset=Vector(((low.x+high.x)/2,(low.y+high.y)/2,low.z))
    for u in m.vertices:u.co=(u.co-offset)*scale
    obj=bpy.data.objects.new(key,m)
    bpy.context.collection.objects.link(obj)
    obj.location=(x,y,z)
    obj.rotation_euler.z=yaw


    if key in ['longhouse','granary_shed','palisade_tower','stilt_granary']:
        # Hand-laid straw courses with timber battens above the imported roof.
        half,run,base,peak,transverse={'longhouse':(2.08,1.25,1.15,2.2,True),
            'granary_shed':(1.08,.96,1.62,2.34,True),'palisade_tower':(1.38,1.375,3.88,5.03,False),
            'stilt_granary':(2.17,1.52,3.05,4.4,False)}[key]
        def point(t,k,lift):
            side=run*k
            a,b=(side,t) if transverse else (t,side)
            if key=='stilt_granary':b+=.185
            return Vector((x+scale*(a*math.cos(yaw)-b*math.sin(yaw)),
                           y+scale*(a*math.sin(yaw)+b*math.cos(yaw)),
                           z+scale*(peak+(base-peak)*abs(k)+lift)))
        rng=random.Random(41520)
        beam(point(-half-.18,0,.062),point(half+.18,0,.062),.09*scale,'timber')
        for d in [1,-1]:
            for i in range(29):
                t=(i/14-1)*half
                beam(point(t,0,.03),point(t,rng.uniform(1.02,1.1)*d,.04),half*.037*scale,
                     ['thatch','thatch','reed','straw','loam'][rng.randrange(5)])
            for t in [-half*.87,0,half*.87]:
                beam(point(t,0,.144),point(t,d*1.04,.14),.043*scale,'timber')
            for k in [.38,.82]:
                beam(point(-half,k*d,.112),point(half,k*d,.112),.027*scale,'cord')


def beam(a,b,r,mat):
    p=drum(0,0,0,r,r,(a-b).length,mat,5)
    p.location=a
    p.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler()


def lodge(x,y,r):
    # Layered thatch and exposed ridge lashings. Front doorway faces the camera.
    drum(x,y,.01,r*.83,r*.78,r*.77,'rammed_earth',16)
    for i in range(12):
        t=TAU*i/12
        drum(x+.8*r*math.cos(t),y+.8*r*math.sin(t),0,.042,.038,r*.82,'aged_timber',5)
    for j in range(4):
        drum(x,y,r*(.70+.215*j),r*(1.06-j*.246),r*(.75-j*.246),r*.28,
             ['loam','thatch','crop','straw'][j],24)
    drum(x,y,1.57*r,.084,.062,.29,'cord',8)
    for i in range(28):
        t=TAU*i/28
        p=drum(0,0,0,.026,.018,r*1.37,'reed' if i%3 else 'loam',5)
        p.location=(x+r*1.055*math.cos(t),y+r*1.055*math.sin(t),r*.707)
        p.rotation_euler=Vector((-math.cos(t),-math.sin(t),.86)).to_track_quat('Z','Y').to_euler()
    drum(x+.15*r,y-r*.79,.03,.245,.21,r*.61,'dark_loam',8,.5)


def field(x,y,w,h):
    drum(x,y,.0,w*.66,w*.63,.07,'bund',8,h/w)
    for i in range(8):
        px=x+w*(i-3.5)/8
        length=h*(1.06-.026*(i-3.5)**2)
        drum(px,y,.065,w*.054,w*.043,.066,'crop' if i%3 else 'crop2',8,length/(w*.108))


def build(kind):
    rng=random.Random(41519)
    drum(0,0,-.30,5.25,5.0,.33,'bank',24,.72)
    drum(-.2,.1,.025,4.65,4.35,.03,'soil',24,.72)
    field(2.22,-1.24,2.18,1.69)
    field(3.3,.39,1.52,1.50)
    lodge(-1.56,-1.30,.96)
    lodge(.43,-1.73,.72)
    model('granary_shed',1.66,.55,.054,1.54,-.5)
    if kind=='ford':
        model('stone_quay_dock',-2.88,.5,.054,2.34,.3)
        model('longhouse',-.54,.92,.054,2.76,-1.27)
    elif kind=='pass':
        model('palisade_tower',-1.09,1.01,.054,3.42,-.27)
        for j in range(3):model('palisade_fence',-3.55+j*.16,-.8+j*.87,.04,1.05,1.45)
    elif kind=='stores':
        model('stilt_granary',-1.07,1.04,.054,3.08,-.35)
        model('granary_shed',-3.16,.36,.05,1.52,.43)
    else:
        model('longhouse',-.86,1.03,.05,3.15,-1.34)
        lodge(-3.12,.39,.71)
    for i in range(7):
        t=TAU*(i*.009+.676)
        drum(5.01*math.cos(t),3.24*math.sin(t),-.02,.09,.084,.58+rng.random()*.2,'timber',6)
    for i,(x,y,w) in enumerate([(-4.04,1.56,1.29),(-3.27,2,1.08),(-2.72,2.57,1.25),
                                    (1.27,2.21,1.55),(2.53,1.97,1.31),(4.32,.3,.94),(-3.15,-1.78,1.08)]):
        model('tree_pine' if (i%3==0 or kind=='pass') else 'tree_oak',x,y,.015,w,rng.random()*6,
              ['pine','leafsGreen','oak'][i%3])
    if kind=='ford':
        drum(-3.52,-.6,.015,1.46,1.48,.06,'water',24,.71)
        for x in [-3.47,-3.22]:
            for y in [-.48,-.73,-.98]:
                drum(x,y,.08,.132,.132,.04,'aged_timber',6,1.16)
        for i in range(4):
            drum(-4.07,-.77,.12+i*.034,.23+i*.033,.264+i*.033,.042,'timber',12,2.35)
        drum(-4.07,-.77,.256,.249,.265,.044,'loam',12,2.35)
    for i in range(120):
        a=rng.random()*TAU
        k=rng.uniform(.84,1.015)
        x,y=4.9*k*math.cos(a),3.45*k*math.sin(a)
        base=Vector((x,y,0))
        beam(base,base+Vector((rng.uniform(-.12,.12),.07,rng.uniform(.16,.41))),rng.uniform(.03,.072),
             ['leafsGreen','bank','oak','crop2'][i%4])
    for i in range(32):
        a=rng.random()*TAU
        model('rock_large' if i%2 else 'rock_medium',math.cos(a)*4.92,math.sin(a)*3.54,-.12,rng.uniform(.35,.83),a)
    for x,y in [(-.49,-.82),(-.22,-.73),(.05,-.81),(1.1,-.19)]:
        drum(x,y,.05,.12,.19,.25,'terracotta',9)
        drum(x,y,.30,.19,.12,.11,'fired_clay',9)


def render(kind):
    scene=bpy.context.scene
    scene.render.engine='CYCLES'
    scene.cycles.samples=28
    scene.cycles.use_denoising=False
    scene.cycles.max_bounces=3
    scene.render.resolution_percentage=100
    scene.render.resolution_x=480
    scene.render.resolution_y=360
    scene.render.film_transparent=True
    scene.world=bpy.data.worlds.new("Morning")
    scene.world.color=(.49,.57,.67)
    scene.view_settings.view_transform="AgX"
    scene.view_settings.look='AgX - Medium High Contrast'
    bpy.ops.object.light_add(type='SUN', location=(-6,-5,9))
    sun=bpy.context.object
    sun.rotation_euler=Vector((6,5,-8)).to_track_quat('-Z','Y').to_euler()
    sun.data.energy=4.1
    sun.data.color=(1.,.87,.66)
    sun.data.angle=.18
    bpy.ops.object.camera_add(location=(5,-16,12))
    scene.camera=bpy.context.object
    scene.camera.rotation_euler=(Vector((0,0,.69))-scene.camera.location).to_track_quat('-Z','Y').to_euler()
    scene.camera.data.type='ORTHO'
    scene.camera.data.ortho_scale=11.4
    scene.render.filepath=str(OUT/(kind+'.png'))
    bpy.ops.render.render(write_still=True)


for kind in ['village','ford','pass','stores']:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats,sources={},{}
    build(kind)
    bpy.ops.object.select_all(action='SELECT')
    bpy.context.view_layer.objects.active=next(o for o in bpy.context.scene.objects if o.type=='MESH')
    bpy.ops.object.join()
    item=bpy.context.object
    item.name='Shanhe_'+kind
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/(kind+'.glb')),export_format='GLB',use_selection=True,
                              export_animations=False,export_texcoords=False)
    render(kind)
