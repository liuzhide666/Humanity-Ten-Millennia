extends SceneTree

var bridge: Object
var deadline: int

func _initialize() -> void:
	_verify.call_deferred()

func _next_reply() -> Dictionary:
	while Time.get_ticks_msec() < deadline:
		var wire: String = bridge.call("poll_reply")
		if not wire.is_empty():
			var reply: Variant = JSON.parse_string(wire)
			if reply is Dictionary:
				return reply
			return {}
		await process_frame
	return {}

func _verify() -> void:
	if not ClassDB.class_exists("HtmWorld"):
		quit(2)
		return
	bridge = ClassDB.instantiate("HtmWorld")
	deadline = Time.get_ticks_msec() + 5000
	var command := {"world_id":"9", "command_id":"1", "command_type":"TOGGLE_PUBLIC_RESERVE",
		"target":{"scope":"WORLD"}, "submitted_quarter":0, "effective_quarter":0,
		"duration_quarters":1, "payload":{"enabled":false}, "preconditions":{"reserve_enabled":true}}
	if not bridge.call("open", "9", "2026120601") or not bridge.call("submit", JSON.stringify(command)):
		quit(2)
		return
	var queued := await _next_reply()
	if queued.get("reply") != "RECEIPT" or queued.data.status != "QUEUED" or not bridge.call("advance", 2):
		quit(2)
		return
	if (await _next_reply()).get("reply") != "ACCEPTED":
		quit(2)
		return
	var frame: Variant
	while Time.get_ticks_msec() < deadline:
		frame = JSON.parse_string(bridge.call("read_render", -1))
		if frame is Dictionary and frame.version == 2:
			break
		await process_frame
	if not frame is Dictionary or frame.version != 2 or not frame.public_reserve or not bridge.call("read_journal", 0, 0, 8):
		quit(2)
		return
	var journal := await _next_reply()
	if journal.get("reply") != "JOURNAL" or journal.data.quarters.size() != 2 or journal.data.events.size() != 3:
		quit(2)
		return
	if journal.data.quarters[0].public_reserve or not journal.data.quarters[1].public_reserve:
		quit(2)
		return
	if journal.data.events[1].receipt.status != "APPLIED" or journal.data.events[2].receipt.reason_code != "DURATION_ELAPSED":
		quit(2)
		return
	print(JSON.stringify({"render":frame, "journal":journal, "queued":queued}))
	quit(0)
