extends RefCounted
## Prefix-only projection of the existing V5 council replay. No simulation, reward or save.
const F := preload("res://view/council_report.gd")
const Data := preload("res://view/compact_summary_data.gd")
const Membership := preload("res://view/council_map_projection.gd")
const Cases := preload("res://view/river_cases.gd")
const TOPICS := ["耕作","制陶","公议"]
const TITLES := {"chapter":"四季立制","ford":"渡口争时","guard":"守险有方","books":"百工兼修","master":"一艺精深","dual":"河务兼学","thrift":"八季节用"}
const WORKS := {"Road":"road","Ford":"ford","Granary":"granary","Irrigation":"irrigation","Housing":"housing","SiteSurvey":"site_survey"}
const CRISIS := "ProlongedDroughtGranaryCrisis/"
const READINESS := {"exchange_ready":"渡口衔接","cultivation_ready":"农事","residential_ready":"定居","policy_ready":"地方议政","charter_ready":"章程"}

var pages := {}
var events := []
var live := 0
var start := 0
var player := 0
var site := 0
var scenario := ""
var title := ""
var milestone := 0
var hold := 0
var rules := {}
var _marks := {}
var _works := {}
var _first := {}
var _starts := {}
var _receipts := {}
var _orders := {}
var _issue := {}
var _broken := false
var _target := 0
var _phase := ""
var _resolved := 0
var _climax := 0
var _response := 0
var _series := 0
var _last_review := 0
var _link_streak := 0
var _max_link := 0
var _lost := 0

func _init(state: Dictionary) -> void:
	var setup := Cases.case_for(str(state.get("scenario","")))
	if setup.is_empty() or Data.identity(state).is_empty(): return
	if not state.get("parameters") is Dictionary or not state.get("history") is Array: return
	var params: Dictionary = state.parameters
	if not params.get("docket") is Dictionary or not params.get("chapter") is Dictionary: return
	if Data._int(params.docket.get("milestone"),1,100)==null or Data._int(params.chapter.get("streak_required"),1)==null: return
	player = int(state.player)
	var members := Membership.single_site_polities(state)
	for key in members:
		if members[key].id==player: site=int(key)
	if site==0: return
	milestone=int(params.docket.milestone)
	hold=int(params.chapter.streak_required)
	scenario=setup.id
	title=setup.label
	start=maxi(1,int(setup.start))
	live=int(state.quarter)
	if live>int(setup.end) or (scenario=="granary_crisis" and live<start):
		live=0
		return
	var crisis := scenario=="granary_crisis"
	if crisis and state.get("outcome") is Dictionary and state.outcome.get("case") is Dictionary:
		_issue=state.outcome.case
	rules={
		"ford":("Q316 当季" if crisis else "同一季内")+"，渡口案审结并保有对外联系意向。单方意向不代表实际交易。",
		"guard":"首轮粮压缓解前作出有效回应，全程未进入高潮。只计粮仓险季。",
		"books":("截至 Q343" if crisis else "本局内")+"，耕作、制陶、公议三卷各积满 %d 点。转研保留旧卷进度。"%milestone,
		"master":"任一卷积满 60 点。知识优先和知识劳作达 12% 各使每季多积 1 点。",
		"dual":"本局先后取得渡口衔接和至少一卷研习印记，顺序不限。",
		"thrift":"连续八季，每季末治理点不少于 2 点，且这八季内至少有一案审结。"
	}
	if not crisis:
		rules["chapter"]=("完成农业议程，备齐农事、定居和渡口条件" if scenario=="agriculture" else "完成自治议程，备齐地方议政、章程和渡口条件")+"，并维持议程条件连续 %d 季。"%hold
		rules={"chapter":rules.chapter}.merged(rules)
	if state.get("input") is Dictionary and state.input.get("commands") is Array:
		for order in state.input.commands:
			if not order is Dictionary or Data._int(order.get("command_id"),1)==null: continue
			var id := int(order.command_id)
			_orders[id]=order if not _orders.has(id) else {}
	if state.get("receipts") is Array:
		for receipt in state.receipts:
			if not receipt is Dictionary or Data._int(receipt.get("q"),start,live)==null: continue
			if Data._int(receipt.get("id"),1)==null or not receipt.get("action") is String or not receipt.get("status") is String: continue
			var at := int(receipt.q)
			if not _receipts.has(at): _receipts[at]=[]
			_receipts[at].append(receipt)
	var rows := {}
	for h in state.history:
		if not h is Dictionary or Data._int(h.get("q"),start,live)==null: continue
		var q := int(h.q)
		rows[q]=h if not rows.has(q) else {}
	var previous := {}
	for q in range(start,live+1):
		var row: Dictionary=rows.get(q,{})
		if not _trusted(row,q):
			_broken=true
			previous={}
			_series=0
			_link_streak=0
			continue
		_record(row,previous,q)
		previous=row

func _trusted(row: Dictionary,q: int) -> bool:
	if row.get("source")!="FrozenWorldView/quarter" or not row.get("ledger") is Dictionary or not row.get("council") is Dictionary: return false
	var ledger: Dictionary=row.ledger
	if ledger.get("source")!="QuarterObservations.SettlementQuarterView" or ledger.get("reconciled")!=true: return false
	if Data._int(ledger.get("settlement"),1)!=site or Data._int(ledger.get("quarter"))!=q: return false
	var c: Dictionary=row.council
	if c.get("scope")!="RESEARCH_PLANS_NOT_PHYSICAL_CONSTRUCTION" or not c.get("assessment") is Dictionary or not c.get("completed") is Dictionary: return false
	if not c.get("knowledge") is Array or c.knowledge.size()!=3 or Data._int(c.get("research"),0,3)==null: return false
	for x in c.knowledge:
		if Data._int(x,0,100)==null: return false
	for k in READINESS:
		if not c.assessment.get(k) is bool: return false
	if not row.get("chapter") is Dictionary or Data._int(row.chapter.get("streak_q"))==null: return false
	if Data._int(row.get("effort"))==null or Data._int(row.get("progress"),0,10000)==null: return false
	return row.get("event") is String and row.get("civic_events") is Array and row.get("decisions") is Array

func _goal(key: String,q: int,won: bool,detail: String,ratio: float,failed:=false,applies:=true) -> Dictionary:
	if won and applies and not _broken and not _first.has(key): _first[key]=q
	var first: int=_first.get(key,0)
	var status := "进行中"
	if not applies: status="不适用"
	elif first: status="已达成"
	elif _broken: status="资料不全"
	elif failed or q==Cases.case_for(scenario).end: status="未达成"
	return {"first":first,"status":status,"detail":detail,"ratio":clampf(ratio,0,1)}

func _action(r: Dictionary) -> String:
	var action := F.term(r.action)
	var order: Dictionary=_orders.get(int(r.id),{})
	if order.get("action")!=r.action or order.get("q")!=r.q or order.get("submitted_q")!=r.get("submitted_q"): return action
	var v: Variant=Data._int(order.get("value"),-10000,10000)
	if v==null: return action
	match r.action:
		"respond":
			if _issue.get("first_response_q")==r.q and _issue.get("last_approach")==v and v in [1,2,3]:
				return ["均配意向","易粮意向","迁徙意向"][v-1]
		"link","unlink":
			if v>=1 and v<=6: return action+" S%d"%v
		"reserve","crop_share","labor_knowledge","labor_build","labor_farm":
			return action+" %.1f%%"%(v/100.0)
		"research":
			if v in [1,2,3]: return "研习"+TOPICS[v-1]
		"priority":
			if v in [2,3]: return "知识优先" if v==3 else "营建优先"
		"institution","administration":
			return action+" %+.1f 个百分点"%(v/100.0)
	return action

func _record(h: Dictionary,prev: Dictionary,q: int) -> void:
	var c: Dictionary=h.council
	var notes := PackedStringArray()
	var achievements := PackedStringArray()
	var crisis := scenario=="granary_crisis"
	var setback := false
	var links: Array=[]
	for r in _receipts.get(q,[]):
		var confirmed: bool=h.decisions.has(r) or r.status=="TakeoverApplied"
		var result := F.term(r.status) if confirmed else "本季记录未能互证"
		var reason := " · "+F.term(r.reason) if r.get("reason") not in [null,"None"] else ""
		notes.append("#%d   %s  ·  %s%s"%[r.id,_action(r),result,reason])
		if r.status in ["ExecutionFailed","Rejected"]: setback=true
		if not confirmed or r.status!="ShadowApplied": continue
		if r.action=="respond" and _issue.get("first_response_q")==q: _response=q
		if c.get("active") is Dictionary and c.active.get("started_q")==q and WORKS.get(c.active.get("kind"))==r.action:
			_starts[c.active.kind]={"q":q,"id":int(r.id)}
	for token in h.event.split(" · ",false):
		if token.begins_with(CRISIS):
			_phase=token.trim_prefix(CRISIS)
			if _phase=="Climax" and not _resolved:
				_climax=q
				setback=true
			if _phase=="Resolved" and not _resolved: _resolved=q
			notes.append({"Escalating":"粮压初起，议席可商定应对。","Climax":"粮压进入高潮。","Resolved":"本轮粮压已缓解，后续仍需观察。","Dormant":"冷却期过，转入观察。"}.get(_phase,"粮压 · "+F.term(_phase)))
		elif token.begins_with("ReviewComplete:"):
			var kind: String=token.get_slice(":",1)
			if not WORKS.has(kind) or c.completed.get(kind)!=q or not h.civic_events.has(token): continue
			_works[kind]=q
			_last_review=q
			var text := "%s案审结"%F.term(kind)
			if _starts.has(kind):
				var origin: Dictionary=_starts[kind]
				text+="，自 Q%d 立案 #%d 起，历时 %d 季"%[origin.q,origin.id,q-origin.q]
				links.append(origin.q)
			notes.append(text+"。")
		elif token=="AwaitingGovernanceCapacity":
			notes.append("治理点不足，本季审查停顿。")
			setback=true
		elif token!="ReadinessChanged" and not token.begins_with("ResearchMilestone:"):
			notes.append(F.event_line(token))
	if not prev.is_empty():
		for k in READINESS:
			if c.assessment[k]!=prev.council.assessment[k]:
				notes.append(READINESS[k]+("条件齐备。" if c.assessment[k] else "条件中断。"))
				if not c.assessment[k]: setback=true
		if h.progress<prev.progress:
			if not setback: notes.append("议程条件失守，进度回落。")
			setback=true
		if h.chapter.streak_q==0 and prev.chapter.streak_q>0:
			notes.append("上季已连守 %d 季，本季中断。"%prev.chapter.streak_q)
			setback=true
		var old := int(prev.council.research)-1
		var now := int(c.research)-1
		if old>=0 and now>=0 and old!=now:
			notes.append("转研%s，本季新增 %d 点。%s旧卷留存 %d 点。"%[TOPICS[now],c.knowledge[now]-prev.council.knowledge[now],TOPICS[old],c.knowledge[old]])
	var totals := PackedStringArray()
	var learned := 0
	var highest := 0
	for i in 3:
		var points := int(c.knowledge[i])
		highest=maxi(highest,points)
		if points>=milestone:
			learned+=1
			if not _marks.has(i) and not _broken:
				_marks[i]=q
				if not _target: _target=q
				notes.append("%s卷初成，积 %d 点。"%[TOPICS[i],points])
		if points>=60 and not prev.is_empty() and prev.council.knowledge[i]<60:
			notes.append("%s卷已达专精，积 %d 点。"%[TOPICS[i],points])
		totals.append("%s %d%s"%[TOPICS[i],points," · Q%d 成卷"%_marks[i] if _marks.has(i) else ""])
	var learning := "    /    ".join(totals)
	var ready: bool=c.assessment.exchange_ready
	if ready:
		_link_streak+=1
		_max_link=maxi(_max_link,_link_streak)
		if not _first.has("linked") and not _broken: _first.linked=q
	elif _link_streak:
		_link_streak=0
		_lost=q
	_series=_series+1 if h.effort>=2 and (not crisis or q>start) else 0
	var reviewed := _last_review>0 and q-_last_review<8
	var goals := {}
	var joined: int=_first.get("linked",0)
	var ford := "道路 %s   ·   渡口 %s   ·   %s"%[_date(_works.get("Road",0)),_date(_works.get("Ford",0)),"联系已衔接" if ready else "尚未衔接"]
	if joined: ford+="\n首度衔接 Q%d   ·   最长 %d 季   ·   当前 %d 季"%[joined,_max_link,_link_streak]
	if _lost: ford+="   ·   上次中断 Q%d"%_lost
	if crisis and q>316 and pages.has(316):
		ford+="\nQ316 验收时"+("已衔接。" if pages[316].goals.ford.first else "未衔接。")
	if not ready and not _broken:
		ford+="\n"+("先审道路，再议渡口。" if not _works.has("Road") else ("道路已过审，接着审渡口并保留联系。" if not _works.has("Ford") else "渡口已审结，还需向邻邦提出联系。"))
	if crisis and q==316: notes.append("渡口如期衔接。" if ready else "渡口未能按期衔接。")
	goals.ford=_goal("ford",q,ready and (not crisis or q==316),ford,float(int(_works.has("Road"))+int(_works.has("Ford"))+int(ready))/3,crisis and q>=316)
	var phase := "首轮粮压   ·   回应 %s   /   高潮 %s   /   缓解 %s"%[_date(_response),_date(_climax),_date(_resolved)]
	if not crisis: phase="当前剧本没有首轮粮仓险季样本。"
	elif q==live and Data._int(_issue.get("peak_bps"),0,10000)!=null: phase+="   ·   峰值 %.1f%%"%(_issue.peak_bps/100.0)
	if crisis and q==start: phase+="\n可先回应粮压，或抢先立道路案。每季只占一席。"
	var valid_issue: bool=crisis and _issue.get("onset_q")==start
	var verified: bool=_resolved>0 and _issue.get("first_resolved_q")==_resolved and _issue.has("climax_q") and _issue.climax_q==null
	goals.guard=_goal("guard",q,verified and _response>0 and _response<=_resolved and not _climax,phase,0.5*int(_response>0)+0.5*int(verified),_climax>0 or _resolved>0,valid_issue)
	var study := "%d / 3 卷   ·   "%learned+learning
	if crisis and q==343: notes.append("百工验卷，共成 %d 卷。"%learned)
	if crisis and q>343 and pages.has(343): study+="\nQ343 验卷时已成 %d 卷。"%pages[343].learned
	goals.books=_goal("books",q,learned==3 and (not crisis or q<=343),study,learned/3.0,crisis and q>=343)
	goals.master=_goal("master",q,highest>=60,"最高 %d / 60 点\n"%highest+learning,highest/60.0)
	var order := "渡口衔接 %s   /   首卷 %s"%[_date(joined),_date(_target)]
	if joined and _target: order+="   ·   "+("同季完成" if joined==_target else ("先通渡口" if joined<_target else "先成一卷"))
	goals.dual=_goal("dual",q,joined>0 and _target>0,order,float(int(joined>0)+int(_target>0))/2)
	var savings := "结余达标连续 %d 季   ·   本季余 %d 点   ·   近八季%s"%[_series,h.effort,"最近审结 Q%d"%_last_review if reviewed else "无案审结"]
	goals.thrift=_goal("thrift",q,_series>=8 and reviewed,savings,(minf(_series,8)+int(reviewed))/9.0)
	if not crisis:
		var fields := ["exchange_ready","cultivation_ready","residential_ready"] if scenario=="agriculture" else ["exchange_ready","policy_ready","charter_ready"]
		var missing := PackedStringArray()
		for k in fields:
			if not c.assessment[k]: missing.append(READINESS[k])
		var chapter := "议程 %.1f%%   ·   连守 %d / %d 季   ·   %s"%[h.progress/100.0,h.chapter.streak_q,hold,"三项齐备" if missing.is_empty() else "待补 "+"、".join(missing)]
		chapter+="\n"+("储备目标至少 35%，有余粮，自治提案不高于 10%。" if scenario=="agriculture" else "自治提案至少 5%，保持联系，储备目标不高于 30%。")
		if not c.assessment.exchange_ready: chapter+="\n先议道路与渡口，并向邻邦提出联系。"
		elif scenario=="agriculture":
			if not c.assessment.cultivation_ready: chapter+="\n需通过粮仓、水利两案，耕作份额达 45%，耕地目标达 55%。"
			elif not c.assessment.residential_ready: chapter+="\n需通过住宅与选址，选择定居优先、欢迎迁入。"
		elif not c.assessment.policy_ready: chapter+="\n设职责、分组与议事办法，征收不高于 15%，行政或自治提案为正。"
		elif not c.assessment.charter_ready: chapter+="\n选择组织章程与议事办法，将公议卷研至 %d 点。"%milestone
		goals.chapter=_goal("chapter",q,h.chapter.get("completed_q")==q and h.chapter.streak_q>=hold and h.civic_events.has("ChapterCompleted"),chapter,h.chapter.streak_q/float(hold))
	for key in goals:
		if goals[key].first==q: achievements.append(TITLES[key])
	if not achievements.is_empty(): notes.append("初获印记   ·   "+"、".join(achievements))
	if not notes.is_empty() or q==start or q==live: events.append(q)
	if _broken: notes.append("前卷有缺，后续新印记暂不判定。")
	var work := PackedStringArray()
	for k in _works: work.append("%s Q%d"%[F.term(k),_works[k]])
	if c.get("active") is Dictionary:
		var a: Dictionary=c.active
		if WORKS.has(a.get("kind")) and Data._int(a.get("work"))!=null and Data._int(a.get("required"),1)!=null:
			work.append("%s在审 %d/%d"%[F.term(a.kind),a.work,a.required])
	pages[q]={"goals":goals,"notes":"\n".join(notes),"learned":learned,"study":learning,"ledger":_account(h.ledger),
		"work":"   ·   ".join(work) if not work.is_empty() else "尚无可核实的审议工程","links":links,
		"setback":setback,"effort":h.effort,"earned":achievements.size(),"progress":h.progress}

static func _date(q: int) -> String:
	return "Q%d"%q if q>0 else "未见"

static func _account(l: Dictionary) -> String:
	for k in ["opening_g","closing_g","production_g","inflow_g","outflow_g","consumption_g","spoilage_g","opening_population","births","deaths","closing_population","net_migration"]:
		if Data._int(l.get(k),-9007199254740991 if k=="net_migration" else 0)==null: return "本季收支记录不全。"
	var net: int=l.inflow_g-l.outflow_g
	if l.opening_g+l.production_g+net-l.consumption_g-l.spoilage_g!=l.closing_g or l.opening_population+l.births-l.deaths+l.net_migration!=l.closing_population: return "本季收支未能核平。"
	return "库存 %.3f → %.3f 吨   ·   生产 %+.3f   净流入 %+.3f   实耗 −%.3f   损耗 −%.3f\n人口 %d → %d 人   ·   出生 +%d   死亡 −%d   净迁移 %+d"%[l.opening_g/1e6,l.closing_g/1e6,l.production_g/1e6,net/1e6,l.consumption_g/1e6,l.spoilage_g/1e6,l.opening_population,l.closing_population,l.births,l.deaths,l.net_migration]
