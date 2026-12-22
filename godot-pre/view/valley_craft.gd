extends RefCounted
## Hand-built map vignettes. Dimensions are illustrative map units. The model
## knows only visual transforms and ground height, never stocks or decisions.
const BARK := Color("67412b")
const CUT := Color("ac744b")
const STRAW := Color("d6ad65")
const DARK := Color("392e26")
const CLAY := Color("b7734e")
const STONE := Color("817666")
const WALL := Color("d5ad79")
const ROPE := Color("e1c48d")
const SIGNS := [-1.0,1.0]

var shell := {}
var fine := {}
var materials := {}
var feet := PackedVector3Array()
var frame: Transform3D
var height_fn: Callable

func compose(id: String, place: Transform3D, radius: float, height: Callable, far: Node3D, near: Node3D) -> Dictionary:
	frame = place
	height_fn = height
	match id:
		"101": _boatshed()
		"102": _earth_lodge()
		"103": _pile_house()
		"104": _stone_house()
		"105": _drying_floor()
		"106": _windbreak()
		"quay": _quay()
	return {"shell":_finish(shell,far,id+"_outline"), "fine":_finish(fine,near,id+"_craft"),
		"feet":feet, "radius":radius}

# Geometry is batched by finish and visibility tier. No per-beam scene nodes.
func _finish(batch: Dictionary, parent: Node3D, label: String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for key: String in batch:
		if not materials.has(key):
			var mat := StandardMaterial3D.new()
			mat.resource_name = key
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = true
			mat.roughness = 0.77 if key == "timber" else 0.96
			materials[key] = mat
		var tool: SurfaceTool = batch[key]
		tool.set_material(materials[key])
		tool.index()
		tool.commit(mesh)
	var display := MeshInstance3D.new()
	display.name = label
	display.mesh = mesh
	display.transform = frame
	parent.add_child(display)
	return display

func _face(batch: Dictionary, kind: String, color: Color, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if not batch.has(kind):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		batch[kind] = surface
	var st: SurfaceTool = batch[kind]
	# Clockwise front faces in Godot. A triangle passes c a second time.
	st.set_normal((c-a).cross(b-a).normalized())
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	if d != c:
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(d)

func _slab(at: Vector3, size: Vector3, color: Color, kind := "timber", detail := false, axes := Basis.IDENTITY) -> void:
	var half := axes.scaled_local(size*0.5)
	var batch := fine if detail else shell
	for i in 3:
		var a := half[i]
		var b := half[(i+1)%3]
		var c := half[(i+2)%3]
		_face(batch,kind,color,at+a-b-c,at+a-b+c,at+a+b+c,at+a+b-c)
		_face(batch,kind,color,at-a-b-c,at-a+b-c,at-a+b+c,at-a-b+c)

func _pole(a: Vector3, b: Vector3, radius: float, color := BARK, detail := false, taper := 1.0, kind := "timber", sides := 6) -> void:
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x)<0.85 else Vector3.UP).normalized()*radius
	var v := axis.cross(u)
	var batch := fine if detail else shell
	var p := u
	for i in sides:
		var angle := TAU*(i+1)/sides
		var q := u*cos(angle)+v*sin(angle)
		_face(batch,kind,color,a+p,b+p*taper,b+q*taper,a+q)
		_face(batch,kind,color,a,a+p,a+q,a+q)
		_face(batch,kind,color.lightened(0.08),b,b+q*taper,b+p*taper,b+p*taper)
		p = q

func _ground(x: float, z: float) -> float:
	var p := frame * Vector3(x,0,z)
	return float(height_fn.call(p.x,p.z))-frame.origin.y

func _stake(x: float,z: float,top: float,r := 0.064) -> void:
	var start := Vector3(x,_ground(x,z)-0.15,z)
	feet.append(start)
	_pole(start,Vector3(x,top,z),r,BARK,false,0.87)
	_pole(Vector3(x,top-0.12,z),Vector3(x,top-0.07,z),r*1.08,ROPE,true)

# Tapered hip, overlapping courses, compression poles along the slope and
# projecting ridge are shared. Width, pitch and cutback vary by site.
func _roof(z: float, w: float, d: float, low: float, pitch: float, cut: float, hue: Color) -> void:
	var high := low+pitch
	for sign_x: float in SIGNS:
		var apex := Vector3(sign_x*(w-cut),high,z)
		var a := Vector3(sign_x*w,low,z-sign_x*d)
		var b := Vector3(sign_x*w,low,z+sign_x*d)
		_face(shell,"reed",hue.darkened(0.09),a,b,apex,apex)
		_pole(apex,a,0.039,CUT)
		_pole(apex,b,0.039,CUT)
		var end := Vector3(sign_x*w,low,z)
		_pole(apex,end,0.034,BARK,true)
	for s: float in SIGNS:
		var a := Vector3(-s*w,low,z+s*d)
		var b := Vector3(s*w,low,z+s*d)
		var top_a := Vector3(-s*(w-cut),high,z)
		var top_b := Vector3(s*(w-cut),high,z)
		for i in 5:
			var t := i/5.0
			var v := (i+1)/5.0
			var lip := Vector3(0,0.041,0)
			var p := a.lerp(top_a,t)+lip
			var q := b.lerp(top_b,t)+lip
			var tint := hue.darkened(0.024*((i*7)%4))
			var left := a.lerp(top_a,v)
			var right := b.lerp(top_b,v)
			_face(shell,"reed",tint,q,p,left,right)
			# Alternate light and dark straw in irregular bands. The thin
			# overlay follows the actual roof slope, even on the shallow lodge.
			for k in 23:
				var begin := (k+0.14+0.076*((i+k*5)%4))/23.0
				var end := begin+(0.29+0.074*((i+3*k)%5))/23.0
				var shade := tint.lightened(0.114) if (k*3+i)%5<2 else tint.darkened(0.075)
				var lift := Vector3.UP*0.004
				_face(fine,"reed",shade,q.lerp(p,begin)+lift,q.lerp(p,end)+lift,
					right.lerp(left,end)+lift,right.lerp(left,begin)+lift)
			_face(shell,"reed",tint.darkened(0.21),p,q,q-lip,p-lip)
		_pole(a,b,0.058,CUT)
		for i in range(-2,3):
			var x := 0.36*i
			_pole(Vector3(x*w,low+0.064,z+s*d),Vector3(x*(w-cut),high+0.045,z),0.026,BARK,true)
		for i in 21:
			var x := (i-10)*0.092
			_pole(Vector3(x*w,low+0.022,z+s*(d+0.018)),Vector3(x*w,low-0.09-0.015*(i%3),z+s*(d+0.044)),0.027,hue,true,0.65,"reed",4)
	_pole(Vector3(-w+cut-0.16,high+0.045,z),Vector3(w-cut+0.16,high+0.045,z),0.079,BARK)
	for x: float in SIGNS:
		var tip := Vector3(x*(w-cut),high+0.045,z)
		_pole(tip-Vector3.RIGHT*0.06,tip+Vector3.RIGHT*0.06,0.088,ROPE,true)

func _room(z: float,w: float,d: float,base: float,h: float,color: Color) -> void:
	_slab(Vector3(0,base+h*0.5,z),Vector3(2*w,h,2*d),color,"earth")
	_slab(Vector3(0,base+h-0.044,z),Vector3(2*w+0.11,0.115,2*d+0.11),BARK)
	_slab(Vector3(0,base+0.055,z),Vector3(2*w+0.042,0.11,2*d+0.042),color.darkened(0.23),"earth")
	for side: float in SIGNS:
		_slab(Vector3(side*(w+0.012),base+h*0.52,z),Vector3(0.072,h,0.083),CUT,"timber",true)
		for j in 4:
			var y := base+h*(0.18+j*0.17)
			_slab(Vector3(side*(w+0.014),y,z),Vector3(0.018,0.023,d*1.96),color.darkened(0.16),"earth",true)
		var vent_x := side*(w-0.27)
		_slab(Vector3(vent_x,base+0.62*h,z+d+0.008),Vector3(0.254,0.178,0.018),DARK,"earth",true)
		for j in 3:
			_slab(Vector3(vent_x-0.082+j*0.082,base+0.62*h,z+d+0.02),Vector3(0.024,0.186,0.03),CUT,"timber",true)
		_slab(Vector3(vent_x,base+0.62*h+0.098,z+d+0.022),Vector3(0.32,0.034,0.08),BARK,"timber",true)
	for x: float in SIGNS:
		for side: float in SIGNS:
			_stake(x*w,z+side*d,base+h+0.10)
		_slab(Vector3(x*0.245,base+h*0.41,z+d+0.046),Vector3(0.07,h*0.82,0.09),CUT)
	_slab(Vector3(0,base+h*0.4,z+d+0.024),Vector3(0.45,0.8*h,0.05),DARK)
	_slab(Vector3(0,base+0.83*h,z+d+0.04),Vector3(0.68,0.075,0.11),BARK)
	for i in 4:
		_slab(Vector3(-0.17+i*0.05,base+h*0.37,z+d+0.064),Vector3(0.044,h*0.74,0.025),CUT.darkened(0.055*i),"timber",true)

func _bundle(x: float,z: float,base: float,h: float) -> void:
	var p := Vector3(x,base,z)
	var neck := p+Vector3.UP*h*0.59
	_pole(p,neck,0.15,STRAW,false,0.54,"reed",8)
	_pole(neck,Vector3(x+0.047,base+h,z),0.08,STRAW.darkened(0.12),false,1.55,"reed",8)
	_pole(neck-Vector3.UP*0.027,neck+Vector3.UP*0.027,0.096,BARK,true)

func _jar(x: float,z: float,y: float) -> void:
	var p := Vector3(x,y,z)
	_pole(p,p+Vector3.UP*0.19,0.085,CLAY,true,1.77,"earth",10)
	_pole(p+Vector3.UP*0.19,p+Vector3.UP*0.31,0.15,CLAY,true,0.52,"earth",10)
	_pole(p+Vector3.UP*0.31,p+Vector3.UP*0.35,0.084,CLAY,true,1.17,"earth",10)
	_pole(p+Vector3.UP*0.35,p+Vector3.UP*0.354,0.067,DARK,true,1.0,"earth",10)

func _boatshed() -> void:
	# Open-sided net loft, with a dugout hull resting on cross-timbers.
	for side: float in SIGNS:
		for x in [-1.06,0.0,1.06]:
			_stake(x,-0.47+side*0.51,1.18)
		_pole(Vector3(side*1.06,0.69,0.04),Vector3(side*0.66,1.15,0.04),0.045,CUT)
		_pole(Vector3(side*1.06,1.13,-1.09),Vector3(side*1.06,1.13,0.14),0.059)
		_slab(Vector3(side*0.61,0.096,0.79),Vector3(0.13,0.19,0.8),BARK)
		_pole(Vector3(side*0.82,0.28,0.79),Vector3(side*1.27,0.46,0.79),0.18,CUT,false,0.21)
		_pole(Vector3(-1.08,0.32,0.79+0.185*side),Vector3(1.08,0.32,0.79+0.185*side),0.072,CUT)
	_slab(Vector3(0,0.24,0.79),Vector3(1.79,0.12,0.38),DARK)
	_roof(-0.47,1.27,0.74,1.13,0.59,0.43,Color("cc9353"))
	for i in 10:
		var x := -1.03+i*0.21
		_pole(Vector3(x,0.35,-0.95),Vector3(x+0.15,1.16,-0.95),0.018,ROPE,true)
	for i in 5:
		_pole(Vector3(-1.05,0.4+i*0.15,-0.95),Vector3(1.05,0.4+i*0.15,-0.95),0.018,ROPE,true)
	_jar(0.68,0.06,0.0)

func _earth_lodge() -> void:
	# A cut entrance between low earthen cheeks keeps the threshold clear.
	_room(-0.24,0.93,0.69,-0.15,0.81,Color("bc744d"))
	_roof(-0.24,1.21,0.91,0.62,0.48,0.60,Color("ca8c53"))
	for s: float in SIGNS:
		_slab(Vector3(s*0.83,0.106,0.61),Vector3(0.73,0.31,0.38),CLAY,"earth")
		_slab(Vector3(s*0.43,0.074,0.97),Vector3(0.135,0.26,0.90),WALL,"earth")
		_stake(s*0.36,0.89,0.61,0.044)
	_slab(Vector3(0,0.60,0.72),Vector3(0.90,0.085,0.68),STRAW,"reed",false,Basis(Vector3.RIGHT,0.18))
	for i in 4:
		_slab(Vector3(0,0.009+0.022*i,1.24-i*0.20),Vector3(0.71,0.045,0.19),STONE.lightened(0.04*i),"earth")
	_jar(-0.73,0.98,0.0)

func _pile_house() -> void:
	_room(-0.48,0.84,0.59,0.76,0.92,Color("bf925d"))
	_roof(-0.48,1.08,0.84,1.61,0.84,0.34,Color("baa36a"))
	for i in 11:
		_slab(Vector3(0,0.71,-1.17+i*0.16),Vector3(2.12,0.09,0.151),CUT.darkened(0.05*(i%4)))
	for s: float in SIGNS:
		_stake(s*0.98,0.42,1.1)
		_stake(s*0.39,0.42,1.10)
		_pole(Vector3(s*0.98,1.05,0.42),Vector3(s*0.39,1.05,0.42),0.039)
		_pole(Vector3(s*0.35,0.68,0.44),Vector3(s*0.35,0.015,1.49),0.054)
		_pole(Vector3(s*0.98,0.66,0.42),Vector3(s*0.39,0.04,0.42),0.049)
	for i in 7:
		_slab(Vector3(0,0.666-i*0.10,0.53+i*0.15),Vector3(0.74,0.09,0.15),CUT)
	_jar(0.7,0.27,0.76)

func _stone_house() -> void:
	for i in 3:
		_slab(Vector3(0,0.065+i*0.15,-0.14-i*0.11),Vector3(2.35-i*0.17,0.17,2.0-i*0.21),STONE.lightened(i*0.065),"earth")
		for j in 7:
			_slab(Vector3((j-3)*(0.33-i*0.024),0.07+i*0.15,0.852-i*0.215),
				Vector3(0.317-i*0.024,0.14,0.088),STONE.lightened(0.045*((j*3+i)%5)),"earth",true)
	_room(-0.36,0.86,0.65,0.45,0.86,WALL)
	_roof(-0.36,1.16,0.88,1.25,0.87,0.23,Color("986347"))
	for s: float in SIGNS:
		_pole(Vector3(s*0.86,1.23,0.34),Vector3(s*0.34,0.48,0.34),0.044)
	for i in 3:
		_slab(Vector3(0,0.06+i*0.15,1.21-i*0.21),Vector3(0.7,0.15,0.23),STONE,"earth")
	_jar(0.8,0.67,0.15)

func _drying_floor() -> void:
	_pole(Vector3(0,-0.03,0),Vector3(0,0.044,0),1.49,Color("bc8951"),false,0.97,"earth",20)
	for z in [-0.98,-0.61]:
		for s: float in SIGNS:
			_stake(s*0.99,z,1.16)
		_pole(Vector3(-1.2,1.02,z),Vector3(1.2,1.02,z),0.06,CUT)
		for i in 6:
			_bundle(-0.78+i*0.31,z,0.57,0.76+0.032*(i%3))
	for i in 8:
		_slab(Vector3(-0.87+i*0.23,0.069,0.53),Vector3(0.15,0.054,1.02),STRAW.darkened(0.027*(i%3)),"reed")
	for s: float in SIGNS:
		_bundle(s*1.13,0.04,0.042,0.82)
	_jar(-1.19,0.46,0.04)

func _windbreak() -> void:
	_room(-0.49,1.09,0.49,0.0,0.64,Color("be9469"))
	_roof(-0.49,1.31,0.65,0.59,0.58,0.35,Color("bc985e"))
	for i in 13:
		var angle := -0.18+i*0.196
		var p := Vector3(-1.48*cos(angle),0,1.34*sin(angle))
		_stake(p.x,p.z,0.63+0.043*(i%3),0.067)
		if i>0:
			var q := Vector3(-1.48*cos(angle-0.196),0,1.34*sin(angle-0.196))
			for j in 4:
				_pole(p+Vector3.UP*(0.12+j*0.126),q+Vector3.UP*(0.12+j*0.126),0.048,CUT,j%2==0)
	for i in 3:
		_bundle(-1.0+i*0.26,0.54,0,0.63+i*0.068)
	_jar(0.69,0.32,0)

func _quay() -> void:
	# Local +Z follows the shoreline, +X points out over the river.
	for x in [-0.52,0.58]:
		for z in [-1.31,0.0,1.31]:
			_stake(x,z,0.51,0.084)
		_pole(Vector3(x,-0.105,-1.5),Vector3(x,-0.105,1.5),0.083)
	for i in 17:
		_slab(Vector3(0.023,0.0,-1.44+i*0.18),Vector3(1.26+0.013*(i%4),0.10,0.168),CUT.darkened(0.046*(i%4)))
	for i in 7:
		var x := -0.73-i*0.157
		var y := maxf(0.0,_ground(x,0)+0.052)
		_slab(Vector3(x,y,0),Vector3(0.16,0.11,0.78),CUT.darkened(0.075*(i%3)))
		if i>0:
			var previous := maxf(0.0,_ground(x+0.157,0)+0.052)
			for s: float in SIGNS:
				_pole(Vector3(x+0.157,previous-0.07,s*0.30),Vector3(x,y-0.07,s*0.30),0.064,BARK)
		if i%3==0:
			for s: float in SIGNS:
				_stake(x,s*0.34,y+0.086)
	for i in 3:
		_pole(Vector3(0.58,0.38,-1.31+i*1.31),Vector3(0.58,0.43,-1.31+i*1.31),0.113,ROPE,true)
	_jar(-0.22,-1.0,0.05)
