extends ColorRect
## V0.1.5 research package intentionally does not expose the primary native vault.
## The reused bridge may fall back if its portable marker disappears. Do not even
## start a vault operation; save continuity is via isolated research recordings.
var game
var busy := false
var io: Object
var status := Label.new()

func setup(owner_scene) -> void:
	game = owner_scene
	add_child(status)
	hide()

func dismiss() -> void:
	hide()

func display_slots() -> void:
	game.notify_player("开发预览暂不开放主世界存读档。议事厅可用「记下本局」和「续接记录」。")
