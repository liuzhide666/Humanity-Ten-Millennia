extends SceneTree
const ViewProjection:=preload("res://view/irrigation_study_projection.gd")
var run_rows:Array=[]
var foreign:=false
var visual_directory:=""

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
	if n.name=="CompactSettlement":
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

func card_text(card: Control) -> String:
	var found:=""
	for el in walk(card):
		if el is Label and el.is_visible_in_tree():found+=el.text+"\n"
	return found

func native_trial(q:int,orders:Array) -> Dictionary:
	var command:Dictionary=initial.request.duplicate(true)
	command.turns=q
	command.commands=orders
	var fixture:String=JSON.stringify(command)
	var exe:=ProjectSettings.globalize_path("res://civ-proto-sim"+(".exe" if OS.get_name()=="Windows" else ""))
	var out:Array=[]
	var code:=OS.execute(exe,["hex:"+fixture.to_utf8_buffer().hex_encode()],out)
	if code!=0 or out.is_empty():return {}
	var read:Variant=JSON.parse_string("".join(out))
	return read if read is Dictionary else {}

func science_matches(q:int) -> bool:
	var idle:=native_trial(q,[])
	var live:Dictionary=lab.get("state")
	if idle.is_empty() or idle.quarter!=live.quarter or idle.science_hash!=live.science_hash:return false
	if idle.polities.size()!=live.polities.size() or g.get("model").snapshot!=initial.main:return false
	for i in live.polities.size():
		if idle.polities[i].population!=live.polities[i].population or idle.polities[i].grain_g!=live.polities[i].grain_g:
			return false
	var instead:Variant=null if idle.history.is_empty() else idle.history[-1].get("ledger")
	var observed:Variant=null if live.history.is_empty() else live.history[-1].get("ledger")
	if instead!=observed:return false
	run_rows.append({"q":q,"science":live.science_hash,"view":ViewProjection.project(live).phase,"local_ledger":observed})
	return true

func capture(stage:String)->void:
	if visual_directory.is_empty():return
	for i in 12:await process_frame
	await RenderingServer.frame_post_draw
	var image:=vp.get_texture().get_image()
	var path:=visual_directory.path_join(stage+".png")
	check(not image.is_empty() and not FileAccess.file_exists(path) and image.save_png(path)==OK,
		"captured actual Godot viewport for "+stage)

func run() -> void:
	foreign=OS.get_cmdline_user_args().has("foreign")
	var narrow:=OS.get_cmdline_user_args().has("compact")
	if OS.get_cmdline_user_args().has("render"):
		visual_directory=OS.get_environment("HTM_EVIDENCE")
		if DisplayServer.get_name()=="headless" or visual_directory.is_empty() or not DirAccess.dir_exists_absolute(visual_directory):
			print("Visual capture requires a real rendering Window and a fresh existing exact directory.")
			quit(2);return
	vp=SubViewport.new()
	vp.gui_embed_subwindows=true
	vp.handle_input_locally=true
	vp.size=Vector2i(1280,720) if narrow else Vector2i(1600,900)
	if visual_directory.is_empty():
		root.add_child(vp)
	else:
		root.size=vp.size
		var output:=SubViewportContainer.new()
		output.stretch=true
		root.add_child(output)
		output.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		output.add_child(vp)
		vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	g=load("res://preview.tscn").instantiate()
	vp.add_child(g)
	await process_frame
	await process_frame
	await key(KEY_G)
	await create_timer(.30).timeout
	lab=g.get("lab")
	if not check(lab.visible and lab.get("state").get("scenario")=="agriculture","public keyboard opens the original agriculture play workspace"):
		g.call("drain_and_quit",1); return
	var picker:OptionButton=lab.get("player")
	await click(picker.get_global_rect().get_center())
	await key(KEY_HOME)
	for i in (6 if foreign else 5): await key(KEY_DOWN)
	await key(KEY_ENTER)
	await process_frame
	if not check(picker.selected==(5 if foreign else 4),"public site picker selects permitted home polity"):
		print("S5_PICKER_ACTUAL ",picker.selected)
		g.call("drain_and_quit",1); return
	var restart:=get_button("重新开局",lab)
	await click(restart.get_global_rect().get_center())
	await create_timer(.28).timeout
	var state:Dictionary=lab.get("state")
	if not check(state.player==(6 if foreign else 5) and state.quarter==0,"new isolated native Agriculture world starts Q0 at the chosen polity"):
		g.call("drain_and_quit",1); return
	initial={"state":state.duplicate(true),"request":lab.get("request").duplicate(true),"main":g.get("model").snapshot.duplicate(true)}
	var enter:=locate(lab,"OpenSeasonBoard")
	await click(enter.get_global_rect().get_center())
	await create_timer(.30).timeout
	map=lab.get("valley");side=lab.get("side")
	if not check(map!=null and map.is_visible_in_tree(),"actual full-map workspace is entered"):
		g.call("drain_and_quit",1); return
	hud_stage("default")
	var home:Button=lab.get("season")
	if foreign:await click(mark("105"),MOUSE_BUTTON_LEFT,true)
	else:await click(home.get_global_rect().get_center())
	await create_timer(.32).timeout
	var card:=lab.find_child("CompactSettlement",false,false)
	var close:=locate(card,"CloseDetail") if card!=null else null
	if close!=null: await click(close.get_global_rect().get_center())
	var zoom:Button
	for item in walk(map):
		if item is Button and item.tooltip_text=="放大": zoom=item; break
	for i in 4: await click(zoom.get_global_rect().get_center())
	await create_timer(.70).timeout
	var objects:Dictionary=map.get("object_boxes")
	var terrain:Node3D=map.get("world")
	var found:Variant=terrain.get("irrigation_study")
	var model_pos:Variant=found.anchor.global_position if is_instance_valid(found) else null
	print("IRRIGATION_NEAR_DIAGNOSTIC ",JSON.stringify({"chosen":map.chosen,"zoom":map.zoom,"wanted":map.desired_zoom,
		"layer":map.mode,"object_keys":objects.keys(),"placement_checked":terrain.get("_irrigation_checked"),
		"field_plots":terrain.districts["105"].field.size(),"art_placed":is_instance_valid(found),"map_offset":map.desired_pan,
		"model_position":model_pos,"screen_point":terrain.camera.unproject_position(model_pos) if model_pos is Vector3 else null,
		"actual_panel":map.size,"phase":ViewProjection.project(lab.state).phase}))

	if not check(objects.has("105:irrigation"),"S5's actual near-map offers its native waterworks inspection marker"):
		g.call("drain_and_quit",1);return
	check(same_simulation(),"camera approach alone never sends an order")
	var landscape:Node3D=map.get("world")
	var site:Node3D=landscape.get("irrigation_study")
	var anchor:Node3D=site.get("anchor")
	var camera:Camera3D=landscape.get("camera")
	var draft_model:Dictionary=objects["105:irrigation"]
	check(site.is_visible_in_tree() and camera.unproject_position(anchor.global_position).distance_to(draft_model.anchor)<1.0,
		"screen mark in the real near map projects the authored ground-contact model, not a HUD rectangle")
	check(site.design_samples.size()==6 and site.design_samples.all(func(v):return absf(v.y-landscape.height(v.x,v.z))<0.0001),
		"all six construction foundation samples lie on the actual site terrain")
	check(site.survey.visible and not site.cut.visible and not site.audited.visible and site.phase=="survey",
		"native Q0 shows survey timber and no excavated or wet completion assets")
	await click(map.get_global_rect().position+draft_model.rect.get_center())
	await create_timer(.15).timeout
	hud_stage("selected","105")
	check(card.visible and not side.visible and card_text(card).contains("丈量候案") and card_text(card).contains("示意"),
		"real marker opens same-site management card with honest shadow/visual labels")
	await capture("01-S5-Q0-peg-and-ledger")
	var inspect_open:=locate(card,"OpenProposal")
	if foreign:
		check(inspect_open!=null and inspect_open.disabled and card_text(card).contains("仅查看"),
			"foreign S6 can inspect S5's projected ditch but the native approval entry is disabled")
		await click(inspect_open.get_global_rect().get_center())
		check(not side.visible and same_simulation(),"a real foreign click emits no request, advances nothing and cannot add resources")
		print("S5_WATERWORKS_FOREIGN ",JSON.stringify({"shadow_phase":site.phase,"quarter":lab.state.quarter,"commands":lab.request.commands.size()}))
		g.call("drain_and_quit",int(fails>0));return
	check(inspect_open!=null and not inspect_open.disabled and same_simulation(),"home may open proposal, but inspection itself stays read-only")
	await click(locate(card,"CloseDetail").get_global_rect().get_center())
	await click(mark("105"))
	var account:=locate(card,"ReadIrrigationStudy")
	var hops:Array[String]=[]
	for i in 5:
		var local:=vp.gui_get_focus_owner()
		hops.append(str(local.name) if local!=null else "none")
		if local==account and account!=null:break
		await key(KEY_TAB)
	check(account!=null and vp.gui_get_focus_owner()==account
		and hops==["Valley","CloseDetail","OpenProposal","ReadGranaryLedger","ReadIrrigationStudy"],
		"natural map focus preserves granary access then reaches the new waterworks ledger")
	print("WATERWORKS_KEY_ROUTE ",JSON.stringify(hops))
	await key(KEY_ENTER)
	check(card.visible and card_text(card).contains("水利议案") and not side.visible and same_simulation(),
		"Enter shows the same S5 ledger as the model, not a pointer or command substitute")
	await click(locate(card,"OpenProposal").get_global_rect().get_center())
	await create_timer(.19).timeout
	hud_stage("proposal","105")
	var apply:=locate(lab,"ApplyPlan")
	var propose:=locate(lab,"PlanIrrigation")
	var wait_button:=locate(lab,"WaitSeason")
	if not check(propose!=null and apply!=null and wait_button!=null and not propose.disabled and apply.disabled and side.visible,
			"explicit plan opens the existing native quarterly panel with exact legal waterworks option"):
		g.call("drain_and_quit",1);return
	check(science_matches(0),"native idle independent run Q0 matches both science and local material accounts")
	await click(propose.get_global_rect().get_center())
	check(not apply.disabled and lab.plans.draft.get("action")=="irrigation" and same_simulation() and site.phase=="survey",
		"staging the real proposal does not paint construction or advance a quarter")
	await click(apply.get_global_rect().get_center())
	await create_timer(.12).timeout
	var settled:Dictionary=lab.get("state")
	if not check(settled.quarter==1 and lab.request.commands.size()==1 and settled.receipts.size()==1
			and settled.receipts[0].status=="ShadowApplied" and settled.receipts[0].id==lab.request.commands[0].command_id,
			"one explicit confirmation issues exactly one authorized V5 native receipt"):
		g.call("drain_and_quit",1);return
	check(site.phase=="reviewing" and site.cut.visible and not site.audited.visible and settled.polities[4].council.active.required==5,
		"native Q1 switches dry survey to an actual earthworks mesh, no premature water")
	var invented_closed:Dictionary=settled.duplicate(true)
	invented_closed.polities[4].council.active=null
	invented_closed.polities[4].council.completed.Irrigation=1
	invented_closed.history[-1].council.active=null
	invented_closed.history[-1].council.completed.Irrigation=1
	invented_closed.history[-1].civic_events.append("ReviewComplete:Irrigation")
	check(ViewProjection.project(invented_closed).phase=="unknown",
		"review cannot complete in its actual acceptance quarter even with a bogus completion mark")
	var invented_start:Dictionary=settled.duplicate(true)
	invented_start.polities[4].council.active.work=1
	invented_start.history[-1].council.active.work=1
	check(ViewProjection.project(invented_start).phase=="unknown",
		"accepted start quarter cannot already have any review work even if duplicate state agrees")
	await capture("02-S5-Q1-review-and-dry-trench")
	check(science_matches(1),"native Q1 material accounts, snapshot and local ledger exactly match an independent idle run")
	for q in range(2,7):
		await click(wait_button.get_global_rect().get_center())
		await process_frame
		if not check(lab.state.quarter==q and lab.request.commands.size()==1 and science_matches(q),
				"native Q%d advances by explicit wait; branch science and material accounts remain identical"%q):break
		if q<6:
			check(site.phase=="reviewing" and site.cut.visible and not site.audited.visible
				and lab.state.polities[4].council.active.work==q-1,"visible proxy stays dry while %d/5 review is unfinished"%(q-1))
	var closed:Dictionary=lab.state.polities[4].council
	check(lab.state.quarter==6 and closed.completed.get("Irrigation")==6 and site.phase=="reviewed" and site.audited.visible,
		"Q6 validated conclusion enables the pegged gate and wet surface illustration, not real hydrology")
	check(not closed.assessment.cultivation_ready and lab.request.commands.size()==1 and closed.crop_share_bps==5000,
		"a waterworks review is not the completed farming program, real agriculture or a second order")
	check(propose.disabled and apply.disabled,"a completed docket cannot be resubmitted")
	for why in ["future","advanced-without-completion","duplicate","mismatched-scope"]:
		var bad:Dictionary=lab.state.duplicate(true)
		match why:
			"future":bad.polities[4].council.completed.Irrigation=7
			"advanced-without-completion":
				bad.polities[4].council.completed.erase("Irrigation")
				bad.polities[4].council.active={"kind":"Irrigation","started_q":1,"work":5,"required":5}
			"duplicate":bad.polities[1].id=bad.polities[4].id
			"mismatched-scope":bad.polities[4].council.scope="unknown"
		var rejected:=ViewProjection.project(bad)
		check(rejected.phase=="unknown" and not rejected.proposable,"UI fails closed if "+why+" science-independent data claims waterworks completion")
	if not visual_directory.is_empty():
		await key(KEY_ESCAPE)
		await capture("03-S5-Q6-completed-shadow-and-wet-gate")
	var absent_receipt:Dictionary=lab.state.duplicate(true)
	absent_receipt.receipts=[]
	check(ViewProjection.project(absent_receipt).phase=="unknown",
		"the finished shadow object requires the actual accepted V5 order")
	var absent_event:Dictionary=lab.state.duplicate(true)
	absent_event.history[-1].civic_events=[]
	check(ViewProjection.project(absent_event).phase=="unknown",
		"a current completion flag is not the original native closing event")
	# Existing construction labor/priority can legally review two per quarter.
	# Do not require five chronological quarters in the presentation layer.
	var accelerated_orders:=[
		{"command_id":1050001,"submitted_q":0,"q":1,"action":"labor_build","value":1800},
		{"command_id":2050002,"submitted_q":1,"q":2,"action":"priority","value":2},
		{"command_id":3050003,"submitted_q":2,"q":3,"action":"irrigation","value":1},
	]
	var advanced_review:=ViewProjection.project(native_trial(4,accelerated_orders))
	var advanced_closed:=ViewProjection.project(native_trial(6,accelerated_orders))
	check(advanced_review.phase=="reviewing" and advanced_review.work==2 and advanced_review.started_q==3,
		"independent native accelerated work remains a valid reviewing state")
	check(advanced_closed.phase=="reviewed" and advanced_closed.closed_q==6 and advanced_closed.work==5,
		"independent native Q3 to Q6 legal accelerated closure remains accepted")
	var saved_hash:String=lab.state.hash
	var saved_request:Dictionary=lab.request.duplicate(true)
	var saved_receipt:Dictionary=lab.state.receipts[0].duplicate(true)
	var saved_scope:Dictionary=ViewProjection.project(lab.state)
	var save:=get_button("记下本局",lab.get("hud"))
	if check(save!=null,"the original isolated archive action is reachable from the S5 map"):
		await click(save.get_global_rect().get_center())
		check(lab.status.text.contains("本局已记录") and not lab.books.disabled and lab.state.hash==saved_hash,
			"volume keeps only the verified S5 shadow commands without touching the formal save")
		if side.visible:await key(KEY_ESCAPE)
		await key(KEY_ESCAPE)
		check(not lab.planning and lab.page.visible,"original desk opens the existing isolated archive controls")
		restart=get_button("重新开局",lab)
		await click(restart.get_global_rect().get_center())
		check(lab.state.quarter==0 and lab.request.commands.is_empty() and lab.state.hash!=saved_hash,
			"second actual run is a fresh Q0 before testing replay")
		var resume:=get_button("续接记录",lab)
		if check(resume!=null,"saved S5 entry can be resumed on the public original desk"):
			await click(resume.get_global_rect().get_center())
			check(lab.state.quarter==6 and lab.state.hash==saved_hash and lab.request==saved_request
				and lab.state.receipts.size()==1 and lab.state.receipts[0]==saved_receipt and g.get("model").snapshot==initial.main,
				"original isolated V5 resume reproduces Q6 and its single receipt without main-world changes")
			await click(locate(lab,"OpenSeasonBoard").get_global_rect().get_center())
			await process_frame
			var reopened:Node3D=lab.valley.get("world").get("irrigation_study")
			check(is_instance_valid(reopened) and reopened.phase=="reviewed" and reopened.audited.visible
				and ViewProjection.project(lab.state)==saved_scope,"reopened world repaints the saved project state from real replay, no stored fake progress")
	print("S5_WATERWORKS_NATIVE_RESULT ",JSON.stringify({"actual_viewport":[vp.size.x,vp.size.y],"rows":run_rows,
		"completion":closed.completed,"final_scope":closed.scope,"commands":saved_request.commands,"receipt":saved_receipt}))
	g.call("drain_and_quit",int(fails>0))
