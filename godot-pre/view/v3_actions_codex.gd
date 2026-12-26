extends VBoxContainer
## V3.0 Stage-1 「万象政令 · 540 项」 Interactive Decree Desk.
## Displays live sub-phase progression (晚石器聚落 → 早期奴隶城邦), honest chronology note,
## 12 domain filter chips, phase filter, keyword search, affordance filter, and paginated action cards.

signal execute_requested(action_id: String)

const V3Theme := preload("res://view/v3_theme.gd")

const PAGE_SIZE := 24

var stage1_catalog: Dictionary = {}
var all_actions: Array = []
var domains: Array = []
var phases: Array = []
var current_polity: Dictionary = {}
var current_node_grain_t := 0.0

var filter_domain := ""
var filter_phase := -1
var filter_text := ""
var filter_available_only := false
var page_index := 0
var _dirty := false

var phase_lbl: Label
var phase_bar: ProgressBar
var stats_lbl: Label
var note_lbl: Label
var domain_row: HFlowContainer
var domain_buttons: Dictionary = {}
var phase_picker: OptionButton
var search_edit: LineEdit
var avail_check: CheckButton
var count_lbl: Label
var grid: GridContainer
var page_lbl: Label
var prev_btn: Button
var next_btn: Button

func _ready() -> void:
	name = "万象政令(540)"
	add_theme_constant_override("separation", 7)
	visibility_changed.connect(func():
		if is_visible_in_tree() and _dirty:
			_dirty = false
			_render_cards())
	_build_ui()

func _build_ui() -> void:
	# 1. Stage-1 Evolution Header Panel
	var hdr := PanelContainer.new()
	hdr.add_theme_stylebox_override("panel", V3Theme.box(V3Theme.CARD_BG, V3Theme.GOLD_EDGE, 6, 12, 8, 1, true))
	add_child(hdr)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	hdr.add_child(hv)

	var top_r := HBoxContainer.new()
	top_r.add_theme_constant_override("separation", 10)
	hv.add_child(top_r)
	phase_lbl = Label.new()
	V3Theme.style_title(phase_lbl, 16)
	phase_lbl.text = "第一阶段：晚石器聚落（0 / 110 项达成早期奴隶城邦）"
	phase_lbl.custom_minimum_size.x = 380
	top_r.add_child(phase_lbl)
	phase_bar = ProgressBar.new()
	phase_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	phase_bar.max_value = 110
	phase_bar.show_percentage = false
	phase_bar.custom_minimum_size.y = 12
	top_r.add_child(phase_bar)

	stats_lbl = Label.new()
	V3Theme.style_numeric(stats_lbl, 13, V3Theme.TEXT_PARCHMENT)
	stats_lbl.text = "奴隶劳力: 12 ｜ 徭役池: 40 ｜ 神权虔敬: 42% ｜ 贝币信用: 60 ｜ 陶筹记账: L0 (+0% 控制)"
	stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hv.add_child(stats_lbl)

	note_lbl = Label.new()
	note_lbl.add_theme_font_size_override("font_size", 11)
	note_lbl.add_theme_color_override("font_color", V3Theme.TEXT_SAGE)
	note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_lbl.text = "历史年表说明：加载中……"
	hv.add_child(note_lbl)

	# 2. Domain filter pills (12 domains + All)
	domain_row = HFlowContainer.new()
	domain_row.add_theme_constant_override("h_separation", 5)
	domain_row.add_theme_constant_override("v_separation", 4)
	add_child(domain_row)

	# 3. Search / Phase / Affordance bar
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	add_child(bar)
	search_edit = LineEdit.new()
	search_edit.name = "V3SearchInput"
	search_edit.placeholder_text = "搜索 540 项政令（例：彩陶、债奴、青铜、堰闸、历法、盟誓）"
	search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_edit.text_changed.connect(func(txt: String):
		filter_text = txt.strip_edges()
		page_index = 0
		_render_cards())
	bar.add_child(search_edit)

	phase_picker = OptionButton.new()
	phase_picker.custom_minimum_size.x = 148
	phase_picker.add_item("全部时期", -1)
	phase_picker.item_selected.connect(func(idx: int):
		filter_phase = phase_picker.get_item_id(idx)
		page_index = 0
		_render_cards())
	bar.add_child(phase_picker)

	avail_check = CheckButton.new()
	avail_check.text = "仅看可执行"
	avail_check.toggled.connect(func(on: bool):
		filter_available_only = on
		page_index = 0
		_render_cards())
	bar.add_child(avail_check)

	count_lbl = Label.new()
	V3Theme.style_numeric(count_lbl, 12, V3Theme.GOLD_BRIGHT)
	count_lbl.custom_minimum_size.x = 84
	count_lbl.text = "匹配 0 项"
	bar.add_child(count_lbl)

	# 4. Scrollable Action Cards Grid
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	grid = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)

	# 5. Pagination footer
	var pg := HBoxContainer.new()
	pg.add_theme_constant_override("separation", 8)
	pg.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(pg)
	prev_btn = Button.new()
	prev_btn.text = "◀ 上一页"
	prev_btn.pressed.connect(func():
		if page_index > 0:
			page_index -= 1
			_render_cards())
	pg.add_child(prev_btn)
	page_lbl = Label.new()
	V3Theme.style_numeric(page_lbl, 13, V3Theme.TEXT_PARCHMENT)
	page_lbl.text = "第 1 / 1 页"
	pg.add_child(page_lbl)
	next_btn = Button.new()
	next_btn.text = "下一页 ▶"
	next_btn.pressed.connect(func():
		page_index += 1
		_render_cards())
	pg.add_child(next_btn)

func set_catalog(data: Dictionary) -> void:
	stage1_catalog = data
	all_actions = data.get("actions", [])
	domains = data.get("domains", [])
	phases = data.get("phases", [])
	note_lbl.text = str(data.get("chronology_note", ""))

	for c in domain_row.get_children():
		domain_row.remove_child(c)
		c.queue_free()
	domain_buttons.clear()

	var all_btn := Button.new()
	all_btn.text = "全部 (%d)" % all_actions.size()
	all_btn.toggle_mode = true
	all_btn.button_pressed = true
	all_btn.pressed.connect(func():
		filter_domain = ""
		page_index = 0
		_update_domain_btns()
		_render_cards())
	domain_row.add_child(all_btn)
	domain_buttons[""] = all_btn

	for d in domains:
		var did := str(d.get("id", ""))
		var dname := str(d.get("short", did))
		var dcnt := int(d.get("count", 0))
		var b := Button.new()
		b.text = "%s %d" % [dname, dcnt]
		b.toggle_mode = true
		b.pressed.connect(func():
			filter_domain = did
			page_index = 0
			_update_domain_btns()
			_render_cards())
		domain_row.add_child(b)
		domain_buttons[did] = b

	phase_picker.clear()
	phase_picker.add_item("全部时期 (0-5)", -1)
	for p in phases:
		phase_picker.add_item("第%d期 · %s" % [int(p.get("id", 0)), str(p.get("name", ""))], int(p.get("id", 0)))

	_update_domain_btns()
	_render_cards()

func _update_domain_btns() -> void:
	for k in domain_buttons:
		var b: Button = domain_buttons[k]
		var active := (str(k) == filter_domain)
		b.set_pressed_no_signal(active)
		if active:
			b.add_theme_stylebox_override("normal", V3Theme.box(V3Theme.JADE_DARK, V3Theme.GOLD_BRIGHT, 5, 8, 4, 1, false))
			b.add_theme_stylebox_override("pressed", V3Theme.box(V3Theme.JADE_DARK, V3Theme.GOLD_BRIGHT, 5, 8, 4, 2, false))
		else:
			b.remove_theme_stylebox_override("normal")
			b.remove_theme_stylebox_override("pressed")

func update_state(polity: Dictionary, node_grain_g: float) -> void:
	current_polity = polity
	current_node_grain_t = node_grain_g / 1000000.0
	var s1: Dictionary = polity.get("stage1", {}) if polity.get("stage1", null) is Dictionary else {}
	var exec_cnt := int(s1.get("executed_count", 0))
	var pname := str(s1.get("phase_name", "晚石器聚落"))
	var ph := int(s1.get("phase", 0))
	phase_lbl.text = "第 %d 期 · %s（已颁行 %d / %d 项）" % [ph, pname, exec_cnt, all_actions.size()]
	phase_bar.value = mini(exec_cnt, 110)
	stats_lbl.text = "奴隶劳力: %d ｜ 徭役池: %d ｜ 神权虔敬: %.0f%% ｜ 贝币信用: %d ｜ 陶筹: L%d (+%.1f%% 控税) ｜ 国库: %d ｜ 本城仓粮: %.1f t" % [
		int(s1.get("slaves", 0)),
		int(s1.get("corvee", 0)),
		float(s1.get("piety_bps", 0)) / 100.0,
		int(s1.get("cowrie", 0)),
		int(s1.get("token_level", 0)),
		float(s1.get("token_bonus_bps", 0)) / 100.0,
		int(polity.get("treasury", 0)),
		current_node_grain_t,
	]
	if is_visible_in_tree():
		_dirty = false
		_render_cards()
	else:
		_dirty = true

func _fx_badges(a: Dictionary) -> Array[String]:
	var fx: Dictionary = a.get("fx", {}) if a.get("fx", null) is Dictionary else {}
	var out: Array[String] = []
	var mapping := [
		["grain_t", "粮", "t", 1.0],
		["cap_t", "仓容", "t", 1.0],
		["soil", "地力", "%", 0.01],
		["salinity", "盐碱", "%", 0.01],
		["control", "控制", "%", 0.01],
		["loyalty", "忠诚", "%", 0.01],
		["treasury", "国库", "", 1.0],
		["legitimacy", "正统", "%", 0.01],
		["unity", "凝聚", "%", 0.01],
		["radicals", "激进", "%", 0.01],
		["loyalists", "拥戴", "%", 0.01],
		["slave", "奴隶", "", 1.0],
		["corvee", "徭役", "", 1.0],
		["piety", "虔敬", "%", 0.01],
		["cowrie", "贝币", "", 1.0],
		["timber", "木", "", 1.0],
		["stone", "石陶", "", 1.0],
		["copper", "铜", "", 1.0],
		["tin", "锡", "", 1.0],
		["org", "战备", "%", 0.01],
		["trust", "信誉", "%", 0.01],
		["civic", "人文", "", 1.0],
		["era", "时代分", "", 1.0],
	]
	for item in mapping:
		var key := str(item[0])
		var raw := int(fx.get(key, 0))
		if raw != 0:
			var sc := float(item[3])
			var sign := "+" if raw > 0 else ""
			if sc < 1.0:
				out.append("%s%s%.1f%s" % [str(item[1]), sign, float(raw) * sc, str(item[2])])
			else:
				out.append("%s%s%d%s" % [str(item[1]), sign, raw, str(item[2])])
	if bool(fx.get("token", false)):
		out.append("陶筹记账↑")
	if bool(fx.get("canal", false)):
		out.append("修筑水渠")
	if bool(fx.get("drainage", false)):
		out.append("排碱沟")
	if bool(fx.get("pottery", false)):
		out.append("陶窖防霉")
	if bool(fx.get("fort", false)):
		out.append("筑防寨")
	if bool(fx.get("road", false)):
		out.append("整修石道")
	if bool(fx.get("wonder", false)):
		out.append("★巨构奇观")
	return out

func _render_cards() -> void:
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()

	var s1: Dictionary = current_polity.get("stage1", {}) if current_polity.get("stage1", null) is Dictionary else {}
	var cds: Dictionary = s1.get("cooldowns", {}) if s1.get("cooldowns", null) is Dictionary else {}
	var cur_phase := int(s1.get("phase", 0))
	var exec_ids: Array = s1.get("executed_ids", [])
	var exec_map: Dictionary = {}
	for eid in exec_ids:
		exec_map[str(eid)] = true
	var treasury := int(current_polity.get("treasury", 0))
	var corvee := int(s1.get("corvee", 0))
	var slaves := int(s1.get("slaves", 0))

	var filtered: Array = []
	var q := filter_text.to_lower()
	for a in all_actions:
		if filter_domain != "" and str(a.get("domain", "")) != filter_domain:
			continue
		if filter_phase >= 0 and int(a.get("phase", 0)) != filter_phase:
			continue
		if q != "":
			var hay := (str(a.get("id", "")) + " " + str(a.get("title", "")) + " " + str(a.get("desc", "")) + " " + str(a.get("domain_name", ""))).to_lower()
			if not hay.contains(q):
				continue
		var aid := str(a.get("id", ""))
		var fx: Dictionary = a.get("fx", {}) if a.get("fx", null) is Dictionary else {}
		var cd_rem := int(cds.get(aid, 0))
		var phase_ok := int(a.get("phase", 0)) <= cur_phase + 1
		var affordable := phase_ok and treasury >= int(a.get("treasury_cost", 0)) and corvee >= int(a.get("corvee_cost", 0)) and slaves >= maxi(0, -int(fx.get("slave", 0))) and current_node_grain_t >= float(a.get("grain_cost_t", 0)) and cd_rem == 0
		if filter_available_only and not affordable:
			continue
		filtered.append(a)

	var total := filtered.size()
	var total_pages := maxi(1, int(ceil(float(total) / float(PAGE_SIZE))))
	page_index = clampi(page_index, 0, total_pages - 1)
	count_lbl.text = "匹配 %d 项" % total
	page_lbl.text = "第 %d / %d 页（共 %d 项）" % [page_index + 1, total_pages, total]
	prev_btn.disabled = page_index <= 0
	next_btn.disabled = page_index >= total_pages - 1

	var start := page_index * PAGE_SIZE
	var finish := mini(start + PAGE_SIZE, total)
	for i in range(start, finish):
		var a: Dictionary = filtered[i]
		var aid := str(a.get("id", ""))
		var fx: Dictionary = a.get("fx", {}) if a.get("fx", null) is Dictionary else {}
		var cd_rem := int(cds.get(aid, 0))
		var done_once := exec_map.has(aid)
		var tc := int(a.get("treasury_cost", 0))
		var gc := int(a.get("grain_cost_t", 0))
		var cc := int(a.get("corvee_cost", 0))
		var sc := maxi(0, -int(fx.get("slave", 0)))
		var aphase := int(a.get("phase", 0))
		var phase_ok := aphase <= cur_phase + 1
		var can_exec := phase_ok and cd_rem == 0 and treasury >= tc and corvee >= cc and slaves >= sc and current_node_grain_t >= float(gc)

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var edge := V3Theme.JADE if done_once else (V3Theme.GOLD_EDGE if can_exec else V3Theme.GOLD_DIM.darkened(0.25))
		var bg := V3Theme.CARD_BG if can_exec else V3Theme.CARD_LOCKED
		card.add_theme_stylebox_override("panel", V3Theme.box(bg, edge, 6, 10, 8, 1, false))
		grid.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		card.add_child(vb)

		var hr := HBoxContainer.new()
		hr.add_theme_constant_override("separation", 6)
		vb.add_child(hr)
		var id_pill := V3Theme.make_pill("%s·%d期" % [aid, aphase], Color("#162120"), V3Theme.GOLD_DIM, V3Theme.GOLD_BRIGHT)
		hr.add_child(id_pill)
		var title := Label.new()
		title.text = ("✓ " if done_once else "") + str(a.get("title", ""))
		title.add_theme_font_size_override("font_size", 14)
		title.add_theme_color_override("font_color", V3Theme.TEXT_PARCHMENT if can_exec else V3Theme.TEXT_SAGE)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title.tooltip_text = str(a.get("title", ""))
		hr.add_child(title)

		var desc := Label.new()
		desc.text = str(a.get("desc", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", V3Theme.TEXT_SAGE)
		desc.custom_minimum_size.y = 32
		vb.add_child(desc)

		var fx_flow := HFlowContainer.new()
		fx_flow.add_theme_constant_override("h_separation", 4)
		fx_flow.add_theme_constant_override("v_separation", 3)
		vb.add_child(fx_flow)
		var badges := _fx_badges(a)
		for bi in range(mini(badges.size(), 6)):
			fx_flow.add_child(V3Theme.make_pill(badges[bi], Color("#1e312e"), V3Theme.JADE.darkened(0.25), Color("#cdebe2")))

		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 6)
		vb.add_child(foot)
		var cost_parts: Array[String] = []
		if tc > 0:
			cost_parts.append("币%d" % tc)
		if gc > 0:
			cost_parts.append("粮%dt" % gc)
		if cc > 0:
			cost_parts.append("役%d" % cc)
		if sc > 0:
			cost_parts.append("奴%d" % sc)
		if cost_parts.is_empty():
			cost_parts.append("无消耗")
		var cost_l := Label.new()
		cost_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cost_l.add_theme_font_size_override("font_size", 11)
		cost_l.add_theme_color_override("font_color", V3Theme.AMBER)
		cost_l.text = "耗：" + " ".join(cost_parts) + (" · CD:%d季" % cd_rem if cd_rem > 0 else " · CD:%d季" % int(a.get("cooldown_q", 4)))
		foot.add_child(cost_l)

		var btn_label := "需%d期" % maxi(0, aphase - 1) if not phase_ok else ("冷却" if cd_rem > 0 else ("颁行" if can_exec else "不足"))
		var btn := V3Theme.make_seal_button(btn_label, func():
			execute_requested.emit(aid), V3Theme.CINNABAR if can_exec else Color("#4a4a46"))
		btn.disabled = not can_exec
		foot.add_child(btn)
