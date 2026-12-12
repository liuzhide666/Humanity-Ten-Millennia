extends SceneTree
const Layout = preload("res://view/algorithms.gd")
func _initialize() -> void:
	var obstacles: Array[Vector2] = [Vector2(1.75,0),Vector2(2.58,1.27)]
	for order in range(2):
		var homes := Layout.plots(800,obstacles)
		for h in homes:
			for p in obstacles:
				if h.distance_to(p) < 1.29999:
					printerr("lost exclusion ",p," near ",h)
					quit(1)
					return
		obstacles.reverse()
	print("both obstacle orders preserved")
	quit(0)
