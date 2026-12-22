extends SceneTree
## Live scene-graph QA for two genuinely distinct explainable landscape landmarks.
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok
	return ok

func run() -> void:
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	var lab = game.lab
	lab.scenario.select(2)
	lab.restart()
	await process_frame
	var landmark := lab.find_child("CouncilLandmark", true, false) as Control
	if check(landmark != null and landmark.is_visible_in_tree(), "live council contains an illustrative 3D scene"):
		var main_before: Dictionary = game.model.snapshot.duplicate(true)
		var shadow_before: String = lab.state.hash
		var ridge := landmark.find_child("HighlandGranary", true, false) as Node3D
		var bay := landmark.find_child("RiverBendLanding", true, false) as Node3D
		var view := landmark.find_child("LandmarkViewport", true, false) as SubViewport
		var picker := landmark.find_child("LandmarkSite", true, false) as OptionButton
		if check(ridge != null and bay != null and picker != null and view != null, "real two-scene meshes, local viewport and keyboard site picker"):
			check(ridge.visible and not bay.visible and view.own_world_3d and picker.get_selected_id() == 6, "S6 shows the granary on an independent scene")
			check(ridge.find_child("StiltGranary", true, false) != null and ridge.find_child("ContourFields", true, false) != null,
				"granary building model and slope geometry actually exist")
			picker.select(0)
			picker.item_selected.emit(0)
			await process_frame
			check(lab.focus_id == 1 and bay.visible and not ridge.visible, "keyboard-selectable S1 swaps to the river landing")
			check(bay.find_child("TimberLanding", true, false) != null and bay.find_child("ShallowRiver", true, false) != null,
				"river landing has its own pier and river geometry")
			picker.select(1)
			picker.item_selected.emit(1)
			await process_frame
			check(lab.focus_id == 2 and not ridge.visible and not bay.visible and not view.get_parent().visible,
				"region without a model has an honest fallback instead of misusing either")
			check(lab.state.hash == shadow_before and game.model.snapshot == main_before, "moving between visual landmarks never touches either simulation")
	game.queue_free()
	await create_timer(0.65).timeout
	quit(int(failed))

