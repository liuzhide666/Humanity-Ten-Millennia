extends RefCounted

const GOLDEN_ANGLE := PI * (3.0 - sqrt(5.0))

static func dwelling_count(population: int) -> int:
	if population <= 0:
		return 0
	return clampi(ceili(2.35 * log(1.0 + population / 12.0) / log(2.0)), 1, 26)

static func plots(population: int, exclusion: Array[Vector2]) -> Array[Vector2]:
	var capacity := dwelling_count(population)
	var result: Array[Vector2] = []
	var grid: Dictionary = {}
	const CELL := 1.3
	for p: Vector2 in exclusion:
		var key := Vector2i(floor(p / CELL))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(p)
	for proposal: int in range(capacity * 12):
		if result.size() >= capacity:
			break
		var radius := 1.75 + 0.73 * sqrt(proposal)
		var candidate := Vector2.from_angle(float(proposal) * GOLDEN_ANGLE) * radius
		var cell := Vector2i(floor(candidate / CELL))
		var blocked := false
		for y: int in range(-1, 2):
			for x: int in range(-1, 2):
				for p: Vector2 in grid.get(cell + Vector2i(x, y), []):
					if p.distance_to(candidate) < CELL:
						blocked = true
		if not blocked:
			result.append(candidate)
			if not grid.has(cell):
				grid[cell] = []
			grid[cell].append(candidate)
	return result

static func place_labels(entries: Array, viewport: Rect2, previous: Dictionary) -> Dictionary:
	var ordered := entries.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.priority > b.priority if a.priority != b.priority else a.id < b.id)
	var placements := {}
	var occupied: Array[Rect2] = []
	for entry: Dictionary in ordered:
		var size: Vector2 = entry.size
		var offsets := [Vector2(-size.x / 2, -size.y - 13), Vector2(13, -size.y / 2),
			Vector2(-size.x - 13, -size.y / 2), Vector2(-size.x / 2, 14)]
		var old := int(previous.get(entry.id, -1))
		var candidates: Array = [0, 1, 2, 3]
		if old >= 0 and old < offsets.size():
			candidates.erase(old)
			candidates.push_front(old)
		for slot: int in candidates:
			var box := Rect2(entry.anchor + offsets[slot], size)
			if not viewport.encloses(box):
				continue
			if occupied.any(func(other: Rect2) -> bool: return other.intersects(box.grow(5.0))):
				continue
			placements[entry.id] = {"rect": box, "slot": slot}
			occupied.append(box)
			break
	return placements

static func sample_indices(series: Array, buckets: int, important: Dictionary) -> Array:
	var marks := {}
	if series.is_empty():
		return []
	marks[0] = true
	marks[series.size() - 1] = true
	for index: int in important:
		if 0 <= index and index < series.size():
			marks[index] = true
	var block := maxi(1, ceili(float(series.size()) / maxi(1, buckets)))
	for start: int in range(0, series.size(), block):
		var low := start
		var high := start
		for i: int in range(start + 1, mini(start + block, series.size())):
			if series[i] < series[low]:
				low = i
			if series[i] > series[high]:
				high = i
		marks[low] = true
		marks[high] = true
	var sorted := marks.keys()
	sorted.sort()
	return sorted

static func blend_fraction(delta: float, half_life: float) -> float:
	return 1.0 - pow(0.5, maxf(0.0, delta) / half_life)
