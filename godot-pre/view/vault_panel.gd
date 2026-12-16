extends ColorRect
# The previous session stays alive until the read worker has verified the entire new generation.
var game
var active := 0
var generation := ""
var confirm_slot := 0
var busy := false
var result := {}
var data: Array = []
var io: Object
var slots: Array[Label] = []
var save_buttons: Array[Button] = []
var load_buttons: Array[Button] = []
var close_button: Button
var status: Label

func setup(owner_scene) -> void:
	game=owner_scene
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color=Color(0.035,0.029,0.023,0.68)
	var center:=CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer=game._panel(center,game.look.color(1),25)
	var content:=VBoxContainer.new()
	content.custom_minimum_size.x=586
	content.add_theme_constant_override("separation",15)
	panel.add_child(content)
	var title:=HBoxContainer.new()
	content.add_child(title)
	game._icon(title,"archive",26)
	var text:Label=game._label(title,"河谷纪年  ·  本地存档",23,6,"title")
	text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	close_button=game._button(title,"返回","",dismiss,76)
	game._label(content,"手动保存  /  仅可写入空位或当前档位。读取前请先保存进度。",14,4)
	game._separator(content)
	for i in range(3):
		var row:=HBoxContainer.new()
		row.add_theme_constant_override("separation",10)
		var tile:PanelContainer=game._panel(content,game.look.color(0),9)
		tile.add_child(row)
		game._label(row,"0%d" % (i+1),17,6,"numeric")
		var nameplate:Label=game._label(row,"",16,3)
		nameplate.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		slots.append(nameplate)
		save_buttons.append(game._button(row,"保存","save",_save.bind(i+1),96))
		load_buttons.append(game._button(row,"读取","",_load_slot.bind(i+1),104))
	game._separator(content)
	status=game._label(content,"",14,4)
	status.custom_minimum_size=Vector2(505,42)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hide()

func dismiss() -> void:
	if not busy:
		hide()
		confirm_slot=0
		if game.landing.visible: game.seed_box.release_focus()
		else: game.store_button.release_focus()

func display_slots() -> void:
	game.stop_clock()
	if busy or game.model==null or game.model.bridge==null:
		return
	if game.model.requested_through>game.model.version or game.model.version!=game.model.quarters.size():
		if game.model.paused or game.model.journal_fault:
			game._failure("请在本次推进和记录完成后打开存档")
		else:
			game.save_wait=true
			game.notify_player("正在等待本季记账…")
		return
	show()
	data.clear()
	confirm_slot=0
	_start("LIST",0)

func _paint() -> void:
	close_button.disabled=busy
	for i in range(3):
		var record:Variant = data[i] if data.size()==3 else null
		var broken:bool=record is Dictionary and record.has("error")
		var available:bool=not busy and data.size()==3 and not broken
		var owned:bool=record is Dictionary and active==i+1 and generation==record.get("generation","")
		save_buttons[i].disabled=game.landing.visible or not available or (record!=null and not owned)
		load_buttons[i].disabled=not available or record==null
		load_buttons[i].text="确认读取" if confirm_slot==i+1 else "读取"
		slots[i].tooltip_text=""
		slots[i].text="正在检查" if busy and data.is_empty() else "空位"
		if broken:
			slots[i].text="核验失败 · 原档保留"
			slots[i].tooltip_text=str(record.error)
		elif record!=null:
			slots[i].text="第 %d 季  ·  第 %s 代%s" % [int(record.tick),record.generation,"  ·  当前" if owned else ""]

func _save(n:int)->void:
	if not busy and not save_buttons[n-1].disabled:
		confirm_slot=0
		_start("SAVE",n)

func _load_slot(n:int)->void:
	if busy or load_buttons[n-1].disabled:
		return
	if confirm_slot!=n:
		confirm_slot=n
		status.text="读取将离开当前世界，未保存的变化会丢失。再次点击确认读取。"
		_paint()
		return
	confirm_slot=0
	_start("LOAD",n)

func _start(op:String,n:int)->void:
	io=ClassDB.instantiate("HtmWorld") if op=="LOAD" else game.model.bridge
	var expected:String=generation if n==active else ""
	busy=io!=null and io.call("vault_start",op,n,expected)
	status.text="正在核验科学状态和历史，请稍候…" if busy else "存档任务未能启动，当前世界已保留。"
	status.tooltip_text=""
	_paint()

func _process(_delta:float)->void:
	if not busy:
		return
	var raw:String=io.call("vault_poll")
	if raw.is_empty():
		return
	var response:Variant=JSON.parse_string(raw)
	result=response if response is Dictionary else {"kind":"ERROR","detail":"reply"}
	busy=false
	match result.kind:
		"LIST":
			data=result.slots
			status.text="选择已有世界，再次点击确认读取。" if game.landing.visible else "当前世界 · 已提交 %d 季" % game.model.version
			close_button.grab_focus()
		"SAVED","LOADED":
			if result.kind=="LOADED" and not game._adopt(io,result):
				result={"kind":"ERROR","detail":"无法建立新会话"}
			else:
				active=int(result.slot)
				generation=str(result.generation)
				if result.kind == "SAVED": game.audio.play_post_commit_save_chime()
				else: game.cue("done")
				game.notify_player("已%s · 档位 %d · 第 %d 季" % ["保存" if result.kind=="SAVED" else "读取",active,int(result.tick)])
				dismiss()
	if result.kind=="ERROR":
		game.cue("error")
		status.text="操作失败，当前世界已保留。请检查档案、磁盘和访问权限。"
		status.tooltip_text=str(result.get("detail",""))
	io=null
	_paint()
