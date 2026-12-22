extends ColorRect
## An isolated council. Replay from a seed; it cannot issue writes to the main session or vault.
signal dismissed
signal guardrail
signal decision_feedback(applied: bool)

const Docket := preload("res://view/civic_docket.gd")
var docket := Docket.new()
const Board := preload("res://view/council_map.gd")
const Brief := preload("res://view/council_report.gd")
const Cases := preload("res://view/river_cases.gd")
const WaterStudy := preload("res://view/irrigation_study_projection.gd")
const MapMembership := preload("res://view/council_map_projection.gd")
const GranaryDesk := preload("res://view/granary_desk.gd")
const Landmark := preload("res://view/council_landmark.gd")
const ReserveExperiment := preload("res://view/reserve_experiment.gd")
const CompactSummary := preload("res://view/compact_summary_data.gd")
const CompactCard := preload("res://view/compact_settlement_card.gd")
const CompactMapEdge := preload("res://view/compact_map_edge.gd")
const CrisisProjection := preload("res://view/crisis_attention_data.gd")
const CrisisWidget := preload("res://view/crisis_attention_button.gd")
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
var last_ui_frame := -1
const bookkeeper := preload("res://view/council_archive.gd")
var books := OptionButton.new()
var restore: Button
var granary_desk := GranaryDesk.new()
var detail_toggle: Button
var standard_panels: Array[Control] = []
var detail_mode := false
var landmark := Landmark.new()
var plans := preload("res://view/season_board.gd").new()
var plan_toggle: Button
var planning := false
var experiment := ReserveExperiment.new()
var showing_trial := false
var outliner_scroll: ScrollContainer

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
	page = VBoxContainer.new()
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
	banner.text = "隔离研究模拟 · 科学粮账只读"
	header.add_child(banner)
	detail_toggle = button(header, "详细议事台", toggle_detail, "在粮仓险季切换现场与完整运行记录。")
	detail_toggle.name = "CouncilDetailMode"
	detail_toggle.hide()
	plan_toggle = button(header,"河务与百工 · 渡口争时",toggle_plans)
	plan_toggle.name = "OpenSeasonBoard"
	button(header, "返回  ·  Esc", back)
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
	refresh_books("")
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
	outliner_scroll = scroll
	scroll.add_child(outliner)
	outliner.size_flags_horizontal = SIZE_EXPAND_FILL
	outliner.focus_settlement.connect(focus_polity)
	landmark.name = "CouncilLandmark"
	left.add_child(landmark)
	landmark.hide()
	landmark.inspected.connect(focus_polity)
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
	button(r, "设储备率", func(): submit_ui("reserve", roundi(reserve.value * 100)), "1 点 · 设定影子目标，不移动真实粮食")
	r.add_child(destination)
	button(r, "提出连接", func(): submit_ui("link", destination.selected + 1), "2 点 · 记录单方面区域联系，不等于成交")
	button(r, "撤回连接", func(): submit_ui("unlink", destination.selected + 1))
	button(r, "自治 +5%", submit_ui.bind("institution", 500), "3 点 · +5 个百分点，累计限 ±25 个百分点")
	button(r, "自治 −5%", submit_ui.bind("institution", -500))
	button(r, "行政 +5%", submit_ui.bind("administration", 500), "3 点 · 可改变下一季影子控制，不改只读制度")
	button(r, "行政 −5%", submit_ui.bind("administration", -500))
	var mandate := row(controls)
	for level in ["手动","辅助","委托"]:
		automation.add_item(level)
	mandate.add_child(automation)
	button(mandate, "切换授权", func(): submit_ui("reserve_mandate", automation.selected),"仅调整本邦储备授权，不改通路、治理或生产。触及护栏时停止代理并暂停推进。")
	button(mandate, "人工接管", takeover, "立即撤销全部委托。时间不推进；检查回执后再选择推进。")
	floor_input.max_value = 100
	floor_input.step = 0.01
	floor_input.suffix = "%"
	floor_input.custom_minimum_size.x = 120
	mandate.add_child(floor_input)
	button(mandate, "设覆盖护栏", func(): submit_ui("guardrail",roundi(floor_input.value * 100)), "委托下口粮覆盖度低于或等于该阈值时，季度引擎确认暂停。100% 为一季。")
	var respond := row(controls)
	respond.add_child(situation)
	situation.item_selected.connect(func(_i): update_approach())
	for option in ["观察", "稳定", "加速"]:
		approach.add_item(option)
	respond.add_child(approach)
	respond_button = button(respond, "回应情境", react, "1 点 · 仅能回应执政邦处于升级或高潮期的事件。只改变研究进度，不会触发实物分配。")
	var time := row(controls)
	for n in [1, 4, 12]:
		button(time, "推进 %d 季" % n, advance_ui.bind(n))
	resume_button = button(time, "人工接管", takeover, "撤销全部委托，不消耗季度。")
	var guide := Label.new()
	guide.text = "议案推进 1 季，仅作用于执政邦。人工接管不推进。"
	time.add_child(guide)
	main.add_child(docket)
	main.move_child(docket,controls.get_index())
	docket.section_changed.connect(_section)
	docket.manual_takeover.connect(takeover)
	docket.submit.connect(func(a,v,extra): submit_ui(a,v,1,extra))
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
	standard_panels.assign([notice, progress, detail, controls, docket, reports, history])
	main.add_child(plans)
	plans.hide()
	plans.confirmed.connect(confirm_plan)
	plans.takeover.connect(takeover)
	plans.watch_requested.connect(watch_year)
	granary_desk.name = "GranaryDesk"
	main.add_child(granary_desk)
	granary_desk.hide()
	granary_desk.order_confirmed.connect(confirm_granary)
	granary_desk.quarter_requested.connect(advance_ui)
	granary_desk.experiment_requested.connect(open_experiment)
	experiment.name = "ReserveExperiment"
	main.add_child(experiment)
	experiment.hide()
	experiment.dismissed.connect(close_experiment)
	visibility_changed.connect(func():
		if not visible and showing_trial: close_experiment()
	)

func open_experiment() -> void:
	if not granary_desk.is_visible_in_tree():
		return
	showing_trial = true
	set_council_view()

func close_experiment() -> void:
	showing_trial = false
	experiment.cancel()
	set_council_view()

func refresh_books(key: String) -> void:
	bookkeeper.populate(books,key)
	if books.disabled:
		# A placeholder caption is not a stored record or selectable replay.
		books.text = "暂无本机研究档案"
	restore.disabled = books.disabled

func toggle_detail() -> void:
	if showing_trial:
		close_experiment()
		return
	detail_mode = not detail_mode
	set_council_view()

func back() -> void:
	if active_book!=null:
		active_book.dismiss()
		return
	if planning and (side.visible or compact_card.is_visible_in_tree()):
		fold()
		if valley.is_visible_in_tree(): valley.grab_focus()
	elif planning: toggle_plans()
	elif showing_trial: close_experiment()
	else: dismissed.emit()

func toggle_plans() -> void:
	if state.is_empty() or showing_trial: return
	planning = not planning
	plans.discard()
	granary_desk.clear_draft()
	set_council_view()
	# Return to the native desk control which opened the map workspace;
	# the player can now proceed with normal Tab navigation.
	if not planning and plan_toggle.is_visible_in_tree(): plan_toggle.grab_focus()

func confirm_plan(order:Dictionary, revision:String) -> void:
	if active_book!=null or not plans.is_visible_in_tree() or revision!=state.hash or state.paused: return
	if order.is_empty():
		if not plans.draft.is_empty(): return
		advance_ui(1)
	elif order==plans.draft and order.q==int(state.quarter)+1:
		if order.get("actor") != int(state.player) or order.get("basis") != state.hash: return
		if order.get("target") != (focus_id if order.action in ["link","irrigation"] else int(state.player)): return
		if order.action=="irrigation" and (focus_id!=5 or not WaterStudy.project(state).proposable):return
		submit_ui(order.action,order.value,1,order.extra)
	else: return
	if state.hash==revision:
		plans.result.text = "未推进 · "+status.text
	elif not order.is_empty():
		for entry in state.receipts:
			if entry.id==request.commands[-1].command_id:
				decision_feedback.emit(entry.status=="ShadowApplied")
				if entry.status=="ShadowApplied" and is_instance_valid(valley):
					valley.acknowledge_order(_selected_site_key(int(state.player)))
				break

func set_council_view() -> void:
	var is_granary: bool = state.get("outcome", {}).has("case")
	var compact: bool = planning or (is_granary and not detail_mode)
	show_valley()
	plans.visible = planning
	plan_toggle.visible = not showing_trial
	plan_toggle.text = "返回原桌 · 清空草稿" if planning else "河务与百工 · 渡口争时"
	detail_toggle.visible = is_granary and not planning
	detail_toggle.text = "返回险季现场" if detail_mode or showing_trial else "详细议事台"
	for panel in standard_panels:
		panel.visible = not compact
	controls.visible = not compact and int(state.get("quarter", 0)) < int(state.get("outcome", {}).get("end_q", 0))
	granary_desk.visible = compact and not showing_trial and not planning
	experiment.visible = compact and showing_trial
	landmark.visible = compact
	outliner_scroll.visible = not compact

func confirm_granary(choice: int, issue_id: int, revision: String) -> void:
	if detail_mode or not granary_desk.is_visible_in_tree() or revision != state.get("hash"):
		return
	if choice not in [2, 3] or state.get("paused", true) or state.quarter >= state.outcome.end_q:
		return
	for issue: Dictionary in state.polities[int(state.player) - 1].situations:
		if int(issue.id) == issue_id and issue.kind == "ProlongedDroughtGranaryCrisis" and issue.phase in ["Escalating", "Climax"]:
			var prior: String = str(state.hash)
			submit_ui("respond", choice, 1, {"situation_id":issue_id})
			if str(state.hash) == prior:
				granary_desk.show_refusal("运行未更新 · " + status.text)
				return
			var order_id := int(request.commands[-1].command_id)
			for entry: Dictionary in state.receipts:
				if int(entry.id) == order_id and entry.action == "respond":
					decision_feedback.emit(entry.status == "ShadowApplied")
					return
			return

func _section(active:bool)->void:
	for i in controls.get_child_count()-1:
		controls.get_child(i).visible=not active
	var choice:=0
	if active:
		if docket.selected==8 and not state.is_empty(): focus_polity(str(int(state.player)))
		choice=6 if docket.selected==8 else (4 if docket.selected==7 else 8)
	log_mode.select(choice)
	render_log()

func enter(case_index: int = -1) -> void:
	show()
	scenario.grab_focus()
	if case_index >= 0 and case_index < scenario.item_count:
		scenario.select(case_index)
		restart()
	elif state.is_empty():
		restart()

func update_case_settings() -> void:
	var chosen:Dictionary=Cases.CASES[scenario.selected]
	player.disabled=chosen.has("player")
	seed.editable=not chosen.has("seed")
	if player.disabled:player.select(int(chosen.player)-1)
	if not seed.editable:seed.value=int(chosen.seed)

func restart() -> void:
	if active_book!=null:active_book.dismiss()
	plans.discard()
	if showing_trial:
		close_experiment()
	granary_desk.clear_draft()
	seed.apply()
	update_case_settings()
	var chosen:Dictionary=Cases.CASES[scenario.selected]
	run_trial({"scenario":chosen.id,"player":player.selected+1,
		"seed":int(seed.value),"turns":chosen.start,"commands":[]})

# All interactive controls share a frame boundary. Replay tools call act directly.
# UI-only observation. Each committed season still uses the V5 single-step path.
var watching:=false
var watch_interrupted:=false

func _input(event:InputEvent)->void:
	if not watching:return
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventJoypadButton) and event.is_pressed():
		watch_interrupted=true
		get_viewport().set_input_as_handled()

func _watch_valid(board:bool,stamp:String)->bool:
	if not is_visible_in_tree() or active_book!=null or showing_trial or state.is_empty():return false
	if state.hash!=stamp or state.paused or state.quarter>=state.outcome.end_q:return false
	if board:return planning and plans.is_visible_in_tree() and plans.draft.is_empty() and plans.ready_to_step
	return granary_desk.is_visible_in_tree() and granary_desk.chosen==0 and granary_desk.can_advance

func watch_year()->void:
	if watching or state.is_empty():return
	var board:=planning
	var stamp:String=state.hash
	if not _watch_valid(board,stamp):return
	watching=true
	watch_interrupted=false
	var note:Label=plans.result if board else granary_desk.receipt
	var start:=int(state.quarter)
	var reason:="四季届满"
	for index in 4:
		note.text="守望第 %d 季 · 点击或按键可停"%(index+1)
		await get_tree().create_timer(.28).timeout
		if watch_interrupted:
			reason="手动停止"
			break
		if not _watch_valid(board,stamp):
			reason="视图或权限已变"
			break
		submit_ui("",0,1)
		if state.quarter!=start+index+1 or state.hash==stamp:
			reason="未推进 · "+status.text
			break
		stamp=state.hash
		var row:Dictionary=state.history[-1]
		if state.paused:reason="护栏已暂停"
		elif not row.alerts.is_empty():reason="收到警报"
		elif not str(row.event).is_empty():reason="情境变化 · "+Brief.term(str(row.event).get_slice("/",1))
		elif not row.civic_events.is_empty():reason="议事有新进展"
		elif state.quarter>=state.outcome.end_q:reason="本局结束"
		else:continue
		break
	watching=false
	if state.get("hash")==stamp and note.is_visible_in_tree():
		note.text="守望 Q%d → Q%d · %s"%[start,state.quarter,reason]

func advance_ui(count: int) -> void:
	if count==4 and granary_desk.is_visible_in_tree():
		watch_year()
		return
	submit_ui("", 0, count)

func submit_ui(action: String, value: int, count := 1, extra: Dictionary = {}) -> void:
	var frame := Engine.get_process_frames()
	if last_ui_frame == frame:
		return
	last_ui_frame = frame
	act(action, value, count, extra)

func sequence_available() -> bool:
	# The V5 actor slot reserves four decimal digits per local sequence.
	if next_id < 1 or next_id > 9999:
		status.text = "命令序号已用尽，未提交。请保留本局记录。"
		return false
	return true

func advance(count: int) -> void:
	act("", 0, count)

func takeover() -> void:
	if state.is_empty() or state.quarter<=0 or not sequence_available():return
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
		submit_ui("respond",approach.selected+1)

func act(action: String, value: int, count := 1, extra:Dictionary = {}) -> void:
	if count < 1 or count > 200 or state.is_empty() or state.quarter >= int(state.outcome.end_q):
		return
	if state.paused:
		status.text = "护栏已暂停，请先人工接管。"
		return
	var trial := request.duplicate(true)
	trial.turns = mini(int(state.outcome.end_q), int(state.quarter) + count)
	if action != "":
		if not sequence_available(): return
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
	refresh_books(key)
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
		set_council_view()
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
	if not fresh and not state.is_empty() and state.player==reply.player:
		var old_k=state.polities[int(state.player)-1].council.knowledge
		var new_k=reply.polities[int(reply.player)-1].council.knowledge
		if old_k[1]<24 and new_k[1]>=24:
			get_parent().audio.play_pottery_completed(str(reply.hash))
	request = trial
	state = reply
	if fresh:
		if showing_trial:
			close_experiment()
		planning = false
		detail_mode = false
		granary_desk.clear_draft()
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
	granary_desk.refresh(state)
	set_council_view()

func focus_polity(key: String) -> void:
	if state.is_empty() or int(key) not in range(1,7):
		return
	focus_id = int(key)
	var p: Dictionary = state.polities[focus_id-1]
	var forecast := "暂无" if p.forecast_g==null else "%.2f 吨" % (p.forecast_g/1e6)
	detail.text = "查看 S%d · %s    控制度 %.1f%%    储备 %.1f%%    四季预测 %s    %s\n" % [focus_id, SITES[focus_id-1], p.control_bps/100.0, p.reserve_bps/100.0, forecast, Brief.term(p.strategy)]
	detail.text += "自治提案 %+.1f%%   行政提案 %+.1f%%    联系意向 %s    直接邻邦 %s" % [p.proposal/100.0,p.administration/100.0,Brief.sites(p.links),Brief.sites(p.neighbors)]
	board.observe(state,focus_id)
	plans.refresh(state,focus_id,request.commands)
	if planning: sync_valley()
	landmark.observe(focus_id)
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

var page: VBoxContainer
var valley
var side: PanelContainer
var proposal_stack: VBoxContainer
var proposal_scroll: ScrollContainer
var open_plan: Button
var season: Button
var hud: HBoxContainer
var original: Node
var compact_card: CompactCard
var crisis_alert: CrisisWidget
var _detail_stamp: Array=[]
var _detail_target: String=""
var _detail_kind: String=""
var _detail_placement: Dictionary={}
var _navigation_clock:=0.0

func fold() -> void:
	plans.discard()
	side.hide()
	compact_card.close_detail()
	_detail_stamp=[]
	_detail_target=""
	_detail_kind=""
	open_plan.text = "季度提案 · 河务与百工"

func inspect_site(id: String) -> void:
	# Both a map click and the existing keyboard site-cycle select a place.
	# An already-open board may change its intent target, but a fresh
	# selection never auto-opens the board or creates a draft.
	if not planning or not is_visible_in_tree() or state.is_empty(): return
	var model:=CompactSummary.build(id,state,valley.map)
	if model.get("valid")!=true: return
	focus_polity(str(model.polity))
	if side.is_visible_in_tree():
		_frame_open_map_target(id)
		return
	_show_compact_map_detail(model)

func _show_compact_map_detail(model: Dictionary) -> void:
	var revision:=CompactSummary.identity(state)
	if model.get("valid")!=true or revision.is_empty(): return
	_detail_stamp=revision
	_detail_target=model.site
	_detail_kind=str(model.get("object_kind",""))
	compact_card.present(model,revision)
	# A real mouse selection focuses MapView (not a hidden toolbar) and
	# the next two native Tab presses enter the detail and proposal CTA.
	valley.focus_next=valley.get_path_to(compact_card.first_focus_target())
	_reflow_map_detail.call_deferred()

func _inspect_map_object(site: String,kind: String) -> void:
	if not planning or not is_visible_in_tree() or side.is_visible_in_tree():return
	var data:Dictionary={}
	match kind:
		"granary":data=CompactSummary.build_granary(site,state,valley.map)
		"irrigation":data=CompactSummary.build_irrigation(site,state,valley.map)
	if data.get("valid")!=true:return
	_show_compact_map_detail(data)

func _open_object_ledger(site:String,kind:String,revision:Array) -> void:
	if not planning or not is_visible_in_tree() or side.is_visible_in_tree() or revision!=CompactSummary.identity(state):
		compact_card.close_detail()
		return
	_inspect_map_object(site,kind)
	if compact_card.is_visible_in_tree():compact_card.first_focus_target().grab_focus()

func _frame_open_map_target(id: String) -> void:
	if valley.held or not valley.world.anchors.has(id): return
	var pane_edge: float=side.get_global_rect().position.x-valley.get_global_rect().position.x-24.0
	if valley.anchor_points.get(id,Vector2.ZERO).x > pane_edge:
		valley.desired_pan.x=clampf(valley.world.anchors[id].x,-42,42)

func _selected_site_key(id: int) -> String:
	var registry:=MapMembership.single_site_polities(state)
	for site in registry:
		if registry[site].get("id")==id: return site
	return ""

func _open_map_proposal(id: String, revision: Array = []) -> void:
	if not planning or not is_visible_in_tree(): return
	if not revision.is_empty() and revision!=CompactSummary.identity(state):
		compact_card.close_detail()
		return
	var model:=CompactSummary.build(id,state,valley.map)
	if model.get("valid")!=true: return
	var object_request:=not revision.is_empty() and revision==_detail_stamp and id==_detail_target
	if object_request and _detail_kind=="irrigation" and not WaterStudy.project(state).proposable:return
	focus_polity(str(model.polity))
	if object_request and _detail_kind in ["granary","irrigation"]:
		plans.switch_book(false)
		proposal_scroll.scroll_vertical=0
	compact_card.close_detail()
	side.show()
	_frame_open_map_target(id)
	open_plan.text="撤稿收起"

func _focus_map_site(id: String) -> void:
	if not valley.focus_site(id): return
	inspect_site(id)

func _map_attention_snapshot() -> Dictionary:
	if not planning or not is_visible_in_tree() or not is_instance_valid(valley) or side.is_visible_in_tree():
		return {}
	var model:=CrisisProjection.build(state)
	var revision:=CompactSummary.identity(state)
	if model.is_empty() or revision.is_empty(): return {}
	return {"model":model,"revision":revision}

func _refresh_map_attention() -> void:
	if not is_instance_valid(crisis_alert): return
	var record:=_map_attention_snapshot()
	crisis_alert.present(record.get("model",{}),record.get("revision",[]))

func _focus_map_crisis(site: String,issue: int,revision: Array) -> void:
	var record:=_map_attention_snapshot()
	if record.is_empty() or record.revision!=revision or record.model.site!=site or record.model.issue!=issue:
		_refresh_map_attention()
		return
	plans.switch_book(false)
	_focus_map_site(site)

func _reflow_map_detail() -> void:
	if not is_instance_valid(compact_card) or not compact_card.is_visible_in_tree(): return
	if _detail_stamp!=CompactSummary.identity(state):
		compact_card.close_detail()
		return
	if valley.held or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
	var hover:=get_viewport().gui_get_hovered_control()
	if is_instance_valid(hover) and (hover==compact_card or compact_card.is_ancestor_of(hover)): return
	var rects: Dictionary={}
	var origin: Vector2=valley.get_global_rect().position
	for id in valley.boxes:
		var mark: Rect2=valley.boxes[id].rect
		mark.position+=origin
		rects[id]=mark
	_detail_placement=CompactMapEdge.place(valley.get_global_rect(),compact_card.size,rects,_detail_target,compact_card.get_global_rect().position.y)
	if _detail_placement.get("top") is float:
		compact_card.offset_top=_detail_placement.top-get_global_rect().position.y

func show_valley() -> void:
	page.visible = not planning
	if planning and valley==null:
		var game = get_parent()
		valley = preload("res://view/map_view.gd").new()
		valley.name = "Valley"
		valley.focus_mode = Control.FOCUS_CLICK
		add_child(valley)
		valley.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		valley.setup(game.fixed_map,game.look,true)
		valley.restore_quality()
		valley.site_selected.connect(inspect_site)
		valley.object_selected.connect(_inspect_map_object)
		valley.blank.connect(fold)
		side = PanelContainer.new()
		add_child(side)
		side.set_anchors_preset(PRESET_RIGHT_WIDE)
		side.offset_left=-454
		side.offset_right=-14
		side.offset_top=72
		side.offset_bottom=-80
		side.add_theme_stylebox_override("panel",game.look.panel(Color("202820fa"),GOLD,6,12))
		proposal_stack=VBoxContainer.new()
		proposal_stack.add_theme_constant_override("separation",8)
		side.add_child(proposal_stack)
		proposal_scroll=ScrollContainer.new()
		proposal_scroll.name="ProposalScroll"
		proposal_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		proposal_scroll.follow_focus=true
		proposal_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
		proposal_stack.add_child(proposal_scroll)
		original=plans.get_parent()
		hud=row(self)
		hud.position=Vector2(16,14)
		season=button(hud,"",func(): _focus_map_site(_selected_site_key(int(state.player))))
		open_plan=button(hud,"季度提案 · 河务与百工",func():
			if side.visible: fold()
			else: _open_map_proposal(_selected_site_key(focus_id)))
		button(hud,"记下本局",func():
			record_run()
			valley.legend.text=status.text)
		button(hud,"原议事桌",toggle_plans)
		button(hud,"退出",dismissed.emit)
		for b in hud.get_children():
			b.add_theme_stylebox_override("normal",game.look.panel(Color("28271ef5"),Color("b49056"),4,10))
			b.add_theme_color_override("font_color",GOLD)
		compact_card=CompactCard.new()
		add_child(compact_card)
		compact_card.proposal_requested.connect(_open_map_proposal)
		compact_card.object_requested.connect(_open_object_ledger)
		compact_card.dismissed.connect(func(): valley.focus_next=NodePath())
		# Own the Control only when this optional map view is mounted.
		# A session that never enters the panorama creates no orphan RID.
		crisis_alert=CrisisWidget.new()
		add_child(crisis_alert)
		crisis_alert.focus_requested.connect(_focus_map_crisis)
		side.visibility_changed.connect(_refresh_map_attention)
		install_books()
		fold()
	if valley==null: return
	valley.visible=planning
	hud.visible=planning
	shelves.visible=planning
	if not planning and active_book!=null:active_book.dismiss()
	if planning:
		if plans.get_parent()==original:
			plans.reparent(proposal_scroll,false)
			plans.mount_action_footer(proposal_stack)
			plans.size_flags_horizontal=SIZE_EXPAND_FILL
			fold()
		sync_valley()
	else:
		fold()
		if plans.get_parent()!=original:
			plans.mount_action_footer()
			plans.reparent(original,false)
	if not planning or not crisis_alert.visible: _refresh_map_attention()

func sync_valley() -> void:
	if valley==null: return
	var registry:=MapMembership.single_site_polities(state)
	var own:=_selected_site_key(int(state.player))
	var home:Dictionary=registry.get(own,{})
	if home.is_empty():
		season.text="河谷公议  /  Q%d  ·  本方归属暂不可核  |  隔离试验"%state.quarter
	else:
		season.text="河谷公议   ◆   Q%d    %s   ·   %s    治理 %d    |   隔离试验"%[state.quarter,SITES[int(state.player)-1],MapMembership.short_observation(home),home.effort]
	valley.motion=get_parent().motion
	valley.council=state
	valley.chosen=_selected_site_key(focus_id)
	var frame:Dictionary=get_parent().world_frame.duplicate(true)
	frame.last_completed_quarter=state.quarter
	for site in frame.settlements:
		if not registry.has(site.id):
			site.population="0" # Label priority fallback only; the caption remains UNKNOWN.
			continue
		var h:Dictionary=registry[site.id]
		var count:Variant=MapMembership._integer(h.get("population"))
		site.population=str(count if count!=null else 0)
	valley.apply_frame(frame)
	valley.set_mode(valley.mode)

func _process(delta:float) -> void:
	if not planning or not visible or valley==null or active_book!=null: return
	_navigation_clock+=delta
	if _navigation_clock>=.10:
		_navigation_clock=0.0
		_refresh_map_attention()
		_reflow_map_detail()
	var dir:=Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	if dir!=Vector2.ZERO:
		valley.desired_pan=(valley.desired_pan+dir.normalized()*delta*valley.zoom*0.65).clamp(Vector2(-42,-34),Vector2(42,34))

# The modal layer blocks mouse, keyboard map scrolling and the old desk while a
# book is open. Only the draft callback below can reach the planning interface.
var active_book:Control
var desk_shade:ColorRect
var bindings:Dictionary={}
var standing:Control
var shelves:VBoxContainer
var rich_relief:=true

func install_books()->void:
	shelves=VBoxContainer.new()
	shelves.name="RiverBooks"
	add_child(shelves)
	shelves.position=Vector2(14,102)
	shelves.add_theme_constant_override("separation",6)
	for entry in [["Economy","民生","粮食、人口、地域与劳作    E"],["Store","公仓","地方公仓 · 四轮隔离试验    C"],["History","纪事","文明目标与年代记    J"],["Epoch","纪元","河谷诸世 · 32 季独立推演    Y"],["Relief","地貌","切换新旧地貌材质与林丛    V"],["Quality","画质","仅调三维渲染 · 自适应、轻量、省电、原生    F6"]]:
		var b:=button(shelves,entry[1],show_book.bind(entry[0]),entry[2])
		b.name="Open"+entry[0]
		b.custom_minimum_size=Vector2(49,44)
		b.add_theme_font_override("font",get_parent().look.font("title"))
		b.add_theme_font_size_override("font_size",15)
		b.add_theme_color_override("font_color",GOLD)
	desk_shade=ColorRect.new()
	desk_shade.name="DeskCurtain"
	desk_shade.color=Color("0815109a")
	add_child(desk_shade)
	desk_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	desk_shade.hide()

func show_book(key:String)->void:
	if not planning or not is_visible_in_tree() or state.is_empty() or active_book!=null:return
	if key=="Quality":
		valley.quality((valley.profile+1)%valley.PROFILES.size())
		var caption:String="三维画质 · "+valley.PROFILES[valley.profile]
		if not valley.save_quality():caption+="（仅本次）"
		valley.legend.text=caption
		shelves.get_node("OpenQuality").tooltip_text=caption+"  ·  F6 切换"
		return
	if key=="Relief":
		rich_relief=not rich_relief
		valley.world.set_relief(rich_relief)
		valley.scene_dirty=true
		valley.legend.text="雨后河谷 · 地貌示意" if rich_relief else "原版地貌 · 示意"
		return
	var paths:={"Economy":"valley_accounts","Store":"local_store","History":"chronicle_desk","Epoch":"epoch_desk"}
	if not paths.has(key):return
	if not bindings.has(key):
		var script:=load("res://view/%s.gd"%paths[key])
		if script==null:return
		var widget:Control=script.new()
		desk_shade.add_child(widget)
		bindings[key]=widget
		widget.visibility_changed.connect(_book_visibility.bind(widget))
		if key=="Economy":widget.draft_requested.connect(_labor_draft)
	desk_shade.color=Color("08151045") if key=="Epoch" else Color("0815109a")
	standing=get_viewport().gui_get_focus_owner()
	active_book=bindings[key]
	desk_shade.show()
	active_book.present(state)

func _book_visibility(widget:Control)->void:
	if widget!=active_book or widget.visible:return
	active_book=null
	desk_shade.hide()
	if is_instance_valid(standing) and standing.is_visible_in_tree():standing.grab_focus()
	elif valley.is_visible_in_tree():valley.grab_focus()
	standing=null

func _labor_draft(stamp:String,k:int,bps:int)->void:
	if active_book==null or active_book!=bindings.get("Economy") or state.hash!=stamp or not planning:return
	if state.paused or state.quarter>=state.outcome.end_q or k<0 or k>=6 or bps<100 or bps>8000:return
	if not plans.draft.is_empty():
		active_book.footer.text="已有草案。请先回提案板撤稿，再拟劳作意向。"
		return
	active_book.dismiss()
	_open_map_proposal(_selected_site_key(int(state.player)))
	plans.switch_book(true)
	plans.draft={"title":"%s %.2f%% · 1 点"%[Docket.LABOR[k],bps/100.0],"action":"labor_"+Docket.LABOR_IDS[k],"value":bps,
		"extra":{},"q":int(state.quarter)+1,"effect":"仅重排议事意向，不调拨人力。","basis":state.hash,
		"actor":int(state.player),"target":int(state.player),"fee":1,"before_vote":mini(int(state.parameters.effort.cap),int(state.polities[int(state.player)-1].effort+state.parameters.effort.per_quarter))}
	plans.update_preview()
	plans.apply.grab_focus()
