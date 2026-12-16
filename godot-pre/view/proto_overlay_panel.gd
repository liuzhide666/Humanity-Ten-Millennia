extends ColorRect
## An isolated council. Replay from a seed; it cannot issue writes to the main session or vault.
signal dismissed
signal guardrail

const Docket := preload("res://view/civic_docket.gd")
var docket := Docket.new()
const Board := preload("res://view/council_map.gd")
const Brief := preload("res://view/council_report.gd")
const Cases := preload("res://view/river_cases.gd")
const SITES := ["河湾","黄土台地","沼泽边缘","山麓","冲积扇","高地草原"]
const GOLD := Color("f2ce89")
const TEAL := Color("8ed7cc")
var state := {}
var request := {}
var focus_id := 1
var scenario := OptionButton.new()
var player := OptionButton.new()
var seed := SpinBox.new()
var board := Board.new()
var outliner := preload("res://view/outliner_panel.gd").new()
var title := Label.new()
var detail := Label.new()
var status := Label.new()
var history := TextEdit.new()
var controls := VBoxContainer.new()
var resume_button: Button
var reserve := SpinBox.new()
var destination := OptionButton.new()
var automation := OptionButton.new()
var floor_input := SpinBox.new()
var situation := OptionButton.new()
var approach := OptionButton.new()
var respond_button: Button
var log_mode := OptionButton.new()
var progress := ProgressBar.new()
var council_source := Label.new()
var notice := Label.new()
var next_id := 1
const bookkeeper := preload("res://view/council_archive.gd")
var books := OptionButton.new()
var restore: Button

func button(parent: Control, caption: String, action: Callable, hint := "") -> Button:
	var b := Button.new()
	b.text = caption
	b.tooltip_text = hint
	parent.add_child(b)
	b.pressed.connect(action)
	return b

func row(parent: Control) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 9)
	parent.add_child(line)
	return line

func _ready() -> void:
	hide()
	color = Color("#101d1e")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page := VBoxContainer.new()
	add_child(page)
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	page.offset_left = 38
	page.offset_right = -38
	page.offset_top = 22
	page.offset_bottom = -22
	page.add_theme_constant_override("separation", 9)
	var header := row(page)
	title.add_theme_font_size_override("font_size", 25)
	title.add_theme_color_override("font_color", GOLD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.text = "河谷诸邦"
	header.add_child(title)
	var banner := Label.new()
	banner.text = "隔离研究模拟   /   人口与粮食只读，影子政策不改变科学存档"
	header.add_child(banner)
	button(header, "返回  ·  Esc", dismissed.emit)
	var setup := row(page)
	for item in Cases.CASES: scenario.add_item(item.label)
	scenario.item_selected.connect(func(_i): update_case_settings())
	for i in range(1, 7):
		player.add_item("执政 · "+SITES[i-1])
		destination.add_item("S%d  %s" % [i,SITES[i-1]])
	setup.add_child(scenario)
	setup.add_child(player)
	seed.max_value = 4294967295
	seed.value = 2026120601
	seed.prefix = "种子"
	seed.custom_minimum_size.x = 195
	setup.add_child(seed)
	button(setup, "重新开局", restart, "按左侧剧本、聚落与种子重开。当前隔离记录会被替换，不改科学档。")
	button(setup,"记下本局",record_run,"只把剧本和原型命令写入独立记录。不会覆盖已有记录或改动科学存档。")
	books.custom_minimum_size.x=239
	setup.add_child(books)
	restore=button(setup,"续接记录",resume_run,"按命令重跑，仅结果相同才替换当前议事局。如需保留当前进度，请先记下本局。")
	bookkeeper.populate(books,"")
	restore.disabled=books.disabled
	status.add_theme_color_override("font_color", GOLD)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(status)
	var body := row(page)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 375
	left.add_theme_constant_override("separation", 10)
	body.add_child(left)
	left.add_child(board)
	board.inspected.connect(focus_polity)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	scroll.add_child(outliner)
	outliner.size_flags_horizontal = SIZE_EXPAND_FILL
	outliner.focus_settlement.connect(focus_polity)
	var main := VBoxContainer.new()
	main.size_flags_horizontal = SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 9)
	body.add_child(main)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.add_theme_color_override("font_color", TEAL)
	notice.add_theme_font_size_override("font_size", 18)
	main.add_child(notice)
	progress.show_percentage = false
	progress.custom_minimum_size.y = 7
	progress.tooltip_text = "仅为影子议程分。每个合格季度增加 5 个百分点，未满足时退 1 个百分点。"
	var back := StyleBoxFlat.new()
	back.bg_color=Color("1c3641")
	back.set_corner_radius_all(4)
	progress.add_theme_stylebox_override("background",back)
	var fill:StyleBoxFlat=back.duplicate()
	fill.bg_color=TEAL
	progress.add_theme_stylebox_override("fill",fill)
	main.add_child(progress)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 16)
	main.add_child(detail)
	main.add_child(controls)
	controls.add_theme_constant_override("separation", 7)
	var r := row(controls)
	reserve.max_value = 100
	reserve.step = 0.01
	reserve.suffix = "%"
	reserve.custom_minimum_size.x = 115
	r.add_child(reserve)
	button(r, "设储备率", func(): act("reserve", roundi(reserve.value * 100)), "1 点 · 设定影子目标，不移动真实粮食")
	r.add_child(destination)
	button(r, "提出连接", func(): act("link", destination.selected + 1), "2 点 · 记录单方面区域联系，不等于成交")
	button(r, "撤回连接", func(): act("unlink", destination.selected + 1))
	button(r, "自治 +5%", act.bind("institution", 500), "3 点 · +5 个百分点，累计限 ±25 个百分点")
	button(r, "自治 −5%", act.bind("institution", -500))
	button(r, "行政 +5%", act.bind("administration", 500), "3 点 · 可改变下一季影子控制，不改只读制度")
	button(r, "行政 −5%", act.bind("administration", -500))
	var mandate := row(controls)
	for level in ["手动","辅助","委托"]:
		automation.add_item(level)
	mandate.add_child(automation)
	button(mandate, "切换授权", func(): act("reserve_mandate", automation.selected),"仅调整本邦储备授权，不改通路、治理或生产。触及护栏时停止代理并暂停推进。")
	button(mandate, "人工接管", takeover, "立即撤销全部委托。时间不推进；检查回执后再选择推进。")
	floor_input.max_value = 100
	floor_input.step = 0.01
	floor_input.suffix = "%"
	floor_input.custom_minimum_size.x = 120
	mandate.add_child(floor_input)
	button(mandate, "设覆盖护栏", func(): act("guardrail",roundi(floor_input.value * 100)), "委托下口粮覆盖度低于或等于该阈值时，季度引擎确认暂停。100% 为一季。")
	var respond := row(controls)
	respond.add_child(situation)
	situation.item_selected.connect(func(_i): update_approach())
	for option in ["观察", "稳定", "加速"]:
		approach.add_item(option)
	respond.add_child(approach)
	respond_button = button(respond, "回应情境", react, "1 点 · 仅能回应执政邦处于升级或高潮期的事件。只改变研究进度，不会触发实物分配。")
	var time := row(controls)
	for n in [1, 4, 12]:
		button(time, "推进 %d 季" % n, advance.bind(n))
	resume_button = button(time, "人工接管", takeover, "撤销全部委托，不消耗季度。")
	var guide := Label.new()
	guide.text = "议案推进 1 季，仅作用于执政邦。人工接管不推进。"
	time.add_child(guide)
	main.add_child(docket)
	main.move_child(docket,controls.get_index())
	docket.section_changed.connect(_section)
	docket.manual_takeover.connect(takeover)
	docket.submit.connect(func(a,v,extra): act(a,v,1,extra))
	var reports := row(main)
	for section in ["命令回执","逐季历史","粮食预测","资源总账","邻邦研判","制度与劳作","历史情境","权限与依据","施政议事"]:
		log_mode.add_item(section)
	log_mode.item_selected.connect(func(_i): render_log())
	reports.add_child(log_mode)
	council_source.add_theme_color_override("font_color", TEAL)
	council_source.clip_text = true
	council_source.size_flags_horizontal = SIZE_EXPAND_FILL
	reports.add_child(council_source)
	history.editable = false
	history.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	history.size_flags_vertical = SIZE_EXPAND_FILL
	history.custom_minimum_size.y = 126
	history.add_theme_font_size_override("font_size", 16)
	history.add_theme_color_override("font_readonly_color",Color("e8e3d3"))
	main.add_child(history)

func _section(active:bool)->void:
	for i in controls.get_child_count()-1:
		controls.get_child(i).visible=not active
	var choice:=0
	if active:
		if docket.selected==8 and not state.is_empty(): focus_polity(str(int(state.player)))
		choice=6 if docket.selected==8 else (4 if docket.selected==7 else 8)
	log_mode.select(choice)
	render_log()

func enter() -> void:
	show()
	scenario.grab_focus()
	if state.is_empty():
		restart()

func update_case_settings() -> void:
	var chosen:Dictionary=Cases.CASES[scenario.selected]
	player.disabled=chosen.has("player")
	seed.editable=not chosen.has("seed")
	if player.disabled:player.select(int(chosen.player)-1)
	if not seed.editable:seed.value=int(chosen.seed)

func restart() -> void:
	seed.apply()
	update_case_settings()
	var chosen:Dictionary=Cases.CASES[scenario.selected]
	run_trial({"scenario":chosen.id,"player":player.selected+1,
		"seed":int(seed.value),"turns":chosen.start,"commands":[]})

func advance(count: int) -> void:
	act("", 0, count)

func takeover() -> void:
	if state.is_empty() or state.quarter<=0:return
	var trial:=request.duplicate(true)
	var q:=int(state.quarter)
	trial.turns=q
	trial.commands.append({"command_id":q*1000000+int(state.player)*10000+next_id,
		"submitted_q":q,"q":q,"action":"takeover_now","value":1})
	log_mode.select(0)
	run_trial(trial)

func update_approach() -> void:
	if situation.disabled or state.is_empty():return
	for item in state.polities[int(state.player)-1].situations:
		if item.id==situation.get_selected_id():
			for i in 3: approach.set_item_text(i,Brief.ANSWERS[item.kind][i])
			approach.select(clampi(int(item.selected_approach)-1,0,2))
			break

func react() -> void:
	if situation.selected >= 0 and not respond_button.disabled:
		act("respond",approach.selected+1)

func act(action: String, value: int, count := 1, extra:Dictionary = {}) -> void:
	if state.is_empty() or state.quarter >= int(state.outcome.end_q):
		return
	if state.paused:
		status.text = "护栏已暂停，请先人工接管。"
		return
	var trial := request.duplicate(true)
	trial.turns = mini(int(state.outcome.end_q), int(state.quarter) + count)
	if action != "":
		var command := {"command_id":trial.turns*1000000+int(state.player)*10000+next_id, "submitted_q":int(state.quarter), "q":trial.turns, "action":action, "value":value}
		if action=="respond" and situation.selected >= 0:
			command["situation_id"] = situation.get_selected_id()
		for key in ["destination","threshold_bps","situation_id"]:
			if key in extra:
				command[key]=extra[key]
		trial.commands.append(command)
		log_mode.select(0)
	run_trial(trial)

func record_run()->void:
	if state.is_empty():return
	var key:String=bookkeeper.save_request(request,state.hash)
	if key.is_empty():
		status.text="未写入：无法确认记录完整。原局未变。"
		return
	bookkeeper.populate(books,key)
	restore.disabled=books.disabled
	status.text="本局已记录 · 仅本机研究命令，未改科学存档 · "+str(state.hash).left(16)

func resume_run()->void:
	if books.disabled or books.selected<0:return
	var entry:Dictionary=bookkeeper.read_entry(books.get_selected_metadata())
	if entry.is_empty():
		status.text="记录不完整，原局未变。"
		return
	run_trial(entry.trial,entry.expected)

func run_trial(trial: Dictionary,expected: String="") -> void:
	var exe := "civ-proto-sim" + (".exe" if OS.get_name() == "Windows" else "")
	var path := ProjectSettings.globalize_path("res://" + exe) if OS.has_feature("editor") else OS.get_executable_path().get_base_dir().path_join(exe)
	var output := []
	var serialized := JSON.stringify(trial)
	var args: PackedStringArray
	var tmp: FileAccess
	# A full 200-command session can exceed the Windows command line limit.
	if serialized.to_utf8_buffer().size()>12000:
		tmp = FileAccess.create_temp(FileAccess.READ_WRITE, "htm-council", "json", false)
		if not tmp:
			status.text = "未更新 · 无法建立本次命令缓冲。"
			return
		tmp.store_string(serialized)
		tmp.flush()
		args = ["--ui-request", tmp.get_path_absolute()]
	else:
		args = ["hex:" + serialized.to_utf8_buffer().hex_encode()]
	var code := OS.execute(path, args, output) if FileAccess.file_exists(path) else -1
	var reply: Variant = JSON.parse_string("".join(output)) if not output.is_empty() and not str(output[0]).is_empty() else null
	if code != 0 or not reply is Dictionary or not reply.has("polities") or reply.polities.size() != 6 or not reply.has("schedule") or reply.protocol!="HTM-PROTO-REPLAY-V5-ISOLATED":
		status.text = "未更新 · " + (str(reply.error) if reply is Dictionary and reply.has("error") else "请检查独立模拟程序 " + exe + " 与 V5 协议")
		controls.visible = not state.is_empty()
		return
	var setup:=Cases.case_for(trial.scenario)
	var fresh:bool=state.is_empty() or (int(setup.start)==int(trial.turns) and trial.commands.is_empty()) or not expected.is_empty()
	var selected_issue:=situation.get_selected_id() if not fresh and not situation.disabled else -1
	var was_paused:bool=state.get("paused",false)
	if not expected.is_empty():
		if reply.get("hash")!=expected:
			status.text="复演摘要不符，未替换原局。"
			return
		scenario.select(Cases.index(trial.scenario))
		player.select(int(trial.player)-1)
		seed.value=trial.seed
		update_case_settings()
	request = trial
	state = reply
	next_id = 1
	for cmd in request.commands:
		next_id = maxi(next_id, int(cmd.get("command_id",cmd.get("id",0)))%10000+1)
	var id := int(state.player)
	var home: Dictionary = state.polities[id-1]
	var horizon:=int(state.outcome.end_q)
	title.text = "%s   /   %s执政   ·   第 %d / %d 季" % [setup.label,SITES[id-1],state.quarter,horizon]
	if state.outcome.has("case"):
		var study:Dictionary=state.outcome.case
		var issue:Dictionary=home.situations[0]
		var ended:Variant=study.first_resolved_q
		notice.text=("第 %d 季险情 · 已于第 %d 季结束 / 见历史情境"%[int(study.onset_q),int(ended)]) if ended!=null else (
			"第 %d 季险情 · %s %.1f%% / 查历史情境，再选择应对"%[int(study.onset_q),Brief.term(issue.phase),issue.progress_bps/100.0])
		progress.tooltip_text="选定粮仓险情的研究压力，不是存粮变化。"
		progress.value=issue.progress_bps/100.0 if ended==null else 0.0
	else:
		var chapter:Dictionary=state.outcome.chapter
		var awarded:="达成于第 %d 季" % state.outcome.first_completed_q if state.outcome.status=="Completed" else ("期限届满，未达成" if state.quarter>=horizon else "进行中")
		notice.text = "本邦议程   %.0f%%   ·   %s    /    %s" % [home.progress/100.0,home.agenda,awarded]
		if state.outcome.status=="Completed":
			notice.text += "  /  " + ("进阶达成 · 第 %d 季"%chapter.completed_q if chapter.completed_q!=null else "进阶 %d / 4 · 详见施政议事"%chapter.streak_q)
		progress.value = home.progress/100.0
		progress.tooltip_text="仅为影子议程分。每个合格季度增加 5 个百分点，未满足时退 1 个百分点。"
	status.text = "治理点 %d/%d，每季恢复 1 点   ·   粮储%s   ·   覆盖护栏 %.1f%%   /   种子 %d   /   回放 %s" % [home.effort, state.parameters.effort.cap,Brief.term(home.automation),home.guardrail_bps/100.0,request.seed,str(state.hash).left(14)]
	status.tooltip_text = "原型回放 " + str(state.hash) + "\n科学快照 " + str(state.get("science_hash","未知"))
	controls.visible = state.quarter < horizon
	resume_button.visible = state.paused
	situation.clear()
	for item in home.situations:
		if item.phase in ["Escalating","Climax"]:
			situation.add_item(Brief.term(item.kind),int(item.id))
	respond_button.disabled = situation.item_count == 0
	if respond_button.disabled:
		situation.add_item("本邦暂无可回应情境")
	situation.disabled = respond_button.disabled
	approach.disabled = respond_button.disabled
	var issue_index:=situation.get_item_index(selected_issue) if selected_issue>=0 else -1
	if issue_index>=0: situation.select(issue_index)
	update_approach()
	if home.automation in ["Manual","Assisted","Delegated"]:
		automation.select(["Manual","Assisted","Delegated"].find(home.automation))
	var alerts := []
	var entries := []
	if state.paused:
		status.text = "引擎已确认安全暂停 · 请查阅记录后人工接管。不会自动续季。"
		alerts.append({"severity_rank":3,"title":"已暂停推进"})
		if not was_paused and expected.is_empty(): guardrail.emit()
	for p in state.polities:
		var label := "S%d  %s%s" % [p.id,SITES[int(p.id)-1]," ★" if p.id==id else ""]
		entries.append({"id":int(p.id),"name":label,"population":int(p.population),"grain_label":"%.1f 吨" % (p.grain_g/1e6)})
		for item in p.situations:
			if item.phase in ["Escalating","Climax"]:
				alerts.append({"severity_rank":2 if p.id==id else 1,"title":label+" · "+Brief.term(item.kind)+" "+Brief.term(item.phase)})
	outliner.update_outliner(alerts,entries)
	if state.quarter==setup.start or not expected.is_empty():
		destination.select(id%6)
		reserve.value = home.reserve_bps/100.0
		floor_input.value = home.guardrail_bps/100.0
	docket.set_result(state)
	docket.actions.visible=state.quarter<horizon and docket.selected!=0
	if fresh:
		log_mode.select(6 if state.outcome.has("case") else 0)
	focus_polity(str(id if fresh else focus_id))

func focus_polity(key: String) -> void:
	if state.is_empty() or int(key) not in range(1,7):
		return
	focus_id = int(key)
	var p: Dictionary = state.polities[focus_id-1]
	var forecast := "暂无" if p.forecast_g==null else "%.2f 吨" % (p.forecast_g/1e6)
	detail.text = "查看 S%d · %s    控制度 %.1f%%    储备 %.1f%%    四季预测 %s    %s\n" % [focus_id, SITES[focus_id-1], p.control_bps/100.0, p.reserve_bps/100.0, forecast, Brief.term(p.strategy)]
	detail.text += "自治提案 %+.1f%%   行政提案 %+.1f%%    联系意向 %s    直接邻邦 %s" % [p.proposal/100.0,p.administration/100.0,Brief.sites(p.links),Brief.sites(p.neighbors)]
	board.observe(state,focus_id)
	render_log()

func council_report() -> String:
	if log_mode.selected==8:
		return Docket.ledger(state)
	return Brief.report(state,focus_id,log_mode.selected)

func render_log() -> void:
	if state.is_empty():
		return
	var is_home := log_mode.selected in [0,1,3,7,8]
	var id := int(state.player) if is_home else focus_id
	council_source.text = "%s · S%d %s   /   季度 %d   /   只读观测与影子回执分列" % ["执政邦" if is_home else "当前所选",id,SITES[id-1],state.quarter]
	history.text = council_report()
	history.scroll_vertical = 0
