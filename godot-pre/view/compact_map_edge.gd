extends RefCounted
## A compact overlay may be small by area but still cover the only actionable
## marker. Preserve the right edge, map camera, and existing legal actions.
## Choose the nearest stable free slot. Do not claim clipping was prevented
## if this resolution/zoom leaves no free lane.

const RIGHT_MARGIN := 14.0
const HEADER_LANE := 72.0
const FOOTER_LANE := 74.0
const MARKER_CLEARANCE := 8.0

static func place(window: Rect2,size: Vector2,markers: Dictionary, selected: String,preferred: float) -> Dictionary:
	if not window.has_area() or not size.is_finite() or size.x<=0 or size.y<=0 or not is_finite(preferred):
		return {"status":"unavailable"}
	var top:=window.position.y+HEADER_LANE
	var bottom:=window.end.y-FOOTER_LANE-size.y
	var x:=window.end.x-RIGHT_MARGIN-size.x
	if x<window.position.x or top>bottom: return {"status":"no_lane"}
	var y:=clampf(preferred,top,bottom)
	var candidates: Array[float]=[y,top,bottom]
	var obstacles: Dictionary={}
	for id in markers:
		var box: Variant=markers[id]
		if not box is Rect2 or not box.has_area(): continue
		var marker: Rect2=box.intersection(window)
		if not marker.has_area(): continue
		marker=marker.grow(MARKER_CLEARANCE)
		if marker.end.x<=x or marker.position.x>=x+size.x: continue
		obstacles[id]=marker
		candidates.append(clampf(marker.position.y-size.y,top,bottom))
		candidates.append(clampf(marker.end.y,top,bottom))
	var best_score:=INF
	var best_distance:=INF
	var best_y:=y
	var best_ids: Array=[]
	for candidate in candidates:
		var at:=Rect2(Vector2(x,candidate),size)
		var covered: Array=[]
		var score:=0.0
		for id in obstacles:
			var blocker: Rect2=obstacles[id]
			var hit:=at.intersection(blocker)
			if hit.has_area():
				covered.append(id)
				var weight:=6.0 if id==selected else 1.0
				score+=weight*(1.0+hit.get_area()/blocker.get_area())
		var movement:=absf(candidate-y)
		if score<best_score or (is_equal_approx(score,best_score) and movement<best_distance):
			best_score=score
			best_distance=movement
			best_y=candidate
			best_ids=covered
	return {"status":"clear" if best_ids.is_empty() else "partially_covered","top":best_y,"covered":best_ids}
