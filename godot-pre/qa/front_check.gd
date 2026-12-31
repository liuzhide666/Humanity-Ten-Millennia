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
		check(final_site.edicts==initial.edicts-1 and final_site.treasury==initial.treasury-48,"native costs")
		check(not JSON.parse_string(m.bridge.v4_china_order(2,site,1)).ok,"native foreign command rejected")
	m.advance(4)
	check(m.state.quarter==4 and str(m.state.conservation_err_g)=="0","four quarter receipt")
	m.map.focus(1197)
	check(m.actions[0].disabled,"foreign node locked")
	m.home()
	m.start_page()
	m.play()
	check(m.state.quarter==4 and m.pid==1197,"resume session")
	await process_frame
	await process_frame
	check(m.map.size.x*m.map.size.y/(m.size.x*m.size.y)>0.65,"collapsed map >65%")
	if native:
		m.save_record()
		var old=m.bridge.v4_china_snapshot_bin()
		m.bridge=null
		m.home()
		m.start_page()
		m.read_record()
		check(m.bridge!=null and m.bridge.v4_china_snapshot_bin()==old,"replay persisted session")
		check(JSON.parse_string(m.bridge.v4_china_site(site)).capacity==final_site.capacity,"replayed granary capacity")
	m.home()
	m.gallery()
	m.idx=4
	m.show_item()
	m.favorite()
	m.audio.shutdown()
	await create_timer(0.45).timeout
	m.free()
	await process_frame
	var n=load("res://front/menu.tscn").instantiate()
	root.add_child(n)
	check(n.stars==["market"] and not n.motion and n.fps==0 and n.detail==0,"preferences persisted")
	n.audio.shutdown()
	await create_timer(0.45).timeout
	n.free()
	await process_frame
	print("failures=",failures)
	quit(int(failures!=0))
