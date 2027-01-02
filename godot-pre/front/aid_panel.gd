extends PanelContainer
## Read-only proposal. The existing confirmation dialog owns the single native order.
const NEED = 6500
const SEND = 1000000
const ARRIVE = 980000
var ui
var targets := []
var sources := []
var dest := 0
var origin := 0
var submit: Button
var previous: Dictionary
var receiving: Label
var giving: Label
var limits: Label
var balance: Label
var sender_button: Button
var title: Label
var receiver_bar: Control
var sender_bar: Control

func build(host):
	ui=host
	hide()
	add_theme_stylebox_override("panel",ui.look.panel(Color("#102724"),Color("#ae8953"),2,13))
	var page=ui.box(self,true,10)
	page.custom_minimum_size.x=332
	var top=ui.box(page,false,6)
	title=ui.label(top,"",22,ui.GOLD,true)
	title.size_flags_horizontal=SIZE_EXPAND_FILL
	ui.btn(top,"收起  T",ui.toggle_aid,88)
	ui.label(page,"按现粮折算口粮，不计收成、税与损耗",16,ui.CELADON)
	receiving=ui.label(page,"",19,ui.PAPER,true)
	receiver_bar=meter(page,true)
	var row=ui.box(page,false,10)
	ui.btn(row,"上一邑",cycle_target.bind(-1),161)
	ui.btn(row,"下一邑",cycle_target.bind(1),161)
	giving=ui.label(page,"",19,ui.PAPER,true)
	sender_bar=meter(page,false)
	sender_button=ui.btn(page,"",cycle_source.bind(1),160)
	sender_button.tooltip_text="按发粮后超过两季口粮的克数从多到少排序"
	balance=ui.label(page,"",17,Color("#221d14"))
	balance.add_theme_stylebox_override("normal",ui.look.panel(Color("#ecdfc0"),Color("#bb9654"),2,12))
	limits=ui.label(page,"",16,ui.CELADON)
	limits.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	limits.custom_minimum_size.y=48
	limits.size_flags_vertical=SIZE_EXPAND_FILL
	submit=ui.btn(page,"核对调粮",propose,160)
	ui.label(page,"点本邦聚落换收粮地    /    Esc 撤案",16,ui.GOLD)

func meter(parent,receives):
	var bar=Control.new()
	bar.custom_minimum_size.y=20
	parent.add_child(bar)
	bar.draw.connect(func():
		var id=dest if receives else origin
		if id==0 or not ui.map.current.has(id):return
		var d=ui.map.current[id]
		var after=d.grain+(ARRIVE if receives else -SEND) if not submit.disabled else d.grain
		var unit=maxf(NEED*d.pop*3,maxf(d.grain,after))
		if unit<=0:return
		var w=bar.size.x/unit
		bar.draw_rect(Rect2(0,5,bar.size.x,10),Color("#39544c"))
		bar.draw_rect(Rect2(0,5,minf(d.grain,after)*w,10),Color("#73bfa6"))
		bar.draw_rect(Rect2(minf(d.grain,after)*w,5,absf(d.grain-after)*w,10),ui.GOLD if receives else Color("#e08d68"))
		for i in [1,2]:
			var x=NEED*d.pop*i*w
			bar.draw_line(Vector2(x,2),Vector2(x,18),ui.PAPER,2))
	bar.tooltip_text="白刻线表示一季与两季口粮，金色为拟到仓量，赭色为拟调出量。每条按本地存粮缩放"
	return bar

func target():
	return dest

func source():
	return origin

func need(id):
	return ui.map.current[id].pop*NEED

func reserve(id,change=0):
	return float(ui.map.current[id].grain+change)/need(id)

func surplus(id):
	return ui.map.current[id].grain-SEND-2*need(id)

func open():
	previous=ui.map.camera_state()
	targets.clear()
	for id in ui.map.current:
		var d=ui.map.current[id]
		if d.pol==ui.actor and d.pop>0:targets.append(id)
	if targets.is_empty():
		ui.hint.text="无本邦人口记录，无法比较口粮"
		return
	targets.sort_custom(func(a,b):return a<b if reserve(a)==reserve(b) else reserve(a)<reserve(b))
	show()
	ui.map.labels.planning=ui.actor
	choose(targets[0])

func close(restore=true):
	if not visible:return
	hide()
	ui.map.labels.planning=0
	ui.map.labels.draft=Vector2i.ZERO
	ui.map.labels.queue_redraw()
	if restore:ui.map.restore_camera(previous)
	ui.map._leave()
	ui.hint.text="已收起赈粮图，仍暂停"

func cycle_target(step):
	if visible and not ui.asking():choose(targets[(targets.find(dest)+step)%targets.size()])

func cycle_source(step):
	if not visible or sources.is_empty() or ui.asking():return
	origin=sources[(sources.find(origin)+step)%sources.size()]
	refresh()

func choose(id):
	if not targets.has(id):
		ui.hint.text="只能选择本邦有居民的聚落"
		ui.map._selected_id=dest
		ui.map._refresh_state_lut()
		return
	dest=id
	ui.map._selected_id=id
	ui.map._refresh_state_lut()
	ui.select_site(dest,false)
	sources.clear()
	for candidate in targets:
		if candidate!=id and surplus(candidate)>=0:sources.append(candidate)
	sources.sort_custom(func(a,b):return a<b if surplus(a)==surplus(b) else surplus(a)>surplus(b))
	origin=0 if sources.is_empty() else sources[0]
	refresh()

func issue():
	if ui.blocked or ui.state.quarter>=24000:return "战役已停止"
	if origin==0:return "其余各邑发出一吨后都不够两季口粮"
	var d=ui.map.current[dest]
	var s=ui.map.current[origin]
	if dest==origin or d.pol!=ui.actor or s.pol!=ui.actor:return "须选本邦两个不同聚落"
	if surplus(origin)<0:return "发粮后须留足两季口粮"
	if not ui.map.capacities.has(str(dest)):return "收粮地仓容未知"
	if ui.map.capacities[str(dest)]-d.grain<ARRIVE:return "收粮地余仓不足 980 千克，可先扩仓"
	var x=JSON.parse_string(ui.bridge.v4_china_site(origin))
	if not x is Dictionary or not x.get("ok",false):return "无法核实发粮地"
	if x.edicts<1 or x.corvee<2:return "本邦余令 %d、徭役 %d，不足一令两役"%[x.edicts,x.corvee]
	return ""

func refresh():
	var why=issue()
	var valid=why.is_empty()
	submit.disabled=not valid
	title.text="赈  粮    /    第 %d 季"%ui.state.quarter
	var d=ui.map.current[dest]
	receiving.text="收    %s     %d / %d\n%.3f 吨    ·    %.2f 季"%[ui.map.by_id[dest].name_zh,targets.find(dest)+1,targets.size(),d.grain/1e6,reserve(dest)]
	if valid:receiving.text+="  →  %.2f 季"%reserve(dest,ARRIVE)
	giving.text="发    暂无可用余粮\n—"
	if origin:
		giving.text="发    %s\n%.3f 吨    ·    %.2f 季"%[ui.map.by_id[origin].name_zh,ui.map.current[origin].grain/1e6,reserve(origin)]
		if valid:giving.text+="  →  %.2f 季"%reserve(origin,-SEND)
	sender_button.disabled=sources.size()<2
	sender_button.text="换发粮地    %d / %d"%[sources.find(origin)+1,sources.size()] if origin else "暂无发粮地"
	balance.text="调出 1 吨    /    到仓 0.98 吨\n途中损耗 20 千克    ·    一令两役"
	limits.text=why if not valid else ("到仓后仍不足一季口粮" if reserve(dest,ARRIVE)<1 else ("现粮已足一季，仍可调粮" if reserve(dest)>=1 else "到仓后可补足一季静态口粮"))
	limits.add_theme_color_override("font_color",ui.CELADON if valid else Color("#ffac86"))
	submit.text="核对调粮    /    不推进季度" if valid else "暂不可调粮"
	receiver_bar.queue_redraw()
	sender_bar.queue_redraw()
	ui.map.labels.draft=Vector2i(origin,dest) if valid else Vector2i.ZERO
	ui.hint.text="虚线为拟议调运，非实际商路    ·    收粮按口粮季数排序，发粮按留足两季后的余粮排序" if valid else why
	ui.map._leave()
	var a=ui.map.by_id[dest]
	var b=ui.map.by_id[origin] if valid else a
	var mid=Vector2(a.u+b.u,a.v+b.v)*.5
	var scale=clampf(.62/maxf(.01,maxf(absf(a.u-b.u),absf(a.v-b.v))),1.0,4.6)
	ui.map.restore_camera({"center":Vector2(.5,.5)-mid,"zoom":scale})
	ui.map.labels.queue_redraw()

func propose():
	if not visible or ui.asking():return
	if not issue().is_empty():
		refresh()
		return
	var route=ui.map.by_id[origin].name_zh+"  →  "+ui.map.by_id[dest].name_zh
	var effect="调出 1 吨，实到 0.98 吨，途中损耗 20 千克，耗两役"
	effect+="\n发粮地余 %.2f 季，收粮地余 %.2f 季（静态）"%[reserve(origin,-SEND),reserve(dest,ARRIVE)]
	ui.request_order(origin,6,dest,route,effect)
