extends RefCounted
## Read-only presentation projection from the verified V5 native response.
## Marker ids come from native membership, never assumed from a site index.
## Absence/ambiguous aggregate membership is explicit, not a measured zero.

const LEGENDS := {
	"nature":"自然地理 · 地貌和建筑外观是视觉代理",
	"population":"人口分布 · 已观测 · 人",
	"stocks":"粮食库存 · 已观测 · 吨",
	"production":"农业生产 · 本季可核到逐聚落账本的产量 · 吨",
	"food_safety":"粮食安全 · 库存相当于下季理论需求的多少季度 · 估算",
	"topology":"交通拓扑 · 原型合法邻接；不表示已动工或成路",
	"development":"聚落发展 · 隔离议事审查及结案；不表示实物建成",
	"polities":"政治共同体 · 隔离原型归属，不是已成立的科学国家",
	"control":"行政控制度 · 隔离原型百分比",
	"institutions":"制度发展 · 观测的 C/P/A/R/U 分轴，不将各轴加总",
	"link_intent":"区域联系意向 · 原型内单方有向边，不推断双边贸易",
	"situations":"历史情境 · 隔离原型事件阶段与进度"
}
const DIM := ["C","P","A","R","U"]
const ACTIVE_PHASES := ["Escalating","Active","Climax","Resolving"]

static func _integer(raw: Variant, low: int = 0, high: int = 9007199254740991) -> Variant:
	if not (raw is float or raw is int): return null
	var x := float(raw)
	if not is_finite(x) or x < float(low) or x > float(high) or floor(x) != x: return null
	return int(x)

static func _membership(raw: Dictionary) -> Dictionary:
	var rows: Variant=raw.get("polities")
	if not rows is Array: return {"rows":{},"sites":[],"unmapped_polities":[]}
	var id_claims:Dictionary={}
	var site_claims:Dictionary={}
	var known_ids:Dictionary={}
	for row in rows:
		if not row is Dictionary: continue
		var pid:Variant=_integer(row.get("id"),1,999999)
		if pid!=null:
			id_claims[pid]=int(id_claims.get(pid,0))+1
			known_ids[pid]=true
		var members:Variant=row.get("members")
		if not members is Array: continue
		var row_sites:Dictionary={}
		for member in members:
			var sid:Variant=_integer(member,1,999999)
			if sid!=null: row_sites[str(sid)]=true
		for sid in row_sites:
			site_claims[sid]=int(site_claims.get(sid,0))+1
	var valid:Dictionary={}
	for row in rows:
		if not row is Dictionary: continue
		var pid:Variant=_integer(row.get("id"),1,999999)
		if pid==null or id_claims[pid]!=1: continue
		var members:Variant=row.get("members")
		if not members is Array or members.size()!=1: continue
		var sid:Variant=_integer(members[0],1,999999)
		if sid==null or site_claims[str(sid)]!=1: continue
		valid[str(sid)]=row
		known_ids.erase(pid)
	var ids:=known_ids.keys()
	ids.sort()
	var sites:=site_claims.keys()
	sites.sort()
	return {"rows":valid,"sites":sites,"unmapped_polities":ids}

static func single_site_polities(raw: Dictionary) -> Dictionary:
	if raw.get("protocol")!="HTM-PROTO-REPLAY-V5-ISOLATED" or _integer(raw.get("quarter"))==null: return {}
	return _membership(raw).rows

static func short_observation(record: Dictionary) -> String:
	var population:Variant=_integer(record.get("population"))
	var grain:Variant=_integer(record.get("grain_g"))
	return "%s · %s"%["未知人口" if population==null else "%d 人"%population,"未知库存" if grain==null else _tons(grain)]

static func _entry(id: String, mode: String, provenance: String, status: String, display: String, value: Dictionary = {}) -> Dictionary:
	var out := {"id":id,"mode":mode,"provenance":provenance,"status":status,"label":display}
	out.merge(value)
	return out

static func _unknown(id: String, mode: String) -> Dictionary:
	return _entry(id,mode,"未知","unknown","暂无同口径记录")

static func _quarter_ledger(raw: Dictionary, q: int, sid: String) -> Dictionary:
	var hist: Variant = raw.get("history")
	if not hist is Array or hist.is_empty(): return {}
	var last: Variant = hist[-1]
	if not last is Dictionary: return {}
	var ledger: Variant = last.get("ledger")
	if not ledger is Dictionary or ledger.get("quarter") != q or str(_integer(ledger.get("settlement"),1,999999)) != sid: return {}
	if ledger.get("source") != "QuarterObservations.SettlementQuarterView" or ledger.get("reconciled") != true: return {}
	return ledger

static func _tons(g: int) -> String: return "%.3f 吨" % (float(g)/1000000.0)
static func _percent(bps: int) -> String: return "%.2f%%" % (float(bps)/100.0)

static func _node(mode: String, sid: String, p: Dictionary, raw: Dictionary, q: int) -> Dictionary:
	match mode:
		"population":
			var v: Variant = _integer(p.get("population"))
			if v != null: return _entry(sid,mode,"已观测","observed","%d 人"%v,{"value_count":v})
		"stocks":
			var v: Variant = _integer(p.get("grain_g"))
			if v != null: return _entry(sid,mode,"已观测","observed",_tons(v),{"value_g":v})
		"production":
			var v: Variant = _integer(_quarter_ledger(raw,q,sid).get("production_g"))
			if v != null: return _entry(sid,mode,"已观测","observed",_tons(v),{"value_g":v})
		"food_safety":
			var fc: Variant = p.get("forecast")
			var coverage: Variant = fc.get("theoretical_coverage") if fc is Dictionary else null
			var v: Variant = _integer(coverage.get("QuartersBps")) if coverage is Dictionary else null
			if v != null:
				return _entry(sid,mode,"估算","low" if v<10000 else "covered",
					"约 %.2f 季"%(float(v)/10000.0),{"value_bps":v})
		"topology":
			var neighbors: Variant = p.get("neighbors")
			if neighbors is Array:
				return _entry(sid,mode,"影子议事","recorded","%d 条邻接"%neighbors.size(),{"degree":neighbors.size()})
		"development":
			var c: Variant = p.get("council")
			if c is Dictionary and c.get("completed") is Dictionary:
				var tally: int = c.completed.size()
				var current: Variant = c.get("active")
				var kind := str(current.get("kind","")) if current is Dictionary else ""
				var dec := {"Granary":"粮仓","Road":"道路","Ford":"渡口"}
				return _entry(sid,mode,"影子议事","reviewing" if not kind.is_empty() else "recorded",
					"结案 %d · %s" % [tally,dec.get(kind,"无在审")],
					{"completed":tally,"active_kind":kind})
		"polities":
			var pid: Variant = _integer(p.get("id"),1,999999)
			if pid != null: return _entry(sid,mode,"影子议事","recorded","共同体 %d"%pid,{"polity":pid})
		"control":
			var v: Variant = _integer(p.get("control_bps"),0,10000)
			if v != null: return _entry(sid,mode,"影子议事","recorded",_percent(v),{"value_bps":v})
		"institutions":
			var axes: Variant = p.get("institutions_bps")
			if axes is Array and axes.size()==5:
				var values: Array[int] = []
				var parts: Array[String] = []
				for i in DIM.size():
					var v: Variant = _integer(axes[i],0,10000)
					if v == null: return _unknown(sid,mode)
					values.append(v)
					parts.append(DIM[i]+" "+_percent(v))
				return _entry(sid,mode,"已观测","observed","  ".join(parts),{"axes_bps":values})
		"link_intent":
			var links: Variant = p.get("links")
			if links is Array:
				return _entry(sid,mode,"影子议事","recorded","%d 项联系意向"%links.size(),{"intent_count":links.size()})
		"situations":
			var scenes: Variant = p.get("situations")
			if scenes is Array and not scenes.is_empty():
				for item in scenes:
					if not item is Dictionary or not ACTIVE_PHASES.has(str(item.get("phase"))): continue
					var v: Variant = _integer(item.get("progress_bps"),0,10000)
					if v == null: continue
					var phase := str(item.phase)
					var local := {"Escalating":"升级","Active":"进行","Climax":"高潮","Resolving":"缓解"}
					return _entry(sid,mode,"影子议事","attend",str(local.get(phase))+" "+_percent(v),{"code":phase,"value_bps":v})
				for item in scenes:
					if not item is Dictionary or not item.has("phase"): continue
					if ["Dormant","Cooldown","Resolved"].has(str(item.get("phase"))):
						return _entry(sid,mode,"影子议事","recorded","未见活跃情境")
	return _unknown(sid,mode)

static func build(mode: String, raw: Dictionary) -> Dictionary:
	var quarter: Variant = _integer(raw.get("quarter"))
	var model := {"mode":mode,"quarter":quarter,"legend":LEGENDS.get(mode,"未知地图模式"),
		"markers":[],"edges":[],"unmapped_polities":[]}
	if not LEGENDS.has(mode) or mode=="nature" or quarter==null or raw.get("protocol")!="HTM-PROTO-REPLAY-V5-ISOLATED": return model
	var registry:=_membership(raw)
	model.unmapped_polities=registry.unmapped_polities
	var mapped:Dictionary={}
	for sid in registry.sites:
		var p:Dictionary=registry.rows.get(sid,{})
		if p.is_empty():
			model.markers.append(_unknown(sid,mode))
		else:
			mapped[_integer(p.id,1,999999)]=sid
			model.markers.append(_node(mode,sid,p,raw,quarter))
	var seen:Dictionary={}
	if mode in ["topology","link_intent"]:
		var field:="neighbors" if mode=="topology" else "links"
		for sid in registry.sites:
			var p:Dictionary=registry.rows.get(sid,{})
			if p.is_empty() or not p.get(field) is Array: continue
			var pid:Variant=_integer(p.id,1,999999)
			for endpoint in p[field]:
				var dest: Variant = _integer(endpoint,1,999999)
				var src: String = mapped[pid]
				var dst: String = mapped.get(dest,"") if dest != null else ""
				if dst.is_empty() or src==dst: continue
				if mode=="topology" and src>dst:
					var temp := src
					src=dst
					dst=temp
				var key := src+":"+dst
				if seen.has(key): continue
				seen[key]=true
				model.edges.append({"a":src,"b":dst,"kind":mode,"directed":mode=="link_intent","provenance":"影子议事"})
	return model

