extends PanelContainer
## Session-only four-round experiment. No proposal or storage calls.
signal closed
const Model := preload("res://view/local_store_model.gd")
const Look := preload("res://view/appearance.gd")
const GOLD := Color("f2ce89")
const MINT := Color("99dac3")
const PAPER := Color("f5ecd7")
const DIM := Color("c4cfc2")
const ROSE := Color("f3ac92")
var look := Look.new()
var initial := {}
var current := {}
var draft := []
var previous := {}
var priority := 0
var advice: Array=[]
var alternative:Label
var last_frame := -1
var panel: PanelContainer
var source: Label
var stage: Label
var note: Label
var round_ui: HBoxContainer
var overview: Label
var stored: Label
var results: VBoxContainer
var table: VBoxContainer
var claims: VBoxContainer
var route: Label
var balance: Label
var stock_bar: ProgressBar
var warehouse_bar: ProgressBar
var slider: HSlider
var offered: Label
var east: Button
var west: Button
var message: Label
var ledger: Label
var records: ScrollContainer
var submit: Button
var again: Button
var exit_button: Button
var scroll: ScrollContainer
var controls: Array[Control] = []

func _ready() -> void:
	hide()
	name="LocalStore"
	mouse_filter=MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events=false
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_theme_stylebox_override("panel",look.panel(Color("091515eb"),Color("091515eb"),0))
	var anchor:=CenterContainer.new()
	add_child(anchor)
	panel=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",look.panel(Color("152b29"),Color("93794f"),10,20))
	anchor.add_child(panel)
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",10)
	panel.add_child(col)
	var top:=line(col)
	stage=label(top,"",25,GOLD)
	stage.add_theme_font_override("font",look.font("title"))
	exit_button=button(top,"StoreClose","返回议事厅   Esc",dismiss)
	exit_button.size_flags_horizontal=SIZE_SHRINK_END
	exit_button.custom_minimum_size.x=175
	source=label(col,"",15,DIM)
	scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=SIZE_EXPAND_FILL
	scroll.follow_focus=true
	col.add_child(scroll)
	var body:=VBoxContainer.new()
	body.size_flags_horizontal=SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",10)
	scroll.add_child(body)
	var facts:=card(body)
	var headings:=line(facts)
	overview=label(headings,"",18,GOLD)
	stored=label(headings,"",18,MINT)
	var bars:=line(facts)
	stock_bar=bar(bars,GOLD)
	warehouse_bar=bar(bars,MINT)
	balance=label(facts,"",14,DIM)
	round_ui=line(body)
	var choices:=card(round_ui)
	label(choices,"一   拨入公仓",18,GOLD)
	offered=label(choices,"",16,PAPER)
	slider=HSlider.new()
	slider.name="StoreAmount"
	slider.custom_minimum_size.y=28
	slider.step=1
	slider.scrollable=false
	slider.max_value=100
	slider.value_changed.connect(func(value:float): project(Model.percent(Model.limit(current),int(value))))
	choices.add_child(slider)
	controls.append(slider)
	var presets:=line(choices)
	button(presets,"StoreSkip","暂缓入仓",preset.bind(0))
	button(presets,"StoreNeed","按本轮所需",preset.bind(1))
	button(presets,"StoreReserve","提前备足",preset.bind(2))
	var counsel:=line(choices)
	button(counsel,"StoreSelf","先留自取",preset.bind(3))
	button(counsel,"StoreLeast","少缺粮",suggest.bind(0))
	button(counsel,"StoreFair","护最缺的一组",suggest.bind(1))
	alternative=label(choices,"",14,MINT)
	label(choices,"二   仓粮不足时，先给哪一组？",17,GOLD)
	var order:=line(choices)
	east=button(order,"StoreEast","东组优先",set_order.bind(0))
	west=button(order,"StoreWest","西组优先",set_order.bind(1))
	east.toggle_mode=true
	west.toggle_mode=true
	var preview:=card(round_ui)
	label(preview,"本轮试算    /    实领与申请量（克）",18,MINT)
	claims=VBoxContainer.new()
	preview.add_child(claims)
	message=label(preview,"",15,MINT)
	results=card(body)
	label(results,"四轮对照    /    各组缺口与余粮（克）",18,MINT)
	table=VBoxContainer.new()
	results.add_child(table)
	route=label(results,"",16,GOLD)
	var fork:=line(results)
	for i in range(1,4):
		button(fork,"StoreFork"+str(i),"从第 %d 轮改选"%(i+1),fork_at.bind(i))
	note=label(body,"",15,DIM)
	label(body,"分粮簿    /    入仓双记与领粮顺序（克）",17,GOLD)
	records=ScrollContainer.new()
	records.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	records.size_flags_vertical=SIZE_EXPAND_FILL
	records.custom_minimum_size.y=104
	body.add_child(records)
	ledger=label(records,"",15,PAPER)
	ledger.name="StoreLedger"
	var footer:=line(col)
	again=button(footer,"StoreReset","从起点重试",restart)
	submit=button(footer,"StoreSubmit","确认本轮分粮",commit)
	submit.add_theme_stylebox_override("normal",look.panel(Color("325f4e"),MINT,5,9))
	submit.add_theme_color_override("font_color",PAPER)
	resized.connect(reflow)
	reflow()

func line(parent: Control) -> HBoxContainer:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	parent.add_child(row)
	return row

func card(parent: Control) -> VBoxContainer:
	var box:=PanelContainer.new()
	box.size_flags_horizontal=SIZE_EXPAND_FILL
	box.add_theme_stylebox_override("panel",look.panel(Color("203b34"),Color("4a6656"),6,12))
	parent.add_child(box)
	var inner:=VBoxContainer.new()
	inner.add_theme_constant_override("separation",6)
	box.add_child(inner)
	return inner

func label(parent: Control, text: String, pts: int, color: Color) -> Label:
	var node:=Label.new()
	node.size_flags_horizontal=SIZE_EXPAND_FILL
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	node.text=text
	node.add_theme_font_size_override("font_size",pts)
	node.add_theme_color_override("font_color",color)
	parent.add_child(node)
	return node

func bar(parent: Control, tint: Color) -> ProgressBar:
	var meter:=ProgressBar.new()
	meter.size_flags_horizontal=SIZE_EXPAND_FILL
	meter.custom_minimum_size.y=9
	meter.show_percentage=false
	meter.add_theme_stylebox_override("background",look.panel(Color("102521"),Color("102521"),3))
	meter.add_theme_stylebox_override("fill",look.panel(tint,tint,3))
	parent.add_child(meter)
	return meter

func button(parent: Control,id: String,text: String,act: Callable) -> Button:
	var node:=Button.new()
	node.name=id
	node.text=text
	node.custom_minimum_size.y=36
	node.size_flags_horizontal=SIZE_EXPAND_FILL
	node.pressed.connect(act)
	parent.add_child(node)
	controls.append(node)
	return node

func reflow() -> void:
	panel.custom_minimum_size=Vector2(minf(1120,size.x-40),minf(728,size.y-32))

func present(state: Dictionary) -> void:
	initial=Model.open(state)
	previous={}
	current={}
	draft=[]
	show()
	move_to_front()
	reflow()
	restart()
	exit_button.grab_focus()

func dismiss() -> void:
	if not visible: return
	hide()
	advice=[]
	initial={}
	current={}
	previous={}
	draft=[]
	closed.emit()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if event is InputEventMouseButton and event.double_click and event.pressed:
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey: return
	if event.keycode==KEY_ESCAPE:
		if event.pressed and not event.echo: dismiss()
	elif event.keycode==KEY_TAB:
		if event.pressed:
			var idx:=controls.find(get_viewport().gui_get_focus_owner())
			for i in controls.size():
				idx=posmod(idx+(-1 if event.shift_pressed else 1),controls.size())
				var n:=controls[idx]
				if n.is_visible_in_tree() and not (n is Button and n.disabled):
					n.grab_focus()
					break
	elif event.keycode in [KEY_SPACE,KEY_ENTER,KEY_KP_ENTER] and not event.echo:
		return
	elif event.keycode in [KEY_LEFT,KEY_RIGHT] and slider.has_focus():
		return
	get_viewport().set_input_as_handled()

func restart() -> void:
	if not visible: return
	if current.get("log",[]).size()==4: previous=current
	current=initial
	priority=0
	scroll.scroll_vertical=0
	refresh()

func refresh() -> void:
	var ready:=not current.is_empty()
	advice=[]
	var complete: bool=ready and current.log.size()==4
	round_ui.visible=ready and not complete
	results.get_parent().visible=complete
	submit.visible=round_ui.visible
	again.visible=ready
	again.disabled=not ready or current.log.is_empty()
	if not ready:
		stage.text="地方公仓   /   暂无本方粮账"
		source.text="须有同一季、同一聚落且已核平的库存和仓容。可从「歉收之后」进入高地草原。"
		overview.text="归属或数量无法核实，分粮试验已停用。"
		stored.text=""
		stock_bar.value=0
		warehouse_bar.value=0
		balance.text=""
		note.text=""
		ledger.text=""
		return
	var base: Dictionary=current.base
	stage.text="地方公仓   /   "+("四轮结算" if complete else "第 %d 轮 · 共四轮"%(current.log.size()+1))
	source.text="S%d 本方聚落 %d   ·   Q%d 观测库存 %d 克，仓容 %d 克   ｜   独立试验，退出清空，不推进原局"%[base.actor,base.site,base.quarter,base.stock,base.capacity]
	overview.text="原池未分配    %d 克"%current.free
	stored.text="试验公仓    %d 克"%current.store
	for meter in [stock_bar,warehouse_bar]: meter.max_value=maxi(1,base.stock)
	stock_bar.value=current.free
	warehouse_bar.value=current.store
	balance.text="满格为起始库存。累计领用 %d 克，损耗 %d 克。收支差额 %d 克。"%[current.used,current.loss,base.stock-current.free-current.store-current.used-current.loss]
	note.text="试验假设    从库存总量起算，公仓新设为空，仓容取观测上限。原粮归属未知。每轮先入仓，再由原池供自取组、公仓按顺序供东西两组，不足时发完为止。余粮损耗率为原池 4%、公仓 1%，按克向下取整。四轮无新增粮。"
	var lines:=PackedStringArray()
	for i in range(current.log.size()-1,-1,-1):
		var r: Dictionary=current.log[i]
		var moved: int=r.orders[0].moved
		lines.append("第 %d 轮   #%d 原池 −%d  /  公仓 +%d    ·    #%d%s → #%d%s    自取 %d  /  东 %d  /  西 %d    ·    损耗 %d  /  %d"%[i+1,r.orders[0].id,moved,moved,r.orders[1].id,"东" if r.orders[1].id%3==2 else "西",r.orders[2].id,"西" if r.orders[2].id%3==0 else "东",r.paid[0],r.paid[1],r.paid[2],r.spoiled[0],r.spoiled[1]])
	if complete:
		note.text="已从起点按指令复算，四轮账目一致。" if Model.replay(initial,current.log)==current else "账目复算不一致，请重试。"
		clear_rows(table)
		table_row(table,["路线","总缺口","自取组","东组","西组","损耗","余粮"],DIM)
		var own_gap:=summary("本次",current,GOLD)
		if not previous.is_empty(): summary("上次",previous,PAPER)
		var other:=[]
		for mode in [1,2]:
			var sim:=initial
			for i in 4:
				var move:=Model.need(sim) if mode==1 else early(sim)
				sim=Model.step(sim,Model.draft(sim,move,i%2))
			other.append(summary("按需" if mode==1 else "早储",sim,MINT))
		var diff: int=own_gap-other[0]
		route.text="本次与按需路线的总缺口相同。" if diff==0 else "与按需路线相比，本次总缺口%s %d 克。"%["减少" if diff<0 else "增加",absi(diff)]
		route.text+=" 早储把粮食留在损耗较低的公仓，但自取组无法动用这笔粮。"
		note.text+=" 对照路线按每轮所需或剩余轮次所需拨粮，均由东组先领，逐轮轮换。"
		again.grab_focus()
	else:
		advice=Model.options(current)
		if advice.size()==2:
			alternative.text="比较 %d 种本轮分法，之后先留自取，余量按需入仓，轮换优先。四轮累计缺口（克）\n少缺粮   合计 %d  /  单组最高 %d\n护最缺   合计 %d  /  单组最高 %d"%[advice[0].samples,advice[0].total,advice[0].worst,advice[1].total,advice[1].worst]
			if advice[0].draft==advice[1].draft:alternative.text+="  ·  同案"
		else:alternative.text="资料不足，无法比较。"
		preset(1)
		submit.text="确认第 %d 轮分粮"%(current.log.size()+1)
	ledger.text="\n".join(lines) if not lines.is_empty() else "目标是减少总缺口，同时照顾三组。提前存粮可以少损耗，但存进公仓的粮无法供自取组领用。\n三组申请量均为假设。依次占初始库存的比例为 12% / 6% / 7%、10% / 10% / 5%、10% / 6% / 9%、8% / 8% / 9%。"
	records.scroll_vertical=0

func clear_rows(parent: VBoxContainer) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func table_row(parent: VBoxContainer, values: Array,tint: Color) -> void:
	var row:=line(parent)
	for i in values.size():
		var cell:=label(row,str(values[i]),15,tint)
		if i>0: cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT

func summary(title: String, result: Dictionary, tint: Color) -> int:
	var gaps:=[0,0,0]
	for r in result.log:
		for i in 3: gaps[i]+=r.asked[i]-r.paid[i]
	var gap: int=gaps[0]+gaps[1]+gaps[2]
	table_row(table,[title,gap,gaps[0],gaps[1],gaps[2],result.loss,result.free+result.store],tint)
	return gap

func early(s: Dictionary) -> int:
	var total:=0
	for j in range(s.log.size(),4):
		for k in [1,2]: total+=Model.percent(s.base.stock,Model.TARGETS[j][k])
	return clampi(total-s.store,0,Model.limit(s))

func preset(mode: int) -> void:
	if current.is_empty() or current.log.size()>=4: return
	var amount: int=[0,Model.need(current),early(current),Model.after_self(current)][mode]
	slider.set_value_no_signal(100.0*amount/maxi(1,Model.limit(current)))
	project(amount)

func set_order(which: int) -> void:
	if draft.is_empty(): return
	priority=which
	project(draft[0].amount)

func project(amount: int) -> void:
	draft=Model.draft(current,amount,priority)
	var next:=Model.step(current,draft)
	submit.disabled=next.is_empty()
	if next.is_empty(): return
	east.set_pressed_no_signal(priority==0)
	west.set_pressed_no_signal(priority==1)
	offered.text="调拨 %d 克   /   最多可拨 %d 克"%[amount,Model.limit(current)]
	var r: Dictionary=next.log[-1]
	clear_rows(claims)
	table_row(claims,["对象","实领","申请","缺口"],DIM)
	var gap:=0
	for i in 3:
		var deficit: int=r.asked[i]-r.paid[i]
		gap+=deficit
		table_row(claims,[["自取组","东组","西组"][i],r.paid[i],r.asked[i],deficit],PAPER if deficit==0 else ROSE)
	message.add_theme_color_override("font_color",ROSE if gap>0 else MINT)
	message.text="本轮共缺 %d 克，预计损耗 %d 克。\n结余    原池 %d 克    /    公仓 %d 克"%[gap,r.spoiled[0]+r.spoiled[1],next.free,next.store]

func commit() -> void:
	if not is_visible_in_tree() or draft.is_empty() or last_frame==Engine.get_process_frames(): return
	var next:=Model.step(current,draft)
	if next.is_empty(): return
	last_frame=Engine.get_process_frames()
	current=next
	draft=[]
	priority=1-priority
	refresh()

func suggest(goal:int)->void:
	if not visible or goal<0 or goal>=advice.size():return
	var orders:Array=advice[goal].draft
	if orders[0].basis!=current.basis:return
	priority=0 if orders[1].rank==1 else 1
	slider.set_value_no_signal(100.0*orders[0].amount/maxi(1,Model.limit(current)))
	project(orders[0].amount)

func fork_at(keep:int)->bool:
	if not visible or keep<1 or keep>=4 or current.get("log",[]).size()!=4:return false
	if Model.replay(initial,current.log)!=current:
		note.text="分粮簿复核失败，原记录保留，无法改选。"
		return false
	var branch:=Model.replay(initial,current.log.slice(0,keep))
	if branch.is_empty():return false
	previous=current
	current=branch
	priority=1 if current.log[-1].commands[1].rank==1 else 0
	draft=[]
	scroll.scroll_vertical=0
	last_frame=Engine.get_process_frames()
	refresh()
	submit.grab_focus()
	return true
