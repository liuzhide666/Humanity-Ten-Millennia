extends Control
const M=preload("res://view/epoch_model.gd")
const Look=preload("res://view/appearance.gd")
const GOLD=Color("f4d294")
const MINT=Color("a4daca")
const IVORY=Color("f5ebd3")
const WARN=Color("ffb58f")
var initial={}
var current={}
var plan=[]
var category=0
var sheet:PanelContainer
var title:Label
var stock:Label
var issue:Label
var event_note:Label
var marker_cache={}
var preview:Label
var feedback:Label
var orders:VBoxContainer
var ledger:VBoxContainer
var record:Label
var code:LineEdit
var commit:Button
var tabs=[]
var picks={}
var scroll:ScrollContainer
var reset_pending=false
var locked_frame=-1
var history={}
func line(p:Control):
	var r=HBoxContainer.new()
	p.add_child(r)
	return r
func text(p:Control,n:String,sz:int,color:Color)->Label:
	var l=Label.new()
	l.name=n
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",sz)
	l.size_flags_horizontal=SIZE_EXPAND_FILL
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	p.add_child(l)
	return l
func button(p:Control,id:String,caption:String,f:Callable)->Button:
	var b=Button.new()
	b.name=id
	b.text=caption
	b.size_flags_horizontal=SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",15)
	b.pressed.connect(f)
	p.add_child(b)
	return b
func _ready()->void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events=false
	sheet=PanelContainer.new()
	add_child(sheet)
	sheet.add_theme_stylebox_override("panel",Look.new().panel(Color("102725fc"),Color("b18a55"),3,12))
	sheet.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	resized.connect(resize_desk)
	resize_desk()
	var box=VBoxContainer.new()
	sheet.add_child(box)
	box.add_theme_constant_override("separation",6)
	var head=line(box)
	title=text(head,"Age",20,GOLD)
	var close=button(head,"CloseEra","返回  Esc",dismiss)
	close.size_flags_horizontal=SIZE_SHRINK_END
	var note=text(box,"Note",14,MINT)
	note.text="河谷诸世   /   独立推演，资源以份计，不写回主世界"
	stock=text(box,"Assets",15,IVORY)
	issue=text(box,"Season",15,WARN)
	event_note=text(box,"Case",14,GOLD)
	var bar=GridContainer.new()
	bar.columns=5
	box.add_child(bar)
	for j in 10:
		tabs.append(button(bar,"Domain%d"%j,M.BOOKS[j],choose.bind(j)))
	scroll=ScrollContainer.new()
	box.add_child(scroll)
	scroll.size_flags_vertical=SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	orders=VBoxContainer.new()
	scroll.add_child(orders)
	orders.size_flags_horizontal=SIZE_EXPAND_FILL
	for k in M.ORDERS:
		var b=button(orders,"Plan_"+k,"",pick.bind(k))
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.y=56
		b.toggle_mode=true
		picks[k]=b
	ledger=VBoxContainer.new()
	scroll.add_child(ledger)
	ledger.size_flags_horizontal=SIZE_EXPAND_FILL
	var row=line(ledger)
	button(row,"Copy","生成复盘码",export_code)
	button(row,"Read","回读至分支",restore_code)
	button(row,"Reset","重新开局",restart)
	code=LineEdit.new()
	code.placeholder_text="复制后自行保存 · 仅同初态可读"
	code.max_length=1800
	ledger.add_child(code)
	record=text(ledger,"Log",15,IVORY)
	box.add_child(HSeparator.new())
	preview=text(box,"Draft",15,GOLD)
	feedback=text(box,"News",14,MINT)
	var bottom=line(box)
	button(bottom,"Book","史册与分支",choose.bind(10))
	button(bottom,"Undo","撤案",clear)
	commit=button(bottom,"Enact","确认本季",enact)
	commit.add_theme_color_override("font_color",GOLD)
	commit.size_flags_stretch_ratio=1.4
func resize_desk():
	sheet.offset_left=-minf(maxf(462,size.x*0.34),minf(size.x,590))
func present(raw:Dictionary)->void:
	initial=M.open(raw)
	if initial.is_empty():
		show()
		hide()
		return
	current=history.get(initial.anchor,initial)
	plan=[]
	code.clear()
	show()
	choose(0)
	tabs[0].grab_focus()
func _process(_delta:float):
	if not is_visible_in_tree() or current.is_empty():return
	var anchors=get_parent().get_parent().valley.anchor_points
	if marker_cache!=anchors:
		marker_cache=anchors.duplicate()
		queue_redraw()

func _draw():
	if current.is_empty():return
	var own=str(100+current.site)
	var peer=str(100+current.peer)
	if not marker_cache.has(own) or not marker_cache.has(peer):return
	var a=marker_cache[own]
	var b=marker_cache[peer]
	var active=current.pact>0
	var edge=MINT if active else GOLD
	if active or category==3:
		draw_dashed_line(a,b,Color("162824"),5,10)
		draw_dashed_line(a,b,edge,2,10)
		var mid=(a+b)*0.5
		if mid.x>90 and mid.x<sheet.position.x-90:
			draw_rect(Rect2(mid-Vector2(65,15),Vector2(130,30)),Color("122522ed"))
			draw_string(get_theme_default_font(),mid+Vector2(-54,5),"互保 · %d 季"%current.pact if active else "拟议往来",HORIZONTAL_ALIGNMENT_CENTER,108,15,edge)
	for dot in [a,b]:
		draw_arc(dot,25,0,TAU,48,GOLD if dot==a else MINT,2,true)
		draw_arc(dot,29,0,PI,32,GOLD if dot==a else MINT,1,true)

func dismiss()->void:
	plan=[]
	hide()
func choose(j:int)->void:
	category=j
	reset_pending=false
	scroll.scroll_vertical=0
	refresh()
func pick(k:String)->void:
	if k in plan:plan.erase(k)
	elif M.reason(current,plan+[k])=="":plan.append(k)
	refresh()
func clear()->void:
	plan=[]
	refresh()
func enact()->void:
	if locked_frame==Engine.get_process_frames():return
	var after=M.step(current,plan)
	if after.is_empty():return
	locked_frame=Engine.get_process_frames()
	current=after
	history[initial.anchor]=current
	plan=[]
	reset_pending=false
	refresh()
func export_code()->void:
	code.text=M.encode(current)
	code.grab_focus()
	code.select_all()
	feedback.text="已生成复盘码。请复制留存，同一快照可重演。"
func restore_code()->void:
	var other=M.decode(initial,code.text.strip_edges())
	if other.is_empty():
		feedback.text="复盘码损坏、版本不兼容或初态不同，当前局保留。"
		return
	code.text=M.encode(current)
	current=other
	history[initial.anchor]=current
	plan=[]
	reset_pending=false
	refresh()
	feedback.text="已回读。输入框保留切换前的局，再次回读可切回。"
func restart()->void:
	if not reset_pending:
		reset_pending=true
		feedback.text="再点一次重新开局。原局复盘码将留在输入框。"
		return
	code.text=M.encode(initial)
	restore_code()
func ledger_text()->String:
	var s=current
	var out=["第 %d 季快照 · S%d · %s"%[s.q,s.site,s.anchor.left(12)],"虚构邻邦与季节事件，仅在本局结算。","发展   陶轮 → 水渠与青铜 → 盟誓建邑","结局   城邑并践约两次，或传唱 10、团结 70，或铸铜且失守至多一次。断粮五季以上优先判饥年。","常产 3 粮，河湾、沼泽、冲积扇多 1。基础食用 5，新增户、轮值、巡守和铸场各加 1，均粮减 1。巡守每季减 2。疲劳达 3、团结低于 30 各减 1 工。","粮账   初存 − 方案 + 收成 + 换入 − 实食 − 损耗 − 献纳 = 结余"]
	out.insert(1,"处置 %d 次   ·   安置 %d 户   ·   邻邦器 %d"%[s.resolved,s.homes,s.peer_goods])
	if s.case!="":out.insert(1,M.CASES[s.case][3]+"  "+event_note.tooltip_text.split("\n")[-1])
	for j in range(s.log.size()-1,-1,-1):
		var r=s.log[j]
		out.append("\n第 %d 季   %s\n%s\n"%[j+1,M.labels(r.actions),r.story]+("%d − %d + %d + %d − %d − %d − %d = %d"%r.food)+"   应食 %d"%r.due)
	return "\n".join(out)
func refresh()->void:
	var s=current
	var done=s.ending!=""
	title.text="%s   ·   %s   %d / %d"%[M.SITES[s.site-1],M.ERAS[s.era],mini(s.round+1,M.LIMIT),M.LIMIT]
	stock.text="粮 %d/%d    器 %d    学识 %d    工班 %d    守备 %d    疲劳 %d\n民望 %d    团结 %d    传唱 %d    %s    %s"%[s.food,M.capacity(s),s.goods,s.ideas,M.labor(s),M.defense(s),s.tired,s.voice,s.unity,s.song,M.title(s.law) if s.law!="" else "无成法",M.title(s.faith) if s.faith!="" else "未定礼"]
	var info="邻邦%s    信任 %d    余粮 %d    盟期 %d    践约 %d"%[M.SITES[s.peer-1],s.trust,s.peer_food,s.pact,s.friends]
	if s.bill!="":info+="    待决 "+M.title(s.bill)
	issue.text=info+"\n"+M.event(s)
	event_note.text=M.situation(s)
	event_note.tooltip_text="每项情境保留两季，第一种处置团结 +7，第二种民望 +6，同时满足时取第一项。失期团结 −7、民望 −6。"
	if s.case!="":event_note.tooltip_text=M.CASES[s.case][3]+"\n"+event_note.tooltip_text
	queue_redraw()
	for i in tabs.size():tabs[i].add_theme_color_override("font_color",GOLD if category==i else IVORY)
	ledger.visible=category==10
	orders.visible=category!=10
	if ledger.visible:record.text=ledger_text()
	for k in picks:
		var b:Button=picks[k]
		var a=M.ORDERS[k]
		b.visible=category==a[0]
		if not b.visible:continue
		var picked=k in plan
		var blocked="" if picked else M.reason(s,plan+[k])
		var hint=a[6]
		if k=="barter":hint="交 2 器得 %d 粮，邻邦须留 5 粮"%M.price(s)
		if s.case!="" and k in M.CASES[s.case].slice(1,3):hint="应对 · "+hint
		var fee="%d工"%a[2]
		if a[3]>0:fee+="  %d粮"%a[3]
		if a[4]>0:fee+="  %d器"%a[4]
		if a[5]>0:fee+="  %d学"%a[5]
		b.disabled=blocked!=""
		b.set_pressed_no_signal(picked)
		b.add_theme_color_override("font_disabled_color",Color("bbb9a6"))
		b.add_theme_color_override("font_color",GOLD if picked else IVORY)
		b.text=("已拟  " if picked else "")+a[1]+"     "+fee+"\n"+(hint if blocked=="" else "暂缓 · "+blocked)
		b.tooltip_text=a[6]
	commit.disabled=done
	commit.text="推演结束" if done else ("休整一季" if plan.is_empty() else "确认本季")
	feedback.text="每季最多两案。点史册查看发展条件与粮账。" if s.log.is_empty() else "上季  "+M.labels(s.log.back().actions)+" · "+s.log.back().story
	if done:
		preview.text="终章 · %s    断粮 %d 季    渡口失守 %d 次"%[s.ending,s.hunger,s.lost]
		return
	var x=M.step(s,plan)
	var r=x.log.back()
	preview.text="拟议   %s    %d / %d 工    ·    本季试算\n粮 %d → %d    器 %d → %d    学识 %d → %d    缺口 %d"%[M.labels(plan),M.cost(plan)[0],M.labor(s),s.food,x.food,s.goods,x.goods,s.ideas,x.ideas,r.due-r.food[4]]
