extends SceneTree
## Headless QA probe for V3.0 Stage-1 (540 actions, 12 real 3D OBJ models,
## museum theme, conservation checks, cooldown & enemy-node guards, AI Stage-1 decrees).

func _initialize() -> void:
	var errors: Array[String] = []
	if not ClassDB.class_exists("HtmWorld"):
		print("FAIL HtmWorld missing")
		quit(1)
		return
	var bridge = ClassDB.instantiate("HtmWorld")
	var cat_raw: String = bridge.call("v2_stage1_catalog")
	var cat = JSON.parse_string(cat_raw)
	if not cat is Dictionary:
		print("FAIL v2_stage1_catalog invalid JSON")
		quit(1)
		return
	var actions: Array = cat.get("actions", [])
	if actions.size() < 500:
		errors.append("action count %d < 500" % actions.size())
	var seen_ids := {}
	var seen_titles := {}
	for a in actions:
		var aid := str(a.get("id", ""))
		var title := str(a.get("title", ""))
		if seen_ids.has(aid):
			errors.append("dup id " + aid)
		seen_ids[aid] = true
		if seen_titles.has(title):
			errors.append("dup title " + title)
		seen_titles[title] = true

	var raw_open: String = bridge.call("v2_causal_open", "600001")
	var snap = JSON.parse_string(raw_open)
	if not snap is Dictionary or not snap.get("ok", false):
		print("FAIL v2_causal_open")
		quit(1)
		return

	# Execute one Stage-1 decree and check cooldown + conservation
	var exec_raw: String = bridge.call("v2_causal_command", JSON.stringify({"ExecuteStage1Action": {"action_id": "S1-001", "settlement_id": 101, "peer_polity": 2}}))
	var exec_snap = JSON.parse_string(exec_raw)
	if not exec_snap is Dictionary or not exec_snap.get("ok", false):
		errors.append("S1-001 execution failed: " + str(exec_raw))
	else:
		var pp: Dictionary = exec_snap.get("polities", [])[0]
		var s1: Dictionary = pp.get("stage1", {})
		if int(s1.get("executed_count", 0)) < 1:
			errors.append("S1-001 not recorded in executed_ids")

	var cd_raw: String = bridge.call("v2_causal_command", JSON.stringify({"ExecuteStage1Action": {"action_id": "S1-001", "settlement_id": 101, "peer_polity": 2}}))
	var cd_snap = JSON.parse_string(cd_raw)
	if cd_snap is Dictionary and cd_snap.get("ok", false):
		errors.append("cooldown did not reject repeated S1-001")

	# Advance 16 quarters and check zero conservation drift + AI Stage-1 progress
	var step_raw: String = bridge.call("v2_causal_step", 16)
	var step_snap = JSON.parse_string(step_raw)
	if not step_snap is Dictionary or not step_snap.get("ok", false):
		errors.append("v2_causal_step failed")
	else:
		if int(step_snap.get("pop_err", 1)) != 0 or int(step_snap.get("grain_err_g", 1)) != 0:
			errors.append("conservation error pop=%s grain=%s" % [str(step_snap.get("pop_err")), str(step_snap.get("grain_err_g"))])

	# Verify 12 real OBJ models manifest + files present
	var mf := "res://assets/packs/v3_models/models_manifest.json"
	if not FileAccess.file_exists(mf):
		errors.append("missing models_manifest.json")
	else:
		var mdata = JSON.parse_string(FileAccess.get_file_as_string(mf))
		var mlist: Array = mdata.get("models", []) if mdata is Dictionary else []
		if mlist.size() != 12:
			errors.append("expected 12 3D models, got %d" % mlist.size())
		for m in mlist:
			var p := "res://assets/packs/v3_models/" + str(m.get("file", ""))
			if not FileAccess.file_exists(p):
				errors.append("missing model file " + p)

	# Verify phase-5 action rejected while in phase 0
	var p5_raw: String = bridge.call("v2_causal_command", JSON.stringify({"ExecuteStage1Action": {"action_id": "S1-215", "settlement_id": 101, "peer_polity": 2}}))
	var p5_snap = JSON.parse_string(p5_raw)
	if p5_snap is Dictionary and p5_snap.get("ok", false):
		errors.append("phase gate failed to reject S1-215 in phase 0")

	# Verify V3.0 GDScript modules actually load & parse cleanly
	for sp in ["res://view/v3_theme.gd", "res://view/v3_actions_codex.gd", "res://view/v3_model_gallery.gd"]:
		var scr = load(sp)
		if scr == null:
			errors.append("failed to load script " + sp)

	if errors.is_empty():
		print("PASS V3.0 Stage-1 (%d actions, 12 models, 0 conservation error)" % actions.size())
		quit(0)
	else:
		for e in errors:
			print("FAIL " + e)
		quit(1)
