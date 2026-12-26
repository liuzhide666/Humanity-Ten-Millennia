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
	var welcome:=get_button("河谷全景",g)
	if not check(welcome!=null,"actual public scenario entry"):g.call("drain_and_quit",1); return
	await click(welcome.get_global_rect().get_center())
	await create_timer(.42).timeout
	lab=g.get("lab")
	map=lab.get("valley")
	side=lab.get("side")
	var state:Dictionary=lab.get("state")
	if not check(state.quarter==306 and state.player==6,"native Q306 scenario"):g.call("drain_and_quit",1);return
	initial={"state":state.duplicate(true),"request":lab.get("request").duplicate(true),"main":g.get("model").snapshot.duplicate(true)}
	var focus:=locate(lab,"FocusActiveCrisis")
	if not check(focus!=null,"native attention locates the actual focus"):g.call("drain_and_quit",1); return
	await click(focus.get_global_rect().get_center())
	await create_timer(.36).timeout
	var card:=lab.find_child("CompactSettlement",false,false) as Control
	var close:=locate(card,"CloseDetail") if card!=null else null
	if not check(close!=null,"genuine compact detail can close without issuing a command"):g.call("drain_and_quit",1); return
	await click(close.get_global_rect().get_center())
	var marks:Dictionary=map.get("boxes")
	var s6:Dictionary=marks.get("106",{})
	if not check(s6.has("rect"),"S6's real map label is visible and reachable"):g.call("drain_and_quit",1); return
	await click(map.get_global_rect().position + s6.rect.get_center())
	var first:=vp.gui_get_focus_owner()
	check(first==map,"native focus starts on the real selected map with no test grab")
	var visited:Array[String]=[]
	var account:=locate(card,"ReadGranaryLedger")
	for i in 4:
		var target:=vp.gui_get_focus_owner()
		visited.append(str(target.name) if target!=null else "none")
		if account!=null and target==account: break
		await key(KEY_TAB)
	if not check(account!=null and vp.gui_get_focus_owner()==account and visited==["Valley","CloseDetail","OpenProposal","ReadGranaryLedger"],
			"natural keyboard Tab reaches the actual granary-ledger CTA, preserving the first two Tab stops"):
		print("GRANARY_KEYBOARD_FOCUS ",JSON.stringify(visited))
		g.call("drain_and_quit",1); return
	var camera_before:Vector2=map.get("desired_pan")
	await key(KEY_ENTER)
	var kb_captions:=""
	for label in walk(card):
		if label is Label and label.is_visible_in_tree(): kb_captions+=label.text+"\n"
	check(card.visible and not side.visible and kb_captions.contains("250.000 吨") and kb_captions.contains("仓容"),
		"Enter opens the same actual granary ledger, not an invented mesh picking event")
	check(same_simulation() and map.get("desired_pan")==camera_before,"keyboard read makes no camera/science/command change")
	var return_focus:=vp.gui_get_focus_owner()
	check(return_focus!=null and return_focus.name=="CloseDetail","keyboard remains inside the ledger when its closed/open state changes")
	await key(KEY_ESCAPE)
	check(not card.visible and same_simulation(),"Escape closes ledger without advancing or emitting any command")
	var zoom_in:Button
	for item in walk(map):
		if item is Button and item.tooltip_text=="放大": zoom_in=item;break
	if not check(zoom_in!=null,"original native zoom control"):g.call("drain_and_quit",1);return
	for i in 4: await click(zoom_in.get_global_rect().get_center())
	await create_timer(.86).timeout
	var world:Node3D=map.get("world")
	var district:Dictionary=world.get("districts").get("106",{})
	var storage:Node3D=district.get("granary")
	check(is_instance_valid(storage) and storage.is_visible_in_tree(),"natural view actually contains a visible authored S6 granary")
	var things: Variant=map.get("object_boxes")
	if not check(things is Dictionary and things.has("106:granary"),"near map exposes selected settlement's genuine granary object for inspection"):
		g.call("drain_and_quit",1); return
	var hit:Dictionary=things["106:granary"]
	var camera:Camera3D=world.get("camera")
	check(Vector2(hit.get("anchor")).distance_to(camera.unproject_position(storage.global_position))<1.0,
			"clickable indicator is attached to the existing 3D model, not a fixed HUD coordinate")
	await click(map.get_global_rect().position + hit.rect.get_center())
	await create_timer(.26).timeout
	var captions:=""
	for label in walk(card):
		if label is Label and label.is_visible_in_tree(): captions+=label.text+"\n"
	print("OBJECT_CARD ",JSON.stringify(captions))
	check(card.visible and not side.visible and captions.contains("粮仓") and captions.contains("仓容") and captions.contains("250.000 吨")
		and captions.contains("27.562 吨") and captions.contains("示意"),"real granary has local ledger capacity/consumption and honest visual proxy language")
	check(same_simulation(),"looking at an object leaves the entire native Q306 and main snapshot intact")
	var open:=locate(card,"OpenProposal")
	if not check(open!=null,"explicit handoff to the same legal quarterly board"):g.call("drain_and_quit",1); return
	await click(open.get_global_rect().get_center())
	await create_timer(.19).timeout
	var granary:=locate(lab,"PlanGranary")
	var verify:=locate(lab,"ApplyPlan")
	if not check(granary!=null and verify!=null and not granary.disabled and verify.disabled,"existing native granary planning is explicit and gated"):
		g.call("drain_and_quit",1);return
	await click(granary.get_global_rect().get_center())
	check(not verify.disabled and same_simulation(),"shadow granary draft changes no scientific state")
	await click(verify.get_global_rect().get_center())
	await create_timer(.23).timeout
	var settled:Dictionary=lab.get("state")
	var commands:Array=lab.get("request").commands
	var receipts:Array=settled.receipts
	var review:Variant=settled.polities[5].council.active
	check(settled.quarter==307 and commands.size()==1 and receipts.size()==1 and receipts[0].id==commands[0].command_id and receipts[0].status=="ShadowApplied"
		and review is Dictionary and review.kind=="Granary","one actual approval, original receipt, and shadow review—not physical construction")
	check(g.get("model").snapshot==initial.main,"no frozen main changes")
	print("GRANARY_MAP_RESULT ",JSON.stringify({"action":commands[0] if commands.size()==1 else null,"quarter":settled.quarter,"review":review,
		"actual_viewport":[vp.size.x,vp.size.y],"native_receipt":receipts[0] if receipts.size()==1 else null,"science":settled.science_hash}))
	g.call("drain_and_quit",int(fails>0))
