extends SceneTree

var g: Control
var map: Control
var lab: Control
var fails := 0
var vp: SubViewport
var mouse_here:=false
var side: Control
var initial: Dictionary = {}
var selected_seen: Array[String] = []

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
		ev.button_mask=(MOUSE_BUTTON_MASK_LEFT if button==MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_MIDDLE) if pressed else 0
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

func same_simulation() -> bool:
	return lab.get("state")==initial.state and lab.get("request")==initial.request and g.get("model").snapshot==initial.main

func prepare() -> bool:
	if side.visible:
		var close: Button=lab.get("open_plan")
		await click(close.get_global_rect().get_center())
	await create_timer(.18).timeout
	var s4:=mark("104")
	if not vp.get_visible_rect().has_point(s4): return false
	await click(s4)
	await create_timer(.26).timeout
	if not side.visible:
		var open: Button=lab.get("open_plan")
		await click(open.get_global_rect().get_center())
		await create_timer(.20).timeout
	var link:=locate(lab,"PlanLink")
	if link==null or link.disabled or not link.text.contains("S4"): return false
	await click(link.get_global_rect().get_center())
	# Reset via the real HUD so all target fixtures can be reached even
	# after an earlier trial panned/clamped the original camera.
	for n in walk(map):
		if n is Button and n.is_visible_in_tree() and n.tooltip_text=="回到全图":
			await click(n.get_global_rect().get_center())
			await create_timer(.80).timeout
			break
	var apply:=locate(lab,"ApplyPlan")
	return side.visible and apply!=null and not apply.disabled and lab.get("plans").get("draft").get("value")==4

func middle(pos: Vector2, shift: Vector2) -> void:
	var m:=InputEventMouseMotion.new()
	m.position=pos
	m.global_position=pos
	vp.push_input(m,true)
	var down:=InputEventMouseButton.new()
	down.position=pos
	down.global_position=pos
	down.button_index=MOUSE_BUTTON_MIDDLE
	down.button_mask=MOUSE_BUTTON_MASK_MIDDLE
	down.pressed=true
	vp.push_input(down,true)
	await process_frame
	var move:=InputEventMouseMotion.new()
	move.position=pos+shift
	move.global_position=move.position
	move.relative=shift
	move.button_mask=MOUSE_BUTTON_MASK_MIDDLE
	vp.push_input(move,true)
	await process_frame
	var up:=InputEventMouseButton.new()
	up.position=move.position
	up.global_position=move.position
	up.button_index=MOUSE_BUTTON_MIDDLE
	up.pressed=false
	vp.push_input(up,true)
	await process_frame

func blank_point() -> Vector2:
	var world:Rect2=map.get_global_rect()
	for y in [0.45,0.54,0.64,0.73]:
		for x in [0.36,0.41,0.50,0.28]:
			var a:=world.position+world.size*Vector2(x,y)
			if map.call("pick",a-world.position)=="" and not side.get_global_rect().has_point(a):
				return a
	return Vector2(-1,-1)

func rec(label: String, draft: Dictionary, focus: int) -> void:
	var result:Dictionary=lab.get("plans").get("draft")
	print("POINTER_CASE ",JSON.stringify({"phase":label,"side":side.visible,"focus":lab.get("focus_id"),
		"draft_old":draft,"draft_now":result,"nature_stable":same_simulation()}))
	check(side.visible and lab.get("focus_id")==focus and result==draft,label+" does not select, fold or discard")
	check(same_simulation(),label+" no command, chance stream, quarter or main-world change")

func keyboard_open() -> void:
	# No grab_focus() or forced owner here; Tab traverses native GUI from
	# the active exact scene reached by actual title and map clicks.
	await click(mark("106"))
	await create_timer(.20).timeout
	var card:=lab.find_child("CompactSettlement",false,false) as Control
	var cta:Button=locate(card,"OpenProposal") if card!=null else null
	if not check(cta!=null and card.is_visible_in_tree() and not side.visible,"read-only map selection from public input opens a compact keyboard target"):
		return
	var path: Array[String]=[]
	for steps in range(25):
		var seat:=vp.gui_get_focus_owner()
		if seat==cta: break
		path.append(str(seat.name) if seat!=null else "none")
		await key(KEY_TAB)
	print("KEYBOARD_TAB_PATH ",JSON.stringify(path))
	check(path.size()<=3,"native map click gives an accessible Tab path of at most three moves")
	if check(vp.gui_get_focus_owner()==cta and path.size()>0,"Tab reaches explicit command-desk entry from natural scene focus"):
		await key(KEY_ENTER)
		await create_timer(.20).timeout
		check(side.visible and not card.is_visible_in_tree() and same_simulation(),"keyboard Enter changes view only, not the native quarter")
		await key(KEY_ESCAPE)
		await create_timer(.12).timeout
		check(not side.visible and same_simulation(),"keyboard Escape closes proposal without a timeline change")

func footer_keys() -> void:
	await click(mark("106"))
	await create_timer(.13).timeout
	var card:=lab.find_child("CompactSettlement",false,false)
	var cta:=locate(card,"OpenProposal")
	await click(cta.get_global_rect().get_center())
	await create_timer(.15).timeout
	var granary:=locate(lab,"PlanGranary")
	var apply:=locate(lab,"ApplyPlan")
	if not check(granary!=null and apply!=null and side.visible and not granary.disabled,
		"native selection exposes the real material proposal inside the side scroll body"): return
	await click(granary.get_global_rect().get_center())
	check(vp.gui_get_focus_owner()==granary and same_simulation() and not apply.disabled,
		"real draft click sets the native focus and still makes no command")
	var turns:Array[String]=[]
	for _i in 9:
		var focus:=vp.gui_get_focus_owner()
		turns.append(str(focus.name) if focus!=null else "none")
		if focus==apply: break
		await key(KEY_TAB)
	print("FOOTER_TAB_PATH ",JSON.stringify(turns))
	if check(vp.gui_get_focus_owner()==apply and turns.size()<=8 and same_simulation(),
			"native Tab enters the visible fixed confirmation without forcing focus"):
		await key(KEY_ENTER)
		await create_timer(.18).timeout
		check(lab.state.quarter==307 and lab.request.commands.size()==1 and lab.state.receipts.size()==1
			and lab.state.receipts[0].status=="ShadowApplied" and g.get("model").snapshot==initial.main,
			"Enter submits precisely one shadow order, leaving the native main snapshot unchanged")
	var settled:Dictionary=lab.state.duplicate(true)
	var request:Dictionary=lab.request.duplicate(true)
	await key(KEY_ESCAPE)
	check(not side.visible and lab.planning and lab.state==settled and lab.request==request,
		"first Escape folds only the map proposal and preserves command history")
	await key(KEY_ESCAPE)
	check(not lab.planning and lab.page.visible and not lab.plans.action_footer.is_visible_in_tree(),
		"second Escape returns the footer ownership to the original desk without a focusable hidden control")
	check(vp.gui_get_focus_owner()==lab.plan_toggle,"the application restores actual keyboard focus to the desk entry that opened the map")
	var old:Array[String]=[]
	for _i in 6:
		await key(KEY_TAB)
		var focus:=vp.gui_get_focus_owner()
		if focus!=null and focus.is_visible_in_tree() and lab.page.is_ancestor_of(focus):old.append(str(focus.name))
	check(old.size()>=2 and not old.has("ApplyPlan") and not old.has("WaitSeason") and lab.state==settled and lab.request==request,
		"native Tabs return to distinct old desk controls without carrying a hidden footer or issuing an order")
	print("DESK_TAB_PATH ",JSON.stringify(old))

func run() -> void:
	var user:=OS.get_cmdline_user_args()
	var keyboard:=user.has("keyboard")
	var footer:=user.has("footer")
	vp=SubViewport.new()
	vp.gui_embed_subwindows=true
	vp.handle_input_locally=true
	vp.size=Vector2i(1280,720) if footer else Vector2i(1366,768)
	root.add_child(vp)
	g=load("res://preview.tscn").instantiate()
	vp.add_child(g)
	await process_frame
	await process_frame
	var entry:=get_button("河谷全景",g)
	if not check(entry!=null,"genuine recovered C04 welcome action"):
		g.call("drain_and_quit",1); return
	await click(entry.get_global_rect().get_center())
	await create_timer(.36).timeout
	lab=g.get("lab")
	var state:Dictionary=lab.get("state")
	map=lab.get("valley")
	side=lab.get("side")
	if not check(state.get("quarter")==306 and is_instance_valid(map) and is_instance_valid(side),"real S6 Q306 map and board"):
		g.call("drain_and_quit",1); return
	initial={"state":state.duplicate(true),"request":lab.get("request").duplicate(true),"main":g.get("model").snapshot.duplicate(true)}
	if footer:
		await footer_keys()
	elif keyboard:
		await keyboard_open()
	else:
		for phase in ["empty middle click","site middle micro-motion","middle drag"]:
			if not check(await prepare(),"original Q306 S4 draft exists before "+phase): break
			var old:Dictionary=lab.get("plans").get("draft").duplicate(true)
			var focus_id:int=lab.get("focus_id")
			var pos:=mark("102") if phase=="site middle micro-motion" else blank_point()
			print("POINTER_GEOMETRY ",JSON.stringify({"phase":phase,"point":str(pos),"side":str(side.get_global_rect()),"S2":str(mark("102"))}))
			if not check(vp.get_visible_rect().has_point(pos) and not side.get_global_rect().has_point(pos),"live coordinate available for "+phase): break
			var original_pan:Vector2=map.get("desired_pan")
			var motion:=Vector2(2,0) if phase=="site middle micro-motion" else (Vector2(64,21) if phase=="middle drag" else Vector2.ZERO)
			await middle(pos,motion)
			await create_timer(.12).timeout
			rec(phase,old,focus_id)
			if phase=="middle drag":
				check(Vector2(map.get("desired_pan")).distance_to(original_pan)>1.0,"middle drag still pans the actual map")
		if check(await prepare(),"new legal S4 draft ready for left-click control"):
			await click(mark("102"))
			await create_timer(.15).timeout
			check(side.visible and lab.get("focus_id")==2 and lab.get("plans").get("draft").is_empty(),
				"intentional left selects S2 and discards obsolete S4 link")
		check(same_simulation(),"all observation, pan and deliberate target switches leave native world and commands untouched")
	g.call("drain_and_quit",int(fails>0))
