extends SceneTree
## Verify the generated geometry in the live map, including distant zoom and pier footings.
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label: String) -> void:
	print("PASS " if value else "FAIL ", label)
	if not value:
		failures += 1

func run() -> void:
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.start_world()
	await process_frame
	var land = game.map_view.world
	check(land.camera.is_inside_tree(), "map camera initialized")
	var props = land.valley_props
	var before = game.model.snapshot.duplicate(true)
	var craft: Variant = props.get("architecture")
	check(craft is Dictionary and craft.size() == 7, "six original settlement models and a bank landing exist in the actual map")
	if craft is Dictionary:
		var faults := {"unreserved": [], "overlap": [], "floating": [], "wet": [], "degenerate": []}
		var total := 0
		for i in land.occupied.size():
			var a: Vector3 = land.occupied[i]
			for j in i:
				var b: Vector3 = land.occupied[j]
				if Vector2(a.x,a.y).distance_to(Vector2(b.x,b.y)) < a.z + b.z - 0.001:
					faults.overlap.append([i,j])
		for id in ["101","102","103","104","105","106","quay"]:
			if not craft.has(id):
				check(false, "missing " + id)
				continue
			var model: Dictionary = craft[id]
			var shell: MeshInstance3D = model.shell
			var fine: MeshInstance3D = model.fine
			var center := shell.global_position
			var disk := Vector3(center.x,center.z,model.radius)
			if not land.occupied.has(disk):
				faults.unreserved.append(id)
			var triangles := 0
			var widest := 0.0
			var materials := {}
			for node: MeshInstance3D in [shell, fine]:
				var points := node.mesh.get_faces()
				triangles += points.size() / 3
				for p: Vector3 in points:
					widest = maxf(widest,Vector2(p.x,p.z).length())
				for n in range(0,points.size(),3):
					if (points[n+1]-points[n]).cross(points[n+2]-points[n]).length_squared() < 1e-15:
						faults.degenerate.append([id,n])
				for j in node.mesh.get_surface_count():
					materials[node.mesh.surface_get_material(j).resource_name] = true
			if widest > model.radius:
				faults.unreserved.append([id,widest,model.radius])
			var shell_vertices := PackedVector3Array()
			for index in shell.mesh.get_surface_count():
				shell_vertices.append_array(shell.mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX])
			var wet := 0
			for foot: Vector3 in model.feet:
				var world := shell.to_global(foot)
				var y: float = land.height(world.x,world.z)
				if y < -0.79:
					wet += 1
					if id != "quay":
						faults.wet.append([id,world])
				if not shell_vertices.has(foot) or world.y > y + 0.002:
					faults.floating.append([id,world,y])
			check(model.feet.size() >= 4, id + " support samples")
			if id == "quay":
				check(wet > 0 and wet < model.feet.size(),"quay crosses the measured shoreline")
			else:
				check(center.is_equal_approx(land.anchors[id]), id + " retains the authoritative anchor")
				check(materials.has("reed") and materials.has("timber"), id + " separate timber and thatch surfaces")
			check(triangles > 220, id + " modeled shell and craft detail")
			total += triangles
			print("MODEL ",id," faces=",triangles," radius=",widest," feet=",model.feet.size()," immersed=",wet," surfaces=",materials)
			props.apply_lod_for_zoom(80.0)
			check(shell.is_visible_in_tree() and not fine.is_visible_in_tree(), id + " silhouette at far range")
			props.apply_lod_for_zoom(21.0)
			check(shell.is_visible_in_tree() and fine.is_visible_in_tree(), id + " detail at close range")
		print("MODEL_GEOMETRY ",JSON.stringify(faults)," faces=",total)
		for key in faults:
			check(faults[key].is_empty(),key+" geometry audit")
		check(total < 22000,"triangle budget for all seven groups")
		var folder := OS.get_environment("HTM_EVIDENCE")
		if land.camera.is_inside_tree() and not folder.is_empty() and DisplayServer.get_name() != "headless":
			await _photograph(game.map_view,craft,folder)
		check(game.model.snapshot == before,"zoom and art leave the main snapshot unchanged")
	game.queue_free()
	await create_timer(0.55).timeout
	quit(int(failures > 0))

# Diagnostic camera in the real map viewport, with all UI labels excluded.
# Deliberately closer than gameplay zoom to inspect contact and roof geometry.
func _photograph(map, craft: Dictionary, folder: String) -> void:
	map.set_process(false)
	var camera: Camera3D = map.world.camera
	var view: SubViewport = map.view
	view.scaling_3d_scale = 1.0
	view.msaa_3d = Viewport.MSAA_2X
	for id in craft:
		var point: Vector3 = craft[id].shell.global_position
		point.y += 0.62 if id != "quay" else 0.08
		camera.position = point + Vector3(3.6,5.8,7.8)
		camera.look_at(point)
		camera.size = 4.12
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await process_frame
		await RenderingServer.frame_post_draw
		var photo := view.get_texture().get_image()
		_save_photo(photo,folder,"craft-"+id)
		if id == "quay":
			camera.position = point + Vector3(4.6,0.95,1.6)
			camera.look_at(point)
			camera.size = 2.9
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
			await process_frame
			await RenderingServer.frame_post_draw
			photo = view.get_texture().get_image()
			_save_photo(photo,folder,"craft-quay-low")


func _save_photo(photo: Image, folder: String, label: String) -> void:
	var samples := {}
	for x in range(0,photo.get_width(),16):
		for y in range(0,photo.get_height(),16):
			samples[photo.get_pixel(x,y).to_rgba32()] = true
	check(samples.size() > 24 and photo.save_png(folder.path_join(label+".png")) == OK, label+" nonblank capture")
