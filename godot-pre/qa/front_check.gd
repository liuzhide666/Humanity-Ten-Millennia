extends SceneTree
var failures=0
func check(ok,title):
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ", title)
func _initialize():run.call_deferred()
class Fixture:
	var quarter=0
	var cap=32000000
	var owner=1
	func v4_china_snapshot_bin():
		var packet=PackedByteArray()
		packet.resize(6928)
		for i in 8:packet[i]="HTMV4BIN".to_ascii_buffer()[i]
		packet.encode_u32(8,216)
		packet.encode_u32(12,1)
		for i in 216:
			var off=16+32*i
			packet.encode_u32(off,1001+i)
			packet.encode_u16(off+4,owner if i==0 else 2)
			packet.encode_u16(off+6,3333)
			packet.encode_s64(off+8,420)
			packet.encode_s64(off+16,22000000-quarter)
			packet.encode_s64(off+24,600)
		return packet
	func v4_china_site(id):
		return JSON.stringify({"ok":true,"realm":"渭水周夏","owner":1 if id==1001 else 2,"treasury":1200,"capacity":cap,"edicts":6,"soil":7500,"salt":700,"agriculture":5000,"corvee":120})
	func v4_china_dirty_delta():return v4_china_snapshot_bin()
	func result():return {"ok":true,"quarter":quarter,"total_pop":90000,"conservation_err_g":"0","siltation_bps":1200,"capacities":{"1001":cap}}
	func v4_china_step(k):
		quarter+=k
		return JSON.stringify(result())
	func v4_china_order(_a,_p,action):
		if action==1:cap+=4000000
		return JSON.stringify(result())
func buttons(m):
	var labels=[]
	for b in m.layer.find_children("*","Button",true,false):
		if b.is_visible_in_tree():labels.append(b.text)
	return labels
func bounds(m):
	var bad=[]
	for b in m.layer.find_children("*","Control",true,false):
		if (b is BaseButton or b is Label or b is Slider) and b.is_visible_in_tree() and not m.get_global_rect().grow(2).encloses(b.get_global_rect()):bad.append(str(b.name)+" "+str(b.get_global_rect()))
	if bad:print("OUTSIDE ", m.get_global_rect(),bad)
	check(not bad,"%s fits control bounds"%m.page)
func run():
	if OS.get_environment("HTM_ISOLATED_QA")!="1":
		print("Use a disposable XDG_DATA_HOME or APPDATA and HTM_ISOLATED_QA=1")
		quit(2)
		return
	var m=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	var dimensions=OS.get_environment("HTM_TEST_SIZE").split("x")
	var requested=Vector2(float(dimensions[0]),float(dimensions[1])) if dimensions.size()==2 else Vector2(1366,768)
	var logical=requested/minf(requested.x/1440.0,requested.y/900.0)
	m.set_anchors_preset(Control.PRESET_TOP_LEFT)
	m.position=Vector2.ZERO
	m.size=logical
	root.add_child(m)
	check(m.size.is_equal_approx(logical),"requested canvas applied")
	await process_frame
	await process_frame
	check(buttons(m)==["开始游戏","设置","画廊"],"three home buttons")
	for key in ["title","body"]:
		var face = m.look.font(key)
		check(face.resource_path.begins_with("res://front/HTMShanhe") and face.has_char("廊".unicode_at(0)) and face.has_char("粜".unicode_at(0)),key+" shipped CJK font")
	bounds(m)
	m.settings()
	m.set_option("fps",0)
	m.set_option("motion",false)
	m.set_option("detail",0)
	await process_frame
	await process_frame
	check(Engine.max_fps==30 and not m.dust.is_processing(),"low preset + reduced motion")
	bounds(m)
	m.start_page()
	await process_frame
	await process_frame
	check(m.choice.item_count==6,"six bookmarks")
	bounds(m)
	m.gallery()
	m.stars.clear()
	m.favorite()
	m.filter_items()
	m.browse(1)
	check(m.idx==0,"filter wraps to only favorite")
	m.favorite()
	check(not m.only and m.stars.is_empty(),"unstar last")
	m.browse(1)
	await process_frame
	await process_frame
	bounds(m)
	var count=0
	for n in m.map._nodes:
		var point=Vector2(n.u,n.v)*m.map.size
		if m.map.pick_node_at(point)==n.id:count+=1
	check(count==216,"Godot picks 216/216 projected points")
	var at=Vector2(0.53,0.61)*m.map.size
	var target=m.map.pick_node_at(at)
	m.map.zoom_at(at,2.2)
	check(target==m.map.pick_node_at(at),"non-square cursor zoom")
	m.browse(1)
	await process_frame
	check(m.exhibit.get_node("Lake").mesh!=null and m.exhibit.find_children("*","MultiMeshInstance3D",true,false).size()==3,"instanced diorama banks")
	check(m.exhibit.prop_count()==5 and m.viewport3d.get_parent().stretch_shrink==3,"wharf")
	for i in 5:
		m.browse(1)
		check(m.exhibit.texture!=null,"gallery image "+str(m.idx))
	m.home()
	var native="--native" in OS.get_cmdline_user_args()
	if native:
		if not m.native_ready():
			check(false,"real V4 bridge unavailable")
			quit(1)
			return
		m.open_china()
		check(m.map.current.size()==216,"native snapshot")
	else:
		print("TEST DOUBLE for campaign commands only")
		m.bridge=Fixture.new()
		m.state=m.bridge.result()
		m.pid=1001
		m.play()
	await process_frame
	await process_frame
	bounds(m)
	var chart=m.map
	chart.focus(m.pid)
	await process_frame
	await process_frame
	bounds(m)
	check(chart.size.x*chart.size.y/(m.size.x*m.size.y)>0.52,"drawer map >52%")
	print("LAYOUT window=",requested," logical=",m.size," playfield=",chart.size," open map share=",chart.size.x*chart.size.y/(m.size.x*m.size.y))
	var before=chart.current.duplicate(true)
	var pkt=m.bridge.v4_china_snapshot_bin()
	var bad=pkt.slice(0,pkt.size()-1)
	check(chart.apply_binary_delta(bad)==0 and chart.current==before,"reject truncated without side effects")
	bad=pkt.duplicate()
	bad.encode_u32(12,2)
	check(chart.apply_binary_delta(bad)==0,"reject incompatible version")
	bad=pkt.duplicate()
	bad.encode_u32(48,1001)
	check(chart.apply_binary_delta(bad)==0,"reject duplicate")
	for offset in [24,32]:
		bad=pkt.duplicate()
		bad.encode_s64(offset,-1)
		check(chart.apply_binary_delta(bad)==0 and chart.current==before,"reject negative field "+str(offset))
	m.switch_lens(1)
	var color=chart._lut_fill_img.get_pixel(233,3)
	for i in chart.LENS_NAMES.size():m.switch_lens(i)
	m.switch_lens(1)
	check(color==chart._lut_fill_img.get_pixel(233,3),"control lens survives toggle")
	var site=m.pid
	var initial=JSON.parse_string(m.bridge.v4_china_site(site))
	m.confirm(1)
	m.ask.confirmed.emit()
	var final_site=JSON.parse_string(m.bridge.v4_china_site(site))
	check(final_site.capacity==initial.capacity+4000000,"granary expansion")
	if native:
		check(m.map.mini.choose(m.map.by_id[site],int(m.map.capacities[str(site)]))=="stores","expansion changes architecture")
		check(final_site.edicts==initial.edicts-1 and final_site.treasury==initial.treasury-48,"native costs")
		check(not JSON.parse_string(m.bridge.v4_china_order(2,site,1)).ok,"native foreign command rejected")
	m.advance(4)
	check(m.state.quarter==4 and str(m.state.conservation_err_g)=="0","four quarter receipt")
	m.map.focus(1197)
	check(m.actions[0].disabled,"foreign node locked")
	m.map.focus(1197,true)
	var pos=m.map.camera_state()
	m.home()
	m.start_page()
	m.play()
	check(m.state.quarter==4 and m.pid==1197,"resume session")
	await process_frame
	await process_frame
	check(m.map.size.x*m.map.size.y/(m.size.x*m.size.y)>0.65,"collapsed map >65%")
	if native:
		check(is_equal_approx(m.map._zoom,pos.zoom) and m.map.camera_state().center.is_equal_approx(pos.center),"resume camera position")
		var total=0
		for v in m.map.current.values():
			if v.pol==m.actor:total+=v.grain
		m.open_ledger()
		await process_frame
		await process_frame
		bounds(m)
		var effects=m.order_effects({"soil":9920,"salt":200,"agriculture":1050},9980,300)
		check("0.8" in effects[0] and "2.0" in effects[2] and "3.0" in effects[3] and "0.5" in effects[4] and "0.2" in effects[5],"capped order descriptions")
		var counted=0
		var differences=0
		for e in m.ledger_rows:
			counted+=e[2]
			differences+=e[5]
		m.sort_by_column(6)
		check(m.ledger_rows.all(func(row):return is_equal_approx(row[6]*row[1]*6500,row[2])),"season reserve units")
		check(m.ledger_rows.size()==22 and counted==total and differences==total-m.baseline.values().reduce(func(a,b):return a+b,0),"ledger reconciles all domestic stock and deltas")
		m.sort_by_column(2)
		check(m.ledger_rows.front()[2]<=m.ledger_rows.back()[2],"ledger order ascending")
		m.sort_by_column(2)
		check(m.ledger_rows.front()[2]>=m.ledger_rows.back()[2],"ledger order descending")
		m.turn_sheet(1)
		check(m.sheet==1,"ledger pagination")
		var link=m.ledger_rows[8][7]
		m.visit_site(link)
		await process_frame
		await process_frame
		check(m.pid==link and m.lens==9 and m.drawer.visible and m.map._zoom>=2.0,"ledger site linked to storage lens")
		check(m.journal.unpack(m.journal.AUTO)[5]==4,"autosave after advance")
		m.save_record()
		var old=m.bridge.v4_china_snapshot_bin()
		m.bridge=null
		m.home()
		m.start_page()
		m.read_record()
		check(m.bridge!=null and m.bridge.v4_china_snapshot_bin()==old,"replay persisted session")
		check(JSON.parse_string(m.bridge.v4_china_site(site)).capacity==final_site.capacity,"replayed granary capacity")
		m.autosave=false
		m.advance(1)
		check(m.journal.unpack(m.journal.AUTO)[5]==4,"disabling autosave preserves last automatic record")
		m.save_record()
		var f=FileAccess.open(m.journal.PATH,FileAccess.READ)
		var damaged=f.get_var(false)
		f.close()
		damaged[3]=1012 if damaged[3]!=1012 else 1013
		f=FileAccess.open(m.journal.PATH,FileAccess.WRITE)
		f.store_var(damaged,false)
		f.close()
		check(m.journal.restore(m.journal.PATH).is_empty(),"detect valid-range metadata corruption")
		m.home()
		m.bridge=null
		m.read_record()
		check(m.bridge!=null and m.state.quarter==4,"manual backup recovery")
		m.advance(2)
		m.save_record()
		check(m.journal.unpack(m.journal.PATH+".bak")[5]==4,"resave retains valid backup")
		check(m.journal.unpack(m.journal.PATH)[5]==6 and m.journal.unpack(m.journal.AUTO)[5]==4,"manual and auto slots independent")
		var legacy=ClassDB.instantiate("HtmWorld")
		legacy.v4_china_open(0)
		legacy.v4_china_step(4)
		var old_format=[41519,0,1,1001,0,4,[[0,4]],legacy.v4_china_snapshot_bin()]
		f=FileAccess.open("user://legacy-test.record",FileAccess.WRITE)
		f.store_var(old_format,false)
		f.close()
		check(not m.journal.restore("user://legacy-test.record").is_empty(),"legacy eight-field record readable")
		m.home()
		m.bridge=null
		m.start_page()
		await process_frame
		await process_frame
		bounds(m)
		m.read_record(true)
		check(m.state.quarter==4 and m.bridge.v4_china_snapshot_bin()==old,"continue autosave")
		m.open_china()
		await process_frame
		await process_frame
		check("9680 人" in m.timebox.text and "114480 人" in m.timebox.tooltip_text,"realm population distinct from global")
		var north=m.map
		var initial_bytes=m.bridge.v4_china_snapshot_bin()
		check(north.has_method("inspect_site"),"R4 map miniature controls")
		if not north.has_method("inspect_site"):
			quit(1)
			return
		north.quality(2,true)
		north.inspect_site(1001)
		await process_frame
		await process_frame
		check(north.mini.kind=="ford" and north.mini.subject!=null and north.mini.subject.find_children("*","MeshInstance3D",true,false).size()>0,"3D ford loaded")
		var yaw=north.mini.subject.rotation.y
		north.spin(1)
		check(not is_equal_approx(yaw,north.mini.subject.rotation.y),"rotate real GLB")
		north.zoom_at(north.size*.5,3.3/north._zoom)
		check(north.mini.active,"near LOD hysteresis")
		north.zoom_at(north.size*.5,2.6/north._zoom)
		check(not north.mini.active,"middle LOD")
		north.reset_view()
		north.quality(0,false)
		north.inspect_site(1001)
		check(not north.mini.active,"low quality uses baked village")
		m.toggle_landscape()
		check(north.landscape and m.bridge.v4_china_snapshot_bin()==initial_bytes and m.journal.logbook.is_empty(),"terrain and orbit preserve campaign")
		m.switch_lens(0)
		check(not north.landscape and north.pick_node_at(north.size*.5)==1001,"political overlay and picking restored")
		north.reset_view()
		m.drawer.hide()
		await process_frame
		await process_frame
		var node=m.map.by_id[1001]
		var event=InputEventMouseMotion.new()
		event.position=Vector2(node.u,node.v)*m.map.size
		m.map._gui_input(event)
		await create_timer(0.24).timeout
		check(m.tip.visible and m.tip.report.id==1001 and m.tip.report.q==0 and m.tip.mouse_filter==Control.MOUSE_FILTER_IGNORE,"map pointer opens passive season report")
		m.tip.pointer=m.map.size-Vector2.ONE
		await process_frame
		await process_frame
		check(Rect2(Vector2.ZERO,m.map.size).encloses(m.tip.get_rect()),"report flips inside bottom right edge")
		m.map._leave()
		check(not m.tip.visible and m.journal.logbook.is_empty(),"leave map clears report without command")
		m.map.focus(1001)
		var recipient=0
		for key in m.map.current:
			if key!=1001 and m.map.current[key].pol==1:
				recipient=key
				break
		m.begin_relay()
		m.map.focus(1197)
		check(m.relay_from==1001 and m.pid==1001 and not m.asking(),"foreign relay refused before spending")
		m.map.focus(recipient)
		m.ask.canceled.emit()
		check(m.journal.logbook.is_empty() and m.state.quarter==0,"cancel relay is free")
		m.map.focus(1001)
		m.begin_relay()
		m.map.focus(recipient)
		m.ask.confirmed.emit()
		check(m.map.current[1001].grain==21000000 and m.map.current[recipient].grain==22980000 and m.map.labels.journey.x==1001,"both warehouses settled on map")
		m.toggle_clock()
		m.confirm(4)
		check(not m.running and m.asking(),"confirmation pauses continuous play")
		m.ask.confirmed.emit()
		m.toggle_clock()
		m._process(2.1)
		m.open_ledger()
		check(not m.running and m.state.quarter==1 and m.journal.logbook.size()==3 and m.map.visible,"quarter clock single step and ledger pause")
		check(m.map.labels.journey.x==0 and "实食" in m.infobox.text,"new quarter shows harvest and removes last receipt")
		m.close_ledger()
		m.save_record()
		var saved_r3=m.journal.restore(m.journal.PATH)
		check(not saved_r3.is_empty() and saved_r3.engine.v4_china_site(recipient)==m.bridge.v4_china_site(recipient),"R3 relay and production replay")
		m.autosave=true
		m.advance(1)
		m.advance(1)
		var bad_auto=m.journal.unpack(m.journal.AUTO)
		bad_auto[7][32]^=1
		var broken=FileAccess.open(m.journal.AUTO,FileAccess.WRITE)
		broken.store_var(bad_auto,false)
		broken.close()
		m.advance(1)
		check(m.journal.unpack(m.journal.AUTO)[5]==4 and m.journal.unpack(m.journal.AUTO+".bak")[5]==2 and not m.journal.restore(m.journal.AUTO+".bak").is_empty(),"invalid automatic replay cannot displace good backup")
		var mixed=ClassDB.instantiate("HtmWorld")
		mixed.v4_china_open(0)
		mixed.v4_china_step(1)
		mixed.v4_china_step_r2(1)
		mixed.v4_river_order(1,1001,4,0)
		mixed.v4_china_step_r3(1)
		var path=[41519,0,1,1001,0,3,[[0,1],[-2,1],[1001,14],[-3,1]],mixed.v4_china_snapshot_bin()]
		check(not m.journal.replay(path).is_empty(),"original R2 R3 mixed history roundtrip")

	m.home()
	m.gallery()
	m.idx=4
	m.show_item()
	m.favorite()
	m.audio.shutdown()
	await create_timer(0.85).timeout
	m.free()
	await process_frame
	var n=load("res://front/menu.tscn").instantiate()
	root.add_child(n)
	check(n.stars==["market"] and not n.motion and n.fps==0 and n.detail==0,"preferences persisted")
	n.audio.shutdown()
	await create_timer(0.85).timeout
	n.free()
	await process_frame
	print("failures=",failures)
	quit(int(failures!=0))
