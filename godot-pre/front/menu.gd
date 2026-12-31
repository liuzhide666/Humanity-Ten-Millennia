extends Control

const Map = preload("res://view/china_map_view.gd")
const Wharf = preload("res://view/wharf_diorama.gd")
const GOLD = Color("#eac683")
const PAPER = Color("#fff4d9")
const CELADON = Color("#afdad0")
const INK = Color("#102321f7")
const FOLIO = [
	["dawn","山河初照","暮色散尽，河上第一只舟正驶过城下。","res://front/dawn.png"],
	["land","山川形势","缩放舆图，点选聚落。地貌与政区为游戏示意。","map"],
	["port","渡口百工","拖动旋转，滚轮推近。仓、埠、舟、窑与玉坛为形制合展。","3d"],
	["kiln","陶火未熄","火候与燃料，决定这一窑能否换来秋粮。","res://assets/packs/v3_art/s1_pottery_kiln.jpg"],
	["market","苇舟早市","水路把各村的余粮与短缺连在一起。","res://assets/packs/v3_art/s1_river_barter.jpg"],
	["old","河谷旧图","旧版聚落地貌底图，留作河谷纪年纪念。","res://assets/packs/v2_art/continent_relief.png"],
	["field","阡陌之间","从田间到公仓，种下的谷物还要经过一个季节。","res://assets/packs/v2_art/era_splash_ancient.jpg"],
	["bronze","金石之音","钟声越过城墙，沿河而下。","res://assets/packs/v2_art/era_splash_bronze.jpg"]]
const DATES = ["前6000年    河梁","前2300年    良渚","前1200年    商代","前770年      春秋","前356年      变法","前202年      汉初"]
const ORDERS = ["培土   役 6","扩仓   钱 48","洗盐   役 10","固堤   役 18","征役   农本↓","平粜   稳控↑"]
const DATA = "user://river-folio-41519.cfg"
var look = preload("res://view/appearance.gd").new()
var audio = preload("res://view/audio_director.gd").new()
var config := ConfigFile.new()
var detail := 1
var fps := 1
var motion := true
var stars := []
var idx := 0
var only := false
var page := ""
var layer: Control
var dust: Control
var hint: Label
var map
var exhibit
var viewport3d: SubViewport
var bridge
var journal=preload("res://front/chronicle.gd").new()
var drawer: PanelContainer
var state := {}
var pid := 1001
var actor := 1
var bookmark := 0
var infobox: Label
var timebox: Label
var status: Label
var panel: VBoxContainer
var actions := []
var lens := 0
var menu_focus := 0
var back_page := "home"
var choice: OptionButton
var ask: ConfirmationDialog
var blocked := false
var autosave := true
var camera := {}
var baseline := {}
var interval := 0
var ledger_rows := []
var sort_index := 0
var descending := false
var sheet := 0

func _ready():
	if not OS.has_feature("editor") and ("--script" in OS.get_cmdline_args() or "-s" in OS.get_cmdline_args()):
		printerr("ERROR: Exported release binary does not execute bare --script probes. Use -- --htm-smoke-fast.")
		audio.free()
		get_tree().quit(2)
		return
	if "--htm-qa-export" in OS.get_cmdline_user_args() or "--htm-smoke-fast" in OS.get_cmdline_user_args():
		audio.free()
		legacy.call_deferred()
		return
	look.font_prefix = "res://front/HTMShanhe"
	theme = look.make_theme()
	if config.load(DATA) == OK:
		detail = option("detail")
		autosave = config.get_value("ui","autosave",true)!=false
		fps = option("fps")
		motion = config.get_value("ui","motion",true) != false
		var saved = config.get_value("ui","stars",[])
		if saved is Array:
			for entry in FOLIO:
				if entry[0] in saved: stars.append(entry[0])
	add_child(audio)
	get_tree().auto_accept_quit=false
	audio.play_bayin_ambience("amb_bayin_yellow_river")
	apply_options()
	if config.get_value("ui","fullscreen",false)==true and DisplayServer.get_name()!="headless":
		get_window().mode=Window.MODE_FULLSCREEN
	var sky = graphic(self,"res://front/dawn.png")
	full(sky)
	var shade = TextureRect.new()
	var wash = GradientTexture2D.new()
	wash.gradient = Gradient.new()
	wash.gradient.colors = PackedColorArray([Color("#061b1ac9"),Color("#10262600")])
	wash.fill_to = Vector2(0.61,0)
	shade.texture = wash
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(shade)
	full(shade)
	dust = preload("res://front/dust.gd").new()
	add_child(dust)
	full(dust)
	dust.mouse_filter = MOUSE_FILTER_IGNORE
	home()

func option(key):
	var n = config.get_value("ui",key,1)
	return n if n is int and n >= 0 and n <= 2 else 1

func apply_options():
	Engine.max_fps = [30,60,120][fps]
	get_viewport().scaling_3d_scale = [0.65,0.85,1.0][detail]
	if dust:
		dust.detail = detail
		dust.visible = motion and detail > 0 and page != "play"
		dust.set_process(dust.visible)

func save():
	for k in ["detail","fps","motion","stars","autosave"]: config.set_value("ui",k,get(k))
	if config.save(DATA) != OK: hint.text = "本次更改未能写入本机"
	apply_options()

func full(n):
	n.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return n

func graphic(parent,path):
	var img = TextureRect.new()
	img.texture = load(path)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	parent.add_child(img)
	return img

func box(parent,vertical=true,gap=12):
	var b = VBoxContainer.new() if vertical else HBoxContainer.new()
	b.add_theme_constant_override("separation",gap)
	parent.add_child(b)
	return b

func ink(parent,color=INK,pad=20):
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel",look.panel(color,Color("#95774b"),2,pad))
	parent.add_child(p)
	return p

func label(parent,txt,sz=19,col=PAPER,serif=false):
	var l = Label.new()
	l.text = txt
	l.add_theme_font_override("font",look.font("title" if serif else "body"))
	l.add_theme_font_size_override("font_size",sz)
	l.add_theme_color_override("font_color",col)
	parent.add_child(l)
	return l

func btn(parent,txt,cb,w=112,main=false):
	var b = Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(w,66 if main else 43)
	b.add_theme_font_override("font",look.font("title"))
	b.add_theme_font_size_override("font_size",27 if main else 18)
	for st in ["normal","focus","hover","pressed","disabled"]:
		var lit = st in ["hover","pressed","focus"]
		b.add_theme_stylebox_override(st,look.panel(Color("#74402df2") if lit else Color("#142b29ed"),GOLD if lit else Color("#856c46"),2,7))
		b.add_theme_color_override("font_color" if st=="normal" else "font_"+st+"_color",Color("#96a09a") if st=="disabled" else PAPER)
	b.pressed.connect(func():
		audio.play_bayin_sfx("sfx_bamboo_scroll")
		cb.call())
	parent.add_child(b)
	return b

func place(n,x,y,w,h):
	n.position = Vector2(x,y)
	n.size = Vector2(w,h)
	return n

func fresh(which):
	var changed=which!=page
	if page=="play" and which!="play" and is_instance_valid(map):
		camera=map.camera_state()
	if layer:
		remove_child(layer)
		layer.queue_free()
	map = null
	exhibit = null
	viewport3d = null
	actions.clear()
	layer = Control.new()
	add_child(layer)
	full(layer)
	page = which
	apply_options()
	hint = label(layer,"",16,GOLD)
	place(hint,85,side_height()-50,1100,34)
	if changed and motion and which not in ["play","ledger"]:
		layer.modulate.a=0.0
		layer.create_tween().tween_property(layer,"modulate:a",1.0,0.22)

func side_height():
	return maxf(size.y,900)

func home():
	fresh("home")
	var b = box(layer,true,16)
	b.set_anchors_preset(PRESET_CENTER_LEFT)
	b.offset_left=122
	b.offset_right=514
	b.offset_top=-260
	b.offset_bottom=260
	label(b,"H U M A N I T Y     /     T E N   M I L L E N N I A",15,GOLD)
	label(b,"人类纪元",90,PAPER,true)
	label(b,"山 河 长 卷      ·      华 夏 篇",22,GOLD,true)
	var bar=ColorRect.new()
	bar.color=Color("#b5945a")
	bar.custom_minimum_size.y=2
	b.add_child(bar)
	var items=[btn(b,"开始游戏",start_page,368,true),btn(b,"设置",settings,368,true),btn(b,"画廊",gallery,368,true)]
	for i in 3:
		items[i].focus_neighbor_top=items[i].get_path_to(items[posmod(i-1,3)])
		items[i].focus_neighbor_bottom=items[i].get_path_to(items[(i+1)%3])
	items[menu_focus].grab_focus()
	hint.text = "人 类 万 年 史      /      V4.1519   /   R2"
	hint.set_anchors_preset(PRESET_BOTTOM_LEFT)
	hint.offset_left=122
	hint.offset_top=-64
	hint.offset_bottom=-24

func subpanel(title):
	var b=box(place(ink(layer),98,78,625,735),true,14)
	label(b,title,35,GOLD,true)
	return b

func preset(group, text, key, index, selected):
	var b=btn(group,text,set_option.bind(key,index),180)
	b.size_flags_horizontal=SIZE_EXPAND_FILL
	if selected:
		b.disabled=true
		b.add_theme_stylebox_override("disabled",look.panel(Color("#6b3929"),GOLD,2,7))
		b.add_theme_color_override("font_disabled_color",PAPER)

func settings():
	menu_focus=1
	fresh("settings")
	var b=subpanel("设置")
	label(b,"画质    ·    地形光影与渡口细节",19,CELADON)
	var q=box(b,false)
	for i in 3:
		preset(q,["流畅","均衡","精细"][i],"detail",i,detail==i)
	label(b,["简化地形，静止水面，低分辨率模型","保留浮雕与水波，动态水面每秒更新 15 次","原生模型分辨率，等高线与渡口投影"][detail],17)
	label(b,"帧率上限",19,CELADON)
	var f=box(b,false)
	for i in 3:preset(f,["30","60","120"][i],"fps",i,fps==i)
	btn(b,"背景与水面动效    ·    "+("开启" if motion else "关闭"),set_option.bind("motion",not motion))
	btn(b,"显示模式    ·    "+("窗口" if get_window().mode==Window.MODE_WINDOWED else "全屏"),screen_mode)
	btn(b,"推进后自动存档    ·    "+("开启" if autosave else "关闭"),set_option.bind("autosave",not autosave))
	for bus in ["Master","Music","Ambience","UI"]:
		var row=box(b,false)
		var name_zh = {"Master":"总音量","Music":"音乐","Ambience":"环境","UI":"界面"}[bus]
		var vol=label(row,"",18)
		vol.custom_minimum_size.x=152
		var slider=HSlider.new()
		slider.size_flags_horizontal=SIZE_EXPAND_FILL
		slider.step=5
		slider.value=audio.get_volume(bus)
		slider.value_changed.connect(func(v):
			audio.set_volume(bus,v)
			vol.text="%s    %d%%"%[name_zh,v])
		vol.text="%s    %d%%"%[name_zh,slider.value]
		row.add_child(slider)
	btn(b,"返回",home).grab_focus()

func screen_mode():
	get_window().mode = Window.MODE_FULLSCREEN if get_window().mode==Window.MODE_WINDOWED else Window.MODE_WINDOWED
	config.set_value("ui","fullscreen",get_window().mode==Window.MODE_FULLSCREEN)
	settings()
	save()

func set_option(k,v):
	set(k,v)
	settings()
	save()

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(audio) and not audio.shutting_down:
		if bridge != null:
			var confirm_exit=ConfirmationDialog.new()
			confirm_exit.dialog_text="未保存的操作会丢失。确定退出吗？"
			layer.add_child(confirm_exit)
			confirm_exit.canceled.connect(confirm_exit.queue_free)
			confirm_exit.confirmed.connect(exit_gracefully)
			confirm_exit.popup_centered()
		else:exit_gracefully()

func exit_gracefully():
	audio.shutdown()
	layer.process_mode=Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.75,true,false,true).timeout
	get_tree().quit()

func legacy():
	if is_instance_valid(layer):
		layer.process_mode=Node.PROCESS_MODE_DISABLED
		audio.shutdown()
		await get_tree().create_timer(0.75,true,false,true).timeout
	get_tree().change_scene_to_file("res://preview.tscn")

func start_page():
	menu_focus=0
	fresh("start")
	var b=subpanel("开始游戏")
	label(b,"山河长卷    /    216 聚落",23,CELADON,true)
	if bridge != null:
		btn(b,"回到本局",play).grab_focus()
		btn(b,"结束本局并重新选年",end_session)
	else:
		label(b,"选择起始年代与执政方。各年代共用初始地理。",17)
		choice=OptionButton.new()
		for d in DATES: choice.add_item(d)
		choice.select(bookmark)
		choice.item_selected.connect(func(i):bookmark=i)
		b.add_child(choice)
		var polity=OptionButton.new()
		var meta=JSON.parse_string(FileAccess.get_file_as_string(Map.META_PATH))
		for p in meta.initial_polities:polity.add_item(p.name_zh,int(p.id))
		polity.select(actor-1)
		polity.item_selected.connect(func(i):actor=polity.get_item_id(i))
		b.add_child(polity)
		var go=btn(b,"开启纪年",open_china)
		if native_ready() and not ClassDB.class_has_method("HtmWorld","v4_china_step_r2"):
			label(b,"旧版引擎，使用旧版收成。",17,GOLD)
		go.grab_focus()
		if not native_ready():
			go.disabled=true
			btn(b,"浏览山川形势",func():idx=1;only=false;gallery())
			label(b,"未加载新版原生引擎，可在画廊浏览舆图。",17,GOLD)
		if native_ready() and (FileAccess.file_exists(journal.PATH) or FileAccess.file_exists(journal.PATH+".bak")):
			btn(b,"读取上次手记",read_record)
		if native_ready() and (FileAccess.file_exists(journal.AUTO) or FileAccess.file_exists(journal.AUTO+".bak")):
			btn(b,"读取自动存档",read_record.bind(true))
	label(b,"手记与自动存档分开保存。下令后可点「记下本局」。",17)
	if bridge==null:
		btn(b,"旧版河谷与四时百工",legacy).disabled=not ClassDB.class_exists("HtmWorld")
	btn(b,"返回",home)

func read_record(automatic=false):
	var slot=journal.AUTO if automatic else journal.PATH
	var result=journal.restore(slot)
	var backup=result.is_empty()
	if backup:result=journal.restore(slot+".bak")
	if result.is_empty():
		hint.text="手记校验未通过，未载入"
		return
	camera.clear()
	baseline.clear()
	bridge=result.engine
	state=result.state
	bookmark=result.date
	actor=result.actor
	pid=result.pid
	lens=result.lens
	blocked=false
	audio.set_bayin_suite(["e01_neolithic","e02_ritual_jade","e03_bianzhong_court"][mini(bookmark,2)])
	play()
	hint.text="已从上一份备份恢复" if backup else "手记已核对，继续上次纪年"

func save_record():
	if blocked:return
	var ok=journal.write(bridge,bookmark,actor,pid,lens,state.quarter)
	hint.text="已记下本局。下次从「开始游戏」读取。" if ok else "写入失败，请检查可用空间"

func native_ready():
	return ClassDB.class_exists("HtmWorld") and ClassDB.class_has_method("HtmWorld","v4_china_order")

func end_session():
	var dialog=ConfirmationDialog.new()
	dialog.dialog_text="未记下的进度会丢失。确定重新选择年代吗？"
	layer.add_child(dialog)
	dialog.confirmed.connect(func():
		bridge=null
		state.clear()
		lens=0
		start_page())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

func _unhandled_key_input(e):
	if not e.pressed or e.echo or not layer or layer.process_mode==Node.PROCESS_MODE_DISABLED:return
	if e.keycode==KEY_ESCAPE:
		if page=="ledger" or (page=="gallery" and back_page=="play"):play()
		elif page!="home":home()
	elif page=="play" and e.keycode==KEY_G:open_ledger()
	elif page=="play" and e.ctrl_pressed and e.keycode==KEY_S:save_record()
	elif page=="ledger" and e.keycode in [KEY_LEFT,KEY_RIGHT]:
		turn_sheet(-1 if e.keycode==KEY_LEFT else 1)
	elif page=="gallery" and e.keycode in [KEY_LEFT,KEY_RIGHT]:
		browse(1 if e.keycode==KEY_RIGHT else -1)
	elif page=="play" and e.keycode==KEY_SPACE:advance(1)
	else:return
	get_viewport().set_input_as_handled()

func gallery():
	menu_focus=2
	back_page="home"
	show_item()

func browse(step):
	for i in FOLIO.size():
		idx=posmod(idx+step,FOLIO.size())
		if not only or FOLIO[idx][0] in stars:break
	show_item()

func favorite():
	var key=FOLIO[idx][0]
	if key in stars:stars.erase(key)
	else:stars.append(key)
	if stars.is_empty():only=false
	if only and key not in stars:browse(1)
	else:show_item()
	save()

func filter_items():
	only=not only
	if only and FOLIO[idx][0] not in stars:browse(1)
	else:show_item()

func show_item():
	fresh("gallery")
	var gallery_box=box(full(ink(layer,Color("#0f211ffd"),26)),true,12)
	var top=box(gallery_box,false)
	label(top,"山河画廊     /     %02d   %s"%[idx+1,FOLIO[idx][1]],29,GOLD,true).size_flags_horizontal=SIZE_EXPAND_FILL
	btn(top,"全部展品" if only else "只看收藏  ·  %d"%stars.size(),filter_items,156).disabled=stars.is_empty()
	btn(top,"取消收藏" if FOLIO[idx][0] in stars else "收藏",favorite)
	btn(top,"返回",play if back_page=="play" else home).grab_focus()
	var frame=Control.new()
	frame.clip_contents=true
	frame.size_flags_vertical=SIZE_EXPAND_FILL
	gallery_box.add_child(frame)
	var bottom=box(gallery_box,false)
	btn(bottom,"上一件",browse.bind(-1))
	status=label(bottom,FOLIO[idx][2],18,PAPER)
	status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	status.size_flags_horizontal=SIZE_EXPAND_FILL
	btn(bottom,"下一件",browse.bind(1))
	match FOLIO[idx][3]:
		"map":
			map=Map.new()
			frame.add_child(map)
			full(map)
			map.quality(detail,motion)
			map.set_lens(4)
			map.node_selected.connect(func(id):
				var n=map.by_id[id]
				status.text="%s    ·    %s     /     海拔 %d 米     /     %s"%[n.region_zh,n.name_zh,n.elevation_m,"津渡" if n.is_river_port else "内陆"])
		"3d":
			var cont=SubViewportContainer.new()
			frame.add_child(cont)
			full(cont)
			cont.stretch=true
			cont.stretch_shrink=[3,2,1][detail]
			viewport3d=SubViewport.new()
			viewport3d.own_world_3d=true
			if detail==2:viewport3d.msaa_3d=Viewport.MSAA_4X
			elif detail==1:viewport3d.msaa_3d=Viewport.MSAA_2X
			cont.add_child(viewport3d)
			exhibit=Wharf.new()
			viewport3d.add_child(exhibit)
			exhibit.get_node("Afternoon").shadow_enabled=detail==2
			exhibit.focus_settlement(pid)
			viewport3d.render_target_update_mode=SubViewport.UPDATE_ONCE
			cont.gui_input.connect(turn)
			cont.resized.connect(refresh_exhibit)
		_:
			exhibit=graphic(frame,FOLIO[idx][3])
			full(exhibit)
			exhibit.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			exhibit.mouse_filter=MOUSE_FILTER_IGNORE
			frame.gui_input.connect(picture.bind(frame))

func refresh_exhibit():
	if is_instance_valid(viewport3d):viewport3d.render_target_update_mode=SubViewport.UPDATE_ONCE

func turn(e):
	if e is InputEventMouseMotion and e.button_mask&MOUSE_BUTTON_MASK_LEFT:
		exhibit.orbit(-e.relative.x*0.008,-e.relative.y*0.005)
	elif e is InputEventMouseButton and e.pressed and e.button_index in [4,5]:
		exhibit.orbit(0,0,0.89 if e.button_index==4 else 1.12)
	else:return
	refresh_exhibit()

func picture(e,frame):
	if e is InputEventMouseMotion and e.button_mask&MOUSE_BUTTON_MASK_LEFT:
		exhibit.position+=e.relative
	elif e is InputEventMouseButton and e.pressed:
		var old=exhibit.scale.x
		if e.double_click:exhibit.scale=Vector2.ONE
		elif e.button_index in [4,5]:
			exhibit.scale=Vector2.ONE*clampf(old*(1.2 if e.button_index==4 else 1.0/1.2),1,4)
		exhibit.position=e.position-(e.position-exhibit.position)*exhibit.scale.x/old
	else:return
	exhibit.position=exhibit.position.clamp(frame.size*(1.0-exhibit.scale.x),Vector2.ZERO)

func open_china():
	if not native_ready():return
	var engine=ClassDB.instantiate("HtmWorld")
	var result=JSON.parse_string(engine.v4_china_open(bookmark))
	if not result is Dictionary or not result.get("ok",false):
		hint.text="开局未成功，未改动原存档"
		return
	camera.clear()
	baseline.clear()
	bridge=engine
	journal.logbook.clear()
	state=result
	actor=clampi(actor,1,16)
	pid=0
	blocked=false
	audio.set_bayin_suite(["e01_neolithic","e02_ritual_jade","e03_bianzhong_court"][mini(bookmark,2)])
	play()

func play():
	fresh("play")
	var desk=box(full(ink(layer,INK,12)),true,10)
	var top=box(desk,false,10)
	btn(top,"主菜单",home,94)
	timebox=label(top,"",20,GOLD,true)
	timebox.size_flags_horizontal=SIZE_EXPAND_FILL
	timebox.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	timebox.clip_text=true
	btn(top,"本邦粮册",open_ledger).tooltip_text="G   比较所属聚落的库存与仓容"
	btn(top,"记下本局",save_record).tooltip_text="Ctrl + S"
	btn(top,"聚落详情",toggle_drawer)
	btn(top,"一季",advance.bind(1),80)
	btn(top,"一年",advance.bind(4),80)
	btn(top,"十年",advance.bind(40),80)
	var body=box(desk,false,12)
	body.size_flags_vertical=SIZE_EXPAND_FILL
	var field=box(body,true,8)
	field.size_flags_horizontal=SIZE_EXPAND_FILL
	var tabs=box(field,false,6)
	tabs.name="Lenses"
	for i in Map.LENS_NAMES.size():
		var tab=btn(tabs,Map.LENS_NAMES[i],switch_lens.bind(i),83)
		tab.size_flags_horizontal=SIZE_EXPAND_FILL
	map=Map.new()
	field.add_child(map)
	map.size_flags_vertical=SIZE_EXPAND_FILL
	map.quality(detail,motion)
	map.capacities=state.get("capacities",{})
	map.node_selected.connect(select_site)
	map.node_hovered.connect(hover)
	map.wharf_requested.connect(func(id):
		if map.by_id[id].is_river_port:open_wharf())
	var foot=box(field,false)
	btn(foot,"全图",map.reset_view)
	btn(foot,"定位",func():map.focus(pid,true))
	btn(foot,"放大",func():map.zoom_at(map.size*0.5,1.3))
	btn(foot,"缩小",func():map.zoom_at(map.size*0.5,1/1.3))
	status=label(foot,"",16,CELADON)
	drawer=ink(body,Color("#192f2efc"),16)
	panel=box(drawer,true,12)
	panel.custom_minimum_size.x=332
	choice=OptionButton.new()
	for n in map._nodes:choice.add_item(n.region_zh+"  ·  "+n.name_zh,int(n.id))
	choice.item_selected.connect(func(i):map.focus(choice.get_item_id(i),true))
	panel.add_child(choice)
	infobox=label(panel,"",18,Color("#1e1a16"))
	infobox.add_theme_stylebox_override("normal",look.panel(Color("#eae0c8"),Color("#b09264"),2,14))
	infobox.add_theme_font_override("font",look.font("numeric"))
	infobox.custom_minimum_size.y=285
	label(panel,"本地政令     /     每次耗一令",19,GOLD,true)
	var grid=GridContainer.new()
	grid.columns=2
	panel.add_child(grid)
	for i in ORDERS.size():
		var action=btn(grid,ORDERS[i],confirm.bind(i),161)
		actions.append(action)
	var harbor=btn(panel,"走访渡口",open_wharf)
	harbor.name="Harbor"
	var note=label(panel,"右键拖动，滚轮缩放。G 查粮册。\n图上地名与归属均为推演示意。",16,CELADON)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	hint=label(desk,"选择本邦聚落下令。每次推进后可对照存粮和淤积变化。",18,GOLD)
	hint.clip_text=true
	if pid==0:
		for n in map._nodes:
			if int(n.initial_polity_id)==actor:
				pid=int(n.id)
				break
	if map.apply_binary_delta(bridge.v4_china_snapshot_bin())!=216:
		blocked=true
		hint.text="快照不完整，已停止操作"
		return
	switch_lens(lens)
	map.focus(pid)
	drawer.hide()
	if not camera.is_empty():
		map.restore_camera.call_deferred(camera.duplicate())
	update_time()

func toggle_drawer():
	drawer.visible=not drawer.visible

func switch_lens(i):
	lens=i
	var tabs=map.get_parent().get_node("Lenses")
	for j in tabs.get_child_count():
		var b=tabs.get_child(j)
		b.add_theme_stylebox_override("normal",look.panel(Color("#70382b") if j==i else Color("#142b29"),GOLD if j==i else Color("#856c46"),2,7))
	map.set_lens(i)
	hover(0)

func hover(id):
	if id>0:
		var d=map.by_id[id]
		status.text="%s  ·  %s   %d 米"%[d.name_zh,d.region_zh,d.elevation_m]
	else:
		status.text=Map.LENS_NAMES[lens]+"  /  "+["色块表示归属","靛至金    0 至 100%","赭至青    0 至 32 吨以上","靛至金    0 至 900 人以上","青至褐    低地至高地","朱红为关隘","青为矿，白为盐","浅青为河港","紫至金    0 至 1200 钱以上","朱至青    0 至满仓，金为超容"][lens]

func open_wharf():
	if not map.by_id[pid].is_river_port:return
	idx=2
	only=false
	back_page="play"
	show_item()

func update_time():
	var q=int(state.quarter)
	var year="公元元年" if q>=24000 else "公元前 %d 年  %s"%[6000-q/4,["春","夏","秋","冬"][q%4]]
	timebox.text="  %s   ·   %s    /    %d 人    /    淤积 %.1f%%"%[map.polities[actor-1].name_zh,year,state.total_pop,state.siltation_bps/100.0]
	timebox.tooltip_text=timebox.text
	map._mat.set_shader_parameter("season_tint",[0.1,0.0,0.26,1.0][q%4])

func select_site(id, reveal=true):
	if not map.current.has(id):return
	if reveal:drawer.show()
	pid=id
	var d=map.current[pid]
	var n=map.by_id[pid]
	var x=JSON.parse_string(bridge.v4_china_site(pid))
	choice.select(choice.get_item_index(pid))
	if not x is Dictionary or not x.get("ok",false):
		blocked=true
		hint.text="无法读取聚落，已暂停"
		return
	var own=int(x.owner)==actor
	var desc="%s     ·     %s\n海拔 %d 米     人口 %d\n控制 %.1f%%     地方钱库 %d\n存粮 %.2f 吨     仓容 %.2f 吨\n地力 %.1f%%     盐碱 %.1f%%"%[n.name_zh,x.realm,n.elevation_m,d.pop,d.control/100.0,d.coin,d.grain/1e6,x.capacity/1e6,x.soil/100.0,x.salt/100.0]
	if x.capacity>0:desc+="\n仓容使用 %.1f%%"%[100.0*d.grain/x.capacity]
	if own:
		desc+="\n本邦国库 %d     徭役 %d\n余令 %d     农本 %.1f%%"%[x.treasury,x.corvee,x.edicts,x.agriculture/100.0]
	else:desc+="\n\n他邦聚落，不能下令。"
	infobox.text=desc
	panel.get_node("Harbor").disabled=not n.is_river_port
	var waste=[x.soil>=10000,false,x.salt<=0,state.siltation_bps<=0,false,d.control>=10000 and x.agriculture>=10000]
	var effects=order_effects(x,d.control,state.siltation_bps)
	for i in actions.size():
		actions[i].tooltip_text=effects[i]
		actions[i].disabled=blocked or not own or state.quarter>=24000 or x.edicts<1 or x.corvee<[6,0,10,18,0,0][i] or (i==1 and x.treasury<48) or waste[i]

# The last application may hit a floor or ceiling. Show the actual marginal effect.
func order_effects(x,control,silt):
	return [
		"地力提高 %.1f 个百分点"%(minf(220,10000-x.soil)/100.0),
		"仓容增加 4 吨，库存不变",
		"盐碱度下降 %.1f 个百分点"%(minf(250,x.salt)/100.0),
		"全域淤积下降 %.1f 个百分点"%(minf(600,silt)/100.0),
		"徭役增加 18，农本下降 %.1f 个百分点"%(minf(140,x.agriculture-1000)/100.0),
		"控制提高 %.1f 个百分点，农本提高 %.1f 个百分点"%[minf(120,10000-control)/100.0,minf(120,10000-x.agriculture)/100.0]]

func confirm(i):
	if blocked or actions[i].disabled:return
	var target=pid
	var effect=actions[i].tooltip_text
	var q=state.quarter
	ask=ConfirmationDialog.new()
	ask.title=map.by_id[pid].name_zh+"   ·   "+ORDERS[i]
	ask.dialog_text=effect+"。消耗一条政令，是否执行？"
	layer.add_child(ask)
	ask.confirmed.connect(func():
		if page=="play" and target==pid and q==state.quarter and not blocked:
			var result=JSON.parse_string(bridge.v4_china_order(actor,pid,i))
			if result is Dictionary and result.get("ok",false):journal.logbook.append([pid,i])
			refresh(result,ORDERS[i]+"   ·   "+effect)
		ask.queue_free())
	ask.canceled.connect(ask.queue_free)
	ask.popup_centered()

func advance(count):
	if blocked or state.quarter>=24000:
		hint.text="本局已停止推进"
		return
	var before=state.quarter
	var stock=map.current[pid].grain
	var previous={}
	for key in map.current:
		if map.current[key].pol==actor:previous[key]=map.current[key].grain
	var steps=mini(count,24000-int(before))
	var upgraded=bridge.has_method("v4_china_step_r2")
	var result=JSON.parse_string(bridge.v4_china_step_r2(steps) if upgraded else bridge.v4_china_step(steps))
	if result is Dictionary and result.get("ok",false):journal.logbook.append([-2 if upgraded else 0,steps])
	refresh(result,"")
	if not blocked and state.quarter>before:
		baseline=previous
		interval=int(state.quarter-before)
		var reason={"yellow_river_diversion_huzi":"黄河改道","yellow_river_diversion_suxukou":"黄河改道","supply_line_interrupted":"军粮中断"}.get(str(state.get("brake")),"")
		hint.text="%s    推进 %d 季    %s存粮变化 %+.2f 吨"%[reason,state.quarter-before,map.by_id[pid].name_zh,(map.current[pid].grain-stock)/1e6]

		if autosave:
			if journal.write(bridge,bookmark,actor,pid,lens,state.quarter,journal.AUTO):
				hint.text+="    ·    已自动保存"
			else:hint.text+="    ·    自动保存失败，请手动记录"

func refresh(result,receipt):
	if not result is Dictionary or not result.get("ok",false):
		hint.text="操作未获批准，请核对归属、政令与费用"
		return
	state=result
	map.capacities=state.get("capacities",{})
	if lens==9:map.set_lens(9)
	var changes=bridge.v4_china_dirty_delta()
	if changes.size()<16 or changes.slice(0,8).get_string_from_ascii()!="HTMV4BIN" or changes.decode_u32(12)!=1 or changes.size()!=16+32*changes.decode_u32(8) or map.apply_binary_delta(changes)!=changes.decode_u32(8):
		if map.apply_binary_delta(bridge.v4_china_snapshot_bin())!=216:blocked=true
	if str(state.conservation_err_g)!="0":blocked=true
	update_time()
	select_site(pid,false)
	if blocked:hint.text="账目或快照校验失败，已停止推进"
	elif receipt!="":
		hint.text=receipt
		audio.play_bayin_sfx("sfx_clay_seal_stamp")

const COLUMNS = ["聚落", "人口", "存粮", "仓容", "仓容使用", "存粮变化", "口粮储备"]
const PER_SHEET = 8

func open_ledger():
	if blocked or page!="play":return
	ledger_rows.clear()
	sheet=0
	sort_index=4
	descending=false
	for key in map.current:
		var site=map.current[key]
		if site.pol!=actor:continue
		var cap=int(map.capacities.get(str(key),0))
		var change=site.grain-baseline.get(key,site.grain)
		var ratio=float(site.grain)/cap if cap>0 else -1.0
		var cover=float(site.grain)/(6500*site.pop) if site.pop>0 else -1.0
		ledger_rows.append([map.by_id[key].name_zh,site.pop,site.grain,cap,ratio,change,cover,key])
	render_ledger()

func sort_by_column(column):
	descending=not descending if column==sort_index else false
	sort_index=column
	sheet=0
	render_ledger()

func before_site(a,b):
	if a[sort_index]==b[sort_index]:return a[7]<b[7]
	return a[sort_index]>b[sort_index] if descending else a[sort_index]<b[sort_index]

func turn_sheet(step):
	var target=clampi(sheet+step,0,maxi(0,ceili(float(ledger_rows.size())/PER_SHEET)-1))
	if sheet!=target:
		sheet=target
		render_ledger()

func visit_site(site):
	pid=site
	lens=9
	camera.clear()
	play()
	drawer.show()
	map.focus.call_deferred(site,true)

func render_ledger():
	fresh("ledger")
	ledger_rows.sort_custom(before_site)
	var stack=box(full(ink(layer,INK,40)),true,16)
	var row=box(stack,false)
	label(row,"本邦粮册     /     "+map_realm(),34,GOLD,true).size_flags_horizontal=SIZE_EXPAND_FILL
	btn(row,"返回舆图",play,160).grab_focus()
	var grain=0
	var capacity=0
	var change=0
	for entry in ledger_rows:
		grain+=entry[2]
		capacity+=entry[3]
		change+=entry[5]
	var summary="共 %d 处     存粮 %.2f 吨     仓容 %.2f 吨"%[ledger_rows.size(),grain/1e6,capacity/1e6]
	label(stack,summary+("     近 %d 季   %+.2f 吨"%[interval,change/1e6] if not baseline.is_empty() else "     推进后显示存粮变化"),23)
	var grid=GridContainer.new()
	grid.columns=COLUMNS.size()+1
	grid.add_theme_constant_override("h_separation",12)
	grid.add_theme_constant_override("v_separation",10)
	stack.add_child(grid)
	for i in COLUMNS.size():
		var header=btn(grid,COLUMNS[i]+((" ↓" if descending else " ↑") if sort_index==i else ""),sort_by_column.bind(i),135)
		header.size_flags_horizontal=SIZE_EXPAND_FILL
		header.disabled=i==5 and baseline.is_empty()
	label(grid,"",18)
	for j in range(sheet*PER_SHEET,mini((sheet+1)*PER_SHEET,ledger_rows.size())):
		var e=ledger_rows[j]
		var values=[e[0],str(e[1]),"%.2f 吨"%(e[2]/1e6),"%.2f 吨"%(e[3]/1e6),"%.1f%%"%(e[4]*100.0) if e[4]>=0 else "—","%+.2f 吨"%(e[5]/1e6) if baseline.has(e[7]) else "—","%.2f 季"%e[6] if e[6]>=0 else "—"]
		for i in values.size():
			var tint=GOLD if i==0 else PAPER
			if i==4 and (e[4]>1 or e[4]<0.25):tint=Color("#ffa57b")
			if i==6 and e[6]>=0 and e[6]<1:tint=Color("#ffa57b")
			if i==5 and e[5]!=0:tint=CELADON if e[5]>0 else Color("#ffa57b")
			var cell=label(grid,values[i],20,tint)
			cell.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			cell.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
			cell.size_flags_vertical=SIZE_EXPAND_FILL
		btn(grid,"查看",visit_site.bind(e[7]),100)
	var note=label(stack,"点击列名排序。口粮储备按每人每季 6.5 千克折算，不计收成与损耗。橙色提示不足一季、低于四分之一仓或超容。",18,CELADON)
	note.size_flags_vertical=SIZE_EXPAND_FILL
	note.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	var nav=box(stack,false)
	btn(nav,"上一页",turn_sheet.bind(-1)).disabled=sheet==0
	var counter=label(nav,"%d  /  %d"%[sheet+1,maxi(1,ceili(float(ledger_rows.size())/PER_SHEET))],20,GOLD)
	counter.size_flags_horizontal=SIZE_EXPAND_FILL
	counter.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	btn(nav,"下一页",turn_sheet.bind(1)).disabled=(sheet+1)*PER_SHEET>=ledger_rows.size()

func map_realm():
	return str(JSON.parse_string(bridge.v4_china_site(ledger_rows[0][7])).realm) if not ledger_rows.is_empty() else "无聚落"
