extends VBoxContainer
signal manual_takeover
## Complete M1 planning controls. A decision is sent to the single Rust authority; this view
## never predicts a completion, settlement, trade or diplomatic agreement.
signal submit(action: String,value: int,extras: Dictionary)
signal section_changed(active: bool)
const SECTIONS := ["日常","营建","农事","地方","议政","交换","居民","外交","历史","委托","文明"]
const DESKS := ["民生与粮食", "营建与通路", "公议与信任", "历史与技术"]
const DESK_SECTIONS := [[0, 2, 6], [1, 5], [3, 4, 7, 9], [8, 10]]
var last_section: Array[int] = [0, 1, 3, 8]
var workstations := HBoxContainer.new()
var work_group := ButtonGroup.new()
const WORKS := {"Housing":"住宅","Granary":"粮仓","Road":"道路","Ford":"渡口","Irrigation":"水利","SiteSurvey":"选址考察"}
const PERCENT := "仅为影子计划。未改变农业产出或科学账户。"
const LABOR := ["耕作","采集","工艺","建设","公共","知识"]
const LABOR_IDS := ["farm","foraging","craft","build","public","knowledge"]
const PRIORITY := ["粮食","工艺","营建","知识"]
const SUBJECT := ["未开始","耕作方法","制陶","记录与议事"]
const OFFICE := ["未指定","粮仓督理","道路联络","议事召集"]
const DISTRICT := ["未分组","河岸事务","台地事务","高地事务"]
const ASSEMBLY := ["未议定","轮流陈述","公开议事","调解优先"]
const MIGRATION := ["未定","欢迎迁入","鼓励留驻","尊重自发迁徙"]
const RESIDENT := ["未定","定居优先","季节驻留","延后选址"]
const CHARTER := ["未定","共同议事","轮值分工","地方协商"]
const GRANTS := ["delegate_route","delegate_office","delegate_production"]
const HINTS := [
	"", "每季最多审一份工程案。表决和审查分开计点。道路先于渡口，住宅先于选址。只形成蓝图，不凭空建房。",
	"指定一项劳作份额，其余按原比例补足 100%。耕地、劳作与生产顺序是计划，不会改写实际劳动。",
	"分配本邦办事职责与议事区域。不是任命具名角色，也不改变科学聚落归属。自治与行政提案影响下季影子控制。",
	"选择议事办法与制度改革方向。议事只记录治理选择；人物与氏族冲突须待第二阶段授权。",
	"设置单方通路强度或征收提案。不会虚构成交、转移实物或执行征收。",
	"选择迁居与定居方针。先通过住宅案才能审查选址。不会迁人或生成第七个聚落。",
	"第 16 号决议保留外交与人物派系至 P2。当前只能查阅邻邦；不允许建立真实同盟、发起谈判或裁决部落争端。",
	"低覆盖、净迁徙、权力集中和通道紧张分别依赖观测。只有升级、高潮中的本邦情境可以回应。",
	"通道护栏看口粮覆盖，常务与生产护栏看合法性。每四季审一次，触线停手。手动撤销当前范围，人工接管清空所有授权。",
	"确定一条研究路线。基础每季 1 分，知识优先和知识劳作达到 12% 各加 1 分。24 分形成研究里程碑，非科技实装。"
]
var bar := HBoxContainer.new()
var actions:=VBoxContainer.new()
var tip:=Label.new()
var selected := 0
var latest := {}
var tabs := ButtonGroup.new()
var destination: OptionButton
var situation: OptionButton
var tier: OptionButton
var domain: OptionButton
var threshold: SpinBox
var percentage: SpinBox
var labor: OptionButton

func _ready()->void:
	add_theme_constant_override("separation",6)
	workstations.name = "CouncilWorkstations"
	workstations.add_theme_constant_override("separation", 6)
	add_child(workstations)
	for i in DESKS.size():
		var desk := btn(workstations, DESKS[i], open_desk.bind(i), "先选工作台；只换界面，不会推进季度。")
		desk.custom_minimum_size.y = 34
		desk.size_flags_horizontal = SIZE_EXPAND_FILL
		desk.toggle_mode = true
		desk.button_group = work_group
	bar.add_theme_constant_override("separation",4)
	add_child(bar)
	for i in SECTIONS.size():
		var t:=btn(bar,SECTIONS[i],choose.bind(i))
		t.toggle_mode=true
		t.button_group=tabs
		t.size_flags_horizontal=SIZE_EXPAND_FILL
		t.button_pressed=i==0
		for key in ["font_pressed_color","font_hover_pressed_color"]:
			t.add_theme_color_override(key,Color("fff4d6"))
		var style:=StyleBoxFlat.new()
		style.bg_color=Color("2d5a50")
		style.border_width_bottom=3
		style.border_color=Color("f0cf8b")
		style.set_corner_radius_all(4)
		t.add_theme_stylebox_override("pressed",style)
	add_child(tip)
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_color_override("font_color",Color("9ccec4"))
	add_child(actions)
	actions.add_theme_constant_override("separation",6)
	choose(0)

func btn(parent: Control,caption:String,action:Callable,help:="")->Button:
	var b:=Button.new()
	b.text=caption
	b.tooltip_text=help
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func line()->HBoxContainer:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",7)
	actions.add_child(row)
	return row

func select(parent:Control,items:Array,start:=0)->OptionButton:
	var box:=OptionButton.new()
	for item in items: box.add_item(item)
	box.select(start)
	parent.add_child(box)
	return box

func amount(parent:Control,lo:float,hi:float,initial:float)->SpinBox:
	var box:=SpinBox.new()
	box.min_value=lo
	box.max_value=hi
	box.step=0.01
	box.suffix="%"
	box.value=initial
	box.custom_minimum_size.x=113
	parent.add_child(box)
	return box

func choices(parent:Control,id:String,items:Array,offset:=1)->void:
	var choice:=select(parent,items,offset)
	for i in offset: choice.set_item_disabled(i,true)
	btn(parent,"提交"+str({"priority":"优先级","office":"职责","district":"分组","assembly":"议事办法","migration_policy":"迁徙方针","settlement_policy":"定居方针","research":"研究方向","civic_charter":"组织章程"}[id]),func(): send(id,choice.selected))

func send(action:String,v:int,extras:={}) ->void:
	submit.emit(action,v,extras)

func set_result(result:Dictionary)->void:
	latest=result
	if selected>0: choose(selected)

func group_for(section: int) -> int:
	for i in DESK_SECTIONS.size():
		if section in DESK_SECTIONS[i]:
			return i
	return -1

func open_desk(group_id: int) -> void:
	if group_id in range(DESKS.size()):
		choose(last_section[group_id])

func choose(index:int)->void:
	var group_id := group_for(index)
	if group_id < 0:
		return
	selected=index
	last_section[group_id] = index
	(workstations.get_child(group_id) as Button).set_pressed_no_signal(true)
	for i in bar.get_child_count():
		bar.get_child(i).visible = i in DESK_SECTIONS[group_id]
	(bar.get_child(index) as Button).set_pressed_no_signal(true)
	for child in actions.get_children():
		actions.remove_child(child)
		child.queue_free()
	tip.visible=index>0
	tip.text=HINTS[index]
	actions.visible=index>0
	section_changed.emit(index>0)
	if latest.is_empty() or index==0:return
	if latest.quarter>=latest.outcome.end_q:
		actions.visible=false
		return
	var home: Dictionary=latest.polities[int(latest.player)-1]
	var c: Dictionary=home.council
	var r:=line()
	match index:
		1:
			var ids:=["housing","granary","road","ford","irrigation"]
			var options:=["住宅案","粮仓案","道路案","渡口案","水利案"]
			for i in ids.size():
				btn(r,"%s · %d 点" % [options[i],latest.parameters.docket.vote_cost[i]],send.bind(ids[i],1), "需 %d 份审查工作。营建优先且营建劳作达 15%% 时每季多审 1 份，不代表真实建成。"%latest.parameters.docket.duration_work[i])
		2:
			var crop:=amount(r,10,90,c.crop_share_bps/100.0)
			btn(r,"设耕地目标",func(): send("crop_share",roundi(crop.value*100)),PERCENT)
			labor=select(r,LABOR)
			percentage=amount(r,1,80,c.labor_bps[0]/100.0)
			labor.item_selected.connect(func(i): percentage.value=c.labor_bps[i]/100.0)
			btn(r,"重排劳作",func(): send("labor_"+LABOR_IDS[labor.selected],roundi(percentage.value*100)))
			choices(r,"priority",PRIORITY,0)
		3:
			choices(r,"office",OFFICE)
			choices(r,"district",DISTRICT)
			btn(r,"行政 +5%",send.bind("administration",500))
			btn(r,"自治 +5%",send.bind("institution",500))
		4:
			choices(r,"assembly",ASSEMBLY)
			choices(r,"civic_charter",CHARTER)
			btn(r,"自治 +5%",send.bind("institution",500))
			btn(r,"自治 −5%",send.bind("institution",-500))
		5:
			destination=select(r,["S1 河湾","S2 台地","S3 沼泽","S4 山麓","S5 冲积扇","S6 草原"],int(latest.player)%6)
			percentage=amount(r,0,100,65)
			btn(r,"提交路线权重",func(): send("route_priority",roundi(percentage.value*100),{"destination":destination.selected+1}))
			var levy:=amount(r,0,25,c.contribution_proposal_bps/100.0)
			btn(r,"提交征收提案",func(): send("contribution",roundi(levy.value*100)))
		6:
			choices(r,"migration_policy",MIGRATION)
			choices(r,"settlement_policy",RESIDENT)
			btn(r,"选址考察 · 3 点",send.bind("site_survey",1))
		7:
			for item in ["结盟 · 待授权","交换实物 · 待授权","谈判 · 待授权","部落争端 · 待授权"]:
				btn(r,item,func(): pass,HINTS[7]).disabled=true
		8:
			situation=OptionButton.new()
			r.add_child(situation)
			for item in home.situations:
				if item.phase in ["Escalating","Climax"]:
					situation.add_item(preload("res://view/council_report.gd").term(item.kind),int(item.id))
			if situation.item_count==0:
				situation.add_item("尚无可回应情境")
				situation.disabled=true
			situation.item_selected.connect(func(_i): _captions(home,r))
			var labels:=["基准","缓和","加速"]
			for i in 3:
				btn(r,labels[i],_respond.bind(i+1)).disabled=situation.disabled
			_captions(home,r)

		9:
			domain=select(r,["通道调整","常务治理","生产计划"])
			tier=select(r,["手动","辅助","委托"],1)
			destination=select(r,["S1 河湾","S2 台地","S3 沼泽","S4 山麓","S5 冲积扇","S6 草原"],int(latest.player)%6)
			threshold=amount(r,0,100,100)
			domain.item_selected.connect(func(i): destination.disabled=i!=0;threshold.value=100 if i==0 else 25)
			btn(r,"确认分域授权",_mandate)
			btn(r,"人工接管",_takeover)
		10:
			choices(r,"research",SUBJECT)
			choices(r,"civic_charter",CHARTER)
			btn(r,"知识优先",send.bind("priority",3))

func _captions(home:Dictionary,r:HBoxContainer)->void:
	if situation.disabled:return
	for item in home.situations:
		if item.id==situation.get_selected_id():
			for i in 3:
				var b:=r.get_child(i+1) as Button
				b.text=preload("res://view/council_report.gd").ANSWERS[item.kind][i]
				b.tooltip_text="仅调节情境进度。触发持续时修正 "+str(["0","−6","+4"][i])+" 个百分点。"
			break

func _takeover()->void:
	manual_takeover.emit()

func _mandate()->void:
	var extras:Dictionary={"threshold_bps":roundi(threshold.value*100)}
	if domain.selected==0: extras.destination=destination.selected+1
	send(GRANTS[domain.selected],tier.selected,extras)

func _respond(option:int)->void:
	if not situation.disabled:
		send("respond",option,{"situation_id":situation.get_selected_id()})

static func ledger(state: Dictionary) -> String:
	var rows:=PackedStringArray()
	var home:Dictionary=state.polities[int(state.player)-1]
	var c:Dictionary=home.council
	var fmt:=preload("res://view/council_report.gd")
	var latest_direct:Dictionary={}
	for i in range(state.receipts.size()-1,-1,-1):
		if state.receipts[i].action!="auto":
			latest_direct=state.receipts[i]
			break
	if not latest_direct.is_empty():
		rows.append("最近手动   /   第 %d 季 · %s · %s   %s" % [latest_direct.q,fmt.term(latest_direct.action),fmt.term(latest_direct.status),fmt.term(latest_direct.reason)])
	if not state.receipts.is_empty() and state.receipts[-1].action=="auto":
		var r:Dictionary=state.receipts[-1]
		rows.append("最近代理   /   第 %d 季 · %s   %s" % [r.q,fmt.term(r.status),fmt.term(r.reason)])
	var chapter:Dictionary=state.outcome.chapter
	var targets:="治理、章程、通行" if state.scenario=="autonomy" else "农事、居住、通行"
	var earned:="进阶达成 · 第 %d 季"%chapter.completed_q if chapter.completed_q!=null else "进阶挑战 · 连续 %d / 4 季"%chapter.streak_q
	rows.append(earned+"    /    基础议程完成后，再连续 4 季维持原条件和"+targets+"三项准备。")
	if state.history.size()>0:
		for tag in state.history[-1].civic_events: rows.append("本季："+fmt.term(tag))
		for alarm in state.history[-1].alerts: rows.append("警报："+fmt.term(alarm.reason))
	if c.active!=null:
		rows.append("审查中  %s案    工作 %d / %d    提交于第 %d 季，每季消耗 1 治理点" % [WORKS[c.active.kind],c.active.work,c.active.required,c.active.started_q])
	else:
		rows.append("议案席空闲，选择营建或居民标签提交下一项。")
	var passed:=PackedStringArray()
	for k in c.completed: passed.append("%s（第 %d 季）"%[WORKS[k], c.completed[k]])
	rows.append("已审蓝图   /   " + ("、".join(passed) if passed.size() else "暂无") + "。不代表真实工程已建成。")
	var shares:=PackedStringArray()
	for i in 6: shares.append("%s %.1f%%"%[LABOR[i],c.labor_bps[i]/100.0])
	rows.append("耕地目标 %.1f%%   /   %s优先   ·   " % [c.crop_share_bps/100.0,PRIORITY[int(c.priority)]] + "   ".join(shares))
	rows.append("本邦分工   %s   /   %s   ·   %s   /   %s" % [OFFICE[int(c.office)],DISTRICT[int(c.district)],ASSEMBLY[int(c.assembly)],CHARTER[int(c.civic_charter)]])
	rows.append("居民方针   %s · %s    /   拟议征收 %.1f%%（不扣除物资）" % [MIGRATION[int(c.migration_policy)],RESIDENT[int(c.settlement_policy)],c.contribution_proposal_bps/100.0])
	var links:=PackedStringArray()
	for key in home.route_priority_bps: links.append("S%s · %.1f%%" % [key,home.route_priority_bps[key]/100.0])
	rows.append("联系权重   /   "+("、".join(links) if links.size() else "无意向"))
	rows.append("研究 %s   /   耕作 %d · 制陶 %d · 议事 %d   /   24 分为里程碑" % [SUBJECT[int(c.research)],c.knowledge[0],c.knowledge[1],c.knowledge[2]])
	rows.append("准备度是研究假设，不是科学模拟的资源或建筑。")
	for key in ["cultivation_ready","residential_ready","exchange_ready","policy_ready","charter_ready"]:
		var label:String={"cultivation_ready":"农事：水利、粮仓蓝图，耕作 ≥45%，耕地目标 ≥55%","residential_ready":"居住：通过选址考察，定居优先、欢迎迁入","exchange_ready":"通行：通过渡口审查并提交联系意向","policy_ready":"治理：填好职责、分组、议事，征收 ≤15%，行政或自治提案为正","charter_ready":"章程：选择组织章程与议事办法，议事研究 ≥24"}[key]
		rows.append(("✓ 已满足   " if c.assessment[key] else "○ 未满足   ")+label)
	if home.mandates.is_empty(): rows.append("没有附加授权。")
	for rule in home.mandates:
		var mode:=str(rule.scope.keys()[0])
		var area:String={"Office":"常务治理","Production":"生产计划","TradeCorridor":"通道调整"}.get(mode,mode)
		if mode=="TradeCorridor": area+=" → S%d"%(int(rule.scope.TradeCorridor.to)-100)
		rows.append("授权   %s · %s  护栏 %.2f%%" % [area,"辅助" if rule.tier=="Assisted" else "委托",rule.min_coverage_guardrail_bps/100.0])
	if not state.history.is_empty():
		for msg in state.history[-1].advice: rows.append("本季建议  "+str(msg))
	return "\n".join(rows)
