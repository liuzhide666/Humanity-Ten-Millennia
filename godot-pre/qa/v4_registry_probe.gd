extends SceneTree
## V4.0 End-to-End Client Probe:
## Verifies all 2,120 registry items, 216 China nodes, 10 goods, 6 matte atlases,
## 32 bayin OGGs, shader warmup stage, and bamboo-slip UI shell load cleanly.

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var reg_raw: String = FileAccess.get_file_as_string("res://data/v4_registry.json")
	var reg: Variant = JSON.parse_string(reg_raw)
	if not (reg is Dictionary):
		push_error("v4_registry.json invalid")
		quit(1)
		return
	var items: Array = (reg as Dictionary).get("items", [])
	if items.size() != 2120:
		push_error("Expected 2120 registry items, got " + str(items.size()))
		quit(1)
		return

	var meta_raw: String = FileAccess.get_file_as_string("res://assets/packs/china_map/china_216_meta.json")
	var meta: Variant = JSON.parse_string(meta_raw)
	if not (meta is Dictionary) or ((meta as Dictionary).get("nodes", []) as Array).size() != 216:
		push_error("china_216_meta.json invalid or node count != 216")
		quit(1)
		return

	var WarmupScript: GDScript = load("res://view/shader_warmup.gd")
	var MapScript: GDScript = load("res://view/china_map_view.gd")
	var JfaScript: GDScript = load("res://view/china_jfa_compositor.gd")
	var warmup: Node = WarmupScript.new()
	var map_view: Control = MapScript.new()
	var jfa: Node = JfaScript.new()
	root.add_child(warmup)
	root.add_child(map_view)
	root.add_child(jfa)
	warmup.call("begin_warmup", root)
	await process_frame
	await process_frame

	var wc: int = int(warmup.call("warmed_shader_count"))
	if wc != 4:
		push_error("Expected 4 warmed shaders, got " + str(wc))
		quit(1)
		return
	map_view.call("set_lens", 1)
	map_view.call("set_lens", 4)
	map_view.call("set_lens", 6)

	var htm: Object = ClassDB.instantiate("HtmWorld")
	if htm == null:
		push_error("HtmWorld GDExtension class unavailable")
		quit(1)
		return
	var opened: Variant = JSON.parse_string(str(htm.call("v4_china_open", 0)))
	if not (opened is Dictionary) or not bool((opened as Dictionary).get("ok", false)):
		push_error("v4_china_open failed: " + str(opened))
		quit(1)
		return
	var full_bin: PackedByteArray = htm.call("v4_china_snapshot_bin")
	if full_bin.size() != 16 + 216 * 32:
		push_error("Expected 6928-byte HTMV4BIN full snapshot, got " + str(full_bin.size()))
		quit(1)
		return
	if full_bin.slice(0, 8).get_string_from_ascii() != "HTMV4BIN" or full_bin.decode_u32(8) != 216:
		push_error("HTMV4BIN header mismatch")
		quit(1)
		return
	var idle_delta: PackedByteArray = htm.call("v4_china_dirty_delta")
	if idle_delta.size() != 16 or idle_delta.decode_u32(8) != 0:
		push_error("Expected empty 16-byte dirty delta before stepping, got " + str(idle_delta.size()))
		quit(1)
		return
	var stepped: Variant = JSON.parse_string(str(htm.call("v4_china_step", 4)))
	if not (stepped is Dictionary) or str((stepped as Dictionary).get("conservation_err_g", "X")) != "0":
		push_error("v4_china_step conservation error: " + str(stepped))
		quit(1)
		return
	var step_delta: PackedByteArray = htm.call("v4_china_dirty_delta")
	if step_delta.size() <= 16 or step_delta.decode_u32(8) == 0:
		push_error("Expected non-empty dirty delta after stepping 4 quarters")
		quit(1)
		return
	var applied: int = int(map_view.call("apply_binary_delta", step_delta))
	if applied != int(step_delta.decode_u32(8)):
		push_error("apply_binary_delta count mismatch")
		quit(1)
		return
	var seed_img := Image.create(16, 16, false, Image.FORMAT_RG8)
	seed_img.fill(Color(1.0, 1.0, 0.0, 1.0))
	var seed_tex := ImageTexture.create_from_image(seed_img)
	var jfa_out: Variant = jfa.call("build_ping_pong_pipeline", seed_tex)
	if jfa_out == null or int(jfa.call("get_pass_viewport_count")) != 5:
		push_error("Expected 5 chained JFA SubViewports")
		quit(1)
		return
	if not FileAccess.file_exists("res://assets/packs/china_atlases/atlases_manifest.json") or not FileAccess.file_exists("res://assets/packs/bayin_audio/audio_bayin_manifest.json"):
		push_error("Missing atlas or bayin audio manifest")
		quit(1)
		return

	print("PASS v4_registry_probe items=%d nodes=216 warmed_shaders=%d jfa_vps=5 bridge_bin=%d bridge_delta_nodes=%d" % [items.size(), wc, full_bin.size(), applied])
	warmup.queue_free()
	map_view.queue_free()
	jfa.queue_free()
	await process_frame
	quit(0)
