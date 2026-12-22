extends SceneTree

var g: Control
var map: Control
var lab: Control
var fails := 0
var vp: SubViewport
var mouse_here:=false
var card: Control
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

func report(rect: Rect2) -> Array:
	return [rect.position.x, rect.position.y, rect.size.x, rect.size.y]

func occlusion(n: Node) -> Dictionary:
	if not visible_control(n) or n == map or n == lab or n is SubViewportContainer: return {}
	var fills := false
	if n is Panel or n is PanelContainer:
		var style: StyleBox = n.get_theme_stylebox("panel")
		fills = not (style is StyleBoxEmpty or (style is StyleBoxFlat and style.bg_color.a <= 0.01 and style.border_color.a <= 0.01))
	elif n is ColorRect: fills = n.color.a * n.modulate.a * n.self_modulate.a > 0.01
	elif n is TextureRect: fills = n.texture != null
	elif n is BaseButton: fills = true
	elif n is Label: fills = not n.text.is_empty()
	var block: bool = n.mouse_filter == Control.MOUSE_FILTER_STOP
	if n.mouse_filter == Control.MOUSE_FILTER_PASS and not map.is_ancestor_of(n):
		block = n.has_method("_gui_input")
	if not fills and not block: return {}
	var rec := {"rect":report(n.get_global_rect()),"visible":true,"draws":fills,"input":block,"type":n.get_class(),"name":str(n.name)}
	var parent := n.get_parent()
	var clip_rect := vp.get_visible_rect()
	while parent != null and parent != g:
		if parent is Control and parent.clip_contents: clip_rect = clip_rect.intersection(parent.get_global_rect())
		parent = parent.get_parent()
	rec["clip"] = report(clip_rect)
	if n==card:
		var painted: Rect2=n.get_global_rect().grow(4.0)
		rec.rect=report(painted)
	return rec

func hud_stage(state: String,site: String="") -> void:
	var masks: Array = []
	var active: Array = []
	for n in walk(lab):
		if visible_control(n):
			if n is Button or n is Label:
				active.append({"name":str(n.name),"text":n.text,"disabled":n.disabled if n is BaseButton else false,"rect":report(n.get_global_rect()),"tooltip":n.tooltip_text})
			var box := occlusion(n)
			if not box.is_empty(): masks.append(box)
	print("HUD_EVIDENCE ",JSON.stringify({"state":state,"site":site,"viewport":report(vp.get_visible_rect()),"map":report(map.get_global_rect()),"obstructions":masks}))
	print("VISIBLE_CONTROLS ", state," ",JSON.stringify(active))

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

func quiet(atlas: Control, tag: String) -> void:
	var state:Dictionary=lab.get("state")
	var request:Dictionary=lab.get("request")
	check(state == initial.state and request == initial.request
		and atlas.get("model").snapshot == initial.main,tag+" leaves complete Q306 state, request, receipts, RNG and frozen main snapshot untouched")

func report_card(label: String) -> String:
	if not is_instance_valid(card): return ""
	var text:=""
	for n in walk(card):
		if n is Label and n.is_visible_in_tree() and n != card: text+="\n"+n.text
	print("CARD_TEXT ",label," ",JSON.stringify(text))
	return text

func in_card() -> bool:
	return is_instance_valid(card) and card.is_visible_in_tree()

func on_viewport_input() -> void:
	var vp_size := vp.get_visible_rect().size
	var point := Vector2(vp_size.x*.36,vp_size.y*.76)
	var before := float(map.get("desired_zoom"))
	await click(point,MOUSE_BUTTON_WHEEL_UP)
	check(float(map.get("desired_zoom"))<before,"wheel still reaches independently active 3D map with detail open")
	await create_timer(.46).timeout
	var cur_pan:Vector2=map.get("desired_pan")
	var motion:=InputEventMouseMotion.new()
	motion.position=point
	motion.global_position=point
	vp.push_input(motion,true)
	var down:=InputEventMouseButton.new()
	down.position=point
	down.global_position=point
	down.button_index=MOUSE_BUTTON_LEFT
	down.button_mask=MOUSE_BUTTON_MASK_LEFT
	down.pressed=true
	vp.push_input(down,true)
	await process_frame
	var drag:=InputEventMouseMotion.new()
	drag.position=point+Vector2(44,-18)
	drag.global_position=drag.position
	drag.relative=Vector2(44,-18)
	drag.button_mask=MOUSE_BUTTON_MASK_LEFT
	vp.push_input(drag,true)
	await process_frame
	var up:=InputEventMouseButton.new()
	up.position=drag.position
	up.global_position=drag.position
	up.button_index=MOUSE_BUTTON_LEFT
	up.pressed=false
	vp.push_input(up,true)
	await process_frame
	check(Vector2(map.get("desired_pan")).distance_to(cur_pan)>.1,"drag pans the actual world rather than a stand-in")
	var reset:Button
	for n in walk(map):
		if n is Button and n.is_visible_in_tree() and n.tooltip_text=="回到全图":
			reset=n
			break
	if check(reset!=null,"original reset camera remains reachable"):
		await click(reset.get_global_rect().get_center())
	await create_timer(.76).timeout

func ready_surface(n: Control) -> bool:
	return n != null and n.is_visible_in_tree() and vp.get_visible_rect().encloses(n.get_global_rect())

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size() < 3: quit(2); return
	var mode:=args[0] # integrated, idle, stale-idle, stale-same-frame
	var resolution:=Vector2i(int(args[1]),int(args[2]))
	vp=SubViewport.new()
	vp.gui_embed_subwindows=true
	vp.size=resolution
	root.add_child(vp)
	g=load("res://preview.tscn").instantiate()
	vp.add_child(g)
	await process_frame
	await process_frame
	var entry:=get_button("河谷全景",g)
	if not check(entry!=null,"C real title has full river world"): g.call("drain_and_quit",1); return
	await click(entry.get_global_rect().get_center())
	await create_timer(.32).timeout
	lab=g.get("lab")
	map=lab.get("valley")
	var state:Dictionary=lab.get("state")
	if not check(is_instance_valid(map) and state.get("quarter")==306 and state.get("player")==6,"original C native Q306/S6, exact logical size"): g.call("drain_and_quit",1); return
	check(vp.get_visible_rect().size==Vector2(resolution),"requested resolution is actual SubViewport, not dummy root")
	initial={"state":state.duplicate(true),"request":lab.get("request").duplicate(true),"main":g.get("model").snapshot.duplicate(true)}
	assert(str(initial.state.science_hash).length()==64)
	map.site_selected.connect(func(id:String):selected_seen.append(id))
	var marker_s6 := mark("106")
	var side:Control=lab.get("side")
	if mode=="idle":
		var qbtn:=get_button("季度提案",lab)
		if check(qbtn!=null,"untouched original shows explicit board entry"):
			await click(qbtn.get_global_rect().get_center())
			await create_timer(.18).timeout
			var wait:=locate(lab,"WaitSeason")
			if check(wait!=null and not wait.disabled,"only wait is selected in untouched native control fixture"):
				quiet(g,"opening original board without card")
				await click(wait.get_global_rect().get_center())
				await create_timer(.12).timeout
				var idle:Dictionary=lab.get("state")
				var req:Dictionary=lab.get("request")
				check(idle.quarter==307 and req.commands.is_empty() and req.turns==307
					and g.get("model").snapshot==initial.main,"untouched control completes same quarter with no order and no main changes")
				print("NATIVE_IDLE ",JSON.stringify({"before_quarter":initial.state.quarter,"after_quarter":idle.quarter,
					"baseline_science":initial.state.science_hash,"science_at_307":idle.science_hash,"request_count":req.commands.size()}))
		g.call("drain_and_quit",int(fails>0))
		return
	card=lab.find_child("CompactSettlement",false,false) as Control
	await process_frame
	hud_stage("default")
	check(marker_s6.x>=0,"S6 site anchor visible")
	await click(marker_s6)
	await create_timer(.18).timeout
	hud_stage("selected","S6")
	check(not selected_seen.is_empty() and selected_seen.back()=="106","Godot physical coordinates resolve to real S6 map signal")
	quiet(g,"map selection")
	if mode=="baseline":
		check(in_card() and not side.visible,"selecting site shows compact detail and not expanded proposal")
		print("ORIGINAL_C_AUTO_EXPANDS ",side.visible)
		g.call("drain_and_quit",int(fails>0))
		return
	if not check(in_card() and not side.visible,"selecting site shows compact detail and not expanded proposal"):
		g.call("drain_and_quit",1); return
	if mode.begins_with("stale-"):
		var old_open:=locate(card,"OpenProposal")
		if not check(old_open!=null,"Q306 action is visible and available before external time action"):
			g.call("drain_and_quit",1); return
		var pos:=old_open.get_global_rect().get_center()
		# Exercise the exact original native time-controller entry (the QA
		# scenario has no visible independent player-facing time button while
		# the detail card is open). This updates real native state.
		lab.call("advance",1)
		var fresh:Dictionary=lab.get("state")
		check(fresh.quarter==307 and lab.get("request").commands.is_empty(),"native time controller advances without an order while card was still open")
		if mode=="stale-same-frame":
			var motion:=InputEventMouseMotion.new()
			motion.position=pos
			motion.global_position=pos
			vp.push_input(motion,true)
			for pressed in [true,false]:
				var event:=InputEventMouseButton.new()
				event.position=pos
				event.global_position=pos
				event.button_index=MOUSE_BUTTON_LEFT
				event.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
				event.pressed=pressed
				vp.push_input(event,true)
		await create_timer(.24).timeout
		print("STALE_PROOF ",JSON.stringify({"mode":mode,"quarter":fresh.quarter,"card":in_card(),"native_proposal":side.visible,"commands":lab.get("request").commands.size()}))
		check(not in_card() and not side.visible,"stale card and CTA cannot survive a change of native quarter")
		check(lab.get("state")==fresh and lab.get("request").turns==307 and lab.get("request").commands.is_empty()
			and g.get("model").snapshot==initial.main,"stale invocation cannot add another tick, command or main-world change")
		if not in_card() and not side.visible:
			await click(mark("106"))
			await create_timer(.18).timeout
			check(in_card() and report_card("S6-resynced").contains("Q307"),"a fresh selection loads the actual new quarter")
		g.call("drain_and_quit",int(fails>0))
		return
	var text6:=report_card("S6")
	check(text6.contains("高地草原") and text6.contains("6.703 吨") and text6.contains("27.562 吨")
		and text6.contains("31.581 吨") and text6.contains("治理\n8 点"),"S6 card clearly shows distinct actual stock, actual consumed, theoretical next need, and actual governance points")
	var open:=locate(card,"OpenProposal")
	var close:=locate(card,"CloseDetail")
	check(ready_surface(open) and open.size.y>=44 and ready_surface(close) and close.size.y>=44,"open and dismiss are reachable with at least 44 logical px")
	await on_viewport_input()
	quiet(g,"zoom and drag with card open")
	# Real map interaction, not a press on the compact panel.
	var s4:=mark("104")
	print("MARKER_REACH ",JSON.stringify({"S4":str(s4),"card":report(card.get_global_rect()),"inside_card":card.get_global_rect().has_point(s4),
		"placement":lab.get("_detail_placement")}))
	check(not card.get_global_rect().has_point(s4),"S4 marker center is reachable after zoom, drag, and reset")
	await click(s4)
	await create_timer(.18).timeout
	check(not selected_seen.is_empty() and selected_seen.back()=="104" and in_card() and not side.visible,"real map switches compact S6 to S4, with proposal still closed")
	hud_stage("selected","S4")
	var text4:=report_card("S4")
	check(text4.contains("山麓") and text4.contains("186.649 吨") and text4.contains("24.373 吨") and text4.contains("未知")
		and not text4.contains("27.562 吨"),"S4 never borrows S6 consumption; local absent ledger stays unknown")
	quiet(g,"neighbor inspection")
	await click(close.get_global_rect().get_center())
	check(not in_card() and not side.visible,"dismiss closes compact card only")
	quiet(g,"dismiss")
	await click(mark("104"))
	await create_timer(.18).timeout
	check(in_card() and not side.visible,"reselect opens same card but no board")
	open=locate(card,"OpenProposal")
	if resolution.x==1920:
		check(not card.is_ancestor_of(vp.gui_get_focus_owner()) if is_instance_valid(vp.gui_get_focus_owner()) else true,
			"map inspection does not steal keyboard focus")
		close.grab_focus()
		await key(KEY_TAB)
		check(vp.gui_get_focus_owner()==open,"native Tab moves from dismiss to explicit CTA")
		await key(KEY_ENTER)
		print("PROPOSAL_TRIGGER keyboard")
	else:
		await click(open.get_global_rect().get_center())
		print("PROPOSAL_TRIGGER pointer")
	await create_timer(.18).timeout
	hud_stage("proposal","S4")
	var link:=locate(lab,"PlanLink")
	check(not in_card() and side.visible and link!=null and not link.disabled and link.text.contains("S4"),
		"explicit proposal CTA opens original board carrying the same S4 target")
	quiet(g,"opening original proposal")
	var apply:=locate(lab,"ApplyPlan")
	check(apply!=null and apply.disabled,"opening never creates a draft or enables confirm")
	if link==null or apply==null: g.call("drain_and_quit",1); return
	await click(link.get_global_rect().get_center())
	check(not apply.disabled,"single native link click stages, but does not execute, proposal")
	quiet(g,"drafting")
	await click(apply.get_global_rect().get_center())
	await create_timer(.18).timeout
	var after:Dictionary=lab.get("state")
	var request:Dictionary=lab.get("request")
	print("NATIVE_RECEIPT ",JSON.stringify(after.get("receipts",[])))
	var player:Dictionary={}
	for p in after.polities:
		if p.id == 6: player=p
	check(after.quarter==307 and request.commands.size()==1 and request.turns==307
		and player.get("links",[]).has(4.0),"one real explicit confirmation takes one season and records S6 to S4")
	check(not after.receipts.is_empty() and after.receipts[-1].id==request.commands[-1].command_id
		and after.receipts[-1].status=="ShadowApplied","receipt belongs to requested native command")
	check(g.get("model").snapshot == initial.main,"frozen main unchanged even after intentional isolated quarterly action")
	print("FINAL_RESULT ",JSON.stringify({"source":"editable-C-with-native-runner","variant":mode,"logical":report(vp.get_visible_rect()),
		"before":{"quarter":initial.state.quarter,"request":initial.request.commands.size(),"hash":initial.state.hash,"science":initial.state.science_hash},
		"after":{"quarter":after.quarter,"request":request.commands.size(),"hash":after.hash,"science":after.science_hash},
		"receipt":after.receipts[-1] if not after.receipts.is_empty() else null,"map_selection":selected_seen,"failures":fails}))
	g.call("drain_and_quit",int(fails>0))
