extends PanelContainer
## Interactive V2.0 Ten-Epoch / 64-Settlement Causal Millennia Sandbox.
## Runs entirely in memory via `HtmWorld` without touching the frozen `FrozenV251` baseline.

signal dismissed()
signal epoch_changed(audio_slot: String)

const TimeScale := preload("res://view/time_scale_control.gd")
const Visuals := preload("res://view/v2_epoch_visuals.gd")

const EPOCH_TITLES := [
	"E01 新石器黎明", "E02 陶作与定居潮", "E03 大河公议与水工", "E04 青铜与盟誓城邑", "E05 邦国法典与礼乐",
	"E06 铁器与轴心百家", "E07 古典帝国与丝路", "E08 封建庄园与海陆网", "E09 大航海与早期近代", "E10 工业革命与现代纪元"
]
const LAW_SLOTS := ["Power", "Land", "Taxation", "Storage", "Trade", "Military", "Education", "Frontier"]

var bridge: Object
var snap: Dictionary = {}
var granularity_id := 1
var selected_node := 101
var law_cursor := 0
var log_lines: Array[String] = []
var last_epoch_idx := -1

var header_lbl: Label
var epoch_bar: ProgressBar
var epoch_lbl: Label
var metrics_lbl: Label
var basins_lbl: Label
var node_picker: OptionButton
var node_detail_lbl: Label
var gran_picker: OptionButton
var forecast_lbl: Label
var log_lbl: RichTextLabel
var status_lbl: Label

func _ready() -> void:
	name = "V2MillenniaDesk"
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 36
	offset_top = 36
	offset_right = -36
	offset_bottom = -36
	_build_ui()

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)

	# Header
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)
	header_lbl = Label.new()
	header_lbl.text = "文明纪元：人类万年史  ·  V2.0 正式版（64 聚落大陆沙盘）"
	header_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_lbl.add_theme_font_size_override("font_size", 20)
	top.add_child(header_lbl)
	gran_picker = OptionButton.new()
	gran_picker.name = "V2Granularity"
	for entry in TimeScale.MODES:
		gran_picker.add_item(entry["label"], entry["id"])
	gran_picker.select(granularity_id)
	gran_picker.item_selected.connect(func(idx: int):
		granularity_id = gran_picker.get_item_id(idx)
		_refresh_view())
	top.add_child(gran_picker)
	var btn_step := _mk_btn(top, "推进一步", func(): _advance(TimeScale.step_quarters(granularity_id)))
	btn_step.name = "V2Step"
	var btn_decade := _mk_btn(top, "巡航 10 年", func(): _advance(40))
	btn_decade.name = "V2Decade"
	var btn_close := _mk_btn(top, "返回河谷", func():
		hide()
		dismissed.emit())
	btn_close.name = "V2Close"

	# Epoch timeline bar
	var epoch_row := HBoxContainer.new()
	epoch_row.add_theme_constant_override("separation", 10)
	root.add_child(epoch_row)
	epoch_lbl = Label.new()
	epoch_lbl.custom_minimum_size.x = 310
	epoch_lbl.text = "E01 新石器黎明 · G1 石器陶作聚落"
	epoch_row.add_child(epoch_lbl)
	epoch_bar = ProgressBar.new()
	epoch_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	epoch_bar.max_value = 40000
	epoch_bar.show_percentage = false
	epoch_bar.custom_minimum_size.y = 14
	epoch_row.add_child(epoch_bar)

	# Conservation metrics
	metrics_lbl = Label.new()
	metrics_lbl.text = "尚未初始化万年沙盘"
	metrics_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(metrics_lbl)

	# Main split body
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)

	# Left column: 6 basins + node inspector
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	var b_title := Label.new()
	b_title.text = "六大流域总览（64 聚落 · 实时整数账本）"
	b_title.add_theme_font_size_override("font_size", 15)
	left.add_child(b_title)
	basins_lbl = Label.new()
	basins_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(basins_lbl)

	var node_row := HBoxContainer.new()
	left.add_child(node_row)
	var n_lbl := Label.new()
	n_lbl.text = "目标聚落："
	node_row.add_child(n_lbl)
	node_picker = OptionButton.new()
	node_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node_picker.item_selected.connect(func(idx: int):
		selected_node = node_picker.get_item_id(idx)
		_refresh_node_detail())
	node_row.add_child(node_picker)
	node_detail_lbl = Label.new()
	node_detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(node_detail_lbl)

	# Causal decree buttons
	var dec_title := Label.new()
	dec_title.text = "真实因果指令（直写人口年龄槽 / 粮仓 / 豪族财富 / 官道）"
	dec_title.add_theme_font_size_override("font_size", 15)
	left.add_child(dec_title)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	left.add_child(grid)
	_mk_btn(grid, "修渠高仓稳控", func(): _send_cmd({"IrrigateAndFortifyGranary": {"settlement_id": selected_node}}, "修渠高仓稳控"))
	_mk_btn(grid, "激进征调失修", func(): _send_cmd({"AggressiveLevyNeglect": {"settlement_id": selected_node}}, "激进征调失修"))
	_mk_btn(grid, "升级官道", func(): _send_cmd({"UpgradeRoad": {"settlement_id": selected_node}}, "升级官道"))
	_mk_btn(grid, "推进法典", func():
		var slot: String = LAW_SLOTS[law_cursor % LAW_SLOTS.size()]
		law_cursor += 1
		_send_cmd({"ProposeLaw": {"slot": slot}}, "推进法典：" + slot))
	_mk_btn(grid, "荒年义赈(2.5×)", func(): _send_cmd({"SendFamineRelief": {"peer_polity": 2, "grain_g": 2000000}}, "向邻邦义赈 2t"))
	_mk_btn(grid, "征调戍卒 20", func(): _send_cmd({"MobilizeCohort": {"settlement_id": selected_node, "troops": 20}}, "征调 20 名青壮"))
	_mk_btn(grid, "解甲归田", func(): _send_cmd({"DemobilizeCohort": {"settlement_id": selected_node}}, "全额归槽复员"))
	_mk_btn(grid, "切换生产方式", func(): _send_cmd({"SwitchProductionMethod": {"settlement_id": selected_node, "pm_id": 2, "family_id": 1}}, "切换工坊产线 PM"))

	# Right column: policy preview sandbox + chronicle log
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)
	var f_row := HBoxContainer.new()
	right.add_child(f_row)
	var f_title := Label.new()
	f_title.text = "政策预演沙盘（preview_fork · 不污染主世界）"
	f_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_row.add_child(f_title)
	var btn_prev := _mk_btn(f_row, "预演 5 年对比", _run_preview)
	btn_prev.name = "V2Preview"
	forecast_lbl = Label.new()
	forecast_lbl.text = "点击「预演 5 年对比」查看「修渠高仓」与「激进征调」未来 5 年的确定性摘要分叉。"
	forecast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(forecast_lbl)

	var l_title := Label.new()
	l_title.text = "万年编年史与守恒审计日志"
	l_title.add_theme_font_size_override("font_size", 15)
	right.add_child(l_title)
	log_lbl = RichTextLabel.new()
	log_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_lbl.scroll_following = true
	right.add_child(log_lbl)

	# Footer
	var foot := HBoxContainer.new()
	root.add_child(foot)
	status_lbl = Label.new()
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_lbl.text = "就绪 · 独立内存桥"
	foot.add_child(status_lbl)
	_mk_btn(foot, "重置 64 节点世界", func(): open_world("2026120601"))
	_mk_btn(foot, "导出快照 JSON", _export_snapshot)

func _mk_btn(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func open_world(seed_str: String = "2026120601") -> bool:
	if not ClassDB.class_exists("HtmWorld"):
		status_lbl.text = "原生扩展 HtmWorld 不可用"
		return false
	if bridge == null:
		bridge = ClassDB.instantiate("HtmWorld")
	var raw: String = bridge.call("v2_causal_open", seed_str)
	var parsed = JSON.parse_string(raw)
	if not parsed is Dictionary or not parsed.get("ok", false):
		status_lbl.text = "初始化失败：" + str(parsed)
		return false
	snap = parsed
	log_lines.clear()
	_populate_nodes()
	_append_log("开启 64 聚落大陆世界（种子 %s）· 摘要 %s" % [seed_str, str(snap.digest).left(12)])
	_refresh_view()
	return true

func _populate_nodes() -> void:
	node_picker.clear()
	for n in snap.get("nodes", []):
		node_picker.add_item("%d · %s" % [int(n.id), str(n.name)], int(n.id))
	if node_picker.item_count > 0:
		selected_node = node_picker.get_item_id(0)

func _advance(quarters: int) -> void:
	if bridge == null or snap.is_empty():
		return
	var raw: String = bridge.call("v2_causal_step", quarters)
	var parsed = JSON.parse_string(raw)
	if parsed is Dictionary and parsed.get("ok", false):
		snap = parsed
		_append_log("%s · 总人口 %d · 误差 (%d人 / %dg)" % [
			TimeScale.format_calendar_zh(int(snap.quarter), granularity_id),
			int(snap.total_pop), int(snap.pop_err), int(snap.grain_err_g)])
		_refresh_view()
	else:
		status_lbl.text = "推进失败：" + str(parsed)

func _send_cmd(payload: Dictionary, label: String) -> void:
	if bridge == null or snap.is_empty():
		return
	var raw: String = bridge.call("v2_causal_command", JSON.stringify(payload))
	var parsed = JSON.parse_string(raw)
	if parsed is Dictionary and parsed.get("ok", false):
		snap = parsed
		_append_log("[指令] %s · 已直写账本 · 累计指令 %d" % [label, int(snap.commands)])
		_refresh_view()
	else:
		status_lbl.text = "指令拒绝：" + str(parsed)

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
		forecast_lbl.text = "5年预演完成 · 稳控摘要 %s | 激进摘要 %s\n分叉：%s · 主世界未受污染：%s" % [
			str(a.fork_digest).left(10), str(b.fork_digest).left(10),
			"是" if diverged else "否", "是" if untouched else "否"]
		status_lbl.text = "政策预演完成（只读分叉）"

func _refresh_view() -> void:
	if snap.is_empty():
		return
	var q := int(snap.quarter)
	var eidx := int(snap.epoch_index)
	var fam: Dictionary = Visuals.family_for_epoch(eidx)
	epoch_lbl.text = "%s · %s %s" % [EPOCH_TITLES[clampi(eidx, 0, 9)], fam["id"], fam["label"]]
	epoch_bar.value = q
	if eidx != last_epoch_idx:
		last_epoch_idx = eidx
		epoch_changed.emit(str(snap.epoch_audio))
	var cal := TimeScale.format_calendar_zh(q, granularity_id)
	metrics_lbl.text = "%s（Q%d/40000）｜总人口 %d｜总粮+豪族财富 %.1f t｜累计运输损耗 %.2f t｜合法性 %.1f%%｜团结 %.1f%%｜法典 %d｜误差 %d人/%dg" % [
		cal, q, int(snap.total_pop),
		float(str(snap.total_grain_and_estate_g)) / 1000000.0,
		float(snap.total_transit_loss_g) / 1000000.0,
		float(snap.legitimacy_bps) / 100.0,
		float(snap.unity_bps) / 100.0,
		int(snap.laws_count),
		int(snap.pop_err), int(snap.grain_err_g)]
	var lines: Array[String] = []
	for b in snap.get("basins", []):
		lines.append("• %s（%d 聚落）：人口 %d · 官仓 %.1f t · 豪族 %.1f t" % [
			str(b.name), int(b.nodes), int(b.pop), float(b.grain_t), float(b.estate_t)])
	basins_lbl.text = "\n".join(lines)
	_refresh_node_detail()
	status_lbl.text = "摘要 %s · 模式 %s" % [str(snap.digest).left(16), TimeScale.mode_by_id(granularity_id)["short"]]

func _refresh_node_detail() -> void:
	for n in snap.get("nodes", []):
		if int(n.id) == selected_node:
			node_detail_lbl.text = "[%d] %s | 人口 %d (在役 %d) | 官仓 %.2f t | 豪族 %.2f t | 控制度 %.1f%% | 肥力 %.1f%% | 盐碱 %.1f%% | 水渠：%s | 道路：%s" % [
				int(n.id), str(n.name), int(n.pop), int(n.troops),
				float(n.grain_g) / 1000000.0, float(n.estate_g) / 1000000.0,
				float(n.control_bps) / 100.0, float(n.soil_bps) / 100.0,
				float(n.salinity_bps) / 100.0,
				"已建" if n.canal else "未建", str(n.road)]
			return

func _append_log(msg: String) -> void:
	log_lines.append(msg)
	if log_lines.size() > 60:
		log_lines.pop_front()
	log_lbl.text = "\n".join(log_lines)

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
