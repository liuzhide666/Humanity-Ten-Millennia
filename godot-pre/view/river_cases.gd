extends RefCounted
## The runner checks scenario identity, entry digest and the actual triggering event.
const CASES:=[{"id":"agriculture","label":"河谷农业发展","start":0,"end":200},
	{"id":"autonomy","label":"地方自治试验","start":0,"end":200},
	{"id":"granary_crisis","label":"歉收之后 · 粮仓险季","start":306,"end":350,
		"player":6,"seed":2026120601}]

static func index(key:String)->int:
	for i in CASES.size():
		if CASES[i].id==key:return i
	return -1

static func case_for(key:String)->Dictionary:
	var i:=index(key)
	return CASES[i] if i>=0 else {}
