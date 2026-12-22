extends VBoxContainer
## Two bounded native scratch worlds. Never connects to the atlas session, vault,
## files, or shadow runner. Switching panels cancels and discards any partial result.
signal dismissed
const Session := preload("res://view/session.gd")
const START := 306
const LAST := 310
const CHECK := 311
const SEED := "2026120601"
const ENTRY := "30ec01c11e089d90104690f05a910157e657b7ca2efc1148e6c0adbb7677e626"

var result := {}
var running := false
var lines: Label
var hint: Label
var run_button: Button
var a := {}
var b := {}
var phase := 0
var target := START
var until_time := 0
var samples := []

func _ready() -> void:
	add_theme_constant_override("separation", 9)
	var heading := Label.new()
	heading.text = "EXP-01   全域公共储备 · 四季对照"
	heading.add_theme_font_size_override("font_size", 25)
	heading.add_theme_color_override("font_color", Color("f0ca82"))
	add_child(heading)
	var scope := Label.new()
	scope.text = "从同一 Q306 起点另开两局，核对快照摘要。当前议事局和存档保持原样。\nA 保持原政策，B 切换全部六个聚落的公共储备四季。S6 仅供观察，不能单仓拨粮。"
	scope.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(scope)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	add_child(buttons)
	run_button = Button.new()
	run_button.name = "ReserveExperimentRun"
	run_button.text = "运行两局四季对照"
	run_button.pressed.connect(start)
	buttons.add_child(run_button)
	var exit := Button.new()
	exit.name = "ReserveExperimentClose"
	exit.text = "返回险季现场"
	exit.pressed.connect(func(): cancel(); dismissed.emit())
	buttons.add_child(exit)
	hint = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "等待你确认运行。"
	hint.add_theme_color_override("font_color", Color("9ed8c6"))
	add_child(hint)
	lines = Label.new()
	lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(lines)
	set_process(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and not is_visible_in_tree():
		cancel()

func cancel() -> void:
	result = {}
	samples.clear()
	if running:
		hint.text = "已取消隔离对照，未记录半局。"
	elif is_node_ready():
		hint.text = "等待你确认运行。"
	if is_node_ready():
		lines.text = ""
	running = false
	set_process(false)
	a.clear()
	b.clear()
	if is_node_ready():
		run_button.disabled = false

func fail(message: String) -> void:
	cancel()
	result.clear()
	lines.text = ""
	hint.text = "对照未完成 · " + message

func start() -> void:
	if running or not is_visible_in_tree():
		return
	result = {}
	samples = []
	lines.text = ""
	a = create_leg()
	b = create_leg()
	if a.is_empty() or b.is_empty():
		fail("原生运行器无法创建双局。未触动现有会话。")
		return
	phase = 0
	target = START
	until_time = Time.get_ticks_msec() + 18000
	running = true
	run_button.disabled = true
	hint.text = "重演两个同种子初态至第 306 季……"
	if not a.bridge.call("advance", START) or not b.bridge.call("advance", START):
		fail("无法请求独立的起始观测。")
		return
	set_process(true)

func create_leg() -> Dictionary:
	if not ClassDB.class_exists("HtmWorld"):
		return {}
	var bridge: Object = ClassDB.instantiate("HtmWorld")
	if bridge == null or not bridge.call("open_view", "1", SEED):
		return {}
	return {"bridge":bridge, "q":-1, "frame":{}, "seen":0, "seen_events":0,
		"journaling":false, "events":[], "row":{}, "audit":{}, "queued":false}

func pump(leg: Dictionary) -> bool:
	for i in 9:
		var raw_reply: String = leg.bridge.call("poll_reply")
		if raw_reply.is_empty():
			break
		var msg: Variant = JSON.parse_string(raw_reply)
		if not msg is Dictionary:
			fail("原生回执无法解析。")
			return false
		match msg.reply:
			"ERROR":
				fail("原生实验失败：" + str(msg.data))
				return false
			"AUDIT":
				leg.audit = msg.data.get("hashes", {})
			"RECEIPT":
				if msg.data.status != "QUEUED" or str(msg.data.command_id) != "1":
					fail("全域命令没有被接受：" + str(msg.data.get("reason_code")))
					return false
				leg.queued = true
			"JOURNAL":
				var page: Dictionary = msg.data
				leg.journaling = false
				if page.get("protocol") != Session.JOURNAL_PROTOCOL or page.get("integer_encoding") != Session.JOURNAL_INTEGER_ENCODING:
					fail("观察账本协议不匹配。")
					return false
				if int(page.next_quarter) != int(leg.seen) + page.quarters.size() or int(page.next_event) != int(leg.seen_events) + page.events.size():
					fail("观察游标不连续。")
					return false
				for i_q in page.quarters.size():
					if int(page.quarters[i_q].quarter) != int(leg.seen) + i_q:
						fail("观察季度顺序不正确。")
						return false
				for event: Dictionary in page.events:
					leg.events.append(event.receipt)
				if not page.quarters.is_empty():
					leg.seen = int(page.next_quarter)
					leg.row = page.quarters.back()
					if not leg.bridge.call("acknowledge", leg.seen):
						fail("不能确认已收到的观察前缀。")
						return false
				leg.seen_events = int(page.next_event)
	var raw_frame: String = leg.bridge.call("read_render_v2", leg.q)
	if not raw_frame.is_empty():
		var frame: Variant = JSON.parse_string(raw_frame)
		if not frame is Dictionary or frame.get("protocol") != "RENDER-SNAPSHOT-V2" or frame.settlements.size() != 6:
			fail("观察世界身份不符。")
			return false
		leg.frame = frame
		leg.q = int(frame.version)
	if not leg.journaling and (leg.seen < leg.q or phase in [2, 5]):
		leg.journaling = leg.bridge.call("read_journal", leg.seen, leg.seen_events, 31)
	return true

func site_six(frame: Dictionary) -> Dictionary:
	for site: Dictionary in frame.settlements:
		if str(site.id) == "106":
			return site
	return {}

func side(leg: Dictionary) -> Dictionary:
	var totals: Dictionary = leg.row.get("ledgers", {})
	var site := site_six(leg.frame)
	if totals.is_empty() or site.is_empty() or not site.get("last") is Dictionary:
		return {}
	var nums := {}
	for key in ["grain_before_g", "produced_g", "grain_after_g", "consumed_g", "spoiled_g"]:
		var value: Variant = totals.get(key)
		if value == null or not str(value).is_valid_int():
			return {}
		nums[key] = int(value)
	if not str(site.stocks.grain_g).is_valid_int() or not str(site.last.grain_consumed_g).is_valid_int():
		return {}
	return {"enabled":leg.frame.public_reserve, "grain_g":nums.grain_after_g,
		"consumed_g":nums.consumed_g, "s6_grain_g":int(site.stocks.grain_g),
		"s6_consumed_g":int(site.last.grain_consumed_g),
		"residual_g":nums.grain_before_g + nums.produced_g - nums.consumed_g - nums.spoiled_g - nums.grain_after_g}

func _process(_dt: float) -> void:
	if not running:
		return
	if Time.get_ticks_msec() >= until_time:
		fail("在时限内没有拿到完整读回。请重新运行。")
		return
	if not pump(a) or not pump(b):
		return
	if phase == 0:
		hint.text = "核对起点：A 第 %d 季 · B 第 %d 季（目标 306）" % [maxi(0,a.q), maxi(0,b.q)]
		if a.seen != START or b.seen != START or a.q != START or b.q != START:
			return
		if a.frame != b.frame or not a.bridge.call("audit_view") or not b.bridge.call("audit_view"):
			fail("两个世界没有合法落在同一个可核验起点。")
			return
		phase = 1
	elif phase == 1:
		if a.audit.is_empty() or b.audit.is_empty():
			return
		if a.audit.get("H_snapshot") != ENTRY or b.audit.get("H_snapshot") != ENTRY:
			fail("双局冻结摘要不等于正式的第 306 季起点。")
			return
		var desired: bool = not b.frame.public_reserve
		var wire := Session.reserve_wire(b.frame, 1, START, 4, desired)
		if not b.bridge.call("submit", wire):
			fail("现有全域储备命令无法提交。")
			return
		phase = 2
	elif phase == 2:
		if b.queued and not b.events.is_empty():
			phase = 3
			next_quarter()
	elif phase == 3:
		if a.q != target or b.q != target or a.seen != target or b.seen != target:
			return
		hint.text = "并排核对第 %d 季粮账…" % target
		if target <= LAST:
			var aa := side(a)
			var bb := side(b)
			if aa.is_empty() or bb.is_empty() or aa.residual_g != 0 or bb.residual_g != 0 or aa.enabled == bb.enabled:
				fail("四季期间缺少同口径账目、政策未分离，或粮账不能对平。")
				return
			samples.append({"q":target, "a":aa, "b":bb})
			next_quarter()
		else:
			phase = 5
	elif phase == 5 and b.events.size() >= 3:
		finish()

func next_quarter() -> void:
	target += 1
	if target > CHECK or not a.bridge.call("advance", 1) or not b.bridge.call("advance", 1):
		fail("无法提交下一个隔离季度。")

func finish() -> void:
	var statuses := PackedStringArray()
	for item in b.events:
		if str(item.command_id) != "1" or str(item.world_id) != "1" or int(item.quarter) != (LAST if statuses.size() == 2 else START):
			fail("回执的命令、世界或季度不匹配。")
			return
		statuses.append(str(item.status))
	if samples.size() != LAST - START or not a.events.is_empty() or statuses != PackedStringArray(["QUEUED","APPLIED","CANCELLED"]) or (
		b.events[-1].reason_code != "DURATION_ELAPSED" or a.frame.public_reserve != b.frame.public_reserve
	):
		fail("没有观测到全域储备自然到期后的共同状态。")
		return
	result = {"start_q":START, "check_q":CHECK, "entry_a":a.audit.H_snapshot, "entry_b":b.audit.H_snapshot,
		"rows":samples.duplicate(true), "receipts":b.events.duplicate(true),
		"after_a":a.frame.public_reserve, "after_b":b.frame.public_reserve}
	cancel_finished_worlds()
	var text_rows := PackedStringArray()
	text_rows.append("每组按 A / B 列出（吨）    库存取季末值，实耗为当季合计。")
	var intake_tied := true
	for row: Dictionary in result.rows:
		text_rows.append("Q%d    全域库存 %.3f / %.3f  ·  实耗 %.3f / %.3f    ｜    S6 库存 %.3f / %.3f  ·  实耗 %.3f / %.3f" % [
			row.q, row.a.grain_g / 1e6, row.b.grain_g / 1e6, row.a.consumed_g / 1e6, row.b.consumed_g / 1e6,
			row.a.s6_grain_g / 1e6, row.b.s6_grain_g / 1e6, row.a.s6_consumed_g / 1e6, row.b.s6_consumed_g / 1e6])
		intake_tied = intake_tied and row.a.consumed_g == row.b.consumed_g
	var end: Dictionary = result.rows[-1]
	hint.text = "已完成   A 保持%s  ·  B 暂时%s  ｜  Q306 排队并生效 → Q310 到期 → Q311 核实政策相同" % [
		"开启" if end.a.enabled else "关闭", "开启" if end.b.enabled else "关闭"]
	text_rows.append("Q310 库存差（B−A）   全域 %+.3f 吨  ·  S6 %+.3f 吨。四季全域实耗%s。" % [
		(end.b.grain_g - end.a.grain_g) / 1e6, (end.b.s6_grain_g - end.a.s6_grain_g) / 1e6,
		"逐季相同" if intake_tied else "存在差异"])
	text_rows.append("两局各季全域粮账残差均为 0 克。仅限这个起点与四季观测，无法据此预测饥荒结局。")
	lines.text = "\n".join(text_rows)

func cancel_finished_worlds() -> void:
	samples.clear()
	running = false
	set_process(false)
	a.clear()
	b.clear()
	run_button.disabled = false

