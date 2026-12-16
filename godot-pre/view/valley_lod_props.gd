extends Node3D
## V0.1.2 Track C1: Deterministic 3D architectural & biome prop placer with zoom-band LOD hysteresis.
## Uses an isolated art_seed derived strictly from visual_seed (never reads or mutates scientific RNG V1).

const PACK_ROOT := "res://assets/packs/valley_012/models/"
const HYSTERESIS_BAND := 2.5

enum LodTier {
	MACRO,    # Far strategic zoom (>= 72)
	REGIONAL, # Mid zoom (38..72)
	MICRO,    # Close settlement zoom (< 38)
}

var current_tier: int = LodTier.REGIONAL
var macro_group := Node3D.new()
var regional_group := Node3D.new()
var micro_group := Node3D.new()
var loaded_scenes: Dictionary = {}

# Local offsets are measured on the same dry terraces as the stock proxies.
# Each radius includes eaves and is reserved even when a tier is hidden.
const LANDMARKS := {
	"101": [["longhouse",0,0,0.18,0.66,1.65],["palisade_fence",0,-2.7,0,0.68,0.86]],
	"102": [["semi_subterranean",0,0,0.3,0.90,1.50],["field_terrace",-2.8,0,0.1,0.68,1.10]],
	"103": [["granary_shed",0,0,-0.3,0.94,1.38],["palisade_fence",0,-2.5,0,0.7,0.9]],
	"104": [["workshop",0,0,-0.4,0.92,1.49],["rock_ledge",-2.7,0,0.3,0.63,1.04]],
	"105": [["threshing_floor",0,0,0,0.73,1.65],["granary_shed",-2.9,0,0.7,0.76,1.12]],
	"106": [["round_house",0,0,1.2,0.93,1.4],["threshing_floor",-2.8,0,0,0.56,1.26]],
}

func build_props(anchors: Dictionary, height_fn: Callable, river_at_fn: Callable, half_fn: Callable, visual_seed: int, reserve: Callable) -> void:
	add_child(macro_group)
	add_child(regional_group)
	add_child(micro_group)
	var rng := RandomNumberGenerator.new()
	rng.seed = visual_seed ^ 0x56414C4C
	for id: String in anchors:
		var center: Vector3 = anchors[id]
		for spec: Array in LANDMARKS[id]:
			var point := center + Vector3(spec[1],0,spec[2])
			if reserve.call(Vector2(point.x,point.z),spec[5]):
				_place_prop(regional_group,spec[0],point,spec[3],spec[4])
		var pools := {"101":["tree_willow","grass_tuft"],"102":["rock_scree","shrub_bush"],
			"103":["tree_willow","shrub_bush"],"104":["tree_pine","rock_boulder"],
			"105":["tree_oak","rock_pebble_cluster"],"106":["grass_tuft","grass_tuft"]}
		for i in 12:
			var offset := Vector2.from_angle(rng.randf_range(0,TAU))*rng.randf_range(8.6,11.5)
			var x := center.x+offset.x
			var z := center.z+offset.y
			if reserve.call(Vector2(x,z),0.96):
				var pos := Vector3(x,height_fn.call(x,z)-0.07,z)
				_place_prop(regional_group if i%2==0 else micro_group,pools[id][i%2],pos,rng.randf_range(0,TAU),0.56)
	# Bank reeds are environmental detail, independent of any simulated flood.
	for i in 58:
		var z := rng.randf_range(-41,41)
		var x := float(river_at_fn.call(z)) + (-1 if i%2 else 1)*(float(half_fn.call(z))+rng.randf_range(0.95,1.65))
		_place_prop(micro_group,"reed_clump",Vector3(x,height_fn.call(x,z)-0.09,z),rng.randf_range(0,TAU),rng.randf_range(0.56,0.9))
	apply_lod_for_zoom(69.0)

func apply_lod_for_zoom(zoom: float) -> void:
	# Apply hysteresis to prevent visual flicker at zoom thresholds
	match current_tier:
		LodTier.MACRO:
			if zoom < 72.0 - HYSTERESIS_BAND:
				current_tier = LodTier.REGIONAL if zoom >= 38.0 - HYSTERESIS_BAND else LodTier.MICRO
		LodTier.REGIONAL:
			if zoom >= 72.0 + HYSTERESIS_BAND:
				current_tier = LodTier.MACRO
			elif zoom < 38.0 - HYSTERESIS_BAND:
				current_tier = LodTier.MICRO
		LodTier.MICRO:
			if zoom >= 38.0 + HYSTERESIS_BAND:
				current_tier = LodTier.MACRO if zoom >= 72.0 + HYSTERESIS_BAND else LodTier.REGIONAL

	macro_group.visible = true
	regional_group.visible = current_tier != LodTier.MACRO
	micro_group.visible = current_tier == LodTier.MICRO

func _place_prop(parent: Node3D, asset_name: String, pos: Vector3, rot_y: float, scale_factor: float) -> void:
	var path := PACK_ROOT + asset_name + ".glb"
	if not ResourceLoader.exists(path):
		return
	if not loaded_scenes.has(asset_name):
		loaded_scenes[asset_name] = load(path)
	var packed: Variant = loaded_scenes[asset_name]
	if packed is PackedScene:
		var inst := (packed as PackedScene).instantiate()
		if inst is Node3D:
			var n := inst as Node3D
			n.position = pos
			n.rotation.y = rot_y
			n.scale = Vector3.ONE * scale_factor
			parent.add_child(n)
