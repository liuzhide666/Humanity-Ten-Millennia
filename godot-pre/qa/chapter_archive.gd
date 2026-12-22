extends SceneTree
## Only invoke via the isolated QA script with a fresh XDG_DATA_HOME.
var failed:=false

func _initialize()->void:
	run.call_deferred()

func check(v:bool,key:String)->bool:
	print("PASS " if v else "FAIL ",key)
	failed=failed or not v
	return v

func press(c:Control,key:String)->void:
	await process_frame
	for b in c.find_children("*","Button",true,false):
		if b.text==key and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return
	check(false,"button not available "+key)

func run()->void:
	if OS.get_environment("HTM_ISOLATED_QA")!="1":
		quit(20)
		return
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab=game.lab
	var previous=game.model.version
	if not check(lab.has_method("record_run") and lab.books.item_count==0 and not DirAccess.dir_exists_absolute("user://isolated-council-v5"),"isolated empty test shelf"):
		quit(25)
		return
	if check(lab.has_method("record_run"),"immutable council record"):
		lab.player.select(2)
		lab.scenario.select(1)
		lab.seed.get_line_edit().text="143337"
		await press(lab,"重新开局")
		await press(lab,"提出连接")
		await press(lab,"自治 +5%")
		await press(lab,"推进 12 季")
		var intended=lab.state.hash
		await press(lab,"记下本局")
		var key=lab.books.get_selected_metadata()
		check(lab.books.item_count==1 and lab.status.text.contains("已记录"),"verified, listed pointer")
		await press(lab,"记下本局")
		check(lab.books.item_count==1,"same position does not overwrite")
		lab.player.select(4)
		lab.scenario.select(0)
		lab.seed.get_line_edit().text="2"
		await press(lab,"重新开局")
		await press(lab,"续接记录")
		check(lab.state.hash==intended and lab.request.commands.size()==2,"independent replay and identity match")
		print("identity ",lab.player.selected," ",lab.seed.value," ",lab.scenario.selected," seed ",lab.request.seed)
		check(lab.player.selected==2 and lab.seed.value==143337 and lab.scenario.selected==1,"restored identity")
		await press(lab,"推进 1 季")
		check(lab.state.quarter==15,"can continue after reopening")
		var before=lab.state.hash
		lab.run_trial(lab.request.duplicate(true),"0000")
		check(lab.state.hash==before and lab.status.text.contains("未替换"),"false replay registered as refusal")
		check(lab.bookkeeper.read_entry("../bad").is_empty(),"no path inputs")
		var damaged=lab.bookkeeper.path_for(key)
		# Only our disposable QA tree. File must be the only entry created in this test.
		if lab.books.item_count==1 and damaged.begins_with("user://isolated-council-v5/"):
			var out=FileAccess.open(damaged,FileAccess.WRITE)
			out.store_string("incomplete")
			out.close()
			await press(lab,"续接记录")
			check(lab.state.hash==before and lab.status.text.contains("原局"),"damaged input does not replace current session")
		check(game.model.version==previous,"main scientific world untouched")
	game._toggle_proto()
	game.queue_free()
	await create_timer(0.6).timeout
	quit(int(failed))
