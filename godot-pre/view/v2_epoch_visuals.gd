class_name V2EpochVisuals
extends RefCounted
## G1-G5 building family metadata, 5-level horizon zoom, ecology density, and VFX gates.

const ZOOM_SPANS := [70.0, 160.0, 340.0, 680.0, 1200.0]

const BUILDING_FAMILIES := [
	{"id": "G1", "epochs": [0, 1], "label": "石器陶作聚落", "accent": Color("#b89c72")},
	{"id": "G2", "epochs": [2, 3, 4], "label": "水工青铜城邑", "accent": Color("#5d8c7b")},
	{"id": "G3", "epochs": [5, 6], "label": "铁器古典坊市", "accent": Color("#9c5243")},
	{"id": "G4", "epochs": [7, 8], "label": "封建海陆港市", "accent": Color("#46698e")},
	{"id": "G5", "epochs": [9], "label": "工业现代灯火", "accent": Color("#e0b85a")},
]

static func family_for_epoch(epoch_index: int) -> Dictionary:
	for fam in BUILDING_FAMILIES:
		if epoch_index in fam["epochs"]:
			return fam
	return BUILDING_FAMILIES[0]

static func horizon_span(discovery_tier: int) -> float:
	return float(ZOOM_SPANS[clampi(discovery_tier, 0, ZOOM_SPANS.size() - 1)])

## Golden-angle non-overlapping placement offsets for MultiMesh buildings.
static func golden_angle_offset(instance_idx: int, radius_step: float = 1.65) -> Vector2:
	const GOLDEN_ANGLE := 2.399963229728653
	var r := radius_step * sqrt(float(instance_idx + 1))
	var theta := float(instance_idx) * GOLDEN_ANGLE
	return Vector2(cos(theta) * r, sin(theta) * r)

## Ecological tree instance ratio linked directly to forest stock bps.
static func visible_tree_count(max_trees: int, forest_bps: int) -> int:
	return int(round(float(max_trees) * clampf(float(forest_bps) / 10000.0, 0.0, 1.0)))

## Disable all particles and wave time animation when accessibility motion == false.
static func apply_motion_gate(material: ShaderMaterial, motion_enabled: bool, cruise_mode: bool) -> void:
	if material == null:
		return
	material.set_shader_parameter("motion", 1.0 if motion_enabled else 0.0)
	material.set_shader_parameter("cruise_mode", cruise_mode)
