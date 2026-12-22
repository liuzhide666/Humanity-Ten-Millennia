extends SceneTree
## Never open native desktop-v2 during an unpacked/editor test without a portable marker.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.drawer.display_slots()
	var allowed := bool(not game.drawer.visible and game.drawer.io == null and not game.drawer.busy)
	print("PASS " if allowed else "FAIL ", "editor without a portable marker cannot access native saves")
	game.queue_free()
	await create_timer(0.65).timeout
	quit(0 if allowed else 1)

