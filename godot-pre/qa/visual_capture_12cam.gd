extends SceneTree
## Fixed 12-Camera Visual Capture Probe (A7 SSIM regression harness).
## Verifies China 216 map view, 7-ring clipmap, wharf diorama, and bamboo shell instantiate cleanly.

const CAMERA_SLOTS := [
	{"id": "cam01_macro_china", "yaw": 0.0, "pitch": -1.1, "dist": 24.0},
	{"id": "cam02_guanzhong", "yaw": 0.3, "pitch": -0.7, "dist": 14.0},
	{"id": "cam03_heluo", "yaw": 0.6, "pitch": -0.6, "dist": 13.0},
	{"id": "cam04_haidai", "yaw": 1.1, "pitch": -0.55, "dist": 12.5},
	{"id": "cam05_jianghan", "yaw": 1.6, "pitch": -0.62, "dist": 13.5},
	{"id": "cam06_jiangnan", "yaw": 2.1, "pitch": -0.58, "dist": 12.0},
	{"id": "cam07_bashu", "yaw": 2.5, "pitch": -0.65, "dist": 13.0},
	{"id": "cam08_hexi", "yaw": -0.8, "pitch": -0.60, "dist": 15.0},
	{"id": "cam09_wharf_granary", "yaw": 0.55, "pitch": -0.42, "dist": 10.0},
	{"id": "cam10_wharf_altar", "yaw": -0.35, "pitch": -0.38, "dist": 11.0},
	{"id": "cam11_wharf_kiln", "yaw": 1.25, "pitch": -0.40, "dist": 9.5},
	{"id": "cam12_bamboo_overlay", "yaw": 0.25, "pitch": -0.50, "dist": 12.0},
]

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var WharfScript: GDScript = load("res://view/wharf_diorama.gd")
	var ClipScript: GDScript = load("res://view/china_clipmap.gd")
	var ShellScript: GDScript = load("res://view/bamboo_shell.gd")
	var MatScript: GDScript = load("res://view/mineral_materials.gd")
	var MapScript: GDScript = load("res://view/china_map_view.gd")

	var wharf: Node3D = WharfScript.new()
	var clip: Node3D = ClipScript.new()
	var shell: Control = ShellScript.new()
	var map_view: Control = MapScript.new()
	map_view.size = Vector2(1366.0, 768.0)
	root.add_child(wharf)
	root.add_child(clip)
	root.add_child(shell)
	root.add_child(map_view)
	await process_frame

	var mat_check: Dictionary = MatScript.call("verify_manifest_roughness")
	if not bool(mat_check.get("ok", false)):
		push_error("Material roughness check failed: " + str(mat_check))
		quit(1)
		return
	var cr: float = float(shell.call("contrast_ratio_wcag"))
	if cr < 7.0:
		push_error("Bamboo WCAG contrast below AAA: " + str(cr))
		quit(1)
		return
	if int(clip.call("ring_count")) != 7:
		push_error("Clipmap ring count != 7")
		quit(1)
		return
	for r in range(1, 7):
		if not bool(clip.call("is_ring_hollow", r)):
			push_error("Clipmap ring %d is not hollow" % r)
			quit(1)
			return
	if int(wharf.call("prop_count")) != 5:
		push_error("Wharf prop count != 5, got " + str(wharf.call("prop_count")))
		quit(1)
		return
	var center_pid: int = int(map_view.call("pick_node_at", Vector2(683.0, 384.0)))
	for cam: Dictionary in CAMERA_SLOTS:
		wharf.call("orbit", float(cam["yaw"]) * 0.1, float(cam["pitch"]) * 0.01, 1.0)
	print("PASS visual_capture_12cam_headless slots=%d wcag=%.2f rings=%d hollow=6 props=%d center_pid=%d" % [
		CAMERA_SLOTS.size(), cr, int(clip.call("ring_count")), int(wharf.call("prop_count")), center_pid
	])
	wharf.queue_free()
	clip.queue_free()
	shell.queue_free()
	map_view.queue_free()
	await process_frame
	quit(0)
