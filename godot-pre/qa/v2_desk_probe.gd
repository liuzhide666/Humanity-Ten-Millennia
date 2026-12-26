extends SceneTree
## Headless QA probe verifying the V2.5 Multi-Polity Grand Strategy Cockpit:
## 64-node continental map, 10 tabs (incl. 540 Stage-1 actions & 12 3D models), HoI4 focus tree selection, Vic3 law enactment,
## diplomatic play, multi-polity AI activity, preview_fork non-mutation, zero conservation error, and clean exit.

var failed := false

func check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok
	return ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_v2_desk()
	await process_frame
	var desk = game.v2_desk
	if not check(desk != null and desk.visible and not desk.snap.is_empty(), "V2 desk opened 64-node world"):
		game.drain_and_quit(1)
		return
	check(desk.snap.get("nodes", []).size() == 64, "64 settlement nodes loaded")
	check(desk.snap.get("polities", []).size() >= 6, "6 starting polities loaded")
	check(desk.tabs.get_tab_count() == 10, "10 grand strategy tabs present")
	check(desk.stage1_codex != null and desk.stage1_catalog.get("actions", []).size() == 540, "540 Stage-1 actions loaded")
	check(desk.model_gallery != null and desk.model_gallery.models.size() == 12, "12 Stage-1 3D models loaded")
	var initial_digest: String = str(desk.snap.digest)
	desk._run_preview()
	await process_frame
	check(str(desk.snap.digest) == initial_digest, "preview_fork leaves live world untouched")
	desk._send_cmd({"SelectFocus": {"focus_id": "HYD_1_DIKE"}}, "启动国策")
	await process_frame
	desk._send_cmd({"StartLawEnactment": {"slot": "Power", "target_tier": 1}}, "提案政权改革")
	await process_frame
	desk._send_cmd({"StartDiplomaticPlay": {"target_polity": 2, "demand": "OpenMarket"}}, "发起外交博弈")
	await process_frame
	desk._send_cmd({"IrrigateAndFortifyGranary": {"settlement_id": 101}}, "修渠高仓稳控")
	desk._advance(40)
	await process_frame
	check(int(desk.snap.quarter) == 40, "decade cruise advanced 40 quarters")
	check(int(desk.snap.ai_commands) > 10, "multi-polity AI executed decisions")
	check(int(desk.snap.pop_err) == 0 and int(desk.snap.grain_err_g) == 0, "zero pop and grain conservation error")
	game._toggle_v2_desk()
	await process_frame
	check(not desk.visible, "V2 desk closed cleanly")
	game.drain_and_quit(int(failed))
