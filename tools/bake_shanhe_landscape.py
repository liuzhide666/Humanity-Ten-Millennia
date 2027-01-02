"""Bake illustrated terrain from the R3 campaign masks. Detail is decorative, not GIS.
Run with Python, numpy, scipy, Pillow. The game loads the result, never this generator.
"""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd

PACKS = Path(__file__).resolve().parents[1]/"godot-pre/assets/packs"
SOURCE = PACKS/"china_map"
OUT = PACKS/"shanhe"


def clamp(x):
    return np.clip(x, 0., 1.)


def ramp(x, a, b):
    t = clamp((x-a)/(b-a))
    return t*t*(3-2*t)


def blend(color, other, t):
    return color + (np.float32(other)-color)*t[..., None]


def terrain():
    seed = np.random.default_rng(741519)
    dem = np.asarray(Image.open(SOURCE/"dem_height.png"), dtype=np.float32)/255
    h,w = dem.shape
    idx = np.asarray(Image.open(SOURCE/"province_id_rg8.png"))
    ocean = (idx[:,:,0]==0) & (idx[:,:,1]==0)
    flow = np.asarray(Image.open(SOURCE/"flow_bathymetry.png").resize((w,h)),dtype=np.float32)
    river = flow[:,:,2]/190
    wet = flow[:,:,3]/200
    del flow,idx
    y,x = np.indices((h,w), dtype=np.float32)
    # Prevent simulated district edges appearing as cliffs.
    small = nd.gaussian_filter(dem[::8,::8], 5)
    elevation = nd.zoom(small, 8, order=1)
    sample = seed.standard_normal((1024,1024), dtype=np.float32)

    def noise(xx,yy,scale):
        phase=seed.uniform(0,1024,2).astype('f')
        return nd.map_coordinates(sample,[yy/scale+phase[0],xx/scale+phase[1]],
                                  mode='grid-wrap',order=3,prefilter=False)*1.6

    def belt(cx,cy,rx,ry,tilt=0):
        return np.exp(-((x/w-cx)/rx)**2-((y/h-cy+(x/w-cx)*tilt)/ry)**2)

    # The folds follow the plateau, northern steppe, Qinling and southeast ranges.
    bulk = (0.26 + elevation*1.15 + 0.57*belt(.43,.53,.17,.044,-.02)
            + .62*belt(.69,.8,.11,.11,.75) + .50*belt(.55,.3,.15,.048,.42)
            + .46*belt(.14,.21,.20,.062,-.2) - .29*belt(.7,.475,.117,.19))
    dx = noise(x,y,140)*53+noise(x,y,37)*12+noise(x,y,11)*3
    dy = noise(x,y,95)*38+noise(x,y,27)*9+noise(x,y,7)*1.8
    a = x+dx-y*.17
    b = y+dy+x*.13
    rough = noise(a,b,160)*.14+noise(a,b,52)*.12
    mountain = ramp(bulk+rough,.28,1.24)*(1-ramp(river,.05,.89))
    # Multi-scale ridged multifractal with larger, directional spines.
    folds=np.zeros_like(x)
    weight=1.
    for scale in [115,54,26,13,6,3]:
        rib=(1-clamp(abs(noise(a,b*1.65,scale))*.77))**1.65
        folds+=weight*rib*(scale**.89)
        weight=.25+.75*clamp(rib*1.9)
    # Let the valley banks fade into the headwaters.
    head=ramp(x/w,.225,.31)
    river*=head
    forest_noise=noise(a,b,47)+noise(x,y,13)*.54+noise(x,y,3)*.30
    trees=clamp(.68*forest_noise+.63*wet+.45-.88*mountain-.5*belt(.18,.14,.43,.31))
    trees*=1-.59*ramp(river,.76,.99)
    crowns=noise(x,y,2.1)*1.5+noise(x,y,4)*1.6
    relief=(folds*.54*mountain + elevation*90 + noise(a,b,42)*2.3
            + trees*crowns + noise(x,y,1.15)*.23)
    # Warm northwest light and cool valley occlusion at three scales.
    light=np.zeros_like(x)
    for s,wt in [(0,.48),(2,.33),(6,.23)]:
        gy,gx=np.gradient(nd.gaussian_filter(relief,s) if s else relief)
        light+=wt*np.tanh((gx*.63+gy*.77)*.74)
    rock=clamp(mountain*.77 + folds*.0023)
    snow=ramp(elevation*.59 + mountain*folds/233 + rough*.19,.57,.89)*ramp(mountain,.42,.94)
    north=clamp((.58-y/h)*1.44+rough*.52+.56*belt(.12,.4,.21,.22))
    plain = blend(np.float32([142,157,94]),[211,174,109],north)
    plain = blend(plain,[192,178,110],wet*.6)
    plain = blend(plain,[49,93,66],trees*.85)
    land=blend(plain,[124,111,89],rock*.89)
    land=blend(land,[180,153,111],clamp((rough+.15)*mountain))
    land=blend(land,[233,233,219],snow)
    land*=1+light[...,None]*.53
    land=blend(land,[32,53,69],clamp(-light)*.23)
    land=blend(land,[206,185,119],ramp(river,.60,.95)*.23)
    del dem, folds, elevation, trees, rock, snow, plain, forest_noise, light, relief, a,b
    # A decorative side channel field. Resolve the main channel within each
    # existing river corridor, retaining the data mask for all game operations.
    water=np.full((h,w),1e4,dtype='f')
    for top,lo,hi in [(True,.22,.84),(False,.24,.88)]:
        y0,y1=(int(h*.24),int(h*.46)) if top else (int(h*.55),int(h*.70))
        row=river[y0:y1].argmax(axis=0)+y0
        start=int((lo+.018)*w)
        stop=int((hi-.012)*w)
        row[:start]=row[start]
        row[stop:]=row[stop-1]
        center=nd.gaussian_filter1d(row.astype('f'),14)
        bend=nd.gaussian_filter1d(seed.standard_normal(w),20)*68+nd.gaussian_filter1d(seed.standard_normal(w),5)*11
        center+=bend.astype('f')
        span=3.7+3.6*ramp(x/w,lo,hi)+noise(x,y,14)*.85
        d=abs(y-center+.105*dy+noise(x,y,7)*1.9)
        d+=np.maximum(start-x,0)*.64
        channel=d/np.maximum(span,.9)
        water=np.minimum(water,channel)
        for c,drift,reach in ([(.31,.048,-.09),(.47,-.06,.09),(.615,.06,-.146),(.725,-.055,.118)]
                              if top else [(.39,.045,-.076),(.57,-.04,.17),(.68,.04,-.123),(.774,-.06,.105)]):
            sy=center[int(w*c)]
            t=(y-sy)/(h*reach)
            spine=(c+drift*t)*w+dx*.23+np.sin(t*8)*19+np.sin(t*21)*5
            delta=abs(x-spine)/np.maximum(3.8-t*3.6,.45)
            water=np.minimum(water,delta+np.maximum(abs(t-.5)-.5,0)*140)
    del dx,dy
    land=blend(land,[227,206,139],(1-ramp(water,1.10,1.80))*.75)
    land=blend(land,[36,68,57],(1-ramp(water,1.02,1.24))*.76)
    channel=blend(np.float32([55,112,132]),[103,177,169],clamp(water+noise(x,y,9)*.18))
    land=blend(land,channel,1-ramp(water,.74,1.04))
    # The old depth channel is shared with the sea. Keep the original ID mask authoritative.
    depth=nd.distance_transform_edt(ocean).astype('f')
    sea=blend(np.float32([90,158,155]),[26,64,83],1-np.exp(-depth/92))
    sea+=((noise(x,y,35)*3+noise(x,y,115)*6)+np.cos(depth*.44)*6*np.exp(-depth/70))[...,None]
    sea+=np.sin(depth*.92)[...,None]*np.exp(-depth/36)[...,None]*8
    sea=blend(sea,[196,213,180],np.exp(-depth/5)*.80)
    tex=np.where(ocean[...,None],sea,land)
    return Image.fromarray(np.clip(tex,0,255).astype('uint8'))


if __name__=="__main__":
    OUT.mkdir(exist_ok=True)
    terrain().save(OUT/"relief.webp",quality=84,method=5)
