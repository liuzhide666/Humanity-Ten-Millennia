"""Render the four actual R4 GLBs without altering them. Blender 4.3.2.
Set SHOTS to an empty output directory. Set STILLS=1 for four stills only.
"""
from pathlib import Path
import math
import os
import bpy
from mathutils import Vector

root=Path(__file__).resolve().parents[2]/"godot-pre/assets/packs/shanhe"
out=Path(os.environ["SHOTS"])
out.mkdir(exist_ok=True)
for idx,kind in enumerate(("village","ford","pass","stores")):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    scene.render.engine="CYCLES"
    scene.cycles.use_denoising=False
    scene.cycles.max_bounces=2
    scene.render.use_persistent_data=True
    scene.render.resolution_percentage=100
    scene.view_settings.view_transform='AgX'
    scene.view_settings.look='AgX - Medium High Contrast'
    scene.render.image_settings.color_mode="RGB"
    bpy.ops.import_scene.gltf(filepath=str(root/(kind+'.glb')))
    scene.world=bpy.data.worlds.new("Skylight")
    scene.world.color=(.46,.55,.63)
    bpy.ops.mesh.primitive_plane_add(size=150,location=(0,0,-.389))
    mat=bpy.data.materials.new("Jade")
    mat.diffuse_color=(.022,.060,.054,1)
    bpy.context.object.data.materials.append(mat)
    for z,r,d,base in [(-.37,5.84,.04,(.35,.176,.046,1)),(-.335,5.79,.04,(.043,.089,.083,1)),
                       (-.302,5.65,.02,(.034,.061,.049,1))]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=160,radius=r,depth=d,location=(0,0,z))
        stone=bpy.data.materials.new("Lacquer")
        stone.diffuse_color=base
        bpy.context.object.data.materials.append(stone)
    bpy.ops.object.light_add(type="SUN",location=(-6,-5,10))
    lamp=bpy.context.object
    lamp.rotation_euler=Vector((5,5,-7)).to_track_quat('-Z','Y').to_euler()
    lamp.data.energy=4.6
    lamp.data.color=(1,.83,.59)
    lamp.data.angle=.22
    bpy.ops.object.light_add(type='AREA',location=(0,5,5))
    rim=bpy.context.object
    rim.data.energy=460
    rim.data.shape='DISK'
    rim.data.size=7
    rim.data.color=(1,.74,.38)
    rim.rotation_euler=Vector((0,-4,-4)).to_track_quat('-Z','Y').to_euler()
    bpy.ops.object.camera_add()
    cam=bpy.context.object
    scene.camera=cam
    cam.data.lens=46
    def position(t):
        a=-.78+1.33*t
        cam.location=(18.0*math.sin(a),-18.0*math.cos(a),11.2+1.6*math.cos(t*math.pi))
        cam.rotation_euler=(Vector((0,0,.58))-cam.location).to_track_quat('-Z','Y').to_euler()
    position(.77 if kind!='ford' else .30)
    scene.render.resolution_x=1320
    scene.render.resolution_y=880
    scene.cycles.samples=32
    scene.render.filepath=str(out/(kind+".png"))
    bpy.ops.render.render(write_still=True)
    if not os.environ.get('STILLS'):
        scene.render.resolution_x=864
        scene.render.resolution_y=576
        scene.cycles.samples=5
        for frame in range(60):
            position(frame/59)
            scene.render.filepath=str(out/f"frame{idx*60+frame:04d}.png")
            bpy.ops.render.render(write_still=True)
