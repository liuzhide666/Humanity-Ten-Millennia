extends Control

const Appearance := preload("res://view/appearance.gd")
const Session := preload("res://view/session.gd")
const MapView := preload("res://view/map_view.gd")
const Chart := preload("res://view/chart.gd")
const TimeScale := preload("res://view/time_scale_control.gd")
const SEASONS := ["春","夏","秋","冬"]
const SEASON_ICONS := ["spring","summer","autumn","winter"]
const LABOR := ["农业","采集","工艺","建设","公共事务","知识"]
const DIMENSIONS := ["C  集中","P  参与","A  行政","R  再分配","U  地方自治"]

var look := Appearance.new()
var model: Node
var drawer=preload("res://view/vault_panel.gd").new()
var store_button: Button
var map_view: Control
var fixed_map: Dictionary
var world_frame: Dictionary = {}
var selected := "101"
var stats: Dictionary = {}
var label_tokens: Array = []
var tab_views: Array[Control] = []
var tab_buttons: Array[Button] = []
var button_step: Button
var button_reserve: Button
var button_year: Button
var button_horizon: Button
var button_pause: Button
var population: Button
var grain: Button
var date: Label
var seasoning: TextureRect
var title_site: Label
var terrain: Label
var civic: Label
var portrait: TextureRect
var policy: Label
var receipt_text: Label
var alerts: Label
var recent_panel: Control
var journal_chart: Control
var age_chart: Control
var age_summary: Label
var journal_summary: Label
var header_status: Label
var site_picker: OptionButton
var backdrop: ColorRect
var panels: Dictionary = {}
var shift_chips: Array[ProgressBar] = []
var pending_policy := false
var motion := true
var audio := preload("res://view/audio_director.gd").new()
var lab := preload("res://view/proto_overlay_panel.gd").new()
var v2_desk := preload("res://view/v2_millennia_desk.gd").new()
var metric_tip := preload("res://view/locked_tooltip.gd").new()
var process_ms: Array[float] = []
var cursor_count := 0
var usage_bars := {}
var sound_key: Button
var cue_player: AudioStreamPlayer
var _smoke_fast_mode := false

func cue(key: String) -> void:
	audio.play_ui_sfx({"tap":"click_002","choose":"switch_002","done":"confirmation_002","error":"error_001"}[key])

var main_map_visible:=true
func _map_visibility()->void:
	if lab.visible or v2_desk.visible:
		main_map_visible=map_view.visible if not (lab.visible and v2_desk.visible) else main_map_visible
		map_view.hide()
	else:
		map_view.visible=main_map_visible
		map_view.scene_dirty=true

func _toggle_v2_desk() -> void:
	if drawer.visible or save_wait:
		return
	if v2_desk.visible:
		v2_desk.hide()
		return
	stop_clock()
	metric_tip.unlock_and_hide()
	if lab.visible:
		lab.hide()
	if v2_desk.snap.is_empty():
		v2_desk.open_world("2026120601")
	v2_desk.show()

func _toggle_proto() -> void:
	if drawer.visible or save_wait:
		return
	if lab.visible:
		lab.hide()
		return
	stop_clock()
	metric_tip.unlock_and_hide()
	lab.enter()

func _enter_granary() -> void:
	if drawer.visible or save_wait:
		return
	stop_clock()
	metric_tip.unlock_and_hide()
	lab.enter(2)
	if lab.state.get("quarter")==306: lab.toggle_plans()

func _show_metric(food: bool) -> void:
	if world_frame.is_empty() or lab.visible or landing.visible or drawer.visible:
		return
	var target := grain if food else population
	var causes: Array = model.ledger_components(food)
	var summary := ("库存 %s 克" % world_frame.grain_g if food else target.text) + " · 点击查看六聚落"
	metric_tip.show_metric("全域季末台账 · 第 %d 季" % model.version, summary, causes, target.position + target.get_parent().global_position + Vector2(0,target.size.y))

func _gauge(parent: Control, key: String) -> void:
	var meter:=ProgressBar.new()
	meter.custom_minimum_size.y=6
	meter.show_percentage=false
	meter.add_theme_stylebox_override("background",look.panel(look.color(0),look.color(0),2))
	meter.add_theme_stylebox_override("fill",look.panel(Color("#9fc8af") if key=="land" else Color("#e1bd77"),Color("#00000000"),2))
	meter.tooltip_text="仓容使用比例，超过容量时显示满格" if key=="storage" else "已耕面积占可耕地比例"
	parent.add_child(meter)
	usage_bars[key]=meter

func _ready() -> void:
	var user_args := OS.get_cmdline_user_args()
	var has_qa_export := "--htm-qa-export" in user_args
	var has_smoke_fast := "--htm-smoke-fast" in user_args
	_smoke_fast_mode = has_smoke_fast
	if not OS.has_feature("editor") and not has_qa_export and not has_smoke_fast:
		var raw_args := OS.get_cmdline_args()
		if "--script" in raw_args or "-s" in raw_args:
			printerr("ERROR: Exported release binary does not execute bare --script probes (would hang preview loop). Use `-- --htm-smoke-fast` or `-- --htm-qa-export`.")
			for node in [drawer, audio, lab, v2_desk, metric_tip]:
				if is_instance_valid(node):
					node.free()
			get_tree().quit(2)
			return
	fixed_map = JSON.parse_string(FileAccess.get_file_as_string("res://data/map_static.json"))
	if fixed_map.get("protocol") != "MAP-STATIC-DATA-V1" or fixed_map.get("source") != "ILLUSTRATIVE_LAYOUT":
		push_error("地图表现数据协议不匹配")
		return
	theme = look.make_theme()
	add_child(audio)
	cue_player = audio.sfx_player
	if not has_smoke_fast:
		audio.set_season_music(0)
		audio.play_biome_ambience("amb_river")
	_build()
	add_child(metric_tip)
	for target in [population,grain]:
		target.tooltip_text = ""
		target.mouse_entered.connect(_show_metric.bind(target == grain))
		target.mouse_exited.connect(func():
			if not metric_tip.is_locked: metric_tip.unlock_and_hide())
	_welcome()
	add_child(lab)
	lab.visibility_changed.connect(_map_visibility)
	lab.dismissed.connect(_toggle_proto)
	lab.guardrail.connect(func(): audio.play_alert_deduped("proto-pause"))
	lab.decision_feedback.connect(func(applied: bool): cue("done" if applied else "error"))
	add_child(v2_desk)
	v2_desk.visibility_changed.connect(_map_visibility)
	v2_desk.epoch_changed.connect(func(slot: String): audio.set_epoch_music(slot))
	v2_desk.sfx_requested.connect(func(cue_name: String): audio.play_custom_cue(cue_name))
	add_child(drawer)
	drawer.setup(self)
	model = Session.new()
	model.snapshot_ready.connect(_frame)
	model.journal_ready.connect(_journal)
	model.receipt_ready.connect(_receipt)
	model.failure.connect(_failure)
	add_child(model)
	if not model.open("2026120601"):
		_failure("原生桥未加载。请从候选构建目录运行。")
		_controls(false)
	else:
		_journal()
	if has_smoke_fast:
		landing.hide()
		_run_smoke_fast.call_deferred()
	elif has_qa_export:
		landing.hide()
		var probe := preload("res://qa/package_probe.gd").new()
		add_child(probe)
		probe.run.call_deferred(self)

func _run_smoke_fast() -> void:
	var errors: Array[String] = []
	var t0 := Time.get_ticks_msec()
	var checks := {}
	var has_world := ClassDB.class_exists("HtmWorld")
	checks["htm_world"] = has_world
	if not has_world:
		errors.append("HtmWorld missing")

	var welcome_node := find_child("WelcomeV2Millennia", true, false)
	checks["welcome_v2_millennia"] = welcome_node != null
	if welcome_node == null:
		errors.append("WelcomeV2Millennia node missing")

	var relief_pieces: Array[String] = [
		"stilt_granary", "pottery_kiln", "irrigation_weir", "palisade_tower",
		"rammed_earth_wall", "neolithic_pit_hut", "jade_altar_terrace", "stone_quay_dock",
		"reed_river_boat", "copper_foundry", "standing_stone_dial", "liangzhu_jade_altar",
	]
	var reliefs_ok := 0
	for piece in relief_pieces:
		var rp: String = "res://assets/packs/map_reliefs/" + piece + ".png"
		if ResourceLoader.exists(rp) and load(rp) is Texture2D:
			reliefs_ok += 1
		else:
			errors.append("missing relief texture: " + rp)
	checks["reliefs_loaded"] = reliefs_ok
	if FileAccess.file_exists("res://assets/packs/map_reliefs/ziggurat_temple.png"):
		errors.append("stale ziggurat_temple.png still present")

	var glb_ok := 0
	var manifest_path := "res://assets/packs/v3_models/models_manifest.json"
	if not FileAccess.file_exists(manifest_path):
		errors.append("missing models_manifest.json")
	else:
		var mdata = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		if not mdata is Dictionary or str(mdata.get("schema", "")) != "htm-v3-models-2":
			errors.append("models_manifest.json schema != htm-v3-models-2")
		else:
			var mlist: Array = mdata.get("models", [])
			if mlist.size() != 12:
				errors.append("expected 12 GLB models, got %d" % mlist.size())
			for entry in mlist:
				var gp := "res://assets/packs/v3_models/" + str(entry.get("file", ""))
				if not gp.ends_with(".glb") or not ResourceLoader.exists(gp):
					errors.append("missing GLB resource: " + gp)
					continue
				var ps := ResourceLoader.load(gp) as PackedScene
				if ps == null:
					errors.append("GLB did not load as PackedScene: " + gp)
					continue
				var inst := ps.instantiate()
				var found_mesh := inst is MeshInstance3D or not inst.find_children("*", "MeshInstance3D", true, false).is_empty()
				inst.free()
				if found_mesh:
					glb_ok += 1
				else:
					errors.append("GLB missing MeshInstance3D: " + gp)
	checks["glbs_loaded"] = glb_ok
	for forbidden in [
		"res://assets/packs/v3_models/ziggurat_temple.glb",
		"res://assets/packs/v3_models/ziggurat_temple.obj",
		"res://assets/packs/v3_models/stage1_materials.mtl",
	]:
		if FileAccess.file_exists(forbidden):
			errors.append("legacy asset leaked into export: " + forbidden)

	var save_resume_ok := false
	var residual_count := 0
	var digest_before := ""
	var digest_after := ""
	if has_world:
		var bridge = ClassDB.instantiate("HtmWorld")
		var open_snap = JSON.parse_string(bridge.call("v2_causal_open", "600001"))
		if not open_snap is Dictionary or not open_snap.get("ok", false) or open_snap.get("nodes", []).size() != 64:
			errors.append("v2_causal_open failed or nodes != 64")
		else:
			var step_snap = JSON.parse_string(bridge.call("v2_causal_step", 4))
			if not step_snap is Dictionary or not step_snap.get("ok", false):
				errors.append("v2_causal_step(4) failed")
			else:
				if int(step_snap.get("pop_err", 1)) != 0 or int(step_snap.get("grain_err_g", 1)) != 0:
					errors.append("conservation err after 4q: pop=%s grain=%s" % [str(step_snap.get("pop_err")), str(step_snap.get("grain_err_g"))])
				var fb: Dictionary = step_snap.get("food_book", {})
				if fb.size() != 64:
					errors.append("expected 64 food_book entries, got %d" % fb.size())
				for k in fb:
					var b: Dictionary = fb[k]
					if b.has("opening") and b.has("closing"):
						var lhs := int(b.get("opening", 0)) + int(b.get("aid_in", 0)) - int(b.get("aid_out", 0)) + int(b.get("freight_in", 0)) - int(b.get("freight_out", 0)) + int(b.get("edict", 0)) + int(b.get("production", 0)) - int(b.get("estate", 0)) - int(b.get("eaten", 0)) - int(b.get("spoiled", 0))
						if lhs != int(b.get("closing", 0)):
							residual_count += 1
					else:
						residual_count += 1
						errors.append("food_book entry %s missing opening/closing" % str(k))
				if residual_count > 0:
					errors.append("food_book 8-phase residual count=%d" % residual_count)
				digest_before = str(step_snap.get("digest_v2", ""))
				var save_res = JSON.parse_string(bridge.call("v2_causal_save", 0))
				if not save_res is Dictionary or not save_res.get("ok", false):
					errors.append("v2_causal_save(0) failed: " + str(save_res))
				else:
					var load_res = JSON.parse_string(bridge.call("v2_causal_load", 0))
					var resume_res = JSON.parse_string(bridge.call("v2_causal_resume", 0))
					digest_after = str(resume_res.get("digest_v2", "")) if resume_res is Dictionary else ""
					var load_digest := str(load_res.get("digest_v2", "")) if load_res is Dictionary else ""
					if load_res is Dictionary and load_res.get("ok", false) and resume_res is Dictionary and resume_res.get("ok", false) and not digest_before.is_empty() and digest_before == load_digest and digest_before == digest_after:
						save_resume_ok = true
					else:
						errors.append("v2_causal save/load/resume digest mismatch")
	checks["food_book_residual_sites"] = residual_count
	checks["save_load_resume_ok"] = save_resume_ok
	var elapsed_ms := Time.get_ticks_msec() - t0
	var ok := errors.is_empty()
	var payload := {
		"mode": "smoke-fast",
		"pass": ok,
		"elapsed_ms": elapsed_ms,
		"checks": checks,
		"errors": errors,
		"is_editor": OS.has_feature("editor"),
		"platform": OS.get_name(),
	}
	print(JSON.stringify(payload))
	drain_and_quit(0 if ok else 1)

func _build() -> void:
	backdrop = ColorRect.new()
	backdrop.color = look.color(0)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	map_view = MapView.new()
	map_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_view.custom_minimum_size = Vector2(450,390)
	add_child(map_view)
	map_view.setup(fixed_map,look)
	map_view.site_selected.connect(_select)
	map_view.camera_changed.connect(func():
		cursor_count += 1
		audio.set_ambience_distance((map_view.zoom - 33.0) / 59.0))
	map_view.blank.connect(close_sheet)
	var resources=dock(0,0,18,16)
	hot(resources,"compass","河谷全景 · Home",map_view.reset_camera)
	population=hot(resources,"people","全域人口 · 查看六聚落",accounts.bind(0))
	grain=hot(resources,"grain","全域谷物 · 查看粮仓",accounts.bind(1))
	hot(resources,"granary","全域公共储备 · 四季",accounts.bind(1))
	var controls=dock(1,0,-564,16)
	seasoning=_icon(controls,"spring",24)
	date=_label(controls,"第 1 年 · 春",17,3,"title")
	date.custom_minimum_size.x=124
	button_pause=hot(controls,"run","播放或暂停 · 空格",_pause)
	button_step=hot(controls,"step","推进一季",_advance.bind(1))
	button_year=_button(controls,"一年","",_advance.bind(4),54)
	button_year.tooltip_text="推进四季"
	var side := sheet(1,0,-374,87,356,690)
	side.anchor_bottom=1
	side.offset_bottom=-88
	detail_sheet=side
	side.custom_minimum_size.x = 354
	var side_track := VBoxContainer.new()
	side_track.add_theme_constant_override("separation",7)
	side.add_child(side_track)
	var site_row := HBoxContainer.new()
	site_row.add_theme_constant_override("separation",9)
	side_track.add_child(site_row)
	portrait = _icon(site_row,"society-4",39)
	var description := VBoxContainer.new()
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	site_row.add_child(description)
	title_site = _label(description,"河湾",27,3,"title")
	terrain = _label(description,"流域聚落",12,4)
	site_picker = OptionButton.new()
	site_picker.custom_minimum_size.x = 99
	for location: Dictionary in fixed_map.sites:
		site_picker.add_item(str(location.label))
	site_picker.item_selected.connect(func(i: int): _select(fixed_map.sites[i].id))
	site_row.add_child(site_picker)
	hot(site_row,"minus","收起 · Esc",close_sheet)
	civic = _label(side_track,"—",13,6)
	_separator(side_track)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation",5)
	side_track.add_child(tabs)
	var sections := ["概要","人口","生产","制度"]
	for i: int in range(sections.size()):
		var tab := _button(tabs,sections[i],"",_tab.bind(i),74)
		tab.toggle_mode = true
		tab_buttons.append(tab)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side_track.add_child(scroll)
	var notebook := VBoxContainer.new()
	notebook.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(notebook)
	for _name: String in sections:
		var group := VBoxContainer.new()
		group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		group.add_theme_constant_override("separation",8)
		notebook.add_child(group)
		tab_views.append(group)
	_make_overview(tab_views[0])
	_make_population(tab_views[1])
	_make_production(tab_views[2])
	_make_society(tab_views[3])
	_tab(0)
	_separator(side_track)
	book=sheet(0,0,82,94,388,495)
	var list:=VBoxContainer.new()
	book.add_child(list)
	var heading:=HBoxContainer.new()
	list.add_child(heading)
	section_name=_label(heading,"流域总账",22,6,"title")
	section_name.size_flags_horizontal=SIZE_EXPAND_FILL
	hot(heading,"minus","收起 · Esc",close_sheet)
	total_line=_label(list,"",14,3)
	total_line.custom_minimum_size.y=54
	for place in fixed_map.sites:
		var entry=_button(list,"","",_select.bind(place.id),340)
		entry.tooltip_text="查看聚落 · "+place.label
		lines[place.id]=entry
	_separator(list)
	_label(list,"全域政策  ·  影响全部六个聚落  ·  持续四季",14,6)
	var policy_row := HBoxContainer.new()
	list.add_child(policy_row)
	policy = _label(policy_row,"全域公共储备",13,4)
	policy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button_reserve = _button(policy_row,"调整储备","granary",_toggle_reserve,124)
	receipt_text = _label(list,"可提交持续四季度的全域政策",11,4)
	receipt_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	recent_panel=sheet(0,1,20,-292,950,204)
	recent_panel.anchor_right=1
	recent_panel.offset_right=-20
	var archive := VBoxContainer.new()
	recent_panel.add_child(archive)
	var archive_header := HBoxContainer.new()
	archive.add_child(archive_header)
	journal_summary = _label(archive_header,"季度历史",14,3,"title")
	journal_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in 3:
		_button(archive_header,["人口","谷物","迁移"][i],"",chart_mode.bind(i),62)
	hot(archive_header,"minus","关闭 · H",_history)
	_button(archive_header,"导出原始日志","export",_export,145)
	journal_chart = Chart.new()
	journal_chart.appearance = look
	journal_chart.custom_minimum_size.y = 116
	archive.add_child(journal_chart)
	recent_panel.hide()

	speed = OptionButton.new()
	for rate in [1,4,12]:
		speed.add_item("%d×" % rate)
	speed.tooltip_text="连续播放目标速度 · 每秒 1 / 4 / 12 季"
	speed.custom_minimum_size.x=72
	controls.add_child(speed)
	var gran_picker := OptionButton.new()
	for entry in TimeScale.MODES:
		gran_picker.add_item(entry["short"], entry["id"])
	gran_picker.tooltip_text = "手动切换时间推进粒度（逐季/按年/五年/十年）"
	gran_picker.custom_minimum_size.x = 76
	gran_picker.item_selected.connect(func(idx: int):
		var gid := gran_picker.get_item_id(idx)
		set_meta("granularity_id", gid)
		var q := int(model.version) if model != null and model.version >= 0 else 0
		date.text = TimeScale.format_calendar_zh(q, gid))
	set_meta("granularity_id", 0)
	controls.add_child(gran_picker)
	var foot=dock(1,1,-284,-70)
	hot(foot,"layers","六聚落名册",accounts.bind(0))
	hot(foot,"chronicle","历史 · H",_history)
	store_button=hot(foot,"save","测试候选存档说明 · F5",drawer.display_slots)
	hot(foot,"info","游玩指南",guide)
	hot(foot,"contrast","设置与快进 · Esc",settings)
	var rail:=VBoxContainer.new()
	rail.position=Vector2(18,132)
	add_child(rail)
	for i in 4:
		hot(rail,["granary","people","tools","institution"][i],["聚落概要","人口结构","生产资源","制度组织"][i],inspect_tab.bind(i))
	options=sheet(1,1,-328,-452,310,370)
	var menu:=VBoxContainer.new()
	options.add_child(menu)
	_label(menu,"河谷纪年   /   设置",20,6,"title")
	var utility:=HBoxContainer.new()
	menu.add_child(utility)
	hot(utility,"contrast","高对比",_switch_contrast)
	sound_key=hot(utility,"audio_off" if audio.is_muted("Master") else "audio_on","声音 · M",_switch_audio)
	hot(utility,"spring","地图动画",_switch_motion)
	hot(utility,"focus","全屏 · F11",_switch_fullscreen)
	var mixer:=HBoxContainer.new()
	menu.add_child(mixer)
	var channel:=OptionButton.new()
	for bus in ["总音量","音乐","环境","界面","警报"]:
		channel.add_item(bus)
	mixer.add_child(channel)
	var volume:=HSlider.new()
	volume.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	volume.value=audio.get_volume("Master")
	channel.item_selected.connect(func(i): volume.set_value_no_signal(audio.get_volume(audio.BUSES[i])))
	volume.value_changed.connect(func(v): audio.set_volume(audio.BUSES[channel.selected],v))
	mixer.add_child(volume)
	var mute := CheckButton.new()
	mute.text = "静音"
	mute.button_pressed = audio.is_muted("Master")
	mixer.add_child(mute)
	channel.item_selected.connect(func(i): mute.set_pressed_no_signal(audio.is_muted(audio.BUSES[i])))
	mute.toggled.connect(func(value):
		audio.set_muted(audio.BUSES[channel.selected],value)
		sound_key.icon = look.icon("audio_off" if audio.is_muted("Master") else "audio_on"))
	mute.name = "MuteChannel"
	channel.name = "BusChannel"
	var arrangement:=OptionButton.new()
	arrangement.name="RiverMusic"
	var choices=["seasonal","original","sparse","dense"]
	for title in ["春夏配乐 · 随季节","春夏配乐 · 晨雾","春夏配乐 · 疏奏","春夏配乐 · 合奏"]:
		arrangement.add_item(title)
	arrangement.select(choices.find(audio.river_arrangement))
	arrangement.item_selected.connect(func(i):audio.set_river_arrangement(choices[i]))
	menu.add_child(arrangement)
	var timeline:=ProgressBar.new()
	timeline.name="Horizon"
	timeline.max_value=2000
	timeline.show_percentage=false
	timeline.custom_minimum_size.y=6
	menu.add_child(timeline)
	button_horizon=_button(menu,"快进至第 2000 季","run",_fast,160)
	_button(menu,"返回河谷","",close_sheet,160)
	_button(menu,"退出游戏","",ask_exit,160)
	header_status=_label(self,"",14,3)
	header_status.position=Vector2(0,20)
	header_status.add_theme_stylebox_override("normal",look.panel(Color("#14211fe6"),look.color(5),5,8))
	header_status.hide()
	header_status.mouse_filter=MOUSE_FILTER_IGNORE
	notice=_button(self,"","alert",accounts.bind(1),130)
	notice.position=Vector2(18,82)
	notice.hide()
	notice.tooltip_text="库存超出仓容 · 查看全部六聚落"
	journal_chart.mouse_filter=MOUSE_FILTER_STOP
	stats.coverage.tooltip_text="季度末库存 ÷ 上季消费量，仅作估算"
	stats.coverage.mouse_filter=MOUSE_FILTER_STOP

var detail_sheet:PanelContainer
var book:PanelContainer
var options:PanelContainer
var lines:={}
var section_name:Label
var total_line:Label
var account:=0
var series:=0
var until:=0
var notice:Button

func hot(parent:Control,key:String,hint:String,action:Callable)->Button:
	var b=_button(parent,"",key,action,42)
	b.tooltip_text=hint
	b.custom_minimum_size.y=42
	b.add_theme_constant_override("icon_max_width",22)
	b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER if key not in ["people","grain","run"] else HORIZONTAL_ALIGNMENT_LEFT
	return b

func sheet(ax:int,ay:int,x:int,y:int,w:int,h:int)->PanelContainer:
	var panel=_panel(self,look.color(1),12)
	panel.set_anchors_preset(PRESET_TOP_LEFT)
	panel.anchor_left=ax
	panel.anchor_right=ax
	panel.anchor_top=ay
	panel.anchor_bottom=ay
	panel.offset_left=x
	panel.offset_top=y
	panel.offset_right=x+w
	panel.offset_bottom=y+h
	var weave:=TextureRect.new()
	weave.texture=preload("res://assets/packs/panorama/rough_linen.jpg") if w>1 else preload("res://assets/packs/panorama/dark_wooden_planks.jpg")
	weave.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	weave.stretch_mode=TextureRect.STRETCH_TILE
	weave.mouse_filter=MOUSE_FILTER_IGNORE
	weave.modulate=Color(1,0.88,0.67,0.13)
	panel.add_child(weave)
	panel.hide()
	return panel

func dock(ax:int,ay:int,x:int,y:int)->HBoxContainer:
	var panel=sheet(ax,ay,x,y,1,1)
	panel.add_theme_stylebox_override("panel",look.panel(Color("#101e20f5"),Color("#ba9865"),9,6))
	panel.show()
	var row:=HBoxContainer.new()
	panel.add_child(row)
	return row

func close_sheet():
	if notice!=null: notice.visible=not notice.text.is_empty() and notice.text!="超仓 0 处"
	for box in [book,options,recent_panel,detail_sheet]:
		box.hide()

func settings():
	var open:=not options.visible
	close_sheet()
	options.visible=open

func inspect_tab(n:int):
	_select(selected)
	_tab(n)

func chart_mode(n:int):
	series=n
	_journal()

func accounts(n:int):
	close_sheet()
	account=n
	book.show()
	notice.hide()
	refresh_book()

func refresh_book():
	if not book.visible: return
	section_name.text=["六聚落  ·  人口","河谷粮仓  ·  存量"][account]
	total_line.text="初始状态  ·  暂无季度收支"
	if model.version>0 and model.quarters.size()==model.version:
		var t:Dictionary=model.quarters.back().ledgers
		total_line.text="第 %d 季结算\n"%model.version+("出生 %s 人    死亡 %s 人    迁移 %s 人"%[t.births,t.deaths,t.migrations] if account==0 else "产出 %.1f    消费 %.1f    损耗 %.1f 吨"%[float(t.produced_g)/1e6,float(t.consumed_g)/1e6,float(t.spoiled_g)/1e6])
	for site in world_frame.settlements:
		var label:String=map_view.sites[site.id].label
		lines[site.id].text=label+"     "+("%s 人"%site.population if account==0 else "%.2f 吨    /    仓容 %.2f 吨"%[float(site.stocks.grain_g)/1e6,float(site.stocks.granary_capacity_g)/1e6])

func notify_player(msg:String):
	header_status.text=msg
	until=Time.get_ticks_msec()+3600

func _make_overview(root: VBoxContainer) -> void:
	_section(root,"存量 · 已提交状态")
	_row(root,"people","人口","p")
	_row(root,"grain","谷物","grain")
	_row(root,"granary","仓容 / 利用率","storage")
	_gauge(root,"storage")
	_row(root,"field","耕地 / 可耕地","land")
	_gauge(root,"land")
	_row(root,"forest","森林","forest")
	_section(root,"营养与季度账户")
	_row(root,"food","人均日热量","energy")
	_row(root,"climate","气候系数","weather")
	_row(root,"grain","谷物估计覆盖期","coverage")
	_row(root,"layers","全域稀缺指数","index")
	_row(root,"build","产出 / 消费 / 损耗","flows")
	alerts = _label(root,"",12,7)
	alerts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var note := _label(root,"地形与建筑是表现代理。覆盖期以最近已提交季度的谷物消费量推算。",11,4)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _make_population(root: VBoxContainer) -> void:
	_section(root,"年龄分布 · 400 个季度年龄槽")
	age_chart = Chart.new()
	age_chart.appearance = look
	age_chart.custom_minimum_size.y = 162
	root.add_child(age_chart)
	age_summary = _label(root,"—",12,4)
	age_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_row(root,"people","当季出生 / 死亡","births")
	_row(root,"migration","全域当季迁徙人数","migration")
	var note := _label(root,"每柱聚合五年，末年龄槽为开放槽。地图线仅显示当季真实迁徙。",11,4)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _make_production(root: VBoxContainer) -> void:
	_section(root,"资源账户")
	_row(root,"wood","木材","timber")
	_row(root,"stone","石材 / 矿藏","stone")
	_row(root,"tools","工具","tools")
	_row(root,"field","作物生物量","crop")
	_section(root,"下一季目标 / 上一季实际工人当量")
	for i: int in range(LABOR.size()):
		_row(root,"labor",LABOR[i],"labor%d" % i)
	_row(root,"works","建设 / 伐木 / 采石","build")
	_row(root,"granary","当季新增仓容","added")

func _make_society(root: VBoxContainer) -> void:
	_section(root,"制度组织 · 冻结原型")
	_row(root,"institution","原型","class")
	for i: int in range(DIMENSIONS.size()):
		_row(root,"institution",DIMENSIONS[i],"dimension%d" % i)
		var item := ProgressBar.new()
		item.set_value_no_signal(0.0)
		item.max_value = 1.0
		item.step = 0.0
		item.show_percentage = false
		item.custom_minimum_size.y = 5
		item.add_theme_stylebox_override("background",look.panel(look.color(0),look.color(2),2))
		item.add_theme_stylebox_override("fill",look.panel(look.color(6).darkened(0.33),look.color(5),2))
		root.add_child(item)
		shift_chips.append(item)
	_row(root,"knowledge","知识存量","knowledge")
	var note := _label(root,"分类来自模型判定顺序。颜色区分类别，条形显示各维度。",11,4)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _adopt(candidate:Object,details:Dictionary)->bool:
	stop_clock()
	var fresh=Session.new()
	if not fresh.attach(candidate,int(details.command_id)) or fresh.version!=int(details.tick):
		fresh.free()
		return false
	var old=model
	old.set_process(false)
	model=fresh
	model.snapshot_ready.connect(_frame)
	model.journal_ready.connect(_journal)
	model.receipt_ready.connect(_receipt)
	model.failure.connect(_failure)
	add_child(model)
	metric_tip.unlock_and_hide()
	old.queue_free()
	landing.hide()
	close_sheet()
	pending_policy=false
	receipt_text.text="正在恢复历史" if model.command_id>0 else "暂无政策回执"
	_frame(model.snapshot)
	_journal()
	return true

func _frame(frame: Dictionary) -> void:
	world_frame = frame
	map_view.apply_frame(frame)
	var q := int(frame.version)
	var timeline:ProgressBar=find_child("Horizon",true,false)
	timeline.value=q
	timeline.tooltip_text="第 %d 季 / 2000 季" % q
	population.text = "%s 人" % frame.population
	grain.text = "%.1f 吨" % (float(frame.grain_g)/1000000.0)
	var season := int(frame.season_next)
	if not _smoke_fast_mode:
		audio.set_season_music(season)
	date.text = "第 500 年 · 冬末" if q>=2000 else "第 %d 年 · %s" % [floori(q/4.0)+1,SEASONS[season]]
	var overflow:PackedStringArray=[]
	for a in frame.settlements:
		if int(a.stocks.grain_g)>int(a.stocks.granary_capacity_g):
			overflow.append(map_view.sites[a.id].label)
	if not _smoke_fast_mode and not overflow.is_empty() and not notice.visible and not landing.visible:
		audio.play_alert_deduped("storage")
	notice.visible=not overflow.is_empty() and not book.visible
	notice.text="超仓 "+str(overflow.size())+" 处"
	notice.tooltip_text="、".join(overflow)+" · 查看全域库存"
	seasoning.texture = look.icon(SEASON_ICONS[season])
	refresh_book()
	button_horizon.text="快进至终局  ·  余 %d 季"%(2000-q)
	_controls(true)
	_inspect()

func _journal() -> void:
	if model == null:
		return
	var current: Array = model.quarters
	var flows: Array = []
	if model.version > 0 and current.size() >= model.version:
		var latest: Dictionary = current[model.version-1]
		flows = latest.observations.migrations
	map_view.apply_migration(flows)
	_value("migration","暂无记录" if current.is_empty() else str(int(current.back().ledgers.migrations)))
	journal_summary.text = "季度历史 · %d 季 · %d 条政策回执" % [current.size(),model.events.size()]
	refresh_book()
	if recent_panel.visible:
		var critical := {}
		for event: Dictionary in model.events:
			critical[int(event.receipt.quarter)] = true
		journal_chart.profile(current.map(func(row: Dictionary) -> float: return float(row.ledgers[["pop_after","grain_after_g","migrations"][series]]) / (1e6 if series==1 else 1.0)),false,critical,["人","吨","人"][series])
	_controls(not world_frame.is_empty())

func _inspect() -> void:
	if world_frame.is_empty():
		return
	var detail: Dictionary
	for settlement: Dictionary in world_frame.settlements:
		if settlement.id == selected:
			detail = settlement
			break
	if detail.is_empty():
		return
	var site: Dictionary = map_view.sites[selected]
	title_site.text = site.label
	terrain.text = "%s · %s" % [site.id,site.terrain]
	civic.text = MapView.ARCHETYPE[int(detail.archetype)]
	portrait.texture = look.icon("society-%d" % int(detail.archetype))
	var stocks: Dictionary = detail.stocks
	var capacity := float(stocks.granary_capacity_g)
	var amount := float(stocks.grain_g)
	usage_bars.storage.visible=capacity>0
	usage_bars.storage.value=100.0*amount/capacity if capacity>0 else 0.0
	usage_bars.land.visible=float(stocks.arable_ha)>0
	usage_bars.land.value=100.0*float(stocks.cultivated_ha)/float(stocks.arable_ha) if float(stocks.arable_ha)>0 else 0.0
	stats.grain.tooltip_text="%s 克" % stocks.grain_g

	var last: Variant = detail.last
	_value("p","%s 人" % detail.population)
	_value("grain","%.2f 吨" % (amount/1000000.0))
	_value("storage","%.1f 吨 / %.0f%%" % [capacity/1000000.0,100.0*amount/capacity] if capacity>0.0 else "容量不可用")
	_value("land","%.0f / %.0f 公顷" % [stocks.cultivated_ha, stocks.arable_ha])
	_value("forest","%.0f m³" % stocks.forest_m3)
	_value("weather","%.3f" % detail.climate_w)
	_value("index","%.3f" % world_frame.grain_scarcity_index)
	if last is Dictionary:
		_value("energy","%.0f kcal" % last.kcal_per_person_day if last.kcal_per_person_day!=null else "无人")
		_value("coverage","%.2f 季" % (amount/float(last.grain_consumed_g)) if int(last.grain_consumed_g)>0 else "无消费基数")
		_value("flows","%.1f / %.1f / %.1f 吨" % [float(last.grain_produced_g)/1e6,float(last.grain_consumed_g)/1e6,float(last.grain_spoiled_g)/1e6])
		_value("births","%s / %s 人" % [last.births,last.deaths])
		_value("build","%.1f / %.1f / %.1f" % [last.build_workers[0],last.build_workers[1],last.build_workers[2]])
		_value("added","%.2f 吨" % (float(last.granary_added_g)/1e6))
	else:
		for key: String in ["energy","coverage","flows","births","build","added"]:
			_value(key,"暂无记录")
	if amount > capacity and capacity > 0:
		alerts.text = "%.2f 吨谷物超出仓容，按容量外损耗率结算。" % ((amount-capacity)/1e6)
	elif int(detail.population) == 0:
		alerts.text = "该地目前无人。"
	else:
		alerts.text = ""
	alerts.visible = not alerts.text.is_empty()
	_value("timber","%.1f m³" % stocks.timber_m3)
	_value("stone","%.1f / %.1f kg" % [stocks.stone_kg,stocks.stone_deposit_kg])
	_value("tools","%.2f 单位" % stocks.tools_units)
	_value("crop","%.1f kg" % (float(stocks.crop_biomass_g)/1000.0))
	_value("class",civic.text)
	_value("knowledge","%.3f" % stocks.knowledge_stock)
	for i: int in range(DIMENSIONS.size()):
		_value("dimension%d" % i,"%.3f" % detail.institutions[i])
		shift_chips[i].set_value_no_signal(float(detail.institutions[i]))
	for i: int in range(LABOR.size()):
		var actual := "%.1f" % last.actual_workers[i] if last is Dictionary else "—"
		_value("labor%d" % i,"%.0f%%   /   %s" % [100.0*float(detail.next_labor_target[i]),actual])
	var bins: Array[int] = []
	bins.resize(20)
	bins.fill(0)
	var children := 0
	var older := 0
	for i: int in range(detail.age_quarters.size()):
		var count := int(detail.age_quarters[i])
		bins[floori(i/20.0)] += count
		if i<60:
			children += count
		if i>=260:
			older += count
	age_chart.profile(bins,true,{},"人")
	age_summary.text = "0–14 岁 %d 人    15–64 岁 %d 人    65 岁以上 %d 人" % [children,int(detail.population)-children-older,older]
	policy.text = "公共储备：启用" if world_frame.public_reserve else "公共储备：关闭"
	button_reserve.text = "关闭四季" if world_frame.public_reserve else "开启四季"

func _select(id: String) -> void:
	if not map_view.sites.has(id):
		return
	if selected!=id: cue("choose")
	close_sheet()
	detail_sheet.show()
	selected = id
	audio.play_biome_ambience({"101":"amb_river","102":"amb_fields","103":"amb_wetland","104":"amb_forest_birds","105":"amb_fields","106":"amb_wind"}.get(id,"amb_river"))
	map_view.choose(id)
	for n: int in range(fixed_map.sites.size()):
		if fixed_map.sites[n].id == id:
			site_picker.select(n)
			break
	_inspect()

func _tab(index: int) -> void:
	for i: int in range(tab_views.size()):
		tab_views[i].visible = i == index
		tab_buttons[i].set_pressed_no_signal(i == index)
	if not world_frame.is_empty():
		_inspect()

func _advance(amount: int) -> void:
	stop_clock()
	if model.advance(amount):
		_controls(true)

func _pause() -> void:
	if continuous:
		stop_clock()
	elif model.requested_through>model.version:
		model.set_paused(not model.paused)
	elif model.version<2000:
		continuous=true
		elapsed=1.0
	_controls(not world_frame.is_empty())

func _toggle_reserve() -> void:
	stop_clock()
	if model.reserve(not world_frame.public_reserve,4):
		pending_policy = true
		receipt_text.text = "等待原生队列确认"
		_controls(true)

func _receipt(event: Dictionary) -> void:
	var state := str(event.status)
	audio.play_receipt(state)
	var message: String = {"QUEUED":"已排队","APPLIED":"已生效","CANCELLED":"已结束",
		"REJECTED":"已拒绝","PARTIALLY_APPLIED":"部分生效"}.get(state,state)
	if event.reason_code == "DURATION_ELAPSED":
		message = "期限届满"
	elif event.reason_code != "NONE":
		message += " · " + str(event.reason_code)
	receipt_text.text = "#%s %s · Q%d" % [event.command_id,message,int(event.quarter)+1]
	notify_player("全域储备   "+receipt_text.text)
	pending_policy = state == "QUEUED"
	_controls(not world_frame.is_empty())

func _controls(ready: bool) -> void:
	var busy: bool = (model.requested_through > model.version or model.version>model.quarters.size()) if model != null else false
	var done := int(world_frame.get("version",0)) >= 2000
	for button: Button in [button_step,button_year,button_horizon]:
		button.disabled = not ready or busy or done
	button_pause.disabled = not ready or done
	var playing:bool=continuous or (busy and model!=null and not model.paused)
	button_pause.icon=look.icon("halt" if playing else "run")
	button_pause.text = "暂停" if playing else "播放"
	button_reserve.disabled = not ready or busy or pending_policy or done

func _history() -> void:
	stop_clock()
	var open:=not recent_panel.visible
	close_sheet()
	recent_panel.visible=open
	_journal()

func _export() -> void:
	var path: String = model.export_journal()
	if not path.is_empty():audio.play_post_commit_save_chime()
	notify_player("原始记录已导出" if not path.is_empty() else "未能写入原始记录")
	header_status.tooltip_text = path

func _failure(detail: String) -> void:
	save_wait=false
	continuous=false
	notify_player(detail)
	header_status.tooltip_text = detail

func _switch_fullscreen() -> void:
	var win := get_window()
	win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN

func _switch_contrast() -> void:
	look.high_contrast = not look.high_contrast
	theme = look.make_theme()
	backdrop.color = look.color(0)
	for label: Label in label_tokens:
		label.add_theme_color_override("font_color",look.color(int(label.get_meta("theme_token"))))
	for control: PanelContainer in panels:
		control.add_theme_stylebox_override("panel",look.panel(look.color(panels[control]),look.color(5).darkened(0.27),6,int(control.get_meta("inset"))))
	if not world_frame.is_empty():
		map_view.apply_frame(world_frame)

func _switch_motion() -> void:
	motion = not motion
	map_view.motion = motion
	notify_player("地图动画已开启" if motion else "地图动画已停用")

func _switch_audio() -> void:
	audio.set_muted("Master", not audio.is_muted("Master"))
	sound_key.icon = look.icon("audio_off" if audio.is_muted("Master") else "audio_on")
	var channel: OptionButton = options.find_child("BusChannel",true,false)
	var mute: CheckButton = options.find_child("MuteChannel",true,false)
	mute.set_pressed_no_signal(audio.is_muted(audio.BUSES[channel.selected]))
	cue("choose")

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if lab.visible and lab.active_book!=null:
			if event.keycode==KEY_ESCAPE:lab.back()
			get_viewport().set_input_as_handled()
			return
		if lab.visible and lab.planning and event.keycode in [KEY_E,KEY_C,KEY_J,KEY_V,KEY_F6,KEY_Y] and not event.ctrl_pressed:
			lab.show_book({KEY_E:"Economy",KEY_C:"Store",KEY_J:"History",KEY_V:"Relief",KEY_F6:"Quality",KEY_Y:"Epoch"}[event.keycode])
			get_viewport().set_input_as_handled()
			return
		if event.keycode in [KEY_F1,KEY_F2,KEY_F3] and not options.visible:
			var target = lab.valley if lab.visible and lab.planning else map_view
			if not target.is_visible_in_tree() or (lab.visible and not lab.planning): return
			var slot := int(event.keycode)-int(KEY_F1)+1
			var ok:bool=target.bookmark(slot,event.ctrl_pressed)
			var text := ("已记下视角" if event.ctrl_pressed else "返回视角") if ok else "视角不可用"
			if lab.visible: lab.status.text=text+" · "+str(slot)
			else: notify_player(text+" · "+str(slot))
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_G and not v2_desk.visible:
			_toggle_proto()
			return
		if v2_desk != null and v2_desk.visible:
			if v2_desk.hud.visible and event.keycode not in [KEY_M,KEY_F11]:
				v2_desk.hud.key(event.keycode)
			elif event.keycode == KEY_ESCAPE:
				v2_desk.hide()
				v2_desk.dismissed.emit()
			elif event.keycode == KEY_M:
				_switch_audio()
			elif event.keycode == KEY_F11:
				_switch_fullscreen()
			get_viewport().set_input_as_handled()
			return
		if lab.visible:
			if lab.planning:
				match event.keycode:
					KEY_HOME: lab.valley.reset_camera()
					KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9: lab.valley.set_mode(event.keycode-KEY_1)
					KEY_0: lab.valley.set_mode(9)
					KEY_MINUS: lab.valley.set_mode(10)
					KEY_EQUAL: lab.valley.set_mode(11)
					KEY_BRACKETLEFT,KEY_BRACKETRIGHT: lab.inspect_site(str(101+posmod(lab.focus_id-1+(1 if event.keycode==KEY_BRACKETRIGHT else -1),6)))
			if event.keycode == KEY_ESCAPE:
				lab.back()
			elif event.keycode == KEY_M: _switch_audio()
			elif event.keycode == KEY_F11: _switch_fullscreen()
			return
		if landing.visible and not drawer.visible:
			if event.keycode==KEY_ENTER: start_world()
			return
		if drawer.visible:
			if event.keycode==KEY_ESCAPE:
				drawer.dismiss()
			return
		match event.keycode:
			KEY_F5: drawer.display_slots()
			KEY_M: _switch_audio()
			KEY_ESCAPE:
				if recent_panel.visible or options.visible or book.visible or detail_sheet.visible: close_sheet()
				else: settings()
			KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
				_select(fixed_map.sites[posmod(site_picker.selected+(1 if event.keycode==KEY_BRACKETRIGHT else -1),6)].id)
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5: map_view.set_mode(event.keycode-KEY_1)
			KEY_SPACE: _pause()
			KEY_F11: _switch_fullscreen()
			KEY_H: _history()
			KEY_EQUAL: map_view.change_zoom(-7.0)
			KEY_MINUS: map_view.change_zoom(7.0)
			KEY_HOME: map_view.reset_camera()

func _stat_card(parent: Control, image: String, text: String, initial: String) -> Label:
	var card := _panel(parent, look.color(1), 8)
	card.custom_minimum_size.x = 117
	var cells := HBoxContainer.new()
	cells.add_theme_constant_override("separation",8)
	card.add_child(cells)
	_icon(cells,image,24)
	var stack := VBoxContainer.new()
	cells.add_child(stack)
	_label(stack,text,11,4)
	return _label(stack,initial,19,3,"numeric")

func _row(parent: Control, image: String, text: String, key: String) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 23
	row.add_theme_constant_override("separation",8)
	parent.add_child(row)
	_icon(row,image,16)
	var left := _label(row,text,13,4)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats[key] = _label(row,"—",14,3,"numeric")

func _value(key: String, value: String) -> void:
	if stats.has(key) and stats[key].text!=value:
		stats[key].text = value

func _section(parent: Control, value: String) -> void:
	var heading := _label(parent,value,14,6,"title")
	heading.custom_minimum_size.y = 27
	heading.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

func _panel(parent: Control, background: Color, inset: int) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel",look.panel(background,look.color(5).darkened(0.27),6,inset))
	box.set_meta("inset",inset)
	panels[box] = 0 if background == look.color(0) else 1
	parent.add_child(box)
	return box

func _label(parent: Control, value: String, size: int, token: int, font_key: String = "body") -> Label:
	var item := Label.new()
	item.text = value
	item.add_theme_font_size_override("font_size",size)
	item.add_theme_font_override("font",look.font(font_key))
	item.add_theme_color_override("font_color",look.color(token))
	item.set_meta("theme_token",token)
	label_tokens.append(item)
	parent.add_child(item)
	return item

func _button(parent: Control, title: String, image: String, callback: Callable, width: float) -> Button:
	var item := Button.new()
	item.text = title
	item.focus_mode=Control.FOCUS_CLICK
	if not image.is_empty():
		item.icon = look.icon(image)
		item.add_theme_constant_override("icon_max_width",18)
	item.custom_minimum_size = Vector2(width,35)
	if callback.is_valid():
		item.pressed.connect(cue.bind("tap"))
		item.pressed.connect(callback)
	parent.add_child(item)
	return item

func _icon(parent: Control, name: String, size: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = look.icon(name)
	icon.custom_minimum_size = Vector2(size,size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.modulate = look.color(6)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon

func _separator(parent: Control) -> void:
	var line := ColorRect.new()
	line.color = look.color(5).darkened(0.29)
	line.custom_minimum_size.y = 1
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

var landing: Control
var seed_box: LineEdit
var hint: Label
var speed: OptionButton
var continuous := false
var rushing := false
var elapsed := 0.0
var exit_dialog: ConfirmationDialog
var guide_dialog: AcceptDialog
var save_wait := false

func idle() -> bool:
	return model!=null and model.version>=0 and model.requested_through<=model.version and model.quarters.size()==model.version

func stop_clock() -> void:
	continuous=false
	rushing=false
	elapsed=0.0
	if model!=null:
		_controls(not world_frame.is_empty())

func _fast() -> void:
	close_sheet()
	rushing=true
	continuous=true
	_controls(true)

func _process(delta:float) -> void:
	if model==null or model.bridge==null: return
	if recent_panel.visible and not model.quarters.is_empty():
		var mx:float=journal_chart.get_local_mouse_position().x
		var k:=roundi(clampf((mx-30)/maxf(journal_chart.size.x-41,1),0,1)*(model.quarters.size()-1))
		var line:Dictionary=model.quarters[k].ledgers
		journal_chart.tooltip_text="查看历史 · 第 %d 季    %s 人    %.2f 吨    迁移 %s 人"%[k+1,line.pop_after,float(line.grain_after_g)/1e6,line.migrations]
	header_status.visible=Time.get_ticks_msec()<until and not landing.visible
	header_status.position.x=(size.x-header_status.size.x)/2
	if save_wait and idle():
		save_wait=false
		drawer.display_slots()
	if not continuous: return
	if drawer.visible or landing.visible or model.version>=2000 or model.journal_fault:
		stop_clock()
		return
	elapsed+=delta
	var period:float=1.0/[1.0,4.0,12.0][speed.selected]
	if idle() and (rushing or elapsed>=period):
		elapsed=0.0
		if not model.advance(32 if rushing else 1):
			stop_clock()
			return
		_controls(true)

func valid_seed(s:String) -> bool:
	if s.is_empty() or s.length()>20 or (s.length()>1 and s[0]=="0"): return false
	for c in s:
		if c<"0" or c>"9": return false
	return s.length()<20 or s<="18446744073709551615"

func start_world() -> void:
	if not landing.visible or drawer.visible: return
	var key:=seed_box.text.strip_edges()
	if not valid_seed(key):
		hint.text="请输入 0 至 18446744073709551615 的整数，不加前导零。"
		return
	if model==null or model.bridge==null or model.version<0:
		hint.text="原生引擎未就绪，请检查扩展与运行库。"
		return
	if key!="2026120601":
		var candidate:Object=ClassDB.instantiate("HtmWorld")
		if candidate==null or not candidate.call("open_view","1",key) or not _adopt(candidate,{"tick":0,"command_id":0}):
			hint.text="无法建立世界，请检查种子。"
			return
	landing.hide()
	seed_box.release_focus()
	notify_player("种子 "+key+"  ·  空格播放")
	header_status.tooltip_text=header_status.text
	stop_clock()

func guide() -> void:
	stop_clock()
	guide_dialog.popup_centered(Vector2i(680,430))

func drain_and_quit(code := 0) -> void:
	if audio.shutting_down:
		return
	stop_clock()
	audio.shutdown()
	process_mode = Node.PROCESS_MODE_DISABLED
	# Headless batches can enqueue many stops before the first audio mix.
	var drain_time := 1.25 if DisplayServer.get_name()=="headless" else 0.60
	await get_tree().create_timer(drain_time,true,false,true).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(code)

func ask_exit() -> void:
	if drawer.busy:
		drawer.status.text="正在核验档案，完成后方可退出。"
		return
	stop_clock()
	exit_dialog.popup_centered(Vector2i(490,205))

func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST and exit_dialog!=null:
		ask_exit()

func _welcome() -> void:
	get_tree().auto_accept_quit=false
	landing=Control.new()
	add_child(landing)
	landing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var art:=TextureRect.new()
	art.texture=preload("res://assets/dawn.png")
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	landing.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade:=TextureRect.new()
	var grad:=GradientTexture2D.new()
	grad.gradient=Gradient.new()
	grad.gradient.offsets=PackedFloat32Array([0.0,0.27,0.59,1.0])
	grad.gradient.colors=PackedColorArray([Color("#081718ee"),Color("#0c191bce"),Color("#0a191833"),Color("#00000000")])
	fade.texture=grad
	fade.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	landing.add_child(fade)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center:=CenterContainer.new()
	landing.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	center.offset_left=92
	center.offset_right=490
	var col:=VBoxContainer.new()
	col.custom_minimum_size.x=394
	col.add_theme_constant_override("separation",14)
	center.add_child(col)
	_label(col,"H U M A N I T Y     /     T E N   M I L L E N N I A",13,6,"numeric")
	_label(col,"人类纪元",74,3,"title")
	_label(col,"人 类 万 年 史     ·     河 山 与 岁 时",21,6,"title")
	_separator(col)
	_label(col,"一条河流，六个聚落，五百年。",19,3,"title")
	_label(col,"从高地草原的粮仓险季开始。按 E 对读民生，\n按 C 试行公仓，按 J 回看文明纪事。",15,4)
	var row:=HBoxContainer.new()
	col.add_child(row)
	_label(row,"世界种子   ",15,4)
	seed_box=LineEdit.new()
	seed_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	seed_box.text="2026120601"
	seed_box.add_theme_font_override("font",look.font("numeric"))
	seed_box.add_theme_stylebox_override("normal",look.panel(Color("#0e1d1ddc"),look.color(5),3,9))
	seed_box.text_submitted.connect(func(_s): start_world())
	row.add_child(seed_box)
	_button(row,"随机","",func(): seed_box.text=str(Crypto.new().generate_random_bytes(4).decode_u32(0)),68)
	var begin:=_button(col,"开启河谷纪年","",start_world,380)
	begin.custom_minimum_size.y=55
	begin.add_theme_font_size_override("font_size",20)
	begin.add_theme_font_override("font",look.font("title"))
	for state in ["normal","hover","pressed"]:
		begin.add_theme_stylebox_override(state,look.panel(Color("#dbb776") if state=="normal" else Color("#f1d194"),Color("#edcf98"),4,10))
		begin.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",Color("#17241f"))
	begin.add_theme_color_override("font_focus_color",Color("#17241f"))
	var first_case := _button(col,"河谷全景  ·  粮仓险季 Q306","institution",_enter_granary,380)
	first_case.name = "WelcomeGranary"
	first_case.custom_minimum_size.y = 44
	var v2_btn := _button(col,"进入大河初兴 · 四时百工","",func():
		landing.hide()
		_toggle_v2_desk(),380)
	v2_btn.name = "WelcomeV2Millennia"
	v2_btn.custom_minimum_size.y = 48
	col.move_child(v2_btn,begin.get_index())
	v2_btn.add_theme_font_size_override("font_size",20)
	v2_btn.add_theme_font_override("font",look.font("title"))
	v2_btn.add_theme_stylebox_override("normal",look.panel(Color("#773e30"),Color("#e2bf79"),5,10))
	v2_btn.add_theme_color_override("font_color",Color("#ffe5ae"))
	_button(col,"查看其他研究剧本    G","",_toggle_proto,380)
	var opts:=HBoxContainer.new()
	col.add_child(opts)
	_button(opts,"存档说明","archive",drawer.display_slots,153)
	_button(opts,"游玩指南","",guide,129)
	_button(opts,"退出","",drain_and_quit,98)
	hint=_label(col,"《文明纪元：人类万年史》 四时百工 · 开发版 · 第一阶段（6000 BCE 晚石器→早期奴隶城邦） · Ctrl+F1–F3 记视角",13,4)
	hint.custom_minimum_size=Vector2(380,44)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	exit_dialog=ConfirmationDialog.new()
	add_child(exit_dialog)
	exit_dialog.title="退出文明纪元"
	exit_dialog.dialog_text="确认退出游戏吗？如在议事厅有未导出研究命令，可先「记下本局」或导出万年快照。"
	exit_dialog.ok_button_text="直接退出"
	exit_dialog.cancel_button_text="返回"
	exit_dialog.confirmed.connect(drain_and_quit)
	guide_dialog=AcceptDialog.new()
	add_child(guide_dialog)
	guide_dialog.title="游玩指南  /  文明纪元：人类万年史 河图行令"
	guide_dialog.ok_button_text="明白了"
	guide_dialog.dialog_text="""四时百工 · 空格运行或暂停，T 百工营造，L 四时簿。浏览不停表，拟令暂停。
第一阶段 · 大河初兴（V3.1）  ·  点击欢迎页或右下角「万年」，进入 64 聚落大陆（6000 BCE 启幕，晚石器→早期奴隶城邦，严格前封建）。
万象政令（540 项）  ·  12 领域 × 45 项独立可执行政令，覆盖采猎驯化、农耕地力、水工仓储、陶石青铜、奴隶徭役、祭祀历法、易物早市、血盟外交与战争掠俘。
器物建筑 3D 博物  ·  旋转缩放浏览 12 件历史建筑 GLB 模型（内置出土颜料哑光材质 + 2K PBR 贴图）及定制历史壁画。

河谷基线（FrozenV251）  ·  点击「推进一年」观察四季粮食与人口变化；保留完整 2,000 季科研检验。

时间  ·  空格播放或暂停。1×、4×、12× 为目标季数每秒。
地图  ·  拖动平移，滚轮缩放，Home 复位，1–5 切换图层。
研究  ·  G 进入独立议事厅。悬停人口或粮食，Alt 固定台账。
记录  ·  H 查看历史，F5 存档说明，M 声音，F11 全屏。
音频  ·  可将自定义 .ogg/.wav/.mp3 放入 custom_audio/ 并填入 manifest.json。"""
