extends SceneTree

var g: Control
var map: Control
var lab: Control
var fails := 0
var vp: SubViewport
var mouse_here:=false
var initial: Dictionary = {}
var selected_seen: Array[String] = []
const SafeLens := preload("res://view/council_map_projection.gd")

func _initialize() -> void: run.call_deferred()

func check(condition: bool, name: String) -> bool:
	print("PASS " if condition else "FAIL ", name)
	if not condition: fails += 1
	return condition

func walk(n: Node) -> Array:
	var out: Array = [n]
	for ch in n.get_children(): out.append_array(walk(ch))
	return out

func visible_control(n: Node) -> bool:
	return n is Control and n.is_visible_in_tree() and n.get_global_rect().has_area()

func get_button(fragment: String, branch: Node) -> Button:
	var out: Button
	for n in walk(branch):
		if n is Button and visible_control(n) and not n.disabled and n.text.contains(fragment): out = n
	return out

func click(pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT, count: bool = false) -> void:
	if not mouse_here:
		vp.notify_mouse_entered()
		mouse_here=true
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	vp.push_input(motion,true)
	for pressed in [true,false]:
		var ev := InputEventMouseButton.new()
		ev.position = pos
		ev.global_position = pos
		ev.button_index = button
		ev.double_click = count and pressed
		ev.pressed = pressed
		ev.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed and button==MOUSE_BUTTON_LEFT else 0
		vp.push_input(ev,true)
		await process_frame

func locate(m: Node, name: String) -> Button:
	for n in walk(m):
		if n is Button and n.name == name and n.is_visible_in_tree():
			return n
	return null

func key(code: Key) -> void:
	for down in [true,false]:
		var ev:=InputEventKey.new()
		ev.keycode=code
		ev.physical_keycode=code
		ev.pressed=down
		vp.push_input(ev,true)
		await process_frame

func mark(id: String) -> Vector2:
	var boxes:Dictionary = map.get("boxes")
	if not boxes.has(id): return Vector2(-1,-1)
	return map.get_global_rect().position+boxes[id].rect.get_center()

const KEYS := ["nature","population","stocks","production","food_safety","topology","development","polities","control","institutions","link_intent","situations"]

func draw_marker(batch: Dictionary,site: String) -> Dictionary:
	for row in batch.get("markers",[]):
		if row.get("id")==site: return row
	return {}

func run() -> void:
	vp=SubViewport.new()
	vp.gui_embed_subwindows=true
	var args:=OS.get_cmdline_user_args()
	vp.size=Vector2i(int(args[0]),int(args[1])) if args.size()>=2 else Vector2i(1366,768)
	root.add_child(vp)
	g=load("res://preview.tscn").instantiate()
	vp.add_child(g)
	await process_frame
	await process_frame
	var entry:=get_button("河谷全景",g)
	if not check(entry!=null,"original Q306 public scenario entry"): g.call("drain_and_quit",1); return
	await click(entry.get_global_rect().get_center())
	await create_timer(.34).timeout
	lab=g.get("lab")
	map=lab.get("valley")
	var state:Dictionary=lab.get("state")
	var source:Dictionary=g.get("model").snapshot.duplicate(true)
	var request:Dictionary=lab.get("request").duplicate(true)
	check(state.get("quarter")==306,"native replay source in actual game")
	var disputed:Dictionary=state.duplicate(true)
	var bad_id:Dictionary=disputed.polities[1].duplicate(true)
	bad_id.id=disputed.polities[0].id
	bad_id.members=[102]
	bad_id.population=8888
	disputed.polities.append(bad_id)
	var bad_member:Dictionary=disputed.polities[3].duplicate(true)
	bad_member.id=77
	bad_member.members=[104,106]
	disputed.polities.append(bad_member)
	var invalid_id:Dictionary=disputed.polities[2].duplicate(true)
	invalid_id.id="untrusted"
	invalid_id.members=[103]
	disputed.polities.append(invalid_id)
	var clean:=SafeLens.build("population",state)
	var unknown:=SafeLens.build("population",disputed)
	check(draw_marker(unknown,"101").get("status")=="unknown" and draw_marker(unknown,"102").get("status")=="unknown",
		"same polity ID on two rows cannot supply either site's recorded value")
	check(draw_marker(unknown,"104").get("status")=="unknown" and draw_marker(unknown,"106").get("status")=="unknown",
		"a multi-site claimant also makes existing single-site claims ambiguous")
	check(draw_marker(unknown,"103").get("status")=="unknown" and draw_marker(unknown,"105")==draw_marker(clean,"105"),
		"invalid claimant IDs cannot bless overlap or erase an unrelated valid observation")
	check(SafeLens.build("topology",disputed).edges.is_empty(),
		"disputed polity endpoints cannot form topology edges even if raw records have neighbors")
	var accepted_edge:Dictionary=state.duplicate(true)
	accepted_edge.polities[4].links=[6]
	check(SafeLens.build("link_intent",accepted_edge).edges.any(func(e): return e.a=="105" and e.b=="106" and e.directed),
		"an explicit otherwise valid directed intention has a genuine edge")
	disputed.polities[4].links=[6]
	check(SafeLens.build("link_intent",disputed).edges.is_empty(),
		"disputed polity endpoints cannot form directional intent edges")
	check(unknown.markers.filter(func(row): return row.status!="unknown").size()==1,
		"only the unrelated validated marker may retain a numeric reading")
	disputed.polities.reverse()
	check(SafeLens.build("population",disputed)==unknown,"ambiguous data is deterministically rejected independent of native row order")
	var tools: Array = map.get("mode_buttons")
	var shown:=tools.filter(func(n):return n.is_visible_in_tree())
	if not check(shown.size()==12,"council map exposes all 12 map lenses from the genuine workspace"):
		print("CURRENT_VISIBLE_LENSES ",shown.size())
		g.call("drain_and_quit",1)
		return
	var lens:Control=map.find_child("CouncilMapLens",false,false)
	if not check(lens!=null and lens.mouse_filter==Control.MOUSE_FILTER_IGNORE,"map lens canvas cannot intercept world input"): g.call("drain_and_quit",1); return
	check(lens.call("current_draw_data").markers.is_empty(),"default terrain stays free of fabricated overlay marks")
	# inject a malformed copy only into the test view, not the lab,
	# then restore the genuine native state before normal scripted input
	disputed.hash="1234".repeat(16)
	map.council=disputed
	await click(tools[1].get_global_rect().get_center())
	var rejected_view:Dictionary=lens.call("current_draw_data")
	var rejected_s6:=draw_marker(rejected_view,"106")
	var local:Vector2=mark("106")-map.get_global_rect().position
	check(rejected_s6.get("style")=="unknown_dash" and lens.call("caption","106").begins_with("未知")
		and map.call("_get_tooltip",local).contains("未知人口 · 未知库存"),
		"actual displayed markers, label, and compact tooltip fail closed from the same disputed membership")
	var trusted_s5:=draw_marker(rejected_view,"105")
	check(trusted_s5.get("style")=="population_circle","unrelated valid actual marker remains painted")
	map.council=state
	await click(tools[0].get_global_rect().get_center())
	var styles:Dictionary={}
	for i in KEYS.size():
		await click(tools[i].get_global_rect().get_center())
		var batch:Dictionary=lens.call("current_draw_data")
		check(map.get("mode")==i and batch.mode==KEYS[i],"actual toolbar coordinates select "+KEYS[i])
		if i==0: continue
		var home:=draw_marker(batch,"106")
		var actual_metric:String=map.get("boxes").get("106",{}).get("metric","")
		check(not home.is_empty() and not str(home.label_text).is_empty() and actual_metric==home.label_text,
			"actual native marker label and painted glyph agree for "+KEYS[i])
		if not home.is_empty(): styles[home.style]=true
		if i==3:
			var other:=draw_marker(batch,"102")
			check(other.get("style")=="unknown_dash" and str(other.get("label_text","")).contains("未知"),
				"unobserved regional harvest stays unknown, not zero or color-only")
		if i==5:
			var anchors:Dictionary=map.get("anchor_points")
			check(batch.edges.any(func(e):return e.a=="104" and e.b=="106" and e.p0==anchors["104"] and e.p1==anchors["106"]),
				"topology actually draws S4–S6 from existing anchors")
		if i==10:
			check(not batch.edges.any(func(e):return e.a=="106" and e.b=="104"),"an unconfirmed intent is not drawn as a route")
	check(styles.size()==11,"same location uses 11 different non-color glyphs")
	await key(KEY_6)
	check(lens.call("current_draw_data").mode=="topology","normal keyboard shortcut maps 6 to the real topology layer")
	var prior:float=map.get("desired_zoom")
	await click(Vector2(550,350),MOUSE_BUTTON_WHEEL_UP)
	check(float(map.get("desired_zoom"))<prior,"wheel still reaches map while actual layer selected")
	check(lab.get("state")==state and lab.get("request")==request and g.get("model").snapshot==source,
		"all layer changes are read-only; complete native state and frozen model unchanged")
	print("MAP_MODES_RESULT ",JSON.stringify({"actual_viewport":[vp.size.x,vp.size.y],"painted_glyphs":styles.size(),"readonly":lab.get("state")==state and lab.get("request")==request,"failed":fails}))
	g.call("drain_and_quit",int(fails>0))
