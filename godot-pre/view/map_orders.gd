extends Control
## One view onto the desk's world. The map never creates or advances a second copy.
const AtlasMap = preload("res://view/v2_continent_map.gd")
const MapSkin = preload("res://view/v3_theme.gd")
const GROUPS = ["田猎","水建","工市","政法","礼俗","邦防"]
const DOMAINS = [
	["ForageDomestic","AgriSoil"], ["HydraulicStore","BuildMonument"],
	["CraftMetallurgy","BarterTrade"], ["SlaveryCorvee","TribalLaw"],
	["RitualCalendar","LoreHealthMig"], ["DiplomacyOath","MilitaryWar"]]
const GOLD = Color("#f2d196")
const JADE = Color("#a8d7c2")
const PAPER = Color("#efe7ce")
const CLAY = Color("#ffaf85")
const INK = Color("#132928f5")
const LINE = Color("#92774d")
var desk
var chart = AtlasMap.new()
var site := 101
var peer := 0
var actor := 0
var checks := {}
var actions := {}
var filtered := []
var group := -1
var page := 0
var query := ""
var scope := ""
var pending := ""
var token := 0
var audit := []
var mode := ""
var top := HBoxContainer.new()
var foot := HBoxContainer.new()
var rail := VBoxContainer.new()
var watch := VBoxContainer.new()
var sheet := PanelContainer.new()
var scroll := ScrollContainer.new()
var body := VBoxContainer.new()
var confirm:Button
var results:VBoxContainer
var last:Label
var active_version := ""
var running := false
var remaining := -1
var rate := 1
var elapsed := 0.0
var stepping := false
var resume_after := false
var feedback := ""
var recent := []
var last_tick := -1
var search_box:LineEdit
var search_summary:Label
const SPEEDS=[4.0,2.0,0.8]
var show_ready := false

func _ready():
	name="MapOrders"
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			stop_clock()
			resume_after=false
			feedback=""
		elif not desk.snap.is_empty():bars())
	desk=get_parent()
	add_child(chart)
	chart.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	chart.node_selected.connect(select_site)
	for bar in [top,foot,rail,watch]:
		add_child(bar)
		bar.add_theme_constant_override("separation",5)
	rail.name="Rail"
	for i in 6:
		var idx=i
		var b=button(rail,"  "+GROUPS[i]+"  ",func(): browse(idx))
		b.name="G%d"%idx
		b.custom_minimum_size=Vector2(90,52)
		b.add_theme_font_size_override("font_size",19)
		b.tooltip_text=["采猎驯化 / 农耕地力","水工仓储 / 营建巨构","陶石青铜 / 易物早市","奴隶徭役 / 公议早法","祭祀历法 / 史诗医疗","血盟外交 / 武装掠俘"][i]
	add_child(sheet)
	sheet.add_theme_stylebox_override("panel",MapSkin.box(INK,LINE,5,15,14,1,true))
	sheet.add_child(scroll)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(body)
	body.size_flags_horizontal=SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",9)
	sheet.hide()
	resized.connect(layout)
	layout()

func layout():
	top.position=Vector2(14,12)
	top.size=Vector2(size.x-28,46)
	foot.position=Vector2(14,size.y-60)
	foot.size=Vector2(size.x-28,46)
	rail.position=Vector2(16,(size.y-337)*0.5)
	watch.position=Vector2(size.x-240,82)
	watch.size=Vector2(222,0)
	sheet.position=Vector2(size.x-387,73)
	sheet.size=Vector2(371,size.y-148)

func button(parent_node,caption:String,fn:Callable,hot:=false)->Button:
	var b=Button.new()
	b.text=caption
	b.custom_minimum_size.y=37
	b.add_theme_font_size_override("font_size",15)
	b.add_theme_stylebox_override("normal",MapSkin.box(Color("#813e2d") if hot else INK,LINE,4,12,6,1,false))
	b.add_theme_color_override("font_color",GOLD if hot else PAPER)
	b.pressed.connect(fn)
	parent_node.add_child(b)
	return b

func line(box,txt:String,tint:=PAPER,fs:=15)->Label:
	var l=Label.new()
	l.text=txt
	l.add_theme_color_override("font_color",tint)
	l.add_theme_font_size_override("font_size",fs)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	return l

func spacer(box):
	var c=Control.new()
	c.size_flags_horizontal=SIZE_EXPAND_FILL
	c.mouse_filter=MOUSE_FILTER_IGNORE
	box.add_child(c)

func player()->Dictionary:
	return desk._player_polity()

func node_data()->Dictionary:
	return chart.node_by_id.get(site,{})

func current_work():
	return desk.snap.works.active.get(str(actor),null)

func reset_session():
	stop_clock()
	resume_after=false
	cancel()
	last_tick=-1
	recent.clear()
	feedback=""

func refresh():
	if desk.snap.is_empty(): return
	if actions.is_empty():
		for a in desk.stage1_catalog.actions: actions[a.id]=a
	var pp=player()
	var old_site=site
	var old_actor=actor
	var old_peer=peer
	if actor!=int(pp.id):
		actor=int(pp.id)
		peer=0
		site=int(pp.capital)
		chart.reset_camera()
	chart.set_snapshot(desk.snap,site)
	if int(node_data().get("owner",-1))!=actor: site=int(pp.capital)
	if not chart.polity_by_id.has(peer) or peer==actor or int(chart.polity_by_id[peer].nodes)==0: peer=0
	active_version=str(desk.snap.digest)
	update_checks()
	if last_tick!=int(desk.snap.quarter):
		last_tick=int(desk.snap.quarter)
		if desk.snap.residual_checked:
			recent.append({"q":last_tick,"actor":actor,"money":int(pp.treasury),"pop":int(pp.pop),"routes":desk.snap.trade_routes.filter(func(r):return actor in [int(r.from),int(r.to)])})
			if recent.size()>32:recent.pop_front()
	if actor!=old_actor or site!=old_site or peer!=old_peer:
		stop_clock()
		cancel()
		if old_actor:feedback="管辖或往来对象变动 · 请重选"
	elif sheet.visible:
		revisit()
	bars()

func revisit():
	var pos=scroll.scroll_vertical
	if mode in ["执行回执","未能办理"]:return
	if mode=="政令检索" or mode.ends_with("  /  本地行动"):
		search_summary.text=search_title()
		refilter()
	elif mode=="市货与实运":market()
	elif mode=="传承与国策":civilization()
	elif mode=="公议与早法":politics()
	elif mode=="战区与守备":military()
	elif mode=="河谷纪事":history()
	elif mode=="各地粮仓":granaries()
	elif mode=="舆图图层":layers()
	elif mode=="邦交与来往":diplomacy()
	elif mode=="百工营造":projects()
	elif mode=="四时簿":ledger()
	elif mode=="待决纪事":events()
	elif mode==str(node_data().get("name","")):local_overview()
	else:cancel()
	scroll.set_deferred("scroll_vertical",pos)


func update_checks():
	checks=JSON.parse_string(desk.bridge.call("map_order_checks",site,peer))
	chart.selected_id=site
	chart.foreign_peer=peer
	chart.queue_redraw()

func bars():
	for c in [top,foot,watch]: desk._clear(c)
	var pp=player()
	var grain:=0.0
	for n in desk.snap.nodes:
		if int(n.owner)==actor: grain+=float(n.grain_g)/1e6
	button(top,str(pp.name)+" · 国策",civilization,true).tooltip_text=pp.stage1.phase_name
	button(top,"官仓  %.1f 吨"%grain,granaries)
	button(top,"人口  %d"%pp.pop,local_overview)
	button(top,"徭役  %d"%pp.stage1.corvee,projects)
	button(top,"国库  %d"%pp.treasury,market)
	button(top,"凝聚  %.1f%%"%(pp.unity_bps/100.0),politics)
	spacer(top)
	button(top,str(desk.snap.stage1_calendar_zh)+"  ·  Q%d"%desk.snap.quarter,history)
	button(top,"暂停" if running else "运行",toggle_clock,true).tooltip_text="空格切换。浏览不停表，拟令暂停，确认后续行。"
	button(top,["慢","常","快"][rate],change_speed).tooltip_text="每季 %.1f 秒"%SPEEDS[rate]
	button(top,"一季",step).disabled=running
	button(top,"四季",cruise).disabled=running
	button(foot,"图层  ·  "+AtlasMap.LENSES[chart.lens_index],layers)
	button(foot,"归中",func():chart.reset_camera())
	button(foot,"检索政令",func():browse(-1))
	button(foot,"四时簿",ledger)
	button(foot,"本地  ·  "+str(node_data().get("name","失去管辖")),local_overview)
	last=line(foot,feedback if feedback!="" else (str(audit.back()) if not audit.is_empty() else "点本地办事 · 点他邦往来 · 空格运行"),GOLD,14)
	last.autowrap_mode=TextServer.AUTOWRAP_OFF
	last.clip_text=true
	last.size_flags_horizontal=SIZE_EXPAND_FILL
	last.add_theme_stylebox_override("normal",MapSkin.box(INK,LINE,3,10,6,1,false))
	last.tooltip_text=last.text
	button(foot,"纪事",history)
	button(foot,"总览旧版",to_legacy)
	button(foot,"返回河谷",func():running=false;desk.hide();desk.dismissed.emit())
	button(watch,"本季关注   ·   %d 处聚落"%pp.nodes,granaries,true)
	var job=current_work()
	var caption="百工营造  /  空席"
	if job is Dictionary:
		var plan=desk.snap.plans[int(job.kind)]
		caption=plan.title+" · "+("%d/%d 季"%[job.done,plan.seasons] if job.hold=="" else "待工")
	button(watch,caption,projects,true).clip_text=true
	if pp.active_event is Dictionary:
		button(watch,"待决  /  "+str(pp.active_event.title),events,true).clip_text=true
	button(watch,"国策  /  "+(str(pp.focus_active) if str(pp.focus_active)!="" else "选择方向"),civilization).clip_text=true
	button(watch,"立法  /  "+(str(pp.active_law.name) if pp.active_law is Dictionary else "待提案"),politics).clip_text=true
	button(watch,"商路  /  查看实运",market)
	button(watch,"邦交  /  "+(desk._polity_name(peer) if peer else "选择他邦"),diplomacy).clip_text=true
	button(watch,"战区  /  %d 场战事"%desk.snap.wars.size(),military)
	button(watch,"接管托管" if pp.ai_enabled else "委托全邦",func():offer("ToggleAutoPlay","切换全邦托管","影响下一季的自主决策。"))
	layout()

func open_sheet(title:String):
	resume_after=false
	pending=""
	token+=1
	mode=title
	watch.hide()
	desk._clear(body)
	sheet.show()
	scroll.scroll_vertical=0
	var h=HBoxContainer.new()
	body.add_child(h)
	var label=line(h,title,GOLD,21)
	label.size_flags_horizontal=SIZE_EXPAND_FILL
	button(h,"收起",cancel)
	body.add_child(HSeparator.new())

func cancel():
	resume_after=false
	pending=""
	token+=1
	mode=""
	sheet.hide()
	watch.show()

func local_site(id:int):
	if not chart.node_by_id.has(id) or int(chart.node_by_id[id].owner)!=actor:return
	site=id
	desk.selected_node=id
	desk._sync_node_picker()
	update_checks()
	bars()

func select_site(id:int):
	if not chart.node_by_id.has(id):return
	var n=chart.node_by_id[id]
	var hit=chart._world_to_screen(n.x,n.y)
	if hit.x>size.x-410 or hit.x<120 or hit.y<75 or hit.y>size.y-80:
		chart.pan+=size*0.5-Vector2(130,0)-hit
		chart.pan_velocity=Vector2.ZERO
	if int(n.owner)==actor:
		local_site(id)
		local_overview()
	else:
		choose_peer(int(n.owner))

func choose_peer(id:int):
	if id==actor or not chart.polity_by_id.has(id):return
	peer=id
	update_checks()
	bars()
	if pending!="" and int(actions[pending].fx.trust)!=0:inspect_action(pending)
	else:diplomacy()

func local_overview():
	var n=node_data()
	if n.is_empty():return
	open_sheet(str(n.name))
	line(body,"本邦属地   /   人口 %d   ·   驻军 %d"%[n.pop,n.troops],JADE)
	line(body,"官仓 %.2f / %.2f 吨     粮价 %d 钱\n地力 %.2f%%     盐碱 %.2f%%\n控制 %.2f%%     忠诚 %.2f%%"%[n.grain_g/1e6,n.capacity_g/1e6,n.local_grain_price,n.soil_bps/100.0,n.salinity_bps/100.0,n.control_bps/100.0,n.loyalty_bps/100.0])
	button(body,"百工营造  ·  技艺与工程",projects,true)
	kiln_panel(n)
	button(body,"粮账与实运  ·  四时簿",ledger)
	line(body,"秋前备粮   /   目录效果",GOLD)
	button(body,"采集野粟    ·    2 役   /   粮 +4 吨",func():inspect_action("S1-001"))
	button(body,"河岸刀耕    ·    4 役   /   粮 +6 吨",func():inspect_action("S1-046"))
	button(body,"筑设鱼梁    ·    查看工料",func():inspect_action("S1-018"))
	line(body,"营建与守备   /   本季办理",GOLD)
	for spec in [["IrrigateAndFortifyGranary","修渠高仓","60 币"],["UpgradeRoad","修整道路","55 币"],["BuildFort","筑防寨","80 币"],["BuildWonder","建巨构","220 币"],["MobilizeCohort","征兵","申请 20 人"],["DemobilizeCohort","复员","幸存者归槽"],["AggressiveLevyNeglect","激进征调","影响粮储、忠诚与治理"]]:
		var args={"settlement_id":site}
		if spec[0]=="MobilizeCohort":args.troops=20
		var cmd={}
		cmd[spec[0]]=args
		button(body,spec[1]+"    ·    "+spec[2],offer.bind(cmd,spec[1],str(n.name)+" · "+spec[2]))
	var method=1 if int(n.pm_id)==2 else 2
	button(body,"工坊  /  工艺 %d → %d"%[n.pm_id,method],offer.bind({"SwitchProductionMethod":{"settlement_id":site,"pm_id":method,"family_id":1}},"工坊换艺","同工艺族切换，效率保留 70%，有最低效率限制。"))
	button(body,"此地所有政令",func():browse(-1))

func granaries():
	open_sheet("各地粮仓")
	line(body,"本邦官仓实测 · 低库存优先。库存量不代表可供养季数。",JADE)
	var ns=desk.snap.nodes.filter(func(n):return int(n.owner)==actor)
	ns.sort_custom(func(a,b):return a.grain_g<b.grain_g)
	for n in ns:
		var id=int(n.id)
		button(body,"%s    %.2f / %.2f 吨"%[n.name,n.grain_g/1e6,n.capacity_g/1e6],func():chart.focus_site(id);select_site(id))

func search_title()->String:
	return "起点  "+str(node_data().name)+"    ·    徭役 %d"%player().stage1.corvee

func browse(idx:int):
	group=idx
	query=""
	scope=""
	page=0
	show_ready=false
	open_sheet("政令检索" if idx<0 else GROUPS[idx]+"  /  本地行动")
	search_summary=line(body,search_title(),JADE)
	if idx>=0:
		var h=HBoxContainer.new()
		body.add_child(h)
		for dom in DOMAINS[idx]:
			for a in actions.values():
				if a.domain==dom:
					var key=dom
					button(h,str(a.domain_name),func():scope="" if scope==key else key;page=0;refilter())
					break
	var input=LineEdit.new()
	search_box=input
	input.placeholder_text="搜索名称、领域、编号或说明"
	input.clear_button_enabled=true
	input.text_changed.connect(func(t):query=t.strip_edges().to_lower();page=0;refilter())
	body.add_child(input)
	results=VBoxContainer.new()
	body.add_child(results)
	refilter()
	if idx<0:input.grab_focus()

func refilter():
	desk._clear(results)
	filtered.clear()
	for a in actions.values():
		if group>=0 and a.domain not in DOMAINS[group]:continue
		if scope!="" and scope!=a.domain:continue
		if query!="" and not (a.title+a.id+a.domain_name+a.desc).to_lower().contains(query):continue
		if show_ready and checks.get(a.id,"?")!="":continue
		filtered.append(a)
	var pages=maxi(1,ceili(filtered.size()/9.0))
	page=clampi(page,0,pages-1)
	var h=HBoxContainer.new()
	results.add_child(h)
	button(h,"仅可办" if not show_ready else "看全部",func():show_ready=not show_ready;page=0;refilter())
	button(h,"上页",func():page-=1;refilter()).disabled=page==0
	button(h,"下页",func():page+=1;refilter()).disabled=page+1>=pages
	line(results,"%s · %d 项    %d / %d"%[scope if scope!="" else "本组",filtered.size(),page+1,pages],GOLD)
	for i in range(page*9,mini(filtered.size(),page*9+9)):
		var a=filtered[i]
		var reason=str(checks.get(a.id,"未核验"))
		var prefix="可办" if reason=="" else ("选邦" if int(a.fx.trust)!=0 and not peer else "受限")
		var b=button(results,prefix+"   ·   "+a.title,inspect_action.bind(a.id))
		b.clip_text=true
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text=a.id+"  "+(a.desc if reason=="" else reason)
		if reason=="":b.add_theme_color_override("font_color",JADE)

func inspect_action(id:String):
	var a=actions[id]
	draft(a.title)
	pending=id
	var need_peer=int(a.fx.trust)!=0
	line(body,"%s   /   %s   ·   冷却 %d 季"%[id,a.domain_name,a.cooldown_q],JADE)
	line(body,str(a.desc))
	var icon={"HydraulicStore":"stilt_granary","CraftMetallurgy":"pottery_kiln","BuildMonument":"neolithic_pit_hut","MilitaryWar":"palisade_tower","RitualCalendar":"standing_stone_dial","BarterTrade":"stone_quay_dock","DiplomacyOath":"reed_river_boat"}.get(a.domain,"")
	if chart.reliefs.has(icon):
		var art=TextureRect.new()
		art.texture=chart.reliefs[icon]
		art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.custom_minimum_size.y=90
		art.tooltip_text="领域纹章 · 形制示意"
		body.add_child(art)
	line(body,"本邦起点   "+str(node_data().name),GOLD)
	if need_peer:
		line(body,"往来对象   "+(desk._polity_name(peer) if peer else "请点他邦聚落或下方邦名"),CLAY)
		peer_buttons()
	line(body,"本季投入   /   核对库存",GOLD)
	var costs=desk.stage1_codex.costs(a)
	line(body," · ".join(costs) if not costs.is_empty() else "无列示资源成本")
	line(body,"目录效果   /   实际变化受上限约束",GOLD)
	line(body,"   ".join(desk.stage1_codex._fx_badges(a)))
	var issue=str(checks.get(id,"未预检"))
	if need_peer and peer==0:issue="尚未选定往来邦国。"
	if issue!="":line(body,issue,CLAY)
	var cmd={"ExecuteStage1Action":{"action_id":id,"settlement_id":site,"peer_polity":peer if need_peer else 0}}
	confirm=button(body,"确认办理   ·   本季不推进",commit.bind(cmd,a.title,token),true)
	confirm.disabled=issue!=""
	button(body,"撤销草案",cancel)

func peer_buttons():
	var wrap=HFlowContainer.new()
	body.add_child(wrap)
	for p in desk.snap.polities:
		if int(p.id)!=actor and int(p.nodes)>0:
			button(wrap,str(p.name),choose_peer.bind(int(p.id)),int(p.id)==peer)

func diplomacy():
	open_sheet("邦交与来往")
	line(body,"从 "+node_data().name+" 出发。点邻邦只选对象，执政权不变。",JADE)
	peer_buttons()
	if not peer:return
	var p=chart.polity_by_id[peer]
	line(body,p.name+"   /   "+p.personality,GOLD)
	var rel=p.rel_to_player
	line(body,"信任 %.2f%%"%(rel.trust_bps/100.0) if rel is Dictionary else "尚无关系记录")
	button(body,"筹办渡市互保",projects)
	button(body,"互赠石饰",func():inspect_action("S1-406"))
	for spec in [["SignAlliance","缔结同盟","需信任达到 42%"],["ToggleEmbargo","切换禁运","影响双方全部商路"],["SendFamineRelief","首府义赈","首府发出 2 吨粮，另计河运损耗"]]:
		var args={"peer_polity":peer}
		if spec[0]=="SendFamineRelief":args.grain_g=2000000
		var cmd={}
		cmd[spec[0]]=args
		button(body,spec[1],offer.bind(cmd,spec[1],p.name+" · "+spec[2]))
	for good in p.goods:
		if good.id not in ["Timber","StoneClay","Copper","Tin"]:continue
		var cmd={"EstablishTradeRoute":{"peer_polity":peer,"good":good.id}}
		button(body,"进口"+good.name+"   ·   对方库存 %d"%good.stock,offer.bind(cmd,"开通"+good.name+"商路",p.name+" → "+player().name+"。每季计划 25 单位，按实际到货计价，余额不足不发货。"))
	button(body,"提出开放市场",offer.bind({"StartDiplomaticPlay":{"target_polity":peer,"demand":"OpenMarket"}},"发起外交博弈",p.name+" · 存在升级为战争的风险。"))

	button(body,"直接宣战  /  边地争夺",offer.bind({"DeclareWar":{"target_polity":peer,"demand":"CedeFrontier"}},"确认宣战",p.name+" · 可能发生伤亡、失地与政治动荡。"),true)
	button(body,"切换执政邦",offer.bind({"SwitchPlayerPolity":{"polity_id":peer}},"切换执政邦",player().name+" 将由 AI 托管，你将执政 "+p.name+"。此操作不转移领土。"))

func market():
	open_sheet("市货与实运")
	button(body,"逐季实运与官仓账",ledger)
	line(body,"本邦市场库存  /  与官仓分账",JADE)
	for g in player().goods:
		if g.id in ["Coal","Iron","Oil"]:continue
		line(body,"%s   %d 单位   ·   %d 钱   ·   税率 %.1f%%"%[g.name,g.stock,g.price,g.tariff_bps/100.0])
		var h=HBoxContainer.new()
		body.add_child(h)
		for d in [-1000,1000]:
			var rate=clampi(int(g.tariff_bps)+d,-2500,5000)
			button(h,"调整至 %.1f%%"%(rate/100.0),offer.bind({"SetTariff":{"good":g.id,"tariff_bps":rate}},"调整税率",g.name+" · 新税率 %.1f%%"%(rate/100.0)))
	button(body,"选择供方与商品",diplomacy)
	line(body,"上季实运  /  本邦往来",GOLD)
	for r in desk.snap.trade_routes:
		if actor not in [int(r.from),int(r.to)]:continue
		var f=r.shipment
		line(body,desk._polity_name(int(r.from))+" → "+desk._polity_name(int(r.to))+" · "+r.good+(" · 禁运" if not r.active else ""),JADE)
		line(body,"实发 %d，损耗 %d，到货 %d\n实付 %d 钱，含扣税调整 %d 钱"%[f.sent,f.lost,f.delivered,f.paid,f.duty] if f is Dictionary else "暂无实运记录")

func civilization():
	open_sheet("传承与国策")
	var p=player()
	line(body,"%s   ·   人文 %d   ·   时代分 %d"%[p.stage1.phase_name,p.civic_points,p.era_score],JADE)
	if p.focus_active!="":line(body,"当前 %s   %d / %d 季"%[p.focus_active,p.focus_elapsed,p.focus_total],GOLD)
	button(body,"百工营造 · 试制与授艺",projects,true)
	line(body,"本期着力点",GOLD)
	for d in desk.catalog.dedications:
		button(body,d.title,offer.bind({"PickDedication":{"dedication_id":d.id}},"调整着力点",d.title)).disabled=p.dedication==d.id
	line(body,"传统",GOLD)
	for t in desk.catalog.traditions:
		button(body,t.name,offer.bind({"UnlockTradition":{"tree":t.id}},"解锁传统",t.name)).disabled=t.id in p.traditions
	line(body,"国策树",GOLD)
	for f in desk.catalog.focuses:
		if f.id not in p.focus_completed:
			button(body,f.title,offer.bind({"SelectFocus":{"focus_id":f.id}},f.title,f.desc))

func politics():
	open_sheet("公议与早法")
	var p=player()
	if p.active_law is Dictionary:
		var a=p.active_law
		line(body,"%s   ·   %s   %.1f%%"%[a.name,a.phase,a.progress_bps/100.0],GOLD)
		button(body,"撤回立法",offer.bind("CancelLawEnactment","撤回立法","撤案将触发 8 季冷却。"))
	for law in p.law_tiers:
		button(body,law.name+"  ·  "+law.tier_name,offer.bind({"StartLawEnactment":{"slot":law.slot,"target_tier":int(law.tier)+1}},"提案改革",law.name+" · 提升一阶，提交后进入审议。"))
	for ig in p.igs:
		line(body,"%s   ·   权势 %.1f%%"%[ig.name,ig.clout_bps/100.0],JADE)

		var row=HBoxContainer.new()
		body.add_child(row)
		button(row,"授予特权",offer.bind({"GrantPrivilege":{"stratum":ig.id}},"授予特权",ig.name+" · 改变本邦政治权势。"))
		button(row,"弹压运动",offer.bind({"SuppressMovement":{"stratum":ig.id}},"弹压运动",ig.name+" · 只适用于现有运动。"))

func military():
	open_sheet("战区与守备")
	line(body,"本邦驻军 %d 人"%player().troops,JADE)
	button(body,"筹建烽台 · 查看本地工席",projects)
	for n in desk.snap.nodes:
		if int(n.owner)==actor and n.troops>0:
			button(body,"%s  ·  驻军 %d   /   寨 %d"%[n.name,n.troops,n.fort],go_site.bind(int(n.id)))
	button(body,"聚落守备与征调",local_overview)
	for play in desk.snap.plays:
		if actor not in play.init_side and actor not in play.targ_side:continue
		line(body,"博弈 #%d · %s · 紧张度 %d"%[play.id,play.demand,play.escalation],GOLD)
		if int(play.target)==actor:
			button(body,"屈服避战",offer.bind({"BackDownPlay":{"play_id":play.id}},"接受对方诉求",str(play.demand)))
		for p in desk.snap.polities:
			if p.rel_to_player is Dictionary and p.rel_to_player.allied and p.id not in play.init_side and p.id not in play.targ_side:
				button(body,"号召 "+p.name,offer.bind({"SwayInPlay":{"play_id":play.id,"third_party":int(p.id),"offer":"CallAlly"}},"号召盟友",p.name+" · 消耗 20 机动点"))
	for w in desk.snap.wars:
		if actor not in w.attackers and actor not in w.defenders:continue
		line(body,"战区 #%d"%w.id,GOLD)
		for m in [["Defend","固守"],["Advance","进攻"],["Besiege","围城"]]:
			button(body,m[1],offer.bind({"SetWarPosture":{"war_id":w.id,"posture":m[0]}},m[1],"战区 #%d"%w.id))
		button(body,"提议白和",offer.bind({"OfferPeace":{"war_id":w.id,"terms":"WhitePeace"}},"白和","战区 #%d"%w.id))

func events():
	open_sheet("待决纪事")
	var evt=player().active_event
	if not evt is Dictionary:return
	line(body,evt.title,GOLD)
	line(body,evt.body)
	for e in desk.catalog.events:
		if e.id==evt.id:
			for ch in e.choices:
				button(body,ch.label,offer.bind({"ResolveEvent":{"event_id":evt.id,"choice_idx":int(ch.idx)}},ch.label,ch.desc))

func draft(title):
	var resume=resume_after or running
	if running:
		stop_clock()
		feedback="拟令暂停"
		bars()
	open_sheet(title)
	resume_after=resume
	if resume:line(body,"拟令暂缓 · 确认成功后续行，撤销后保持暂停。",JADE)

func offer(payload,title:String,desc:String):
	draft(title)
	line(body,desc)
	line(body,"确认后提交至当前世界，不推进季度。",JADE)
	confirm=button(body,"确认提交",commit.bind(payload,title,token),true)
	button(body,"撤销",cancel)

func balance()->Dictionary:
	var p=player()
	var n=node_data()
	var d={"劳力名册":int(p.stage1.slaves),"贝币":int(p.stage1.cowrie),"人文":int(p.civic_points),"工艺":int(n.pm_id),"官仓克":int(n.grain_g),"仓容克":int(n.capacity_g),"国库":int(p.treasury),"徭役":int(p.stage1.corvee),"地力":int(n.soil_bps),"控制":int(n.control_bps),"忠诚":int(n.loyalty_bps),"凝聚":int(p.unity_bps),"正统":int(p.legitimacy_bps),"虔敬":int(p.stage1.piety_bps),"时代分":int(p.era_score),"驻军":int(n.troops),"堡垒":int(n.fort)}
	d["工席"]=int(current_work() is Dictionary)
	for g in p.goods:d[g.name]=int(g.stock)
	if peer:
		var r=chart.polity_by_id[peer].rel_to_player
		if r is Dictionary:d["信任"]=int(r.trust_bps)
	return d

func commit(payload,title:String,stamp:int):
	if stamp!=token or confirm.disabled:return
	if str(desk.snap.digest)!=active_version:
		refresh()
		return
	token+=1
	confirm.disabled=true
	var before=balance()
	var id=pending
	var target=str(node_data().name)
	if id!="" and int(actions[id].fx.trust)!=0:target+=" → "+desk._polity_name(peer)
	elif id=="" and payload is Dictionary:
		var args=payload.values()[0]
		if args is Dictionary:
			var other=int(args.get("peer_polity",args.get("target_polity",0)))
			if other:target=player().name+" → "+desk._polity_name(other)
	var resume=resume_after
	var old_actor=actor
	var old_budget=remaining
	var ok=desk._send_cmd(payload,title)
	var after=balance() if not (payload is Dictionary and payload.has("SwitchPlayerPolity")) else {}
	var delta:PackedStringArray=[]
	for k in before:
		if after.has(k) and before[k]!=after[k]:
			var diff=int(after[k])-int(before[k])
			if k in ["官仓克","仓容克"]:delta.append(k.trim_suffix("克")+" %+.3f 吨"%(diff/1e6))
			elif k in ["地力","控制","忠诚","凝聚","正统","虔敬","信任"]:delta.append(k+" %+.2f 个百分点"%(diff/100.0))
			else:delta.append(k+" %+d"%diff)
	var msg="Q%d  ·  %s  %s"%[desk.snap.quarter,id,title]
	if ok:
		msg+="  已办理" if payload is Dictionary and payload.has("SwitchPlayerPolity") else "  已办理 #%d"%desk.snap.commands
		desk.sfx_requested.emit(desk.DOMAIN_SFX.get(actions[id].domain,"sfx_s1_clay_seal") if id!="" else "sfx_s1_clay_seal")
	else:msg+="  "+desk.status_lbl.text
	feedback=""
	audit.append(msg+"  /  "+target+"  "+" · ".join(delta))
	if audit.size()>80:audit.pop_front()
	bars()
	open_sheet("执行回执" if ok else "未能办理")
	line(body,msg,GOLD if ok else CLAY)
	line(body,target)
	line(body,"\n".join(delta) if delta.size() else "详情请查看对应事项。",JADE)
	button(body,"回到聚落",local_overview)
	button(body,"查阅纪事",history)
	if ok:
		chart.flash(site)
		if resume and actor==old_actor and not player().active_event is Dictionary:
			start_clock(old_budget)

func history():
	open_sheet("河谷纪事")
	line(body,"本次地图操作  /  最近 80 笔",GOLD)
	for i in range(audit.size()-1,-1,-1):line(body,audit[i])
	line(body,"世界编年",GOLD)
	for i in range(desk.snap.chronicle.size()-1,-1,-1):line(body,str(desk.snap.chronicle[i]))

func layers():
	open_sheet("舆图图层")
	for i in AtlasMap.LENSES.size():
		var ix=i
		button(body,AtlasMap.LENSES[i],func():chart.set_lens(ix);bars();cancel(),chart.lens_index==i)
	button(body,"显示 / 隐藏地标",func():chart.show_symbols=not chart.show_symbols;chart.queue_redraw())
	button(body,"切换减少动效",func():chart.reduced=not chart.reduced;chart.queue_redraw())
	line(body,"地标为形制示意。色块表示聚落影响范围示意，非实测边界。铜色弧段表示待施工，玉色表示已施工，待字表示停工。",GOLD)
	line(body,"示意地貌 · 河线依据拓扑。虚线为商路，实运光点只代表上季有到货。",JADE)

func go_site(id:int):
	chart.focus_site(id)
	select_site(id)

func kiln_panel(n):
	var ready=false
	for x in desk.snap.works.finished:
		if int(x[0])==actor and int(x[1])==site and int(x[2])==6:ready=true
	var enabled=false
	for x in desk.snap.works.kilns:
		if int(x[0])==actor and int(x[1])==site:enabled=true
	var title="停窑" if enabled else "陶瓮封藏"
	var note="每季开窑消耗木材 2、石土 3，仓内损耗减少四分之一。缺料、期初无粮或工艺不符则不扣料。多窑按地点编号顺序领料。"
	line(body,"工坊效率 %.1f%% · 驻军组织 %.1f%%"%[n.eff_bps/100.0,n.org_bps/100.0],JADE)
	if enabled or ready:
		button(body,title,offer.bind({"ToggleKiln":{"settlement_id":site}},title,"停止以后季度投入" if enabled else note)).disabled=not enabled and n.pm_id!=2
		line(body,note)
		if n.pm_id!=2:line(body,"需切换到工艺二",CLAY)
	else:line(body,"完成刻符授艺后可用陶瓮封藏，减轻仓损。",JADE)

func projects():
	open_sheet("百工营造")
	var job=current_work()
	line(body,"本地 "+str(node_data().name)+"   /   全邦共用一个工席",GOLD)
	var stock=0
	for g in player().goods:
		if g.id=="Timber":stock=g.stock
	line(body,"国库 %d 钱   ·   木 %d   ·   徭役 %d"%[player().treasury,stock,player().stage1.corvee],JADE)
	if job is Dictionary:
		var p=desk.snap.plans[int(job.kind)]
		var n=chart.node_by_id[int(job.site)]
		line(body,"%s · Q%d 开工 · 已做 %d / %d 季"%[p.title,job.since,job.done,p.seasons],GOLD,18)
		var progress=ProgressBar.new()
		progress.max_value=p.seasons
		progress.value=job.done
		body.add_child(progress)
		line(body,p.about)
		line(body,"每季 %d 役 · 最早 Q%d 完工"%[p.labor,desk.snap.quarter+p.seasons-job.done],JADE)
		if job.peer:line(body,"供方  "+desk._polity_name(int(job.peer)))
		if job.hold!="":line(body,"待工  /  "+job.hold,CLAY)
		button(body,"定位  ·  "+n.name,go_site.bind(int(job.site)))
		button(body,"永久撤工",offer.bind("AbandonWork","撤工",p.title+" · 不退还已耗资源。"))
		return
	line(body,"开工即付钱木，满足条件才按季扣役。徭役不足先等工，补充的徭役下季可用。易主中止，不退款。")
	var gate=JSON.parse_string(desk.bridge.call("works_checks",site,peer))
	if not gate is Array or gate.size()!=desk.snap.plans.size():
		line(body,"工席预检不可用",CLAY)
		return
	for k in gate.size():
		var p=desk.snap.plans[k]
		body.add_child(HSeparator.new())
		var cost="%d 钱 · %d 木 · 每季 %d 役 × %d 季"%[p.cost,p.wood,p.labor,p.seasons]
		var desc=str(node_data().name)+" · "+cost+"
"+p.about
		if k==5:desc+="
供方 · "+(desk._polity_name(peer) if peer else "尚未选邦")
		var cmd={"BeginWork":{"kind":k,"settlement_id":site,"peer":peer}}
		button(body,p.title+"    ·    "+("立项" if gate[k]=="" else "受限"),offer.bind(cmd,p.title,desc),gate[k]=="").disabled=gate[k]!=""
		line(body,cost,JADE)
		line(body,p.about)
		if gate[k]!="":line(body,gate[k],CLAY)

func ledger():
	open_sheet("四时簿")
	line(body,str(node_data().name)+" · 农事结算 / 吨",GOLD,18)
	var f=desk.snap.food_book.get(str(site))
	if f is Dictionary:
		if f.kiln:line(body,"烧陶已用 2 木、3 石土，仓内减损 %.3f 吨（已计入下方仓损）。"%(f.protected/1e6),JADE)
		line(body,"Q%d   期初 %.3f   产粮 +%.3f
转入庄产 −%.3f   实耗 −%.3f
理论需求 %.3f   仓损 −%.3f
农事末 %.3f   当前 %.3f"%[f.quarter,f.start/1e6,f.production/1e6,f.estate/1e6,f.eaten/1e6,f.demand/1e6,f.spoiled/1e6,f.end/1e6,node_data().grain_g/1e6])
		var aid_in:=float(f.get("aid_in",0))
		var aid_out:=float(f.get("aid_out",0))
		var freight_in:=float(f.get("freight_in",0))
		var freight_out:=float(f.get("freight_out",0))
		var edict_g:=float(f.get("edict",0))
		if aid_in!=0 or aid_out!=0 or freight_in!=0 or freight_out!=0 or edict_g!=0:
			var parts: Array[String] = ["外援入 +%.3f" % (aid_in/1e6), "外援出 −%.3f" % (aid_out/1e6)]
			if freight_in!=0 or freight_out!=0:
				parts.append("漕运入 +%.3f" % (freight_in/1e6))
				parts.append("漕运出 −%.3f" % (freight_out/1e6))
			parts.append("政令 %+.3f" % (edict_g/1e6))
			line(body,"  ".join(parts),JADE)
		line(body,"双录八相零误差核对（含外援/政令/仓损）。",JADE)
	else:line(body,"尚未过季，无农事结算。")
	line(body,"本邦 · 最近 32 个地图结算点",GOLD)
	for j in range(recent.size()-1,-1,-1):
		var row=recent[j]
		if row.actor!=actor:continue
		line(body,"Q%d   国库 %d   人口 %d"%[row.q,row.money,row.pop],JADE)
		for r in row.routes:
			var tag=desk._polity_name(int(r.from))+" → "+desk._polity_name(int(r.to))+" "+r.good
			if r.shipment is Dictionary:
				var x=r.shipment
				line(body,tag+"
发 %d  损 %d  收 %d  付 %d 钱"%[x.sent,x.lost,x.delivered,x.paid])
			else:line(body,tag+(" · 未见实运" if r.active else " · 停运"))

func has_draft():
	return sheet.visible and (pending!="" or (is_instance_valid(confirm) and confirm.is_inside_tree()))

func stop_clock():
	running=false
	elapsed=0.0

func start_clock(limit:int=-1):
	if has_draft():
		last.text="请先确认或撤销草案"
		return
	if player().active_event is Dictionary:
		events()
		return
	remaining=limit
	elapsed=0.0
	running=true
	feedback="运行中 · 每季 %.1f 秒"%SPEEDS[rate]
	bars()

func toggle_clock():
	if running:
		stop_clock()
		feedback="已暂停"
		bars()
	else:start_clock()

func change_speed():
	rate=(rate+1)%3
	feedback="每季 %.1f 秒"%SPEEDS[rate]
	elapsed=0.0
	bars()

func step():
	if running:
		toggle_clock()
		return
	if has_draft():
		last.text="请先确认或撤销草案"
		return
	tick_once()

func cruise():
	if not running:start_clock(4)

func tick_once():
	if stepping or not is_visible_in_tree():return
	stepping=true
	var q=int(desk.snap.quarter)
	var actor_before=actor
	var wars=desk.snap.total_wars_fought
	var plays=desk.snap.plays.size()
	var job=current_work()
	var focus=player().focus_active
	var law=player().active_law
	desk._advance(1)
	stepping=false
	var reason=""
	var now=current_work()
	if int(desk.snap.quarter)!=q+1:reason="推进失败"
	elif actor!=actor_before:reason="执政权变动"
	elif player().active_event is Dictionary:reason="待决纪事"
	elif desk.snap.total_wars_fought!=wars or plays!=desk.snap.plays.size():reason="战争或博弈变动"
	elif job is Dictionary and not now is Dictionary:reason="工程结束 · 查纪事"
	elif job is Dictionary and now is Dictionary and now.hold!="" and now.hold!=job.hold:reason=now.hold
	elif focus!="" and player().focus_active!=focus:reason="国策进度变动"
	elif law is Dictionary and not player().active_law is Dictionary:reason="审议结束"
	if running and remaining>0:
		remaining-=1
		if remaining==0 and reason=="":reason="四季已过"
	if reason!="":
		stop_clock()
		feedback="Q%d  ·  %s"%[desk.snap.quarter,reason]
		bars()
		if player().active_event is Dictionary:events()

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and running:
		stop_clock()
		feedback="失焦暂停"
		bars()

func _process(delta):
	if not running:return
	if not is_visible_in_tree() or has_draft():
		stop_clock()
		return
	elapsed+=minf(delta,0.25)
	if elapsed>=SPEEDS[rate]:
		elapsed=0.0
		tick_once()

func to_legacy():
	stop_clock()
	cancel()
	desk.legacy.show()
	hide()
	desk._refresh_view()

func key(code:int):
	if code==KEY_SPACE:toggle_clock()
	elif code==KEY_T:projects()
	elif code==KEY_L:ledger()
	elif code>=KEY_1 and code<=KEY_6:browse(code-KEY_1)
	elif code==KEY_SLASH:browse(-1)
	elif code==KEY_HOME:chart.reset_camera()
	elif code==KEY_ESCAPE:
		if sheet.visible:cancel()
		else:
			stop_clock()
			desk.hide()
			desk.dismissed.emit()

func _input(event):
	if not is_visible_in_tree() or not event is InputEventKey:return
	if get_viewport().gui_get_focus_owner() is LineEdit:return
	if event.keycode==KEY_SPACE:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:toggle_clock()
