extends SceneTree
## Headless QA probe verifying the V2.0 64-node Millennia desk, causal commands,
## preview_fork non-mutation, zero conservation error, and clean exit.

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
	var initial_digest: String = str(desk.snap.digest)
	desk._run_preview()
	await process_frame
	check(str(desk.snap.digest) == initial_digest, "preview_fork leaves live world untouched")
	desk._send_cmd({"IrrigateAndFortifyGranary": {"settlement_id": 101}}, "修渠高仓稳控")
	desk._advance(40)
	await process_frame
	check(int(desk.snap.quarter) == 40, "decade cruise advanced 40 quarters")
	check(int(desk.snap.pop_err) == 0 and int(desk.snap.grain_err_g) == 0, "zero pop and grain conservation error")
	game._toggle_v2_desk()
	await process_frame
	check(not desk.visible, "V2 desk closed cleanly")
	game.drain_and_quit(int(failed))
