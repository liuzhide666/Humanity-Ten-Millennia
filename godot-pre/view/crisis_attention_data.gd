extends RefCounted
## Presentation-only projection of one verified current urgency. This core
## slice deliberately ignores not-yet-wired political crises/forecast proxies.
const PHASE_NAMES:={"Escalating":"升级","Active":"进行","Climax":"高潮","Resolving":"缓解"}
const KIND:="ProlongedDroughtGranaryCrisis"
const MAX_SAFE:=9007199254740991
const WIRE:="HTM-PROTO-REPLAY-V5-ISOLATED"

static func _integer(value: Variant, minimum: int=0, maximum: int=MAX_SAFE) -> Variant:
	if value is int: return value if value>=minimum and value<=maximum else null
	if not value is float or not is_finite(value) or value!=floor(value): return null
	if value<float(minimum) or value>float(maximum): return null
	return int(value)

static func build(state: Dictionary) -> Dictionary:
	var q: Variant=_integer(state.get("quarter"))
	var player: Variant=_integer(state.get("player"),1)
	var poles: Variant=state.get("polities")
	if state.get("protocol")!=WIRE or q==null or player==null or not poles is Array:
		return {}
	var home: Dictionary={}
	for p in poles:
		if not p is Dictionary or _integer(p.get("id"),1)!=player: continue
		if not home.is_empty(): return {}
		home=p
	var members: Variant=home.get("members")
	var situations: Variant=home.get("situations")
	if not members is Array or members.size()!=1 or not situations is Array: return {}
	var sid: Variant=_integer(members[0],1)
	if sid==null: return {}
	for p in poles:
		if not p is Dictionary or _integer(p.get("id"),1)==player or not p.get("members") is Array: continue
		if p.members.any(func(x):return _integer(x,1)==sid): return {}
	var crisis: Dictionary={}
	for item in situations:
		if not item is Dictionary or item.get("kind")!=KIND: continue
		if _integer(item.get("polity_id"),1)!=player: return {}
		if not crisis.is_empty(): return {}
		crisis=item
	var phase: String=str(crisis.get("phase",""))
	var bps: Variant=_integer(crisis.get("progress_bps"),0,10000)
	var issue: Variant=_integer(crisis.get("id"),1)
	if issue==null or bps==null or not PHASE_NAMES.has(phase): return {}
	return {"quarter":q,"site":str(sid),"player":player,"issue":issue,"phase":phase,
		"progress_bps":bps,"title":"Q%d · 粮仓险季"%q,
		"label":"研究情境进度 %.1f%% · %s"%[float(bps)/100.0,PHASE_NAMES[phase]],
		"tooltip":"Q%d · 百分比是研究情境进度，不是现实发生率。只定位并读详情；易粮或迁徙属于隔离意向，不搬粮、不迁置。"%q}
