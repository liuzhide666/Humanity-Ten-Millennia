extends VBoxContainer
## Ephemeral proposals. Only the controller translates one confirmed choice to V5.
signal confirmed(order: Dictionary, revision: String)
signal takeover
signal watch_requested
var watch:Button
const PROTOCOL := "HTM-SEASON-BOARD-1"
const WaterStudy := preload("res://view/irrigation_study_projection.gd")
const LedgerInfo := preload("res://view/compact_summary_data.gd")
const Brief := preload("res://view/council_report.gd")
const NAMES := {"Road":"道路","Ford":"渡口","Granary":"粮仓","Irrigation":"水利","Housing":"住宅","SiteSurvey":"勘址"}
var common:Array[Control]=[]
var crafts:Array[Control]=[]
var chronicle:=Label.new()
var milestones:=Label.new()
var tabs:Array[Button]=[]
var rev := ""
var draft := {}
var actor := 0
var options := {}
var buttons := {}
var action_footer: VBoxContainer
var heading := Label.new()
var figures := Label.new()
var progress := Label.new()
var neighbor := Label.new()
var preview := Label.new()
var risk := Label.new()
var result := Label.new()
var apply: Button
var clear: Button
var wait: Button
var manual: Button
var ready_to_step := false

func note(node:Label, color:String, size:int=16, host:Node=null) -> void:
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_color_override("font_color",Color(color))
	node.add_theme_font_size_override("font_size",size)
	(host if host!=null else self).add_child(node)

func line(host:Node=null) -> HBoxContainer:
	var group := HBoxContainer.new()
	(host if host!=null else self).add_child(group)
	return group

func control(group: Control, key:String, caption:String, callback:Callable) -> Button:
	var b := Button.new()
	b.name = key
	b.text = caption
	b.add_theme_font_size_override("font_size",14)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	for state in ["normal","hover","pressed","disabled"]:
		var skin:=StyleBoxFlat.new()
		skin.bg_color=Color({"normal":"503829","hover":"795236","pressed":"97462d","disabled":"272b28"}[state])
		skin.border_color=Color("b49258") if state!="disabled" else Color("564d3b")
		skin.set_border_width_all(1)
		skin.set_corner_radius_all(3)
		skin.content_margin_top=7
		skin.content_margin_bottom=7
		b.add_theme_stylebox_override(state,skin)
	b.add_theme_color_override("font_color",Color("ffe6ae"))
	b.pressed.connect(callback)
	group.add_child(b)
	return b

func _ready() -> void:
	add_theme_constant_override("separation",9)
	note(heading,"f0cb83",19)
	note(figures,"bce3d4")
	var menu:=line()
	tabs.append(control(menu,"WorkTab","壹   河务",switch_book.bind(false)))
	tabs.append(control(menu,"CraftTab","贰   百工志",switch_book.bind(true)))
	control(menu,"CompareWorks","叁   试排",compare_works)
	add_child(comparison)
	note(summary,"f0cb83",15,comparison)
	var choices:=line(comparison)
	control(choices,"PreferRoad","先议道路",choose_first.bind("Road"))
	control(choices,"PreferGranary","先议粮仓",choose_first.bind("Granary"))
	note(accounts,"bce3d4",14,comparison)
	var works := line()
	for key in ["Road","Ford","Granary","Irrigation"]:
		buttons[key] = control(works,"Plan"+key,"",choose.bind(key))
	var policy := line()
	for key in ["Link","Steady","Fast"]:
		buttons[key] = control(policy,"Plan"+key,"",choose.bind(key))
	note(progress,"f9edd1")
	note(neighbor,"bce3d4")
	note(risk,"edb89e")
	common.assign([works,policy,progress,neighbor,risk])
	note(chronicle,"f2cd88",17)
	var studies:=line()
	for key in ["Farm","Pottery","Council"]:
		buttons[key]=control(studies,"Plan"+key,"",choose.bind(key))
	var priorities:=line()
	for key in ["Study","Build","Hands"]:
		buttons[key]=control(priorities,"Plan"+key,"",choose.bind(key))
	note(milestones,"d8d6b3",15)
	crafts.assign([chronicle,studies,priorities,milestones])
	switch_book(false)
	action_footer=VBoxContainer.new()
	action_footer.name="ProposalActionFooter"
	action_footer.add_theme_constant_override("separation",5)
	add_child(action_footer)
	note(preview,"f0cb83",15,action_footer)
	var actions:=line(action_footer)
	apply = control(actions,"ApplyPlan","确认并推进一季",submit)
	clear = control(actions,"ClearPlan","撤稿",discard)
	wait = control(actions,"WaitSeason","仅走一季",observe)
	watch = control(actions,"WatchYear","四季遇事停",watch_requested.emit)
	watch.tooltip_text="按季观察，最多四季。新事件、警报、护栏或任意按键将停止。"
	manual = control(actions,"PlanTakeover","原季接管",takeover.emit)
	note(result,"d9e1d6",15,action_footer)
	var scope := Label.new()
	note(scope,"b8c9c2",13,action_footer)
	scope.text = "议事试验  /  每季一席，选新案替换草稿。只记录已确认操作，不改变科学仓容、实物流量或人口。"

func mount_action_footer(host:Node=null) -> void:
	var target:=host if host!=null else self
	if is_instance_valid(action_footer) and action_footer.get_parent()!=target:
		action_footer.reparent(target,false)

func switch_book(study:bool) -> void:
	comparison.hide()
	for item in common: item.visible=not study
	for item in crafts: item.visible=study
	for i in 2:
		tabs[i].toggle_mode=true
		tabs[i].set_pressed_no_signal(i==int(study))

func discard() -> void:
	draft = {}
	update_preview()

func choose(key:String) -> void:
	if options.has(key) and not buttons[key].disabled:
		draft = options[key].duplicate(true)
		draft.actor = actor
		draft.basis = rev
		draft.target = draft.value if draft.action == "link" else actor
		update_preview()

func update_preview() -> void:
	apply.disabled = draft.is_empty() or not ready_to_step
	wait.disabled = not draft.is_empty() or not ready_to_step
	watch.disabled = wait.disabled
	clear.disabled = draft.is_empty()
	preview.text = "本季留席  ·  可等候审查，或先拟议一案。" if draft.is_empty() else "草案 %s · 表决后预计余%d点（审查前）· 其他案最早Q%d。%s" % [draft.title,draft.before_vote-draft.fee,draft.q+1,draft.effect]

func submit() -> void:
	if not apply.disabled and not draft.is_empty():
		confirmed.emit(draft.duplicate(true),rev)

func observe() -> void:
	if not wait.disabled:
		confirmed.emit({},rev)

func offer(key:String, title:String, action:String, value:int, extra:Dictionary, cost:int, available:int, q:int, reason:String, effect:String) -> void:
	if reason.is_empty() and cost>available:
		reason = "缺%d点" % (cost-available)
	var b:Button = buttons[key]
	b.disabled = not ready_to_step or not reason.is_empty()
	b.text = "%s · %s" % [title,("%d 点" % cost) if reason.is_empty() else reason]
	b.tooltip_text = effect if reason.is_empty() else reason
	options[key] = {"title":b.text,"action":action,"value":value,"extra":extra,"q":q,"effect":effect,"before_vote":available,"fee":cost}

func _input(event:InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventMouseButton and event.double_click and event.button_index==MOUSE_BUTTON_LEFT and wait.get_global_rect().has_point(event.position):
		get_viewport().set_input_as_handled()

func refresh(s:Dictionary, focus:int, orders:Array) -> void:
	if s.is_empty(): return
	if rev != s.hash or actor != int(s.player):
		actor = int(s.player)
		rev = s.hash
		draft = {}
	if draft.get("action")=="link" and draft.value!=focus:
		draft = {}
	var water:=WaterStudy.project(s)
	var water_available:bool=water.owned and focus==5
	buttons.Irrigation.visible=water_available
	if draft.get("action")=="irrigation" and (not water_available or not water.proposable):
		draft={}
	var h:Dictionary = s.polities[int(s.player)-1]
	var c:Dictionary = h.council
	var q := int(s.quarter)
	var cap:Dictionary = s.parameters.effort
	var budget := mini(int(cap.cap),int(h.effort+cap.per_quarter))
	ready_to_step = not s.paused and q<int(s.outcome.end_q)
	manual.visible = s.paused
	heading.text = "渡口争时    /    S%d   ·   Q%d" % [s.player,q]
	if water_available:heading.text="冲积扇水利    /    S5   ·   Q%d"%q
	if s.outcome.has("case"):
		var goal := "Q316 验收渡口与联系" if q<316 else "未能按期衔接"
		if q>=316:
			for item in s.history:
				if item.q==316 and item.council.assessment.exchange_ready: goal="按期衔接"
		heading.text += "\n"+goal
	var ledger:=LedgerInfo.own_ledger(s)
	var ledger_label:="库存与实耗未知 · 缺少本方本季可对账粮账"
	if not ledger.is_empty():
		ledger_label="已观测    库存 %s   实耗 %s    /    下季理论需求 %s"%[
			LedgerInfo.tonnes_for_display(ledger.get("closing_g")),LedgerInfo.tonnes_for_display(ledger.get("consumption_g")),
			LedgerInfo.tonnes_for_display(ledger.get("theoretical_next_demand_g"))]
	figures.text = ledger_label+"\n治理 %d/%d   每季恢复 %d   下季表决前上限 %d"%[h.effort,cap.cap,cap.per_quarter,budget]
	var done := PackedStringArray()
	for kind in c.completed:
		done.append("%s Q%d" % [NAMES.get(kind,kind),c.completed[kind]])
	var active := "空席" if c.active==null else "%s %d/%d" % [NAMES.get(c.active.kind,c.active.kind),c.active.work,c.active.required]
	progress.text = "审查  %s    /    已结案  %s\n先道路，后渡口，同时须有联系。立案次季起每轮审查另用 1 点。" % [active,"暂无" if done.is_empty() else " · ".join(done)]
	var docket:Dictionary = s.parameters.docket
	for key:String in ["Road","Ford","Granary"]:
		var idx:int = docket.works.find(key.to_lower())
		var rate := 2 if c.priority==2 and c.labor_bps[3]>=1500 else 1
		var finish := q+1+ceili(float(docket.duration_work[idx])/rate)
		var reason := "已结" if c.completed.has(key) else ("占席" if c.active!=null else ("需道路" if key=="Ford" and not c.completed.has("Road") else ""))
		offer(key,NAMES[key],key.to_lower(),1,{},docket.vote_cost[idx],budget,q+1,reason,"按现速且点数足，预计 Q%d 审完。"%finish)
	if water_available:
		var reason:="" if water.proposable else ("在审" if water.phase=="reviewing" else ("已结" if water.phase=="reviewed" else "受限"))
		offer("Irrigation","水利立案","irrigation",1,{},int(water.get("fee",0)),budget,q+1,reason,
			"只启动现行影子水利审查，不能改变产量、河水、耕地或库存。")
		if not water.proposable:buttons.Irrigation.tooltip_text=water.reason
	else:
		buttons.Irrigation.disabled=true
		options.erase("Irrigation")
	var topics:=["耕作","制陶","公议"]
	var lines:=PackedStringArray()
	var rate:=1+int(c.priority==3)+int(c.labor_bps[5]>=1200)
	var milestone:=int(docket.milestone)
	var count:=0
	for i in 3:
		var pts:=int(c.knowledge[i])
		var active_topic:bool=c.research==i+1
		var eta:="已成" if pts>=milestone else ("预计 Q%d"%(q+ceili(float(milestone-pts)/rate)) if active_topic else "待研")
		if pts>=milestone: count+=1
		lines.append("%s%s    %d / %d     %s"%["◆ " if active_topic else "◇ ",topics[i],pts,milestone,eta])
		offer(["Farm","Pottery","Council"][i],topics[i],"research",i+1,{},2,budget,q+1,"在研" if active_topic else "","改研保留旧进度，同季只积累一门。")
	chronicle.text="百工三卷    ·    已成 %d / 3\n"%count+"\n".join(lines)
	milestones.text="研习每季 +%d   ·   营建劳作 %.1f%%   ·   知识 %.1f%%\n知识优先与营建优先互斥。营建须劳作达 15%% 才能加快审查。仅计议事目标。"%[rate,c.labor_bps[3]/100.0,c.labor_bps[5]/100.0]
	for study in [true,false]:
		var value:=3 if study else 2
		offer("Study" if study else "Build","知识优先" if study else "营建优先","priority",value,{},1,budget,q+1,"现行" if c.priority==value else "","研习每季多积 1 点。" if study else "满足劳作门槛后每季多审 1 份。" + ("放弃知识优先，研习速度每季少 1 点。" if c.priority==3 else ""))
	offer("Hands","营建18%","labor_build",1800,{},1,budget,q+1,"现行" if c.labor_bps[3]==1800 else "","其余部门份额同步调整，不改变实际产量。")
	var paths := PackedStringArray()
	for id in h.neighbors:
		paths.append("S%d · %s" % [id,str(h.distances.get(str(int(id)),"未知"))])
	var valid:bool = h.neighbors.has(float(focus))
	var peer:Dictionary = s.polities[focus-1]
	neighbor.text = "点地图选邻邦   /   路径成本  %s\n已选 S%d  %s   本方联系 %s   双边运量未知" % ["    ".join(paths),focus,Brief.term(peer.strategy),Brief.sites(h.links)]
	offer("Link","联系 S%d"%focus,"link",focus,{},cap.link,budget,q+1,"选邻邦" if not valid else ("已有" if h.links.has(float(focus)) else ""),"仅登记单方意向，不能换取物资。")
	risk.text = "暂无本邦粮仓险情记录"
	var issue := -1
	for item in h.situations:
		if item.kind!="ProlongedDroughtGranaryCrisis": continue
		if item.phase in ["Escalating","Climax"]: issue=int(item.id)
		risk.text = "粮压  /  %s   ·   议事进度 %.1f%%" % [Brief.term(item.phase),item.progress_bps/100.0]
		if s.outcome.has("case"):
			var study:Dictionary = s.outcome.case
			risk.text += "    峰值 %.1f%%    高潮 %s    缓解 %s" % [study.peak_bps/100.0,"未见" if study.climax_q==null else "Q%d"%study.climax_q,"未见" if study.first_resolved_q==null else "Q%d"%study.first_resolved_q]
	for fast in [false,true]:
		offer("Fast" if fast else "Steady","迁徙意向" if fast else "易粮意向","respond",3 if fast else 2,{"situation_id":issue},cap.respond,budget,q+1,"无险情" if issue<0 else "","加快险情进程，可能进入高潮。无实际迁置。" if fast else "抑制险情升级，不调粮。")
	refresh_trials(s,c)
	update_preview()
	result.text = "护栏已暂停，请接管。" if s.paused else ("本局已结束。" if not ready_to_step else "尚无命令回执。")
	if not orders.is_empty():
		var target := int(orders[-1].command_id)
		result.text = ("" if ready_to_step else result.text+" ")+"上次玩家命令 #%d  "%target
		for r in s.receipts:
			if int(r.id)!=target: continue
			result.text += "Q%d → Q%d    %s · %s %s" % [r.submitted_q,r.q,Brief.term(r.action),"影子已执行" if r.status=="ShadowApplied" else Brief.term(r.status),"" if r.reason=="None" else Brief.term(r.reason)]
			return
		result.text += "未收到执行回执"

var comparison:=VBoxContainer.new()
var summary:=Label.new()
var accounts:=Label.new()
var road_first:=true
var trials:Dictionary={}

func compare_works() -> void:
	for item in common+crafts: item.hide()
	for tab in tabs: tab.set_pressed_no_signal(false)
	comparison.show()
	show_accounts()

func choose_first(key:String) -> void:
	road_first=key=="Road"
	choose(key)
	show_accounts()

func show_accounts() -> void:
	var key:="Road" if road_first else "Granary"
	var lines:=PackedStringArray(["%s先议  ·  季初 + 恢复 − 溢出 − 表决 − 审查 = 余点"%NAMES[key]])
	for r in trials.get(key,[]):
		lines.append("Q%d  %s   %d + %d − %d − %d − %d = %d%s"%[r.q,NAMES[r.kind],r.start,r.gain,r.spill,r.vote,r.review,r.balance," 结" if r.done else ""])
	accounts.text="\n".join(lines) if lines.size()>1 else "当前无可试排的双案。"

# Read-only estimate. A vote uses the seat for the whole season.
func schedule(s:Dictionary, order:Array, speed:int) -> Array:
	var h:Dictionary=s.polities[int(s.player)-1]
	var cap:Dictionary=s.parameters.effort
	var d:Dictionary=s.parameters.docket
	var points:=int(h.effort)
	var q:=int(s.quarter)
	var rows:Array=[]
	if h.council.active!=null or speed not in [1,2]: return []
	for key in order:
		var idx:int=d.works.find(key.to_lower())
		if idx<0 or h.council.completed.has(key):return []
		var work:=int(d.duration_work[idx])
		var voted:=false
		while work>0 and q<int(s.outcome.end_q):
			q+=1
			var start:=points
			var gain:=int(cap.per_quarter)
			var spill:=maxi(0,start+gain-int(cap.cap))
			points=start+gain-spill
			var vote:=0
			var review:=0
			if not voted and points>=int(d.vote_cost[idx]):
				vote=int(d.vote_cost[idx])
				voted=true
			elif voted and points>0:
				review=1
				work-=speed
			elif points==start:
				break
			points-=vote+review
			rows.append({"kind":key,"q":q,"start":start,"gain":gain,"spill":spill,"vote":vote,"review":review,"balance":points,"done":work<=0})
		if work>0: break
	return rows

func refresh_trials(s:Dictionary,c:Dictionary) -> void:
	var lines:=PackedStringArray(["议事试排  ·  不计其他指令，无实物变化"])
	var speed:=2 if c.priority==2 and c.labor_bps[3]>=1500 else 1
	for key in ["Road","Granary"]:
		var other:="Granary" if key=="Road" else "Road"
		var order:=[key,other]
		trials[key]=schedule(s,order,speed)
		var label:="先"+str(NAMES[key])
		for rate in [1,2]:
			var dates:=PackedStringArray()
			for r in schedule(s,order,rate):
				if r.done: dates.append("Q%d"%r.q)
			label+=("  常速 " if rate==1 else "  加速 ")+("→".join(dates) if dates.size()==2 else "未排完")
		lines.append(label)
		var b:Button=comparison.find_child("Prefer"+key,true,false)
		b.disabled=buttons[key].disabled or trials[key].is_empty()
	if c.active!=null: lines.append("席位由%s占用，结案后释放。"%NAMES.get(c.active.kind,c.active.kind))
	elif c.completed.has("Road") or c.completed.has("Granary"): lines.append("已有结案，回河务查看余案。")
	lines.append("下表按现速。加速须营建优先、营建占比至少15%。切换成本未计。只拟首案，次案另议。")
	summary.text="\n".join(lines)
	show_accounts()
