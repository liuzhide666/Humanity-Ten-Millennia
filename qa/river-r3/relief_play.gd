extends SceneTree
func _initialize():
	go.call_deferred()

func click_site(m,id):
	var click=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=m.map.labels.project(id)
	m.map._gui_input(click)
	print("selected=",m.pid," expected=",id," pointer=",click.position)

func button(m,text):
	for b in m.layer.find_children("*","Button",true,false):
		if b.text==text and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return true
	push_error("Cannot use "+text)
	return false

func go():
	if OS.get_environment("HTM_ISOLATED_QA")!="1":
		quit(2)
		return
	var m=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(m)
	m.actor=4
	m.bookmark=0
	m.lens=0
	m.autosave=false
	m.open_china()
	await process_frame
	await process_frame
	button(m,"十年")
	for j in 4:button(m,"一年")
	button(m,"一季")
	print("start q=",m.state.quarter," weakest=",m.weakest," message=",m.hint.text)
	var b=ClassDB.instantiate("HtmWorld")
	b.v4_china_open(0)
	b.v4_china_step_r3(40)
	b.v4_china_step_r3(17)
	if b.v4_china_snapshot_bin()!=m.bridge.v4_china_snapshot_bin():quit(1);return
	b.v4_china_step_r3(1)
	var base=JSON.parse_string(b.v4_china_site(1094))
	click_site(m,1087)
	await process_frame
	await process_frame
	if not button(m,"调粮出仓"):quit(1);return
	await process_frame
	await process_frame
	click_site(m,1094)
	await process_frame
	if not m.asking():quit(1);return
	m.ask.confirmed.emit()
	await process_frame
	print("receipt ",m.hint.text, " q=",m.state.quarter)
	if not button(m,"一季"):quit(1);return
	var outcome=JSON.parse_string(m.bridge.v4_china_site(1094))
	print(m.infobox.text)
	print("farm A=",base.farm," B=",outcome.farm)
	var good=outcome.farm.eaten==outcome.farm.need and base.farm.need-base.farm.eaten==45082 and m.state.quarter==58 and m.journal.logbook.has([-4,1087,1094])
	m.save_record()
	var journal=preload("res://front/chronicle.gd").new()
	var resumed=journal.restore(journal.PATH)
	good=good and not resumed.is_empty() and resumed.engine.v4_china_snapshot_bin()==m.bridge.v4_china_snapshot_bin()
	print("full branch and resume=",good)
	m.audio.shutdown()
	await create_timer(0.9).timeout
	m.free()
	quit(0 if good else 1)
