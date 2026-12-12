extends SceneTree

const Session := preload("res://view/session.gd")

func _initialize() -> void:
	var session := Session.new()
	root.add_child(session)
	if not session.has_method("_persist_page"):
		printerr("The proof requires durable journal pages")
		quit(1)
		return
	var folder := "user://journal-proof-%d" % Time.get_ticks_usec()
	var blocked := FileAccess.open(folder, FileAccess.WRITE)
	if blocked == null:
		quit(1)
		return
	blocked.store_string("retained source")
	blocked.close()
	session.journal_folder = folder
	var raw := '{"reply":"JOURNAL","data":{"protocol":"QUARTER-TELEMETRY-V2","integer_encoding":"HTM-DECIMAL-I64-I128-V1","next_quarter":1,"next_event":0,"quarters":[{"quarter":0}],"events":[]}}'
	var page: Dictionary = JSON.parse_string(raw).data
	session.call("_receive_journal", page, raw)
	if not session.quarters.is_empty() or session.pending_ack != -1:
		printerr("Persist failure advanced the consumer cursor")
		quit(1)
		return
	session.journal_folder = folder + "-retry"
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(session.journal_folder)) != OK:
		quit(1)
		return
	session.call("_receive_journal", page, raw)
	var actual := FileAccess.get_file_as_string(session.journal_folder.path_join("000000.json"))
	if session.pending_ack != 1 or session.quarters.size() != 1 or actual != raw:
		printerr("The repaired path did not retain the original journal page")
		quit(1)
		return
	if FileAccess.get_file_as_string(folder) != "retained source":
		quit(1)
		return
	session.snapshot = {"world_id":"1"}
	session.version = 2
	var boundary := '{"reply":"JOURNAL","data":{"protocol":"QUARTER-TELEMETRY-V2","integer_encoding":"HTM-DECIMAL-I64-I128-V1","next_quarter":2,"next_event":0,"quarters":[{"quarter":1,"ledgers":{"grain_before_g":"9007199254740991","grain_after_g":"9007199254740992","produced_g":"9007199254740993","pop_after":"9223372036854775807","consumed_g":"0"}}],"events":[]}}'
	session.call("_receive_journal", JSON.parse_string(boundary).data, boundary)
	var exported: String = session.export_journal()
	if exported.is_empty() or not FileAccess.get_file_as_string(exported).contains(boundary):
		printerr("Export changed the native bytes at the Int64 boundaries")
		quit(1)
		return
	print("Int64 history export retained 0, 2^53-1, 2^53, 2^53+1, and Int64 MAX as exact native strings")
	print("Journal write fault held the cursor and retry stored the original page")
	quit()
