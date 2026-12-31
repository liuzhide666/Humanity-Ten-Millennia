extends RefCounted
## V4.0 Mineral Stone & Water-Wash Matte PBR Material Library.
## Strictly enforces anti-AI roughness bands:
##   Mineral / Earth / Stone / Timber / Clay: [0.72, 0.96]
##   Chu Black-Red Lacquer:                   [0.34, 0.48]
##   Patinated Bronze:                        [0.55, 0.80]

const ATLAS_MANIFEST := "res://assets/packs/china_atlases/atlases_manifest.json"

const PALETTE := {
	"cinnabar": Color("#C24938"),
	"azurite": Color("#3B6275"),
	"malachite": Color("#467565"),
	"ochre": Color("#A8875A"),
	"pine_soot": Color("#1E1A16"),
	"indigo": Color("#2E4A5C"),
	"gamboge": Color("#CFA046"),
	"bamboo_slip": Color("#EAE0C8"),
	"patinated_bronze": Color("#6E7B64"),
	"chu_lacquer": Color("#7A2820"),
}

static func make_material(kind: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.emission_enabled = false
	match kind:
		"lacquer":
			m.albedo_color = PALETTE["chu_lacquer"]
			m.roughness = 0.42
			m.metallic = 0.02
		"bronze":
			m.albedo_color = PALETTE["patinated_bronze"]
			m.roughness = 0.66
			m.metallic = 0.72
		"brick":
			m.albedo_color = Color("#6E706A")
			m.roughness = 0.84
			m.metallic = 0.0
		"timber":
			m.albedo_color = Color("#7D5F42")
			m.roughness = 0.82
			m.metallic = 0.0
		"terracotta":
			m.albedo_color = Color("#9E5E42")
			m.roughness = 0.86
			m.metallic = 0.0
		_:
			m.albedo_color = PALETTE["ochre"]
			m.roughness = 0.90
			m.metallic = 0.0
	return m

static func verify_manifest_roughness() -> Dictionary:
	if not FileAccess.file_exists(ATLAS_MANIFEST):
		return {"ok": false, "reason": "manifest missing"}
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(ATLAS_MANIFEST))
	if not (doc is Dictionary):
		return {"ok": false, "reason": "invalid json"}
	var mats: Array = (doc as Dictionary).get("materials", [])
	if mats.is_empty():
		return {"ok": false, "reason": "materials list empty"}
	for raw_m: Variant in mats:
		if not (raw_m is Dictionary):
			return {"ok": false, "reason": "invalid material entry"}
		var m: Dictionary = raw_m
		var name: String = str(m.get("name", "")).to_lower()
		var r: float = float(m.get("roughness", -1.0))
		var metal: float = float(m.get("metallic", 0.0))
		var em: float = float(m.get("emissive", 0.0))
		var ok: bool = (r >= 0.34 and r <= 0.48) if "lacquer" in name else ((r >= 0.55 and r <= 0.80) if "bronze" in name else (r >= 0.72 and r <= 0.96))
		if not ok:
			return {"ok": false, "reason": "roughness out of band: " + name}
		if metal < 0.0 or metal > 1.0:
			return {"ok": false, "reason": "metallic out of range: " + name}
		if em > 0.0:
			return {"ok": false, "reason": "emissive disallowed: " + name}
	return {"ok": true, "count": mats.size()}
