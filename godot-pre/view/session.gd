extends Node

signal snapshot_ready(frame: Dictionary)
signal journal_ready()
signal receipt_ready(receipt: Dictionary)
signal audit_ready(audit: Dictionary)
signal failure(detail: String)

const MAX_QUARTER := 2000
const JOURNAL_PROTOCOL := "QUARTER-TELEMETRY-V2"
const JOURNAL_INTEGER_ENCODING := "HTM-DECIMAL-I64-I128-V1"
var bridge: Object
var snapshot: Dictionary = {}
var quarters: Array = []
var events: Array = []
var version := -1
var queued_journal := false
var journal_folder := ""
var journal_pages := 0
var journal_fault := false
var pending_ack := -1
var journal_clock := 0.0
var frame_clock := 0.0
var requested_through := 0
var paused := false
var command_id := 0

func open(seed: String) -> bool:
	if not ClassDB.class_exists("HtmWorld"):
		return false
	bridge = ClassDB.instantiate("HtmWorld")
	if bridge == null or not bridge.call("open_view", "1", seed):
		return false
	return attach(bridge,0)

func attach(candidate: Object, last_id: int) -> bool:
	bridge=candidate
	command_id=last_id
	var session_stamp := int(Time.get_unix_time_from_system() * 1000000.0)
	journal_folder = "user://observation-journals/%d-%d" % [session_stamp, OS.get_process_id()]
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(journal_folder)) != OK:
		failure.emit("无法打开观察日志目录")
		return false
	_poll_frame()
	return not snapshot.is_empty()

func advance(amount: int) -> bool:
	if bridge == null or amount <= 0 or version < 0 or requested_through > version:
		return false
	var steps := mini(amount, MAX_QUARTER - version)
	if steps <= 0:
		return false
	if paused:
		if not bridge.call("resume"):
			return false
		paused = false
	if not bridge.call("advance", steps):
		return false
	requested_through = version + steps
	return true

func set_paused(value: bool) -> bool:
	if bridge == null or not bridge.call("pause" if value else "resume"):
		return false
	paused = value
	return true

func reserve(enabled: bool, duration: int = 4) -> bool:
	if bridge == null or requested_through > version or snapshot.is_empty():
		return false
	command_id += 1
	return bridge.call("submit", reserve_wire(snapshot, command_id, version, duration, enabled))

static func reserve_wire(frame: Dictionary, id: int, quarter: int, duration: int, enabled: bool) -> String:
	var proposal := {"world_id": frame.world_id, "command_id": str(id),
		"command_type":"TOGGLE_PUBLIC_RESERVE", "target":{"scope":"WORLD"},
		"submitted_quarter":quarter, "effective_quarter":quarter, "duration_quarters":duration,
		"payload":{"enabled":enabled}, "preconditions":{"reserve_enabled":frame.public_reserve}}
	return JSON.stringify(proposal)

func request_audit() -> bool:
	return bridge != null and bridge.call("audit_view")

func _process(delta: float) -> void:
	if bridge == null:
		return
	journal_clock += delta
	frame_clock += delta
	for n: int in range(12):
		var response: String = bridge.call("poll_reply")
		if response.is_empty():
			break
		var message: Variant = JSON.parse_string(response)
		if not message is Dictionary:
			failure.emit("原生日志无法解析")
			continue
		match str(message.reply):
			"JOURNAL":
				queued_journal = false
				_receive_journal(message.data, response)
			"RECEIPT":
				receipt_ready.emit(message.data)
			"AUDIT":
				audit_ready.emit(message.data)
			"ERROR":
				queued_journal = false
				failure.emit(str(message.data))
	if pending_ack >= 0 and bridge.call("acknowledge", pending_ack):
		pending_ack = -1
	if frame_clock >= 0.075:
		frame_clock = 0.0
		_poll_frame()
	if journal_clock >= 0.055 and not queued_journal:
		journal_clock = 0.0
		queued_journal = bridge.call("read_journal", quarters.size(), events.size(), 46)

func _poll_frame() -> void:
	var payload: String = bridge.call("read_render_v2", version)
	if payload.is_empty():
		return
	var frame: Variant = JSON.parse_string(payload)
	if not frame is Dictionary or frame.get("protocol") != "RENDER-SNAPSHOT-V2":
		failure.emit("表现快照协议不匹配")
		return
	if frame.settlements.size() != 6:
		failure.emit("固定场景聚落数量不符")
		return
	version = int(frame.version)
	snapshot = frame
	snapshot_ready.emit(snapshot)

func _receive_journal(page: Dictionary, raw: String) -> void:
	if page.get("protocol") != JOURNAL_PROTOCOL or page.get("integer_encoding") != JOURNAL_INTEGER_ENCODING:
		failure.emit("观察日志整数编码不匹配")
		return
	if int(page.next_quarter) != quarters.size() + page.quarters.size() or int(page.next_event) != events.size() + page.events.size():
		failure.emit("季度日志游标不连续")
		return
	for index: int in range(page.quarters.size()):
		if int(page.quarters[index].quarter) != quarters.size() + index:
			failure.emit("季度日志顺序有误")
			return
	if page.quarters.is_empty() and page.events.is_empty():
		return
	if not _persist_page(raw):
		if not journal_fault:
			failure.emit("观察日志暂不可写，尚未确认的季度将在背压下保留")
		journal_fault = true
		return
	journal_fault = false
	quarters.append_array(page.quarters)
	for item: Dictionary in page.events:
		events.append(item)
		receipt_ready.emit(item.receipt)
	if not page.quarters.is_empty():
		pending_ack = quarters.size()
	journal_ready.emit()

func _persist_page(raw: String) -> bool:
	var target := journal_folder.path_join("%06d.json" % journal_pages)
	if FileAccess.file_exists(target):
		return false
	var temp := target + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_buffer(raw.to_utf8_buffer())
	file.flush()
	var error := file.get_error()
	file.close()
	if not written or error != OK:
		return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(target)) != OK:
		return false
	journal_pages += 1
	return true

func export_journal() -> String:
	var folder := "user://observation-exports"
	var path := ProjectSettings.globalize_path(folder)
	if DirAccess.make_dir_recursive_absolute(path) != OK:
		return ""
	var file_name := "htm-view-%d-%d.jsonl" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]
	var target := folder.path_join(file_name)
	var temp := target + ".tmp"
	if FileAccess.file_exists(target) or FileAccess.file_exists(temp):
		return ""
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_line(JSON.stringify({"protocol":JOURNAL_PROTOCOL,"integer_encoding":JOURNAL_INTEGER_ENCODING,"world_id":snapshot.world_id,
		"layout":"NATIVE_JOURNAL_PAGES_JSONL_V1","received_quarters":quarters.size(),
		"receipts":events.size(),"complete_through_view":quarters.size()==version}))
	for index: int in range(journal_pages):
		var raw := FileAccess.get_file_as_string(journal_folder.path_join("%06d.json" % index))
		if raw.is_empty() or not file.store_line(raw):
			file.close()
			return ""
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(target)) != OK:
		return ""
	return ProjectSettings.globalize_path(target)


## Direct global accounting components only. No local attribution from aggregate data.
func ledger_components(food: bool) -> Array:
	var causes := []
	if version > 0 and quarters.size() == version:
		var ledger: Dictionary = quarters.back().ledgers
		var fields := [["产出","produced_g",1],["消费","consumed_g",-1],["损耗","spoiled_g",-1]] if food else [["出生","births",1],["死亡","deaths",-1]]
		for item in fields:
			causes.append({"label":item[0],"delta":int(ledger[item[1]]) * item[2],"evidence_kind":"克" if food else "人"})
		causes.sort_custom(func(a,b): return absi(a.delta)>absi(b.delta))
	return causes
