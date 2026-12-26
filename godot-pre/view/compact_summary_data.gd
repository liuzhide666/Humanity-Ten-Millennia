extends RefCounted
## Project only a single verified member and the current approved native shape.
## This class cannot perform a command, update a View, or mutate its inputs.

const WaterStudy := preload("res://view/irrigation_study_projection.gd")
const Membership := preload("res://view/council_map_projection.gd")

const PROTOCOL := "HTM-PROTO-REPLAY-V5-ISOLATED"
const MAX_EXACT := 9007199254740991
const UNKNOWN := "未知"

static func _int(raw: Variant, lo: int=0, hi: int=MAX_EXACT) -> Variant:
	if raw is int: return raw if raw >= lo and raw <= hi else null
	if not raw is float or not is_finite(raw): return null
	if raw < float(lo) or raw > float(hi) or raw != floor(raw): return null
	return int(raw)

static func identity(snapshot: Dictionary) -> Array:
	var hash: Variant=snapshot.get("hash")
	var quarter: Variant=_int(snapshot.get("quarter"))
	var player: Variant=_int(snapshot.get("player"),1)
	if snapshot.get("protocol")!=PROTOCOL or quarter==null or player==null or not hash is String:
		return []
	if hash.length()!=64 or not hash.is_valid_hex_number(false): return []
	return [quarter,player,hash,snapshot.get("scenario"),snapshot.get("parameter_sha256")]

static func _number(raw: Variant, unit: String) -> String:
	var v: Variant=_int(raw)
	if v == null: return UNKNOWN
	match unit:
		"tonnes": return "%.3f 吨"%(float(v)/1000000.0)
		"people": return "%d 人"%v
		"effort": return "%d 点"%v
	return UNKNOWN

static func _label(site: String, layout: Dictionary) -> String:
	var entries: Variant=layout.get("sites")
	if entries is Array:
		for s in entries:
			if s is Dictionary and s.get("id") is String and s.id == site:
				if s.get("label") is String and not s.label.strip_edges().is_empty():
					return s.label.strip_edges()
	return "聚落 "+site

static func matched_ledger(snapshot: Dictionary, site: int, quarter: int) -> Dictionary:
	var rows: Variant=snapshot.get("history")
	if not rows is Array or rows.is_empty() or not rows[-1] is Dictionary: return {}
	var tail: Variant=rows[-1].get("ledger")
	if not tail is Dictionary or tail.get("source")!="QuarterObservations.SettlementQuarterView" or tail.get("reconciled")!=true: return {}
	if _int(tail.get("quarter"))!=quarter or _int(tail.get("settlement"),1)!=site: return {}
	return tail

static func own_ledger(snapshot: Dictionary) -> Dictionary:
	var actor:Variant=_int(snapshot.get("player"),1)
	var quarter:Variant=_int(snapshot.get("quarter"))
	if actor==null or quarter==null: return {}
	var registry:=Membership.single_site_polities(snapshot)
	for site in registry:
		if _int(registry[site].get("id"),1)==actor:
			return matched_ledger(snapshot,int(site),quarter)
	return {}

static func tonnes_for_display(raw: Variant) -> String:
	return _number(raw,"tonnes")

static func build(site: String,snapshot: Dictionary,layout: Dictionary) -> Dictionary:
	if snapshot.get("protocol") != PROTOCOL or not site.is_valid_int(): return {"valid":false}
	var id: int=int(site)
	if id<1 or id>MAX_EXACT or str(id)!=site: return {"valid":false}
	var q: Variant=_int(snapshot.get("quarter"))
	if q==null: return {"valid":false}
	var local:Dictionary=Membership.single_site_polities(snapshot).get(site,{})
	var pid: Variant=_int(local.get("id"),1)
	if pid==null: return {"valid":false}
	var player: Variant=_int(snapshot.get("player"),1)
	var ledger:=matched_ledger(snapshot,id,q)
	var fc: Variant=local.get("forecast")
	var theoretical: Variant=null
	if fc is Dictionary and _int(fc.get("settlement_id"),1)==id: theoretical=fc.get("theoretical_demand_g")
	var governance: String=UNKNOWN if player==null else "非本方"
	if pid==player: governance=_number(local.get("effort"),"effort")
	return {"valid":true,"site":site,"polity":pid,"quarter":q,"owned":pid==player,
		"title":_label(site,layout)+"  /  S%d"%pid,
		"values":{"population":_number(local.get("population"),"people"),"grain":_number(local.get("grain_g"),"tonnes"),
			"consumption":_number(ledger.get("consumption_g"),"tonnes"),"demand":_number(theoretical,"tonnes"),"effort":governance}}

static func build_granary(site: String,snapshot: Dictionary,layout: Dictionary) -> Dictionary:
	var view:=build(site,snapshot,layout)
	if view.get("valid")!=true: return {}
	var ledger:=matched_ledger(snapshot,int(site),view.quarter)
	view.title=_label(site,layout)+" / 粮仓"
	view.scope_caption="示意仓位 · 同地同季粮账"
	view.object_kind="granary"
	view.metric_labels={"population":"仓容 · 只读"}
	view.values.population=_number(ledger.get("capacity_g"),"tonnes")
	return view

static func build_irrigation(site:String,snapshot:Dictionary,layout:Dictionary) -> Dictionary:
	if site!=WaterStudy.SITE:return {}
	var view:=build(site,snapshot,layout)
	if view.get("valid")!=true:return {}
	var docket:=WaterStudy.project(snapshot)
	var phase:String=docket.phase
	var date:=UNKNOWN
	if docket.has("closed_q"):date="Q%d 已结案"%docket.closed_q
	elif docket.has("started_q"):date="Q%d 立案"%docket.started_q
	elif phase=="survey":date="尚未立案"
	view.title=_label(site,layout)+" / 水利议案"
	view.scope_caption="示意地景 · 不改变实际耕地或水量"
	view.object_kind="irrigation"
	view.proposal_caption="打开水利提案"
	view.proposal_enabled=docket.proposable
	view.proposal_reason=docket.reason
	view.metric_labels={"population":"议事状态","grain":"原生季度","consumption":"审查份数",
		"demand":"表决治理点","effort":"本方权限"}
	view.values={"population":WaterStudy.short_caption(phase),"grain":date,
		"consumption":"%d / %d"%[docket.work,docket.required] if docket.has("work") and docket.has("required") else UNKNOWN,
		"demand":"%d 点"%docket.fee if docket.has("fee") else UNKNOWN,
		"effort":"可提案" if docket.proposable else ("不可提交" if docket.owned else "仅查看")}
	return view
