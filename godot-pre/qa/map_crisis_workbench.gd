extends SceneTree

var g: Control
var map: Control
var lab: Control
var fails := 0
var vp: Viewport
var mouse_here:=false
var card: Control
var initial: Dictionary = {}
var selected_seen: Array[String] = []
var _visual_directory := ""
var _renderer: Node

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

func shot(id: String, delay: float=.22) -> void:
	await create_timer(maxf(delay,1.03) if is_instance_valid(_renderer) else delay).timeout
	if is_instance_valid(_renderer):
		var recorded: bool=await _renderer.capture(id)
		check(recorded,"renderer supplied nonempty actual scene frame "+id)

func crisis_row(state: Dictionary) -> Dictionary:
	for p in state.get("polities",[]):
		if p.id!=6: continue
		for c in p.get("situations",[]):
			if c.kind=="ProlongedDroughtGranaryCrisis": return c
	return {}

func longer(label: String) -> void:
	var q: Dictionary=lab.get("state")
	var ladder: Array=[]
	while q.quarter<=321:
		var status:=crisis_row(q)
		ladder.append({"quarter":q.quarter,"science":q.science_hash,"phase":status.get("phase"),
			"progress_bps":status.get("progress_bps"),"choice":status.get("selected_approach"),
			"response":status.get("response_chosen")})
		if q.quarter==321: break
		var before: int=q.quarter
		lab.call("advance",1)
		await process_frame
		q=lab.get("state")
		if not check(q.quarter==before+1,"longer native clock advances exactly one season from Q%d"%before): break
	check(ladder.size()==15 and g.get("model").snapshot==initial.main,"same native trajectory sampled Q307–Q321; frozen main stable")
	print("CRISIS_SERIES ",JSON.stringify({"variant":label,"ladder":ladder,"commands":lab.get("request").commands.size()}))

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()<3: quit(2); return
	var mode:=args[0]
	var resolution:=Vector2i(int(args[1]),int(args[2]))
	if mode=="graphic":
		if args.size()<4: quit(2); return
		var code:=load(get_script().resource_path.get_base_dir().path_join("capture_display.gd")) as GDScript
		if code==null: quit(2); return
		_renderer=code.new()
		root.add_child(_renderer)
		if not _renderer.configure(root,resolution,args[3]):
			quit(3)
			return
		vp=root
	else:
		var viewport:=SubViewport.new()
		viewport.gui_embed_subwindows=true
		viewport.size=resolution
		root.add_child(viewport)
		vp=viewport
	g=load("res://preview.tscn").instantiate()
	vp.add_child(g)
	await shot("00-标题")
	var entry:=get_button("河谷全景",g)
	if not check(entry!=null,"real C title has full valley"): g.call("drain_and_quit",1); return
	await click(entry.get_global_rect().get_center())
	await shot("01-默认河谷",.38)
	lab=g.get("lab")
	map=lab.get("valley")
	var state:Dictionary=lab.get("state")
	if not check(is_instance_valid(map) and state.get("quarter")==306 and state.get("player")==6,
		"genuine Q306 S6 through original rendered-scene input"): g.call("drain_and_quit",1); return
	check(vp.get_visible_rect().size==Vector2(resolution),"requested viewport is the real Godot logical input surface")
	initial={"state":state.duplicate(true),"request":lab.get("request").duplicate(true),"main":g.get("model").snapshot.duplicate(true)}
	var original_focus: Button=lab.get("season")
	if not check(is_instance_valid(original_focus) and original_focus.is_visible_in_tree(),"original game's focus button exists"): g.call("drain_and_quit",1); return
	var side:Control=lab.get("side")
	var cases: Array=state.polities[5].situations
	check(cases.any(func(x):return x.kind=="ProlongedDroughtGranaryCrisis" and x.phase=="Escalating" and x.progress_bps==2000),
		"exact status from native source: active S6 granary crisis Escalating 20.0%")
	if mode in ["idle","idle-long"]:
		var op:Button=lab.get("open_plan")
		await click(op.get_global_rect().get_center())
		await shot("idle-open")
		var wait:=locate(lab,"WaitSeason")
		if not check(wait!=null and not wait.disabled,"original wait-only control visible"):
			g.call("drain_and_quit",1); return
		await click(wait.get_global_rect().get_center())
		await shot("idle-finished")
		var observed:Dictionary=lab.get("state")
		check(observed.quarter==307 and lab.get("request").commands.is_empty(),"native Q307 no-command control")
		print("CRISIS_IDLE ",JSON.stringify({"q306":initial.state.science_hash,"q307":observed.science_hash,"case":crisis_row(observed)}))
		if mode=="idle-long": await longer("no-action")
		g.call("drain_and_quit",int(fails>0))
		return
	card=lab.find_child("CompactSettlement",false,false) as Control
	await process_frame
	var focus:=locate(lab,"FocusActiveCrisis")
	hud_stage("default")
	if not check(focus!=null,"a visible current crisis can be jumped to without reading the proposal"):
		print("ORIGINAL_C_HAS_NO_MAP_CRISIS_ATTENTION ",focus==null)
		g.call("drain_and_quit",1); return
	check(focus.text.contains("粮仓险季") and focus.text.contains("20.0%"),"attention text is the current native crisis")
	if mode.begins_with("attention-held-"):
		var keyboard:=mode.ends_with("key")
		var viewport_pos:=focus.get_global_rect().get_center()
		var tells: Array[String]=[]
		focus.button_down.connect(func(): tells.append("down"))
		focus.button_up.connect(func(): tells.append("up"))
		focus.pressed.connect(func():tells.append("pressed"))
		if keyboard: focus.grab_focus()
		else:
			var pointer:=InputEventMouseMotion.new()
			pointer.position=viewport_pos
			pointer.global_position=viewport_pos
			vp.push_input(pointer,true)
		var send := func(held:bool) -> void:
			if keyboard:
				var key_evt:=InputEventKey.new()
				key_evt.keycode=KEY_ENTER
				key_evt.physical_keycode=KEY_ENTER
				key_evt.pressed=held
				vp.push_input(key_evt,true)
			else:
				var mouse_evt:=InputEventMouseButton.new()
				mouse_evt.position=viewport_pos
				mouse_evt.global_position=viewport_pos
				mouse_evt.button_index=MOUSE_BUTTON_LEFT
				mouse_evt.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
				mouse_evt.pressed=held
				vp.push_input(mouse_evt,true)
		send.call(true)
		await process_frame
		check(tells.has("down") and not in_card() and not side.visible,"real input held on Q306 without yet activating")
		var old_pan:Vector2=map.get("desired_pan")
		lab.call("advance",1)
		var snapshot:Dictionary=lab.get("state").duplicate(true)
		await shot("held-past-refresh",.30)
		check(focus.visible and focus.tooltip_text.begins_with("Q307"),"focus widget refreshed in place while old input is still held")
		send.call(false)
		await shot("released-old-intent",.25)
		print("HELD_FOCUS_RELEASE ",JSON.stringify({"kind":"key" if keyboard else "pointer","signals":tells,
			"quarter":snapshot.quarter,"card":in_card(),"proposal":side.visible,"camera_neutral":old_pan==map.get("desired_pan"),
			"explained":focus.text.contains("局势已更新")}))
		check(not in_card() and not side.visible and old_pan==map.get("desired_pan"),
			"old release after refresh never moves camera or opens card")
		check(focus.text.contains("局势已更新"),"canceled stale request is explained rather than silently rebound")
		check(snapshot==lab.get("state") and lab.get("request").commands.is_empty() and g.get("model").snapshot==initial.main,
			"old release cannot create a command, advance the quarter, or mutate main")
		if not in_card() and not side.visible:
			# Fresh input should be possible immediately after the older release.
			send.call(true)
			await process_frame
			send.call(false)
			await shot("new-press-and-release",.4)
			check(in_card() and report_card("Q307").contains("Q307") and not side.visible,
				"fresh press and release focuses and reads current Q307 normally")
		g.call("drain_and_quit",int(fails>0))
		return
	if mode=="attention-stale":
		var old_text:=focus.text
		var old_pos:=focus.get_global_rect().get_center()
		var old_pan:Vector2=map.get("desired_pan")
		lab.call("advance",1)
		var fresh:Dictionary=lab.get("state")
		# No process_frame between native change and old-coordinate activation.
		var m:=InputEventMouseMotion.new()
		m.position=old_pos
		m.global_position=old_pos
		vp.push_input(m,true)
		for pressed in [true,false]:
			var ev:=InputEventMouseButton.new()
			ev.position=old_pos
			ev.global_position=old_pos
			ev.button_index=MOUSE_BUTTON_LEFT
			ev.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
			ev.pressed=pressed
			vp.push_input(ev,true)
		await shot("stale-checked")
		check(fresh.quarter==307 and not side.visible and not in_card() and old_pan==map.get("desired_pan"),"stale old crisis click does not open detail, proposal, or move the camera")
		check(lab.get("state")==fresh and lab.get("request").commands.is_empty() and g.get("model").snapshot==initial.main,
			"advance is the only action and prior-quarter CTA cannot write a new command")
		print("ATTENTION_STALE ",JSON.stringify({"old":old_text,"new":focus.text if focus.visible else null,"quarter":fresh.quarter,"old_focus_neutralized":not in_card() and not side.visible,"failures":fails}))
		g.call("drain_and_quit",int(fails>0))
		return
	var pos := Vector2(vp.get_visible_rect().size.x*.32,vp.get_visible_rect().size.y*.65)
	var from := mark("106")
	await click(pos,MOUSE_BUTTON_WHEEL_UP)
	await shot("02-河谷缩放")
	var start_pan:Vector2=map.get("desired_pan")
	var motion:=InputEventMouseMotion.new()
	motion.position=pos
	motion.global_position=pos
	vp.push_input(motion,true)
	var down:=InputEventMouseButton.new()
	down.position=pos
	down.global_position=pos
	down.button_index=MOUSE_BUTTON_LEFT
	down.button_mask=MOUSE_BUTTON_MASK_LEFT
	down.pressed=true
	vp.push_input(down,true)
	await process_frame
	var drag:=InputEventMouseMotion.new()
	var drift:=Vector2(vp.get_visible_rect().size.x*.25,vp.get_visible_rect().size.y*.10)
	drag.position=pos+drift
	drag.global_position=drag.position
	drag.relative=drift
	drag.button_mask=MOUSE_BUTTON_MASK_LEFT
	vp.push_input(drag,true)
	await process_frame
	var up:=InputEventMouseButton.new()
	up.position=drag.position
	up.global_position=drag.position
	up.button_index=MOUSE_BUTTON_LEFT
	up.pressed=false
	vp.push_input(up,true)
	await shot("03-真实平移")
	var before:Vector2=map.get("desired_pan")
	var before_zoom: float=map.get("desired_zoom")
	check(before.distance_to(start_pan)>1.0,"fixture moves the actual camera first; focus test is not already centered")
	await click(focus.get_global_rect().get_center())
	await shot("04-粮仓关注定位与聚落卡",.62)
	var after_pan:Vector2=map.get("desired_pan")
	var after_zoom:float=map.get("desired_zoom")
	print("CAMERA_FOCUS ",JSON.stringify({"from_pan":str(before),"focus_pan":str(after_pan),"from_zoom":before_zoom,"focus_zoom":after_zoom,
		"chosen":map.get("chosen"),"marker":str(mark("106"))}))
	check(after_pan.distance_to(before)>1.0 or absf(after_zoom-before_zoom)>1.0,
		"attention runs original C camera focus and moves or reframes the current target")
	check(map.get("chosen")=="106" and from.x>=0 and vp.get_visible_rect().has_point(mark("106")),
		"existing camera selects the actual S6 marker and it is visible")
	check(in_card() and not side.visible,"attention shows S6 compact facts without opening the proposal")
	var local:=report_card("S6")
	check(local.contains("27.562 吨") and local.contains("31.581 吨"),"read observed consumption separately from theoretical need")
	quiet(g,"attention, camera and real S6 compact read")
	hud_stage("selected","S6")
	var cta:=locate(card,"OpenProposal")
	if not check(cta!=null,"only explicit CTA proceeds to existing original methods"):
		g.call("drain_and_quit",1); return
	await click(cta.get_global_rect().get_center())
	await shot("05-季度提案",.30)
	quiet(g,"open original proposal")
	check(side.visible and locate(lab,"FocusActiveCrisis")==null,"attention hides while the original proposal is expanded")
	hud_stage("proposal","S6")
	var steady:=locate(lab,"PlanFast" if mode.begins_with("attention-fast") else "PlanSteady")
	var go:=locate(lab,"ApplyPlan")
	if not check(steady!=null and go!=null and not steady.disabled and go.disabled,
		"native famine option available and confirm locked before draft"):
		g.call("drain_and_quit",1); return
	await click(steady.get_global_rect().get_center())
	await shot("06-原生粮仓处置草稿",.22)
	check(not go.disabled,"original famine action stages one valid draft")
	quiet(g,"draft without native timeline or authority update")
	await click(go.get_global_rect().get_center())
	await shot("07-第307季原生处置回执",.38)
	var fresh:Dictionary=lab.get("state")
	var req:Dictionary=lab.get("request")
	check(fresh.quarter==307 and req.turns==307 and req.commands.size()==1,"once explicitly confirmed, exactly one original quarter and command")
	var receipts: Array=fresh.receipts
	if check(receipts.size()==1 and receipts[0].id==req.commands[0].command_id and receipts[0].status=="ShadowApplied",
		"separate native receipt attests one isolated governance act"):
		print("RECEIPT_NATIVE ",JSON.stringify(receipts[0]))
	var crisis:=crisis_row(fresh)
	check(crisis.get("response_chosen")==true and crisis.get("selected_approach")== (3 if mode.begins_with("attention-fast") else 2),
		"the specific original option is visible in native crisis branch state")
	var field:Button=lab.get("open_plan")
	if not check(is_instance_valid(field) and field.is_visible_in_tree(),"existing close control is visible after receipt"):
		g.call("drain_and_quit",1); return
	await click(field.get_global_rect().get_center())
	await shot("08-关闭提案后更新关注")
	var refreshed:=locate(lab,"FocusActiveCrisis")
	check(refreshed!=null and refreshed.tooltip_text.begins_with("Q307") and
		refreshed.text.contains("%.1f%%"%(float(crisis.get("progress_bps",-1))/100.0)),
		"going back to world shows matching Q307 crisis progress, never old 20%")
	check(g.get("model").snapshot==initial.main,"frozen production world untouched after prototype action")
	print("ATTENTION_FINAL ",JSON.stringify({"before":{"quarter":initial.state.quarter,"science":initial.state.science_hash},
		"after":{"quarter":fresh.quarter,"science":fresh.science_hash},"receipt":receipts[0] if receipts.size()==1 else null,
		"request":req.commands[0] if req.commands.size()==1 else null,"crisis":crisis,"failures":fails}))
	if mode.ends_with("-long"): await longer("migration-intent" if mode.begins_with("attention-fast") else "grain-intent")
	g.call("drain_and_quit",int(fails>0))
