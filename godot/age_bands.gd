extends Control

var cohort_total: Array[int] = []

func clear_slices() -> void:
	cohort_total.clear()
	queue_redraw()

func use_slices(result: PackedByteArray) -> void:
	cohort_total.clear()
	for group in range(20):
		var count := 0
		for slot in range(group * 20, group * 20 + 20):
			count += result.decode_u64((16 + slot) * 8)
		cohort_total.append(count)
	queue_redraw()

func _draw() -> void:
	var edge := Rect2(0, 0, size.x, size.y)
	draw_rect(edge, Color("191e1a"))
	for i in range(1, 5):
		var y := size.y * float(i) / 5.0
		draw_line(Vector2(18, y), Vector2(size.x - 18, y), Color("34392e"), 1)
	if cohort_total.is_empty():
		return
	var bar_width := (size.x - 36.0) / cohort_total.size()
	var peak := maxi(1, cohort_total.max())
	for i in range(cohort_total.size()):
		var height := (size.y - 30.0) * float(cohort_total[i]) / float(peak)
		var position := Vector2(18 + i * bar_width, size.y - 13.0 - height)
		var color := Color("c6ad72").lerp(Color("748f70"), float(i) / 19.0)
		draw_rect(Rect2(position, Vector2(bar_width - 4.0, height)), color)
