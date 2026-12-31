extends Control
var t := 0.0
var next := 0.0
var detail := 1
func _process(dt):
	t += dt
	if t >= next:
		next = t + 1.0 / (24 if detail == 2 else 15)
		queue_redraw()
func _draw():
	for i in (40 if detail == 2 else 16):
		var p := Vector2(fposmod(i*169.0+t*5.5, size.x), fposmod(i*257.7-t*9+sin(i+t)*5,size.y))
		draw_circle(p, 0.8+i%4*0.33, Color(1,0.82,0.46,0.19+0.18*sin(t+i)))
