extends Control

const Appearance := preload("res://view/appearance.gd")
const Session := preload("res://view/session.gd")
const MapView := preload("res://view/map_view.gd")
const Chart := preload("res://view/chart.gd")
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
var population: Label
var grain: Label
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
var audio: AudioStreamPlayer
var process_ms: Array[float] = []
var cursor_count := 0
var usage_bars := {}
var sound_key: Button
var cue_player := AudioStreamPlayer.new()
const CUES := {
	"tap":preload("res://assets/packs/river_15/click_002.ogg"),
	"choose":preload("res://assets/packs/river_15/switch_002.ogg"),
	"done":preload("res://assets/packs/river_15/confirmation_002.ogg"),
	"error":preload("res://assets/packs/river_15/error_001.ogg")
}

func cue(key: String) -> void:
	if audio != null and audio.playing:
		cue_player.stream=CUES[key]
		cue_player.play()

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
	fixed_map = JSON.parse_string(FileAccess.get_file_as_string("res://data/map_static.json"))
	if fixed_map.get("protocol") != "MAP-STATIC-DATA-V1" or fixed_map.get("source") != "ILLUSTRATIVE_LAYOUT":
		push_error("地图表现数据协议不匹配")
		return
	theme = look.make_theme()
	add_child(cue_player)
	cue_player.volume_db=-13
	_build()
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
	if "--htm-qa-export" in OS.get_cmdline_user_args():
		var probe := preload("res://qa/package_probe.gd").new()
		add_child(probe)
		probe.run.call_deferred(self)

	for mode: String in ["write","read","corrupt"]:
		if OS.get_environment("HTM_DESK_PROBE")=="isolated" and "--htm-vault-"+mode in OS.get_cmdline_user_args():
			var vault_probe := preload("res://qa/vault_probe.gd").new()
			add_child(vault_probe)
			vault_probe.run.call_deferred(self,mode)

func _build() -> void:
	backdrop = ColorRect.new()
	backdrop.color = look.color(0)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var safe := MarginContainer.new()
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left","right","top","bottom"]:
		safe.add_theme_constant_override("margin_"+side,14)
	add_child(safe)
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation",9)
	safe.add_child(shell)
	var header := _panel(shell, look.color(0), 10)
	var horizontal := HBoxContainer.new()
	horizontal.add_theme_constant_override("separation",20)
	header.add_child(horizontal)
	var brand := VBoxContainer.new()
	brand.custom_minimum_size.x = 180
	brand.add_theme_constant_override("separation",1)
	horizontal.add_child(brand)
	_label(brand,"文明纪元",29,3,"title")
	_label(brand,"HUMANITY: TEN MILLENNIA",10,4,"numeric")
	var tally := HBoxContainer.new()
	tally.add_theme_constant_override("separation",8)
	tally.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	horizontal.add_child(tally)
	var head_left := _stat_card(tally,"people","总人口","—")
	population = head_left
	var head_grain := _stat_card(tally,"grain","谷物存量","—")
	grain = head_grain
	var calendar := _panel(tally,look.color(1),8)
	var date_row := HBoxContainer.new()
	calendar.add_child(date_row)
	seasoning = _icon(date_row,"spring",26)
	var date_stack := VBoxContainer.new()
	date_row.add_child(date_stack)
	_label(date_stack,"模拟时钟",11,4)
	date = _label(date_stack,"第 1 年 · 春",18,3,"title")
	var utility := HBoxContainer.new()
	utility.add_theme_constant_override("separation",6)
	horizontal.add_child(utility)
	for choice: Array in [["contrast","高对比主题",_switch_contrast],["audio_off","环境声与操作音效 · M",_switch_audio],
			["spring","动画",_switch_motion],["focus","全屏",_switch_fullscreen]]:
		var tool := _button(utility,"",choice[0],choice[2],37)
		tool.tooltip_text = choice[1]
		if choice[0]=="audio_off": sound_key=tool

	var timeline := ProgressBar.new()
	timeline.name="Horizon"
	timeline.max_value=2000
	timeline.show_percentage=false
	timeline.custom_minimum_size.y=4
	timeline.add_theme_stylebox_override("background",look.panel(look.color(1),look.color(1),0))
	timeline.add_theme_stylebox_override("fill",look.panel(look.color(6),look.color(6),0))
	shell.add_child(timeline)
	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",8)
	shell.add_child(content)
	var map_frame := _panel(content,look.color(0),0)
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_view = MapView.new()
	map_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_view.custom_minimum_size = Vector2(450,390)
	map_frame.add_child(map_view)
	map_view.setup(fixed_map,look)
	map_view.site_selected.connect(_select)
	map_view.camera_changed.connect(func(): cursor_count += 1)
	var side := _panel(content, look.color(1),12)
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
	var policy_row := HBoxContainer.new()
	side_track.add_child(policy_row)
	policy = _label(policy_row,"全域公共储备",13,4)
	policy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button_reserve = _button(policy_row,"调整储备","granary",_toggle_reserve,124)
	receipt_text = _label(side_track,"可提交持续四季度的全域政策",11,4)
	receipt_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	recent_panel = _panel(shell,look.color(1),9)
	var archive := VBoxContainer.new()
	recent_panel.add_child(archive)
	var archive_header := HBoxContainer.new()
	archive.add_child(archive_header)
	journal_summary = _label(archive_header,"季度历史",14,3,"title")
	journal_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(archive_header,"导出原始日志","export",_export,145)
	journal_chart = Chart.new()
	journal_chart.appearance = look
	journal_chart.custom_minimum_size.y = 116
	archive.add_child(journal_chart)
	recent_panel.hide()

	var lower := _panel(shell,look.color(0),8)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation",7)
	lower.add_child(controls)
	button_step = _button(controls,"推进一季","step",_advance.bind(1),105)
	button_year = _button(controls,"推进一年","run",_advance.bind(4),105)
	button_pause = _button(controls,"暂停","halt",_pause,77)
	button_horizon = _button(controls,"推进至五百年","",_advance.bind(2000),135)
	header_status = _label(controls,"正在打开世界",13,4)
	header_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	store_button=_button(controls,"存档","save",drawer.display_slots,84)
	store_button.tooltip_text="本地存档 · F5"
	var history := _button(controls,"历史","chronicle",_history,75)
	history.tooltip_text = "原始季度流、人口折线与政策事件"
	var lab := _button(controls,"实验","lab",Callable(),75)
	lab.disabled = true
	lab.tooltip_text = "社会实验室由 N06 接入"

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
	old.queue_free()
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
	date.text = "第 %d 年 · %s" % [floori(q/4.0)+1,SEASONS[season]]
	seasoning.texture = look.icon(SEASON_ICONS[season])
	header_status.text = "初始快照 · 无季度流水" if q==0 else "已提交 %d / 2000 季" % q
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
	if recent_panel.visible:
		var critical := {}
		for event: Dictionary in model.events:
			critical[int(event.receipt.quarter)] = true
		journal_chart.profile(current.map(func(row: Dictionary) -> float: return float(row.ledgers.pop_after)),false,critical,"人")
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
	grain.tooltip_text="%s 克" % world_frame.grain_g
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
	selected = id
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
	if model.advance(amount):
		_controls(true)

func _pause() -> void:
	model.set_paused(not model.paused)
	_controls(not world_frame.is_empty())

func _toggle_reserve() -> void:
	if model.reserve(not world_frame.public_reserve,4):
		pending_policy = true
		receipt_text.text = "等待原生队列确认"
		_controls(true)

func _receipt(event: Dictionary) -> void:
	var state := str(event.status)
	var message: String = {"QUEUED":"已排队","APPLIED":"已生效","CANCELLED":"已结束",
		"REJECTED":"已拒绝","PARTIALLY_APPLIED":"部分生效"}.get(state,state)
	if event.reason_code == "DURATION_ELAPSED":
		message = "期限届满"
	elif event.reason_code != "NONE":
		message += " · " + str(event.reason_code)
	receipt_text.text = "#%s %s · Q%d" % [event.command_id,message,int(event.quarter)+1]
	pending_policy = state == "QUEUED"
	_controls(not world_frame.is_empty())

func _controls(ready: bool) -> void:
	var busy: bool = (model.requested_through > model.version or model.version>model.quarters.size()) if model != null else false
	var done := int(world_frame.get("version",0)) >= 2000
	for button: Button in [button_step,button_year,button_horizon]:
		button.disabled = not ready or busy or done
	button_pause.disabled = not ready
	button_pause.icon=look.icon("run" if model!=null and model.paused else "halt")
	button_pause.text = "继续" if model != null and model.paused else "暂停"
	button_reserve.disabled = not ready or busy or pending_policy or done

func _history() -> void:
	recent_panel.visible = not recent_panel.visible
	_journal()

func _export() -> void:
	var path: String = model.export_journal()
	header_status.text = "原始记录已导出" if not path.is_empty() else "未能写入原始记录"
	header_status.tooltip_text = path

func _failure(detail: String) -> void:
	header_status.text = detail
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
	header_status.text = "地图动画已开启" if motion else "地图动画已停用"

func _switch_audio() -> void:
	if audio == null:
		audio = AudioStreamPlayer.new()
		audio.bus = "Master"
		audio.volume_db = -26.0
		add_child(audio)
		var tone := AudioStreamWAV.new()
		tone.format = AudioStreamWAV.FORMAT_16_BITS
		tone.mix_rate = 22050
		tone.loop_mode = AudioStreamWAV.LOOP_FORWARD
		var pcm := PackedByteArray()
		pcm.resize(44100*2)
		for i: int in range(44100):
			var t := float(i)/22050.0
			var water_sound := sin(t*TAU*98.0)*0.06 + sin(t*TAU*146.5)*0.03 + sin(t*TAU*196.0)*0.025
			pcm.encode_s16(i*2,int(water_sound*25000.0))
		tone.data = pcm
		tone.loop_end = 44100
		audio.stream = tone
	if audio.playing:
		audio.stop()
		cue_player.stop()
		sound_key.icon=look.icon("audio_off")
	else:
		audio.play()
		sound_key.icon=look.icon("audio_on")
		cue("choose")

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if drawer.visible:
			if event.keycode==KEY_ESCAPE:
				drawer.dismiss()
			return
		match event.keycode:
			KEY_F5: drawer.display_slots()
			KEY_M: _switch_audio()
			KEY_ESCAPE:
				if recent_panel.visible: _history()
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
