extends VBoxContainer
## A read-only rehearsal desk until the real council controller confirms one order.
signal order_confirmed(choice: int, issue_id: int, revision: String)
signal quarter_requested(count: int)
signal experiment_requested

const Brief := preload("res://view/council_report.gd")
const TEXT := Color("f7ecd4")
const MUTED := Color("bbcbbf")
const GOLD := Color("f0cb83")
const TEAL := Color("9ed8c6")
const ALERT := Color("f3b5a2")
const ACTIONS := {2: "稳住粮压", 3: "加快收束"}

var stage: Label
var context_line: Label
var stock: Label
var consumption: Label
var demand: Label
var forecast: Label
var overview: Label
var steady: Button
var fast: Button
var discard: Button
var confirm: Button
var forward: Button
var forward_four: Button
var receipt: Label
var comparison: Label
var chosen := 0
var revision := ""
var quarter := 0
var issue_id := -1
var cost := 0
var effort := 0
var can_advance := false
var blocked := ""
var completed := {}

func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var intro := section(self, Color("203a34"), Color("607153"))
	stage = label(intro, "01 / 看见粮压", 23, GOLD)
	context_line = label(intro, "", 14, MUTED)
	var facts := line(intro)
	stock = metric(facts, "ObservedStock", "季末库存 · 已观测", TEAL)
	consumption = metric(facts, "ObservedConsumption", "本季实耗 · 已观测", TEXT)
	demand = metric(facts, "ProjectedDemand", "下一季口粮 · 理论量", GOLD)
	forecast = label(intro, "", 13, MUTED)
	var choices := section(self, Color("1c312e"), Color("526954"))
	label(choices, "02 / 选择这季的应对", 19, TEXT)
	var cards := line(choices)
	var left := section(cards, Color("294139"), Color("607962"))
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	steady = button(left, "DraftSteady", "拟议：稳住粮压", select_plan.bind(2))
	label(left, "优先缓解升级压力，不求尽快结束。", 14, TEAL)
	var right := section(cards, Color("3a3730"), Color("837251"))
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	fast = button(right, "DraftFast", "拟议：加快收束", select_plan.bind(3))
	label(right, "更快推进情境，但可能提前进入高潮。", 14, GOLD)
	steady.toggle_mode = true
	fast.toggle_mode = true
	overview = label(choices, "", 14, TEXT)
	var commit := line(choices)
	confirm = button(commit, "DraftSubmit", "确认议案并推进 1 季", submit)
	discard = button(commit, "DraftDiscard", "撤销草稿", clear_draft)
	forward = button(commit, "AdvanceSeason", "不下令，观察 1 季", func(): quarter_requested.emit(1))
	forward_four = button(commit, "AdvanceFour", "观察 4 季", func(): quarter_requested.emit(4))
	var reviewed := section(self, Color("172a28"), Color("526954"))
	label(reviewed, "03 / 回执与两次尝试", 17, TEAL)
	receipt = label(reviewed, "尚无已执行的议案", 14, TEXT)
	receipt.name = "DraftReceipt"
	comparison = label(reviewed, "", 13, MUTED)
	comparison.name = "RouteComparison"
	var extra := line(reviewed)
	button(extra, "ReserveExperimentStart", "另开两局：全域储备对照", func(): experiment_requested.emit())
	update_buttons()

func line(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	parent.add_child(row)
	return row

func section(parent: Control, bg: Color, edge: Color) -> VBoxContainer:
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(9)
	card.add_theme_stylebox_override("panel", style)
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 3)
	card.add_child(stack)
	return stack

func label(parent: Control, caption: String, font_size: int, tint: Color) -> Label:
	var l := Label.new()
	l.text = caption
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", tint)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func metric(parent: Control, id: String, caption: String, tint: Color) -> Label:
	var card := section(parent, Color("192d29"), Color("496452"))
	label(card, caption, 13, MUTED)
	var out := label(card, "未观测", 23, tint)
	out.name = id
	return out

func button(parent: Control, id: String, caption: String, act: Callable) -> Button:
	var node := Button.new()
	node.text = caption
	node.name = id
	node.custom_minimum_size.y = 34
	node.pressed.connect(act)
	parent.add_child(node)
	return node

func select_plan(choice: int) -> void:
	if blocked.is_empty() and choice in ACTIONS:
		chosen = choice
	update_buttons()

func clear_draft() -> void:
	chosen = 0
	if is_node_ready():
		update_buttons()

func submit() -> void:
	if chosen not in ACTIONS or not blocked.is_empty():
		return
	order_confirmed.emit(chosen, issue_id, revision)

func show_refusal(message: String) -> void:
	receipt.text = message

func update_buttons() -> void:
	var actionable := blocked.is_empty() and issue_id >= 0
	steady.disabled = not actionable
	fast.disabled = not actionable
	steady.set_pressed_no_signal(chosen == 2)
	fast.set_pressed_no_signal(chosen == 3)
	confirm.disabled = not actionable or chosen == 0
	discard.disabled = chosen == 0
	forward.disabled = not can_advance or chosen != 0
	forward_four.disabled = forward.disabled
	if not actionable:
		overview.text = blocked if not blocked.is_empty() else "当前没有可回应的本邦险情。"
	elif chosen == 0:
		overview.text = "两案均需 %d 治理点（本季有 %d 点）。先比较，尚未提交；本次只选一种应对。" % [cost, effort]
	else:
		overview.text = "草稿：%s · %d 治理点 · 第 %d 季执行。只改影子议程，不会调粮、迁人或改变收成。" % [ACTIONS[chosen], cost, quarter + 1]

func refresh(state: Dictionary) -> void:
	if not state.get("outcome", {}).has("case"):
		return
	var next_revision := str(state.hash)
	if next_revision != revision:
		chosen = 0
	revision = next_revision
	quarter = int(state.quarter)
	var main: Dictionary = state.polities[int(state.player) - 1]
	var study: Dictionary = state.outcome.case
	var last: Dictionary = state.history[-1]
	var ledger: Dictionary = last.ledger
	var crisis := {}
	for item: Dictionary in main.situations:
		if item.kind == "ProlongedDroughtGranaryCrisis":
			crisis = item
			break
	issue_id = int(crisis.id) if crisis.get("phase") in ["Escalating", "Climax"] else -1
	cost = int(state.parameters.effort.respond)
	effort = int(main.effort)
	can_advance = not state.paused and quarter < int(state.outcome.end_q)
	blocked = ("护栏已暂停。切到详细议事台，先检查记录并人工接管。" if state.paused
		else "本轮观察已结束。可重开同一剧本试另一案。" if not can_advance
		else "暂无可回应的本邦粮仓险情。可继续观察。" if issue_id < 0
		else "治理点不足；可空过一季，查看预算恢复。" if effort < cost else "")
	stage.text = "01 / 高地草原 · %s" % Brief.term(crisis.get("phase"))
	context_line.text = "第 %d 季 · S6 本邦粮账；左图可看其他聚落，不会改变执政对象。" % quarter
	stock.text = Brief.tons(ledger.get("closing_g"))
	consumption.text = Brief.tons(ledger.get("consumption_g"))
	demand.text = Brief.tons(ledger.get("theoretical_next_demand_g"))
	forecast.text = "来源：冻结观测（库存、实耗）／按人口及纯粮热量估计（理论口粮）。二者不能直接换算还能撑几季。"
	var modifiers: Array = state.parameters.situations.while_triggered_modifier_bps
	if modifiers.size() == 3:
		steady.tooltip_text = "触发持续时，影子进度修正 %+.0f 个百分点。不是运粮指令。" % (float(modifiers[1]) / 100.0)
		fast.tooltip_text = "触发持续时，影子进度修正 %+.0f 个百分点。不会发生迁徙。" % (float(modifiers[2]) / 100.0)
	if study.first_resolved_q != null:
		context_line.text += "  首轮第 %d 季结束；峰值 %.1f%%。" % [int(study.first_resolved_q), float(study.peak_bps) / 100.0]
	render_receipts(state)
	update_buttons()

func render_receipts(state: Dictionary) -> void:
	receipt.text = "尚无本局应对回执。上面的草稿不会写入命令日志。"
	var orders: Array = state.input.commands
	for idx in range(orders.size() - 1, -1, -1):
		var order: Dictionary = orders[idx]
		if order.action != "respond":
			continue
		for entry: Dictionary in state.receipts:
			if int(entry.id) == int(order.command_id) and entry.action == "respond":
				receipt.text = "第 %d 季 · %s · #%d · %s" % [int(entry.q), ACTIONS.get(int(order.value), "基准应对"), int(entry.id), Brief.term(entry.status)]
				if entry.reason != "None":
					receipt.text += " · " + Brief.term(entry.reason)
		break
	var case_data: Dictionary = state.outcome.case
	if quarter == int(state.outcome.end_q) and orders.size() == 1 and case_data.first_resolved_q != null:
		var only: Dictionary = orders[0]
		if only.action == "respond" and int(only.q) == 307 and int(only.get("situation_id", 0)) == 21 and ACTIONS.has(int(only.value)):
			for entry: Dictionary in state.receipts:
				if int(entry.id) == int(only.command_id) and entry.status == "ShadowApplied":
					completed[int(only.value)] = {"resolved":int(case_data.first_resolved_q),
						"peak":float(case_data.peak_bps), "climax":case_data.climax_q,
						"science":state.science_hash, "seed":state.input.seed, "rules":state.parameter_sha256}
	var sides := PackedStringArray()
	for choice in [2, 3]:
		if completed.has(choice):
			var data: Dictionary = completed[choice]
			sides.append("%s：第 %d 季结束，峰值 %.1f%%，%s" % [ACTIONS[choice], data.resolved, data.peak / 100.0,
				"未入高潮" if data.climax == null else "第 %d 季入高潮" % int(data.climax)])
	if sides.is_empty():
		comparison.text = "试到剧本结束后，留下这一案实测结果；重开同一剧本可并排对照。"
	else:
		comparison.text = "本次启动中实测 · " + " ／ ".join(sides)
		if sides.size() == 2 and completed[2].seed == completed[3].seed and completed[2].rules == completed[3].rules:
			comparison.text += "。第 %d 季冻结摘要%s；上面是影子局势。" % [int(state.outcome.end_q),
				"相同" if completed[2].science == completed[3].science else "不同，请查证"]

