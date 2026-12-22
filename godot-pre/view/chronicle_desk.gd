extends PanelContainer
## Modal, read-only desk. The selected pursuit is a view preference, never a new order.
const Book := preload("res://view/chronicle_book.gd")
const Appearance := preload("res://view/appearance.gd")
const GOLD := Color("f1cf8f")
const JADE := Color("9bdecd")
const INK := Color("152522")
const PAPER := Color("f2ecdb")
const MUTED := Color("bccbc1")
const VERMILION := Color("ffb39a")
var book
var goal := ""
var selected_q := 0
var _look := Appearance.new()
var _header := Label.new()
var _stamp := Label.new()
var _state := Label.new()
var _rules := Label.new()
var _condition := Label.new()
var _notes := Label.new()
var _works := Label.new()
var _grain := Label.new()
var _line := Label.new()
var _marks := Label.new()
var _bar := ProgressBar.new()
var _body := BoxContainer.new()
var _choices := GridContainer.new()
var _tabs := {}
var _navigation := {}
var _seasons := HBoxContainer.new()
var _sheet := ScrollContainer.new()
var _old_focus: Control
var _back: Button
var _milestone: Button
var _start: Button

func _label(host: Control,node: Label,px: int,tint: Color,text: String="") -> void:
	node.add_theme_color_override("font_color",tint)
	node.add_theme_font_size_override("font_size",px)
	node.size_flags_horizontal=SIZE_EXPAND_FILL
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	node.text=text
	host.add_child(node)

func _button(host: Control,id: String,caption: String,callback: Callable) -> Button:
	var b := Button.new()
	b.name=id
	b.text=caption
	b.size_flags_horizontal=SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",15)
	b.pressed.connect(callback)
	host.add_child(b)
	return b

func _block(host: Control,fill: String,edge: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",_look.panel(Color(fill),Color(edge),4,14))
	host.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",6)
	panel.add_child(content)
	return content

func _ready() -> void:
	hide()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_STOP
	z_index=60
	# Reuse the atlas font cache. Rebinding fallbacks on a live font invalidates shaped labels.
	var ancestor := get_parent()
	while ancestor!=null and not ("look" in ancestor and ancestor.look is Appearance):
		ancestor=ancestor.get_parent()
	if ancestor!=null: _look=ancestor.look
	else: theme=_look.make_theme()
	add_theme_stylebox_override("panel",_look.panel(INK,Color("98794d"),0,21))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",10)
	add_child(stack)
	var head := HBoxContainer.new()
	stack.add_child(head)
	_label(head,_header,26,GOLD)
	_header.add_theme_font_override("font",_look.font("title"))
	_back=_button(head,"ChronicleClose","合卷   Esc",dismiss)
	_back.size_flags_horizontal=SIZE_SHRINK_END
	stack.add_child(_body)
	_body.size_flags_vertical=SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation",18)
	var aside := VBoxContainer.new()
	aside.add_theme_constant_override("separation",9)
	_body.add_child(aside)
	_label(aside,_marks,17,GOLD)
	aside.add_child(_choices)
	_choices.add_theme_constant_override("h_separation",6)
	_choices.add_theme_constant_override("v_separation",6)
	for key in ["chapter","ford","guard","books","master","dual","thrift"]:
		var tab := _button(_choices,"Goal"+str(key).capitalize(),Book.TITLES[key],choose.bind(key))
		tab.toggle_mode=true
		tab.alignment=HORIZONTAL_ALIGNMENT_LEFT
		_tabs[key]=tab
	_label(aside,_line,14,MUTED,"各项可兼得。选择只切换追踪目标，不消耗治理点。\n\n议事与研习仅作模拟，粮食和人口来自独立观测。\n\n↑ ↓ 切换目标   ·   ← → 翻季\nPgUp / PgDn 查大事\n印 获得印记   ·   ! 遇挫")
	_sheet.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_sheet.size_flags_horizontal=SIZE_EXPAND_FILL
	_sheet.size_flags_vertical=SIZE_EXPAND_FILL
	_body.add_child(_sheet)
	var main := VBoxContainer.new()
	main.size_flags_horizontal=SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation",9)
	_sheet.add_child(main)
	var chosen := _block(main,"29392e","977a4a")
	_label(chosen,_stamp,21,GOLD)
	_stamp.add_theme_font_override("font",_look.font("title"))
	_label(chosen,_rules,16,PAPER)
	_bar.show_percentage=false
	_bar.custom_minimum_size.y=5
	_bar.add_theme_stylebox_override("background",_look.panel(Color("101d1a"),Color("101d1a"),2))
	_bar.add_theme_stylebox_override("fill",_look.panel(JADE,JADE,2))
	chosen.add_child(_bar)
	_label(chosen,_condition,16,JADE)
	var entries := _block(main,"1d3230","506c5f")
	_label(entries,_state,18,GOLD)
	_label(entries,_notes,16,PAPER)
	var links := HBoxContainer.new()
	entries.add_child(links)
	_start=_button(links,"TracePetition","查立案",_trace)
	_milestone=_button(links,"TraceHonor","查首次达标",_honor)
	_label(entries,_works,15,JADE)
	var ledger := _block(main,"1d2b29","40514a")
	_label(ledger,Label.new(),17,GOLD,"民生实录    /    本季观测，议案不改粮账与人口")
	_label(ledger,_grain,15,MUTED)
	stack.add_child(_seasons)
	_seasons.add_theme_constant_override("separation",4)
	var nav := HBoxContainer.new()
	stack.add_child(nav)
	for spec in [["Start","卷首",_jump.bind(false)],["PriorEvent","上件大事",_event.bind(-1)],["Prior","上一季   ←",_step.bind(-1)],["Next","下一季   →",_step.bind(1)],["NextEvent","下件大事",_event.bind(1)],["Live","回到当季",_jump.bind(true)]]:
		_navigation[spec[0]]=_button(nav,"Chronicle"+str(spec[0]),spec[1],spec[2])
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	var compact := size.x<880 or size.y<610
	_body.vertical=compact
	_body.get_child(0).custom_minimum_size.x=0 if compact else clampf(size.x*0.22,220,315)
	_choices.columns=3 if compact else 1
	_line.visible=not compact and size.y>=790
	for b in _tabs.values(): b.custom_minimum_size.y=32 if compact else clampf(size.y*0.06,37,57)
	if book!=null and visible: _strip()

func present(state: Dictionary) -> void:
	if not visible: _old_focus=get_viewport().gui_get_focus_owner()
	var new_book := Book.new(state)
	if book==null or book.scenario!=new_book.scenario or not new_book.rules.has(goal):
		goal="ford" if new_book.scenario=="granary_crisis" else "chapter"
	book=new_book
	for k in _tabs:
		_tabs[k].visible=book.rules.has(k)
	move_to_front()
	show()
	_layout()
	seek(book.live)
	if _tabs.has(goal) and _tabs[goal].visible: _tabs[goal].grab_focus()
	else: _back.grab_focus()

func dismiss() -> void:
	hide()
	if is_instance_valid(_old_focus) and _old_focus.is_visible_in_tree(): _old_focus.grab_focus()
	_old_focus=null

func choose(key: String) -> void:
	if not book.rules.has(key): return
	goal=key
	seek(selected_q)

func seek(q: int) -> void:
	if book==null: return
	selected_q=clampi(q,mini(book.start,book.live),book.live)
	var page: Dictionary=book.pages.get(selected_q,{})
	var goals: Dictionary=page.get("goals",{})
	var target: Dictionary=goals.get(goal,{})
	var count := 0
	for k in _tabs:
		var g: Dictionary=goals.get(k,{})
		var status: String=g.get("status","待开卷" if book.live==0 else "未知")
		if g.get("first",0):
			status="Q%d 印"%g.first
			count+=1
		_tabs[k].text=Book.TITLES[k]+"    "+status
		_tabs[k].set_pressed_no_signal(k==goal)
		_tabs[k].add_theme_color_override("font_color",JADE if g.get("first",0) else MUTED)
	_header.text="河谷史册    /    %s   ·   S%d   ·   Q%d   %s"%[book.title,book.player,selected_q,"当季" if selected_q==book.live else "回望"]
	_marks.text="本局追求    ·    已获 %d 印"%count
	_stamp.text=Book.TITLES.get(goal,"史册")+"     "+str(target.get("status",""))
	_rules.text=book.rules.get(goal,"未取得有效的议事记录。")
	_condition.text=target.get("detail","首季结算后记入史册。" if book.live==0 else "本季记录缺失或无法核实。")
	_bar.visible=not target.is_empty() and target.status=="进行中"
	_bar.value=100.0*float(target.get("ratio",0))
	_state.text="Q%d   ·   纪事"%selected_q
	if not page.is_empty(): _state.text+="     /     治理余 %d 点     议程 %.1f%%"%[page.effort,page.progress/100.0]
	_notes.text=page.get("notes","")
	if _notes.text.is_empty(): _notes.text="本季未见议案回执或新记事。" if not page.is_empty() else "尚无可核实的本季记录。"
	_notes.add_theme_color_override("font_color",VERMILION if page.get("setback",false) else PAPER)
	_works.text="" if page.is_empty() else page.work+"\n"+page.study
	_grain.text=page.get("ledger","尚无本季观测。")
	_start.visible=not page.get("links",[]).is_empty()
	if _start.visible: _start.text="追溯立案   Q%d"%page.links[0]
	_milestone.visible=target.get("first",0)>0 and target.first!=selected_q
	if _milestone.visible: _milestone.text="首次达成   Q%d"%target.first
	for k in ["Start","Prior"]: _navigation[k].disabled=selected_q<=book.start
	for k in ["Next","Live"]: _navigation[k].disabled=selected_q>=book.live
	_navigation.PriorEvent.disabled=_event_q(-1)==selected_q
	_navigation.NextEvent.disabled=_event_q(1)==selected_q
	_sheet.scroll_vertical=0
	_strip()

func _strip() -> void:
	var width := clampi(int((size.x-42)/76.0),5,20)
	var stop: int=book.live
	var first: int=maxi(book.start,mini(selected_q-floori(width/2.0),stop-width+1))
	var n := maxi(0,mini(width,stop-first+1))
	while _seasons.get_child_count()<n:
		var i := _seasons.get_child_count()
		var b := _button(_seasons,"Leaf%d"%i,"",_leaf.bind(i))
		b.toggle_mode=true
		b.add_theme_font_size_override("font_size",14)
	for i in _seasons.get_child_count():
		var b: Button=_seasons.get_child(i)
		b.visible=i<n
		if i>=n: continue
		var q := first+i
		var p: Dictionary=book.pages.get(q,{})
		var sign := "印" if p.get("earned",0)>0 else ("!" if p.get("setback",false) else ("·" if p.get("notes","")!="" else ""))
		b.text=("%d %s"%[q,sign]).strip_edges()
		b.set_meta("quarter",q)
		b.set_pressed_no_signal(q==selected_q)
		b.tooltip_text="Q%d   "%q+str(p.get("notes","资料缺失")).get_slice("\n",0)
		b.add_theme_color_override("font_color",GOLD if sign=="印" else (VERMILION if sign=="!" else (JADE if sign=="·" else MUTED)))

func _leaf(i: int) -> void:
	seek(_seasons.get_child(i).get_meta("quarter"))

func _trace() -> void:
	var links: Array=book.pages.get(selected_q,{}).get("links",[])
	if not links.is_empty(): seek(links[0])

func _honor() -> void:
	seek(book.pages[selected_q].goals[goal].first)

func _jump(latest: bool) -> void:
	seek(book.live if latest else book.start)

func _step(delta: int) -> void:
	seek(selected_q+delta)

func _event_q(delta: int) -> int:
	var result := selected_q
	for q in book.events:
		if delta<0 and q<selected_q: result=q
		if delta>0 and q>selected_q: return q
	return result

func _event(delta: int) -> void:
	seek(_event_q(delta))

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey: return
	if not event.pressed or event.echo: return
	match event.keycode:
		KEY_ESCAPE: dismiss()
		KEY_LEFT: _step(-1)
		KEY_RIGHT: _step(1)
		KEY_PAGEUP: _event(-1)
		KEY_PAGEDOWN: _event(1)
		KEY_HOME: _jump(false)
		KEY_END: _jump(true)
		KEY_UP,KEY_DOWN:
			if event.shift_pressed:
				_sheet.scroll_vertical+=90 if event.keycode==KEY_DOWN else -90
				get_viewport().set_input_as_handled()
				return
			var keys: Array=book.rules.keys()
			if keys.size()>0:
				choose(keys[posmod(keys.find(goal)+(1 if event.keycode==KEY_DOWN else -1),keys.size())])
				_tabs[goal].grab_focus()
		KEY_TAB:
			var focusables := []
			for b in find_children("*","Button",true,false):
				if b.is_visible_in_tree() and not b.disabled: focusables.append(b)
			var current := focusables.find(get_viewport().gui_get_focus_owner())
			focusables[posmod(current+(-1 if event.shift_pressed else 1),focusables.size())].grab_focus()
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
			var b := get_viewport().gui_get_focus_owner()
			if b is Button and is_ancestor_of(b) and b.is_visible_in_tree() and not b.disabled: b.pressed.emit()
		KEY_F11,KEY_M: return
	get_viewport().set_input_as_handled()
