extends PanelContainer
## V2.5 Multi-Polity Grand Strategy Cockpit (64-node Continent Map + HoI4 Focus DAG +
## Vic3 Market/Politics/Diplomatic Plays + Frontline War/Peace + Civ 6/7 Ages & Events).

signal dismissed()
signal epoch_changed(audio_slot: String)
signal sfx_requested(cue_name: String)

const TimeScale := preload("res://view/time_scale_control.gd")
const Visuals := preload("res://view/v2_epoch_visuals.gd")
const ContinentMap := preload("res://view/v2_continent_map.gd")
const FocusTreeView := preload("res://view/v2_focus_tree_view.gd")
const V3Theme := preload("res://view/v3_theme.gd")
const Stage1Codex := preload("res://view/v3_actions_codex.gd")
const ModelGallery := preload("res://view/v3_model_gallery.gd")

const EPOCH_TITLES := [
	"E01 晚石器与新石器黎明", "E02 陶作与定居潮", "E03 大河公议与水工", "E04 铜石并用与酋邦盟誓", "E05 早期奴隶城邦",
	"E06 铁器与轴心百家", "E07 古典帝国与丝路", "E08 封建庄园与海陆网", "E09 大航海与早期近代", "E10 工业革命与现代纪元"
]

var legacy: VBoxContainer
var hud
var bridge: Object
var catalog: Dictionary = {}
var stage1_catalog: Dictionary = {}
var snap: Dictionary = {}
var granularity_id := 1
var selected_node := 101
var log_lines: Array[String] = []
var last_epoch_idx := -1
var toast_lbl: Label
var toast_tween: Tween
var tab_tween: Tween

var header_lbl: Label
var polity_picker: OptionButton
var epoch_bar: ProgressBar
var epoch_lbl: Label
var metrics_lbl: Label
var gran_picker: OptionButton
var status_lbl: Label
var tabs: TabContainer

# Stage-1 V3.0 tabs
var stage1_codex: VBoxContainer
var model_gallery: HBoxContainer

# Map tab
var continent_map: Control
var lens_buttons: Array[Button] = []
var node_detail_lbl: Label
var node_picker: OptionButton

# Focus tab
var focus_view: ScrollContainer
var focus_status_lbl: Label

# Politics tab
var ig_box: VBoxContainer
var law_box: VBoxContainer
var active_law_lbl: Label
var movement_lbl: Label

# Market tab
var market_summary_lbl: Label
var goods_box: VBoxContainer
var trade_box: VBoxContainer

# Diplomacy tab
var diplo_box: VBoxContainer
var play_box: VBoxContainer

# Military tab
var war_box: VBoxContainer
var garrison_lbl: Label

# Civ / Tech tab
var era_banner: TextureRect
var civ_summary_lbl: Label
var dedication_box: HBoxContainer
var tradition_box: GridContainer

# Events & Chronicle tab
var event_box: VBoxContainer
var forecast_lbl: Label
var log_lbl: RichTextLabel

# Right live outliner
var outliner_lbl: RichTextLabel

func _ready() -> void:
	name = "V2MillenniaDesk"
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 14
	offset_top = 14
	offset_right = -14
	offset_bottom = -14
	V3Theme.apply_to(self)
	_build_ui()
	hud=preload("res://view/map_orders.gd").new()
	add_child(hud)
	legacy.hide()

func open_map():
	legacy.hide()
	hud.show()
	if not snap.is_empty():
		for n in snap.nodes:
			if int(n.id)==selected_node and int(n.owner)==int(snap.player_polity_id):hud.site=selected_node
	hud.refresh()

func _mk_btn(parent: Control, text: String, cb: Callable, min_w: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	if min_w > 0.0:
		b.custom_minimum_size.x = min_w
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

func _build_ui() -> void:
	var root := VBoxContainer.new()
	legacy=root
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	# === TOP BAR ===
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)
	header_lbl = Label.new()
	header_lbl.text = "文明纪元：人类万年史 · 四时百工 · 试验版"
	V3Theme.style_title(header_lbl, 19)
	top.add_child(header_lbl)
	polity_picker = OptionButton.new()
	polity_picker.name = "V2PolityPicker"
	polity_picker.custom_minimum_size.x = 150
	polity_picker.item_selected.connect(func(idx: int):
		var pid := polity_picker.get_item_id(idx)
		if pid != int(snap.get("player_polity_id", 1)):
			_send_cmd({"SwitchPlayerPolity": {"polity_id": pid}}, "切换执政邦国 #%d" % pid))
	top.add_child(polity_picker)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	gran_picker = OptionButton.new()
	gran_picker.name = "V2Granularity"
	for entry in TimeScale.MODES:
		gran_picker.add_item(entry["label"], entry["id"])
	gran_picker.select(granularity_id)
	gran_picker.item_selected.connect(func(idx: int):
		granularity_id = gran_picker.get_item_id(idx)
		_refresh_view())
	top.add_child(gran_picker)
	var btn_step := _mk_btn(top, "推进", func(): _advance(TimeScale.step_quarters(granularity_id)))
	btn_step.name = "V2Step"
	var btn_decade := _mk_btn(top, "10年", func(): _advance(40))
	btn_decade.name = "V2Decade"
	_mk_btn(top, "托管", func(): _send_cmd("ToggleAutoPlay", "切换 AI 托管"))
	var btn_close := _mk_btn(top, "返回河谷", func():
		hide()
		dismissed.emit())
	btn_close.name = "V2Close"

	# Epoch timeline
	var epoch_row := HBoxContainer.new()
	epoch_row.add_theme_constant_override("separation", 8)
	root.add_child(epoch_row)
	epoch_lbl = Label.new()
	epoch_lbl.custom_minimum_size.x = 340
	epoch_lbl.text = "E01 晚石器与新石器黎明"
	V3Theme.style_numeric(epoch_lbl, 13, V3Theme.GOLD_BRIGHT)
	epoch_row.add_child(epoch_lbl)
	epoch_bar = ProgressBar.new()
	epoch_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	epoch_bar.max_value = 40000
	epoch_bar.show_percentage = false
	epoch_bar.custom_minimum_size.y = 11
	epoch_row.add_child(epoch_bar)

	metrics_lbl = Label.new()
	metrics_lbl.text = "尚未初始化"
	V3Theme.style_numeric(metrics_lbl, 12, V3Theme.TEXT_PARCHMENT)
	metrics_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(metrics_lbl)

	# === MAIN SPLIT: 10 TABS + LIVE OUTLINER ===
	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 10)
	root.add_child(mid)

	tabs = TabContainer.new()
	tabs.name = "V2MainTabs"
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_changed.connect(func(idx: int):
		if tab_tween != null and tab_tween.is_valid():
			tab_tween.kill()
		for ti in range(tabs.get_tab_count()):
			var tp := tabs.get_tab_control(ti)
			if tp != null and ti != idx:
				tp.modulate.a = 1.0
		var page := tabs.get_tab_control(idx)
		if page != null:
			page.modulate.a = 0.25
			tab_tween = create_tween()
			tab_tween.tween_property(page, "modulate:a", 1.0, 0.20).set_trans(Tween.TRANS_SINE))
	mid.add_child(tabs)

	_build_map_tab()
	stage1_codex = Stage1Codex.new()
	stage1_codex.execute_requested.connect(_execute_stage1_action)
	tabs.add_child(stage1_codex)
	model_gallery = ModelGallery.new()
	tabs.add_child(model_gallery)
	_build_focus_tab()
	_build_politics_tab()
	_build_market_tab()
	_build_diplo_tab()
	_build_military_tab()
	_build_civ_tab()
	_build_chronicle_tab()

	# Right outliner
	var out_card := PanelContainer.new()
	out_card.custom_minimum_size.x = 232
	out_card.add_theme_stylebox_override("panel", V3Theme.box(V3Theme.BG_SLATE, V3Theme.GOLD_DIM, 6, 10, 8, 1, false))
	mid.add_child(out_card)
	var out_panel := VBoxContainer.new()
	out_panel.add_theme_constant_override("separation", 6)
	out_card.add_child(out_panel)
	var ot := Label.new()
	ot.text = "实时简报 · Outliner"
	V3Theme.style_title(ot, 14)
	out_panel.add_child(ot)
	outliner_lbl = RichTextLabel.new()
	outliner_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outliner_lbl.bbcode_enabled = false
	out_panel.add_child(outliner_lbl)

	# === FOOTER ===
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	root.add_child(foot)
	_mk_btn(foot,"回到舆图",open_map)
	status_lbl = Label.new()
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_lbl.add_theme_color_override("font_color", V3Theme.TEXT_SAGE)
	status_lbl.text = "就绪"
	foot.add_child(status_lbl)
	toast_lbl = Label.new()
	toast_lbl.add_theme_color_override("font_color", V3Theme.GOLD_BRIGHT)
	toast_lbl.text = ""
	foot.add_child(toast_lbl)
	_mk_btn(foot, "重置世界", func(): open_world("2026120601"))
	_mk_btn(foot, "导出快照 JSON", _export_snapshot)

func _build_map_tab() -> void:
	var page := VBoxContainer.new()
	page.name = "大陆沙盘"
	page.add_theme_constant_override("separation", 6)
	tabs.add_child(page)

	var lens_row := HFlowContainer.new()
	lens_row.add_theme_constant_override("h_separation", 4)
	lens_row.add_theme_constant_override("v_separation", 4)
	page.add_child(lens_row)
	for i in range(ContinentMap.LENSES.size()):
		var idx := i
		var lb := _mk_btn(lens_row, ContinentMap.LENSES[i], func():
			continent_map.set_lens(idx))
		lens_buttons.append(lb)
	_mk_btn(lens_row, "复位视角", func(): continent_map.reset_camera())

	continent_map = ContinentMap.new()
	continent_map.node_selected.connect(func(sid: int):
		selected_node = sid
		_sync_node_picker()
		_refresh_view())
	page.add_child(continent_map)

	var ctrl := HFlowContainer.new()
	ctrl.add_theme_constant_override("h_separation", 6)
	ctrl.add_theme_constant_override("v_separation", 4)
	page.add_child(ctrl)
	node_picker = OptionButton.new()
	node_picker.custom_minimum_size.x = 185
	node_picker.item_selected.connect(func(idx: int):
		selected_node = node_picker.get_item_id(idx)
		continent_map.set_snapshot(snap, selected_node)
		_refresh_view())
	ctrl.add_child(node_picker)
	_mk_btn(ctrl, "修渠高仓", func(): _send_cmd({"IrrigateAndFortifyGranary": {"settlement_id": selected_node}}, "修渠高仓"))
	_mk_btn(ctrl, "升官道", func(): _send_cmd({"UpgradeRoad": {"settlement_id": selected_node}}, "升级官道"))
	_mk_btn(ctrl, "筑石堡", func(): _send_cmd({"BuildFort": {"settlement_id": selected_node}}, "修筑石堡"))
	_mk_btn(ctrl, "建奇观", func(): _send_cmd({"BuildWonder": {"settlement_id": selected_node}}, "兴建国家奇观"))
	_mk_btn(ctrl, "征兵20", func(): _send_cmd({"MobilizeCohort": {"settlement_id": selected_node, "troops": 20}}, "征调 20 戍卒"))
	_mk_btn(ctrl, "复员", func(): _send_cmd({"DemobilizeCohort": {"settlement_id": selected_node}}, "全额归槽复员"))
	_mk_btn(ctrl, "激进征调", func(): _send_cmd({"AggressiveLevyNeglect": {"settlement_id": selected_node}}, "激进征调失修"))
	_mk_btn(ctrl, "换PM工坊", func(): _send_cmd({"SwitchProductionMethod": {"settlement_id": selected_node, "pm_id": 2, "family_id": 1}}, "切换工坊 PM"))

	node_detail_lbl = Label.new()
	node_detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(node_detail_lbl)

func _build_focus_tab() -> void:
	var page := VBoxContainer.new()
	page.name = "国策树"
	page.add_theme_constant_override("separation", 6)
	tabs.add_child(page)
	focus_status_lbl = Label.new()
	focus_status_lbl.text = "点击蓝色边框的可用国策即可启动（橙色虚线为互斥路线）。"
	page.add_child(focus_status_lbl)
	focus_view = FocusTreeView.new()
	focus_view.focus_selected.connect(func(fid: String):
		_send_cmd({"SelectFocus": {"focus_id": fid}}, "启动国策 " + fid))
	page.add_child(focus_view)

func _build_politics_tab() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "政制法典"
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)
	scroll.add_child(page)

	active_law_lbl = Label.new()
	active_law_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(active_law_lbl)
	_mk_btn(page, "撤回当前立法议案（进入 2 年冷却）", func(): _send_cmd("CancelLawEnactment", "撤回议案"))

	var ig_t := Label.new()
	ig_t.text = "五大利益集团（权势总和严格等于 100%）"
	ig_t.add_theme_font_size_override("font_size", 15)
	page.add_child(ig_t)
	ig_box = VBoxContainer.new()
	ig_box.add_theme_constant_override("separation", 4)
	page.add_child(ig_box)

	movement_lbl = Label.new()
	movement_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(movement_lbl)

	var law_t := Label.new()
	law_t.text = "八大核心法典（三阶段表决制 · 合法性 <25% 禁止立法）"
	law_t.add_theme_font_size_override("font_size", 15)
	page.add_child(law_t)
	law_box = VBoxContainer.new()
	law_box.add_theme_constant_override("separation", 4)
	page.add_child(law_box)

func _build_market_tab() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "市场经营"
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)
	scroll.add_child(page)
	market_summary_lbl = Label.new()
	page.add_child(market_summary_lbl)
	goods_box = VBoxContainer.new()
	goods_box.add_theme_constant_override("separation", 4)
	page.add_child(goods_box)
	var tr_t := Label.new()
	tr_t.text = "活跃双边商路（运输损耗守恒记账）"
	tr_t.add_theme_font_size_override("font_size", 15)
	page.add_child(tr_t)
	trade_box = VBoxContainer.new()
	page.add_child(trade_box)

func _build_diplo_tab() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "外交博弈"
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)
	scroll.add_child(page)
	var dt := Label.new()
	dt.text = "诸邦邦交矩阵（义赈 2.5× 信任 · 同盟 · 禁运 · 外交博弈 · 宣战）"
	dt.add_theme_font_size_override("font_size", 15)
	page.add_child(dt)
	diplo_box = VBoxContainer.new()
	diplo_box.add_theme_constant_override("separation", 5)
	page.add_child(diplo_box)
	var pt := Label.new()
	pt.text = "进行中的外交博弈（紧张度达到 100 全面开战）"
	pt.add_theme_font_size_override("font_size", 15)
	page.add_child(pt)
	play_box = VBoxContainer.new()
	play_box.add_theme_constant_override("separation", 5)
	page.add_child(play_box)

func _build_military_tab() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "军事战区"
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)
	scroll.add_child(page)
	garrison_lbl = Label.new()
	garrison_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(garrison_lbl)
	var wt := Label.new()
	wt.text = "活跃战争与战区指挥（真实人口伤亡核销 · 围城 · 多条款和约）"
	wt.add_theme_font_size_override("font_size", 15)
	page.add_child(wt)
	war_box = VBoxContainer.new()
	war_box.add_theme_constant_override("separation", 6)
	page.add_child(war_box)

func _build_civ_tab() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "科技传统"
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)
	scroll.add_child(page)
	era_banner = TextureRect.new()
	era_banner.custom_minimum_size = Vector2(0, 170)
	era_banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	era_banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	page.add_child(era_banner)
	civ_summary_lbl = Label.new()
	civ_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(civ_summary_lbl)
	var dt := Label.new()
	dt.text = "纪元着力点（Civ 6/7 Era Dedication）"
	dt.add_theme_font_size_override("font_size", 14)
	page.add_child(dt)
	dedication_box = HBoxContainer.new()
	dedication_box.add_theme_constant_override("separation", 6)
	page.add_child(dedication_box)
	var tt := Label.new()
	tt.text = "七大文明传统树（消耗人文点解锁）"
	tt.add_theme_font_size_override("font_size", 14)
	page.add_child(tt)
	tradition_box = GridContainer.new()
	tradition_box.columns = 3
	tradition_box.add_theme_constant_override("h_separation", 8)
	tradition_box.add_theme_constant_override("v_separation", 8)
	page.add_child(tradition_box)

func _build_chronicle_tab() -> void:
	var page := VBoxContainer.new()
	page.name = "编年事件"
	page.add_theme_constant_override("separation", 6)
	tabs.add_child(page)
	event_box = VBoxContainer.new()
	event_box.add_theme_constant_override("separation", 4)
	page.add_child(event_box)
	var f_row := HBoxContainer.new()
	page.add_child(f_row)
	var f_title := Label.new()
	f_title.text = "政策预演沙盘（preview_fork · 只读不污染主世界）"
	f_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_row.add_child(f_title)
	var btn_prev := _mk_btn(f_row, "预演 5 年对比", _run_preview)
	btn_prev.name = "V2Preview"
	forecast_lbl = Label.new()
	forecast_lbl.text = "点击「预演 5 年对比」查看「修渠高仓」与「激进征调」未来 5 年的确定性摘要分叉。"
	forecast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(forecast_lbl)
	log_lbl = RichTextLabel.new()
	log_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_lbl.scroll_following = true
	page.add_child(log_lbl)

func _player_polity() -> Dictionary:
	var pid := int(snap.get("player_polity_id", 1))
	for p in snap.get("polities", []):
		if int(p.id) == pid:
			return p
	var arr: Array = snap.get("polities", [])
	return arr[0] if arr.size() > 0 else {}

func _polity_name(pid: int) -> String:
	for p in snap.get("polities", []):
		if int(p.id) == pid:
			return str(p.name)
	return "邦国#%d" % pid

func _show_toast(msg: String, is_error: bool = false) -> void:
	if toast_lbl == null:
		return
	toast_lbl.text = msg
	toast_lbl.add_theme_color_override("font_color", V3Theme.CINNABAR_SOFT if is_error else V3Theme.GOLD_BRIGHT)
	toast_lbl.modulate.a = 1.0
	if toast_tween != null and toast_tween.is_valid():
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_interval(2.6)
	toast_tween.tween_property(toast_lbl, "modulate:a", 0.0, 0.55)

func open_world(seed_str: String = "2026120601") -> bool:
	if not ClassDB.class_exists("HtmWorld"):
		status_lbl.text = "原生扩展 HtmWorld 不可用"
		return false
	if bridge == null:
		bridge = ClassDB.instantiate("HtmWorld")
	var cat_raw: String = bridge.call("v2_static_catalog")
	var cat_parsed = JSON.parse_string(cat_raw)
	if cat_parsed is Dictionary:
		catalog = cat_parsed
	var s1_raw: String = bridge.call("v2_stage1_catalog")
	var s1_parsed = JSON.parse_string(s1_raw)
	if s1_parsed is Dictionary and (s1_parsed.get("actions", []) as Array).size() > 0:
		stage1_catalog = s1_parsed
	elif FileAccess.file_exists("res://assets/packs/v3_data/mechanics_540_zh.json"):
		var fb = JSON.parse_string(FileAccess.get_file_as_string("res://assets/packs/v3_data/mechanics_540_zh.json"))
		if fb is Dictionary:
			stage1_catalog = fb
	if stage1_codex != null and not stage1_catalog.is_empty():
		stage1_codex.set_catalog(stage1_catalog)
	var raw: String = bridge.call("v2_causal_open", seed_str)
	var parsed = JSON.parse_string(raw)
	if not parsed is Dictionary or not parsed.get("ok", false):
		status_lbl.text = "初始化失败：" + str(parsed)
		return false
	snap = parsed
	log_lines.clear()
	hud.reset_session()
	hud.audit.clear()
	hud.peer=0
	hud.actor=0
	_populate_nodes()
	_append_log("开启 V3.0 第一阶段「大河初兴」（种子 %s · 6 邦国 64 聚落 · %d 项前封建玩法）" % [
		seed_str, (stage1_catalog.get("actions", []) as Array).size()])
	_refresh_view()
	_show_toast("空格运行 · T 百工营造 · L 四时簿")
	return true

func _populate_nodes() -> void:
	node_picker.clear()
	for n in snap.get("nodes", []):
		node_picker.add_item("%d · %s" % [int(n.id), str(n.name)], int(n.id))
	if node_picker.item_count > 0:
		selected_node = node_picker.get_item_id(0)

func _sync_node_picker() -> void:
	for i in range(node_picker.item_count):
		if node_picker.get_item_id(i) == selected_node:
			node_picker.select(i)
			return

func _advance(quarters: int) -> void:
	if bridge == null or snap.is_empty():
		return
	var raw: String = bridge.call("v2_causal_step", quarters)
	var parsed = JSON.parse_string(raw)
	if parsed is Dictionary and parsed.get("ok", false):
		snap = parsed
		var cal_s1 := str(snap.get("stage1_calendar_zh", TimeScale.format_calendar_zh(int(snap.quarter), granularity_id)))
		_append_log("%s · 总人口 %d · AI决策 %d · 战事 %d · 误差 (%d/%dg)" % [
			cal_s1, int(snap.total_pop), int(snap.ai_commands), int(snap.total_wars_fought),
			int(snap.pop_err), int(snap.grain_err_g)])
		_refresh_view()
		if not hud.running:_show_toast("推进至 " + cal_s1)
	else:
		var emsg := "推进失败：" + str(parsed)
		status_lbl.text = emsg
		_show_toast(emsg, true)

const DOMAIN_SFX := {
	"ForageDomestic": "sfx_s1_harvest_flute",
	"AgriSoil": "sfx_s1_harvest_flute",
	"HydraulicStore": "sfx_s1_canal_sluice",
	"CraftMetallurgy": "sfx_s1_bronze_pour",
	"BuildMonument": "sfx_s1_pottery",
	"SlaveryCorvee": "sfx_s1_slave_drum",
	"RitualCalendar": "sfx_s1_oracle_crack",
	"TribalLaw": "sfx_s1_clay_seal",
	"BarterTrade": "sfx_s1_cowrie",
	"DiplomacyOath": "sfx_s1_oath_horn",
	"MilitaryWar": "sfx_s1_stone_axe",
	"LoreHealthMig": "sfx_s1_temple_gong",
}

func _execute_stage1_action(action_id: String) -> void:
	open_map()
	hud.inspect_action(action_id)

func _send_cmd(payload, label: String) -> bool:
	if bridge == null or snap.is_empty():
		return false
	# Snapshots use Rust display IDs (StoneClay). Commands use SCREAMING_SNAKE_CASE.
	if payload is Dictionary:
		for kind in ["EstablishTradeRoute","SetTariff"]:
			if payload.has(kind):
				payload=payload.duplicate(true)
				payload[kind].good=str(payload[kind].good).to_snake_case().to_upper()
	var wire := JSON.stringify(payload)
	var raw: String = bridge.call("v2_causal_command", wire)
	var parsed = JSON.parse_string(raw)
	if parsed is Dictionary and parsed.get("ok", false):
		snap = parsed
		_append_log("[指令] %s · 累计指令 %d" % [label, int(snap.commands)])
		_refresh_view()
		_show_toast("✓ " + label)
		return true
	var emsg := str(parsed.get("error", parsed)) if parsed is Dictionary else str(parsed)
	status_lbl.text = "指令拒绝：" + emsg
	_show_toast("✗ " + emsg, true)
	sfx_requested.emit("sfx_crisis_alert")
	return false

func _run_preview() -> void:
	if bridge == null or snap.is_empty():
		return
	var a_raw: String = bridge.call("v2_causal_preview", JSON.stringify({"IrrigateAndFortifyGranary": {"settlement_id": selected_node}}), 20)
	var b_raw: String = bridge.call("v2_causal_preview", JSON.stringify({"AggressiveLevyNeglect": {"settlement_id": selected_node}}), 20)
	var a = JSON.parse_string(a_raw)
	var b = JSON.parse_string(b_raw)
	if a is Dictionary and b is Dictionary and a.get("ok", false) and b.get("ok", false):
		var diverged: bool = a.fork_digest != b.fork_digest
		var untouched: bool = a.live_digest == snap.digest and b.live_digest == snap.digest
		forecast_lbl.text = "5年预演完成 · 稳控 %s | 激进 %s · 分叉：%s · 主世界未污染：%s" % [
			str(a.fork_digest).left(10), str(b.fork_digest).left(10),
			"是" if diverged else "否", "是" if untouched else "否"]
		status_lbl.text = "政策预演完成（只读分叉）"

func _refresh_view() -> void:
	if snap.is_empty():
		return
	var q := int(snap.quarter)
	var eidx := int(snap.epoch_index)
	var fam: Dictionary = Visuals.family_for_epoch(eidx)
	var pp := _player_polity()
	var s1: Dictionary = pp.get("stage1", {}) if pp.get("stage1", null) is Dictionary else {}

	# Polity picker
	var cur_pid := int(snap.get("player_polity_id", 1))
	polity_picker.clear()
	var sel_idx := 0
	var pols: Array = snap.get("polities", [])
	for i in range(pols.size()):
		var p: Dictionary = pols[i]
		polity_picker.add_item("%s%s (%d城)" % [str(p.name), "[叛]" if p.is_rebel else "", int(p.nodes)], int(p.id))
		if int(p.id) == cur_pid:
			sel_idx = i
	if polity_picker.item_count > 0:
		polity_picker.select(sel_idx)

	epoch_lbl.text = "%s · %s · %s" % [str(s1.get("phase_name", "晚石器聚落")), str(pp.get("age", "寻常纪元")), fam["id"]]
	epoch_bar.value = q
	if eidx != last_epoch_idx:
		last_epoch_idx = eidx
		epoch_changed.emit(str(snap.epoch_audio))

	var cal := str(snap.get("stage1_calendar_zh", TimeScale.format_calendar_zh(q, granularity_id)))
	metrics_lbl.text = "%s (Q%d) ｜ 国库 %d ｜ 人口 %d (本邦 %d) ｜ 奴隶 %d · 徭役 %d · 虔敬 %.0f%% · 贝币 %d · 陶筹L%d ｜ 正统 %.0f%% ｜ 团结 %.0f%% ｜ 激进 %.0f%% ｜ 误差 %d/%dg" % [
		cal, q, int(pp.get("treasury", 0)), int(snap.total_pop), int(pp.get("pop", 0)),
		int(s1.get("slaves", 0)), int(s1.get("corvee", 0)), float(s1.get("piety_bps", 0)) / 100.0,
		int(s1.get("cowrie", 0)), int(s1.get("token_level", 0)),
		float(pp.get("legitimacy_bps", 0)) / 100.0, float(pp.get("unity_bps", 0)) / 100.0,
		float(pp.get("radicals_bps", 0)) / 100.0, int(snap.pop_err), int(snap.grain_err_g)]
	if not snap.get("residual_checked",false):metrics_lbl.text=metrics_lbl.text.split(" ｜ 误差")[0]+" ｜ 本季未结算"

	if hud.visible:
		hud.refresh()
		return
	continent_map.set_snapshot(snap, selected_node)
	_refresh_node_detail()
	var sel_grain_g := 0.0
	for n in snap.get("nodes", []):
		if int(n.id) == selected_node:
			sel_grain_g = float(n.grain_g)
			break
	if stage1_codex != null:
		stage1_codex.checks=JSON.parse_string(bridge.call("map_order_checks",selected_node,0))
		stage1_codex.update_state(pp, sel_grain_g)
	focus_view.set_data(catalog, pp)
	focus_status_lbl.text = "当前国策：%s · 已完成 %d / 35 · AI 自动运行中：%d 次" % [
		str(pp.get("focus_active", "")) if str(pp.get("focus_active", "")) != "" else "空闲（请选择）",
		(pp.get("focus_completed", []) as Array).size(), int(snap.get("ai_commands", 0))]
	_refresh_politics(pp)
	_refresh_market(pp)
	_refresh_diplo(cur_pid)
	_refresh_military(pp)
	_refresh_civ(pp)
	_refresh_events(pp)
	_refresh_outliner(pp)
	status_lbl.text = "摘要 %s · 已行第一阶段政令 %d/540 · AI决策 %d · 战事 %d · 裂变 %d" % [
		str(snap.digest).left(14), int(s1.get("executed_count", 0)),
		int(snap.get("ai_commands", 0)), int(snap.get("total_wars_fought", 0)), int(snap.get("total_secessions", 0))]

func _refresh_node_detail() -> void:
	for n in snap.get("nodes", []):
		if int(n.id) == selected_node:
			node_detail_lbl.text = "[%d] %s（%s）| 人口 %d (在役 %d · 组织 %.0f%%) | 官仓 %.1f t | 豪族 %.1f t | 控制 %.1f%% | 忠诚 %.1f%% | 粮价 %d钱 | 肥力 %.1f%% | 盐碱 %.1f%% | 水渠:%s | 堡垒:%d | 奇观:%s | 道路:%s" % [
				int(n.id), str(n.name), _polity_name(int(n.owner)), int(n.pop), int(n.troops),
				float(n.org_bps) / 100.0, float(n.grain_g) / 1000000.0, float(n.estate_g) / 1000000.0,
				float(n.control_bps) / 100.0, float(n.loyalty_bps) / 100.0, int(n.local_grain_price),
				float(n.soil_bps) / 100.0, float(n.salinity_bps) / 100.0,
				"有" if n.canal else "无", int(n.fort), "有" if n.wonder else "无", str(n.road)]
			return

func _refresh_politics(pp: Dictionary) -> void:
	var act = pp.get("active_law", null)
	if act is Dictionary:
		active_law_lbl.text = "立法中：%s → 第%d阶 [%s] · 进度 %.0f%% · 成功 %.1f%% | 推进 %.1f%% | 辩议 %.1f%% | 僵局 %.1f%% · 挫败 %d/3" % [
			str(act.name), int(act.target_tier) + 1, str(act.phase),
			float(act.progress_bps) / 100.0, float(act.success_bps) / 100.0,
			float(act.advance_bps) / 100.0, float(act.debate_bps) / 100.0,
			float(act.stall_bps) / 100.0, int(act.setbacks)]
	else:
		active_law_lbl.text = "当前无进行中议案 · 冷却：%d 季 · 效忠者 %.1f%% · 激进派 %.1f%%" % [
			int(pp.get("cooldown_q", 0)), float(pp.get("loyalists_bps", 0)) / 100.0,
			float(pp.get("radicals_bps", 0)) / 100.0]
	_clear(ig_box)
	for ig in pp.get("igs", []):
		var row := HBoxContainer.new()
		ig_box.add_child(row)
		var l := Label.new()
		l.custom_minimum_size.x = 290
		l.text = "%s · 权势 %.1f%% · 满意 %.1f%%" % [str(ig.name), float(ig.clout_bps) / 100.0, float(ig.sat_bps) / 100.0]
		row.add_child(l)
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.max_value = 10000
		bar.value = int(ig.clout_bps)
		bar.show_percentage = false
		row.add_child(bar)
		var sid := str(ig.id)
		_mk_btn(row, "授特权", func(): _send_cmd({"GrantPrivilege": {"stratum": sid}}, "授予特权 " + sid))
		_mk_btn(row, "弹压", func(): _send_cmd({"SuppressMovement": {"stratum": sid}}, "弹压运动 " + sid))

	var mvs: Array = pp.get("movements", [])
	if mvs.is_empty():
		movement_lbl.text = "政治运动：当前无活跃激进请愿运动。"
	else:
		var lines: Array[String] = ["活跃政治运动（激进 >=75% 触发独立革命！）："]
		for m in mvs:
			lines.append("• %s 要求改革「%s」 · 激进度 %.1f%%" % [str(m.stratum_name), str(m.slot_name), float(m.activism_bps) / 100.0])
		movement_lbl.text = "\n".join(lines)

	_clear(law_box)
	for lw in pp.get("law_tiers", []):
		var row := HBoxContainer.new()
		law_box.add_child(row)
		var slot := str(lw.slot)
		var tier := int(lw.tier)
		var l := Label.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text = "%s：第%d阶「%s」" % [str(lw.name), tier + 1, str(lw.tier_name)]
		row.add_child(l)
		if tier < 2:
			_mk_btn(row, "提议改革至第%d阶" % (tier + 2), func():
				_send_cmd({"StartLawEnactment": {"slot": slot, "target_tier": tier + 1}}, "提案改革 " + slot))
		else:
			var done_l := Label.new()
			done_l.text = "已达现代制"
			row.add_child(done_l)

func _refresh_market(pp: Dictionary) -> void:
	market_summary_lbl.text = "GDP 估值：%d · 市场通达度 (MAPI)：%.1f%% · 上季关税收入：%d · 价格区间：基准 ±75%%" % [
		int(pp.get("gdp", 0)), float(pp.get("mapi_bps", 7500)) / 100.0, int(pp.get("tariff_rev", 0))]
	_clear(goods_box)
	for g in pp.get("goods", []):
		var row := HBoxContainer.new()
		goods_box.add_child(row)
		var gid := str(g.id)
		var cur_t := int(g.tariff_bps)
		var short_txt := (" [短缺-%.0f%%]" % (float(g.shortage_bps) / 100.0)) if int(g.shortage_bps) > 0 else ""
		var l := Label.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text = "%s | 现价 %d (基%d · %.0f%%) | 买%d / 卖%d | 库存 %d | 关税 %.0f%%%s" % [
			str(g.name), int(g.price), int(g.base), float(g.ratio_bps) / 100.0,
			int(g.buy), int(g.sell), int(g.stock), float(cur_t) / 100.0, short_txt]
		row.add_child(l)
		_mk_btn(row, "补贴-10%", func(): _send_cmd({"SetTariff": {"good": gid, "tariff_bps": clampi(cur_t - 1000, -2500, 5000)}}, "调整关税"))
		_mk_btn(row, "加税+10%", func(): _send_cmd({"SetTariff": {"good": gid, "tariff_bps": clampi(cur_t + 1000, -2500, 5000)}}, "调整关税"))
	_clear(trade_box)
	var routes: Array = snap.get("trade_routes", [])
	if routes.is_empty():
		var empty_l := Label.new()
		empty_l.text = "暂无商路，可在「外交博弈」中向诸邦开辟通商航道。"
		trade_box.add_child(empty_l)
	for r in routes:
		var rl := Label.new()
		rl.text = "• %s → %s · %s · 计划 %d (%s)" % [_polity_name(int(r.from)), _polity_name(int(r.to)), str(r.good), int(r.volume), "已开通" if r.active else "禁运中断"]
		trade_box.add_child(rl)

func _refresh_diplo(cur_pid: int) -> void:
	_clear(diplo_box)
	for p in snap.get("polities", []):
		var pid := int(p.id)
		if pid == cur_pid:
			continue
		var row := HBoxContainer.new()
		diplo_box.add_child(row)
		var rel: Dictionary = p.get("rel_to_player", {}) if p.get("rel_to_player", null) is Dictionary else {}
		var tag := "[战]" if rel.get("at_war", false) else ("[盟]" if rel.get("allied", false) else ("[禁运]" if rel.get("embargo", false) else ""))
		var l := Label.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text = "%s%s (%s·%d城·%d兵) | 信任 %.0f%% | AE %.0f%%" % [
			str(p.name), tag, str(p.personality), int(p.nodes), int(p.troops),
			float(rel.get("trust_bps", 3000)) / 100.0, float(rel.get("ae_bps", 0)) / 100.0]
		row.add_child(l)
		_mk_btn(row, "义赈", func(): _send_cmd({"SendFamineRelief": {"peer_polity": pid, "grain_g": 2000000}}, "义赈 " + _polity_name(pid)))
		_mk_btn(row, "通商", func(): _send_cmd({"EstablishTradeRoute": {"peer_polity": pid, "good": "Timber"}}, "开通木材商路"))
		_mk_btn(row, "结盟", func(): _send_cmd({"SignAlliance": {"peer_polity": pid}}, "缔结同盟"))
		_mk_btn(row, "禁运", func(): _send_cmd({"ToggleEmbargo": {"peer_polity": pid}}, "切换禁运"))
		_mk_btn(row, "外交博弈", func(): _send_cmd({"StartDiplomaticPlay": {"target_polity": pid, "demand": "CedeFrontier"}}, "发起割地博弈"))
		_mk_btn(row, "宣战", func(): _send_cmd({"DeclareWar": {"target_polity": pid, "demand": "CedeFrontier"}}, "直接宣战"))

	_clear(play_box)
	var plays: Array = snap.get("plays", [])
	if plays.is_empty():
		var el := Label.new()
		el.text = "当前无进行中的外交博弈。"
		play_box.add_child(el)
	for pl in plays:
		var row := HBoxContainer.new()
		play_box.add_child(row)
		var plid := int(pl.id)
		var l := Label.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text = "博弈#%d：%s → %s [%s] · 紧张度 %d/100 · 机动 %d/%d" % [
			plid, _polity_name(int(pl.initiator)), _polity_name(int(pl.target)),
			str(pl.demand), int(pl.escalation), int(pl.init_maneuvers), int(pl.targ_maneuvers)]
		row.add_child(l)
		if int(pl.target) == cur_pid:
			_mk_btn(row, "屈服避战", func(): _send_cmd({"BackDownPlay": {"play_id": plid}}, "屈服妥协"))

func _refresh_military(pp: Dictionary) -> void:
	garrison_lbl.text = "本邦在役兵力：%d · 累计世界战死人口：%d（全数在人口守恒账本中核销） · 累计战事：%d" % [
		int(pp.get("troops", 0)), int(snap.get("total_war_casualties", 0)), int(snap.get("total_wars_fought", 0))]
	_clear(war_box)
	var wars: Array = snap.get("wars", [])
	if wars.is_empty():
		var wl := Label.new()
		wl.text = "天下承平，当前无活跃战事。"
		war_box.add_child(wl)
	for w in wars:
		var wid := int(w.id)
		var box := VBoxContainer.new()
		war_box.add_child(box)
		var l := Label.new()
		l.text = "战事#%d [%s] · 战争分数 %.1f%% · 围城 %.0f%% · 争夺节点 #%d · 历时 %d 季 · 伤亡 %d" % [
			wid, str(w.demand), float(w.warscore_bps) / 100.0, float(w.siege_bps) / 100.0,
			int(w.contested_node), int(w.quarters), int(w.casualties)]
		box.add_child(l)
		var row := HBoxContainer.new()
		box.add_child(row)
		_mk_btn(row, "进攻", func(): _send_cmd({"SetWarPosture": {"war_id": wid, "posture": "Advance"}}, "设为进攻"))
		_mk_btn(row, "固守", func(): _send_cmd({"SetWarPosture": {"war_id": wid, "posture": "Defend"}}, "设为固守"))
		_mk_btn(row, "围城", func(): _send_cmd({"SetWarPosture": {"war_id": wid, "posture": "Besiege"}}, "设为围城"))
		_mk_btn(row, "白和", func(): _send_cmd({"OfferPeace": {"war_id": wid, "terms": "WhitePeace"}}, "提议白和"))
		_mk_btn(row, "割地议和", func(): _send_cmd({"OfferPeace": {"war_id": wid, "terms": "AnnexOccupied"}}, "要求割地"))
		_mk_btn(row, "赔款议和", func(): _send_cmd({"OfferPeace": {"war_id": wid, "terms": "WarReparations"}}, "要求赔款"))

func _refresh_civ(pp: Dictionary) -> void:
	var eidx := int(snap.get("epoch_index", 0))
	var splash := "res://assets/packs/v2_art/era_splash_ancient.jpg"
	if eidx >= 8:
		splash = "res://assets/packs/v2_art/era_splash_industrial.jpg"
	elif eidx >= 7:
		splash = "res://assets/packs/v2_art/era_splash_maritime.jpg"
	elif eidx >= 5:
		splash = "res://assets/packs/v2_art/era_splash_axial.jpg"
	elif eidx >= 3:
		splash = "res://assets/packs/v2_art/era_splash_bronze.jpg"
	if era_banner != null and ResourceLoader.exists(splash):
		era_banner.texture = load(splash) as Texture2D
	civ_summary_lbl.text = "当前纪元状态：%s ｜ 时代分：%d ｜ 人文点：%d ｜ 已落成奇观：%d" % [
		str(pp.get("age", "寻常纪元")), int(pp.get("era_score", 0)),
		int(pp.get("civic_points", 0)), int(pp.get("wonders", 0))]
	_clear(dedication_box)
	var cur_ded := str(pp.get("dedication", ""))
	for d in catalog.get("dedications", []):
		var did := str(d.id)
		var b := _mk_btn(dedication_box, ("★ " if did == cur_ded else "") + str(d.title), func():
			_send_cmd({"PickDedication": {"dedication_id": did}}, "切换着力点 " + str(d.title)))
		b.tooltip_text = str(d.desc)
	_clear(tradition_box)
	var unlocked: Array = pp.get("traditions", [])
	for t in catalog.get("traditions", []):
		var tid := str(t.id)
		var has_it := tid in unlocked
		var b := _mk_btn(tradition_box, ("✓ " if has_it else "") + str(t.name), func():
			_send_cmd({"UnlockTradition": {"tree": tid}}, "解锁传统 " + str(t.name)))
		b.disabled = has_it

func _refresh_events(pp: Dictionary) -> void:
	_clear(event_box)
	var act_evt = pp.get("active_event", null)
	if act_evt is Dictionary:
		var title := Label.new()
		title.text = "【待决历史事件】" + str(act_evt.title)
		title.add_theme_font_size_override("font_size", 16)
		event_box.add_child(title)
		var body := Label.new()
		body.text = str(act_evt.body)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		event_box.add_child(body)
		var row := HBoxContainer.new()
		event_box.add_child(row)
		var eid := str(act_evt.id)
		for ev in catalog.get("events", []):
			if str(ev.id) == eid:
				for ch in ev.get("choices", []):
					var cidx := int(ch.idx)
					var btn := _mk_btn(row, str(ch.label), func():
						_send_cmd({"ResolveEvent": {"event_id": eid, "choice_idx": cidx}}, "抉择：" + str(ch.label)))
					btn.tooltip_text = str(ch.desc)
				break
	else:
		var l := Label.new()
		l.text = "当前无待决历史事件（随季度推进触发）。"
		event_box.add_child(l)
	var lines: Array[String] = []
	for c in snap.get("chronicle", []):
		lines.append(str(c))
	for l in log_lines:
		lines.append(l)
	log_lbl.text = "\n".join(lines.slice(maxi(0, lines.size() - 60)))

func _refresh_outliner(pp: Dictionary) -> void:
	var s1: Dictionary = pp.get("stage1", {}) if pp.get("stage1", null) is Dictionary else {}
	var lines: Array[String] = []
	lines.append("【%s】" % str(pp.get("name", "")))
	lines.append("社会：%s" % str(s1.get("phase_name", "晚石器聚落")))
	lines.append("政令：%d / 540 项" % int(s1.get("executed_count", 0)))
	lines.append("奴隶：%d · 徭役：%d" % [int(s1.get("slaves", 0)), int(s1.get("corvee", 0))])
	lines.append("虔敬：%.0f%% · 贝币：%d" % [float(s1.get("piety_bps", 0)) / 100.0, int(s1.get("cowrie", 0))])
	lines.append("陶筹：L%d (+%.1f%%)" % [int(s1.get("token_level", 0)), float(s1.get("token_bonus_bps", 0)) / 100.0])
	lines.append("国库：%d · GDP：%d" % [int(pp.get("treasury", 0)), int(pp.get("gdp", 0))])
	lines.append("纪元：%s (%d)" % [str(pp.get("age", "")), int(pp.get("era_score", 0))])
	var fa := str(pp.get("focus_active", ""))
	lines.append("国策：%s" % (("%s %d/%d" % [fa, int(pp.get("focus_elapsed", 0)), int(pp.get("focus_total", 0))]) if fa != "" else "空闲"))
	var al = pp.get("active_law", null)
	lines.append("立法：%s" % (("%s %.0f%%" % [str(al.name), float(al.progress_bps) / 100.0]) if al is Dictionary else "空闲"))
	var ev = pp.get("active_event", null)
	if ev is Dictionary:
		lines.append("⚠ 待决事件：%s" % str(ev.title))
	var plays: Array = snap.get("plays", [])
	if plays.size() > 0:
		lines.append("⚠ 外交博弈：%d 场" % plays.size())
	var wars: Array = snap.get("wars", [])
	if wars.size() > 0:
		lines.append("⚔ 进行战争：%d 场" % wars.size())
	var mvs: Array = pp.get("movements", [])
	if mvs.size() > 0:
		lines.append("🔥 动荡运动：%d 项" % mvs.size())
	lines.append("— 全球态势 —")
	lines.append("邦国数：%d（含义军）" % (snap.get("polities", []) as Array).size())
	lines.append("AI 累计决策：%d" % int(snap.get("ai_commands", 0)))
	lines.append("累计裂变：%d" % int(snap.get("total_secessions", 0)))
	outliner_lbl.text = "\n".join(lines)

func _append_log(msg: String) -> void:
	log_lines.append(msg)
	if log_lines.size() > 40:
		log_lines.pop_front()

func _export_snapshot() -> void:
	if snap.is_empty():
		return
	var path := "user://v2_millennia_snapshot.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(snap, "\t"))
		f.close()
		status_lbl.text = "已导出快照：" + ProjectSettings.globalize_path(path)
	else:
		status_lbl.text = "导出失败"
