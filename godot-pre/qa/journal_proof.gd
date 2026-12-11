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
	var raw := '{"reply":"JOURNAL","data":{"next_quarter":1,"next_event":0,"quarters":[{"quarter":0}],"events":[]}}'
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
	print("Journal write fault held the cursor and retry stored the original page")
	quit()
