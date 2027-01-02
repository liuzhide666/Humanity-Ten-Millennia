extends SubViewport
## A single on-demand miniature for the selected settlement. Static scenes
## are re-rendered on camera or building changes, never on every frame.
const ROOT="res://assets/packs/shanhe/"
var kind := ""
var subject: Node3D
var active := false
var camera: Camera3D
var yaw := 0.0

func _ready():
	transparent_bg=true
	own_world_3d=true
	size=Vector2i(416,312)
	msaa_3d=Viewport.MSAA_2X
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=8.7
	camera.environment=Environment.new()
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color=Color("#efe7d9")
	camera.environment.ambient_light_energy=.57
	add_child(camera)
	camera.position=Vector3(5,12,16)
	camera.look_at(Vector3(0,.7,0),Vector3.UP)
	camera.current=true
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-51,-38,0)
	sun.light_color=Color("#ffe6be")
	sun.light_energy=1.75
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=42
	add_child(sun)

func choose(n,capacity):
	if capacity>32000000:return "stores"
	if n.is_pass:return "pass"
	if n.is_river_port:return "ford"
	return "village"

func sync_view(n,capacity,zoom,quality):
	var was_active=active
	active=quality>0 and zoom>=(3.10 if active else 3.50)
	if not active:
		render_target_update_mode=SubViewport.UPDATE_DISABLED
		return
	var target=choose(n,capacity)
	if target!=kind:
		var next=load(ROOT+target+".glb").instantiate()
		if subject:
			remove_child(subject)
			subject.queue_free()
		subject=next
		add_child(subject)
		kind=target
		yaw=0.0
		spin(0)
	elif not was_active:
		render_target_update_mode=SubViewport.UPDATE_ONCE

func spin(direction):
	if not active or not subject:return
	yaw=wrapf(yaw+direction*PI/8,-PI,PI)
	subject.rotation.y=yaw
	render_target_update_mode=SubViewport.UPDATE_ONCE
