extends PanelContainer
## Layout-only GDScript. The host hands us strings and chooses what an explicit
## request means. This component does not know the game model or command bus.

signal proposal_requested(site: String, revision: Array)
signal object_requested(site: String, kind: String, revision: Array)
signal dismissed

const PANEL_WIDTH := 308
const INK := Color("#e9e4d2")
const FAINT := Color("#b2bdaf")
const GOLD := Color("#e9c982")
const UNKNOWN_COLOR := Color("#e1ba87")

var _site := ""
var _revision: Array = []
var _armed: Array = []
var _interaction := 0
var _name: Label
var _stamp: Label
var _scope: Label
var _labels: Dictionary={}
var _captions: Dictionary={}
const FIELD_KEYS := {"population":"人口 · 已观测","grain":"库存 · 已观测","consumption":"本季实际消耗",
	"demand":"下季理论需求","effort":"治理"}
var _open: Button
var _close: Button
var _granary: Button
var _irrigation:Button
var _extra_buttons:Dictionary={}
var _extra_ticket:=0
var _extra_armed:Array=[]

func _ready() -> void:
	name="CompactSettlement"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left=-(PANEL_WIDTH+14)
	offset_right=-14
	offset_top=72
	mouse_filter=Control.MOUSE_FILTER_STOP
	clip_contents=true
	var box:=StyleBoxFlat.new()
	box.bg_color=Color("#212c26")
	box.border_color=Color("#827350")
	box.set_border_width_all(1)
	box.border_width_top=2
	box.content_margin_top=10
	box.content_margin_bottom=10
	box.content_margin_left=13
	box.content_margin_right=13
	box.set_corner_radius_all(7)
	box.shadow_size=4
	box.shadow_color=Color(0.07,0.09,0.06,0.36)
	add_theme_stylebox_override("panel",box)
	var v:=VBoxContainer.new()
	v.mouse_filter=Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation",6)
	add_child(v)
	var head:=HBoxContainer.new()
	head.mouse_filter=Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation",8)
	v.add_child(head)
	var identity:=VBoxContainer.new()
	identity.mouse_filter=Control.MOUSE_FILTER_IGNORE
	identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation",2)
	head.add_child(identity)
	_name=_label("",INK,21)
	_name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	identity.add_child(_name)
	_stamp=_label("",GOLD,12)
	identity.add_child(_stamp)
	_close=_button("CloseDetail","关闭",false)
	_close.custom_minimum_size=Vector2(56,44)
	_close.pressed.connect(close_detail)
	head.add_child(_close)
	_scope=_label("",FAINT,13)
	v.add_child(_scope)
	var line:=HSeparator.new()
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var rule:=StyleBoxLine.new()
	rule.color=Color("#655f46")
	line.add_theme_stylebox_override("separator",rule)
	v.add_child(line)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.mouse_filter=Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",3)
	v.add_child(grid)
	for id in FIELD_KEYS:
		var caption:=_label(FIELD_KEYS[id],FAINT,14)
		caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		grid.add_child(caption)
		_captions[id]=caption
		var value:=_label("",INK,15)
		value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(value)
		_labels[id]=value
	var actions:=HBoxContainer.new()
	actions.mouse_filter=Control.MOUSE_FILTER_IGNORE
	actions.add_theme_constant_override("separation",7)
	v.add_child(actions)
	_open=_button("OpenProposal","打开季度提案  ›",true)
	_open.custom_minimum_size=Vector2(0,44)
	_open.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_open.button_down.connect(_arm_proposal)
	_open.button_up.connect(_release_proposal)
	_open.pressed.connect(_request_proposal)
	actions.add_child(_open)
	_close.focus_next=_close.get_path_to(_open)
	_open.focus_previous=_open.get_path_to(_close)
	_granary=_object_action(actions,"granary","ReadGranaryLedger","粮仓账本 · 只读")
	_granary.tooltip_text="同地同季账本；不会确定建造、交换资源或推进时间。"
	_irrigation=_object_action(actions,"irrigation","ReadIrrigationStudy","水利议案")
	_irrigation.tooltip_text="查看 S5 影子水利议案；在地图上有相同的地景入口。"
	_granary.focus_previous=_granary.get_path_to(_open)
	_irrigation.focus_previous=_irrigation.get_path_to(_granary)
	hide()

func first_focus_target() -> Control:
	return _close

func present(data: Dictionary, revision: Array) -> void:
	if data.get("valid")!=true or revision.is_empty(): close_detail(); return
	_site=str(data.site)
	_revision=revision.duplicate(true)
	_name.text=str(data.title)
	_name.tooltip_text=_name.text
	var kind:=str(data.get("object_kind",""))
	var reviewing:=not kind.is_empty()
	_stamp.text="Q%d  ·  %s"%[data.quarter,{"granary":"粮仓账本","irrigation":"水利审查簿"}.get(kind,"聚落概览")]
	_granary.visible=not reviewing
	_irrigation.visible=not reviewing and _site=="105"
	_granary.text="粮仓账本" if _irrigation.visible else "粮仓账本 · 只读"
	_open.text=str(data.get("proposal_caption","打开季度提案  ›"))
	if _irrigation.visible:_open.text="季度提案  ›"
	_open.disabled=data.get("proposal_enabled",true)!=true
	_open.tooltip_text=str(data.get("proposal_reason","显式打开提案，不会推进一季。"))
	_close.focus_next=NodePath() if _open.disabled else _close.get_path_to(_open)
	_open.focus_next=NodePath() if reviewing else _open.get_path_to(_granary)
	_granary.focus_next=_granary.get_path_to(_irrigation) if _irrigation.visible else NodePath()
	var scope: String="本方 · 可查看治理提案" if data.owned else "他邦 · 本地观测与理论"
	_scope.text=data.get("scope_caption",scope)
	var metric_labels: Dictionary=data.get("metric_labels",{})
	for id in _labels.keys():
		var caption: Label=_captions[id]
		caption.text=metric_labels.get(id,FIELD_KEYS[id])
		var view: Label=_labels[id]
		var v:String=data.values.get(id,"未知")
		view.text=v
		view.add_theme_color_override("font_color",UNKNOWN_COLOR if v=="未知" else INK)
	show()

func close_detail() -> void:
	if not visible: return
	hide()
	_site=""
	_revision=[]
	_armed=[]
	_extra_armed=[]
	dismissed.emit()

func _arm_proposal() -> void:
	_interaction+=1
	_armed=[_site,_revision.duplicate(true)] if is_visible_in_tree() and not _site.is_empty() else []

func _release_proposal() -> void:
	_disarm.call_deferred(_interaction)

func _disarm(ticket: int) -> void:
	if ticket==_interaction: _armed=[]

func _request_proposal() -> void:
	var captured:=_armed
	_armed=[]
	if is_visible_in_tree() and captured.size()==2 and captured[0]==_site and captured[1]==_revision:
		proposal_requested.emit(captured[0],captured[1])

func _object_action(host:Control,kind:String,id:String,caption:String) -> Button:
	var button:=_button(id,caption,false)
	button.custom_minimum_size=Vector2(0,44)
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.button_down.connect(_arm_object.bind(kind))
	button.button_up.connect(_release_object)
	button.pressed.connect(_request_object.bind(kind))
	_extra_buttons[kind]=button
	host.add_child(button)
	return button

func _arm_object(kind:String) -> void:
	_extra_ticket+=1
	var key:Button=_extra_buttons[kind]
	_extra_armed=[_site,_revision.duplicate(true),kind] if key.is_visible_in_tree() and not _site.is_empty() else []

func _release_object() -> void:
	_disarm_object.call_deferred(_extra_ticket)

func _disarm_object(ticket: int) -> void:
	if ticket==_extra_ticket: _extra_armed=[]

func _request_object(kind:String) -> void:
	var captured:=_extra_armed
	_extra_armed=[]
	if _extra_buttons[kind].is_visible_in_tree() and captured.size()==3 and captured[0]==_site and captured[1]==_revision and captured[2]==kind:
		object_requested.emit(captured[0],kind,captured[1])

func _label(value: String,color: Color,font_px: int) -> Label:
	var n:=Label.new()
	n.mouse_filter=Control.MOUSE_FILTER_IGNORE
	n.text=value
	n.add_theme_color_override("font_color",color)
	n.add_theme_font_size_override("font_size",font_px)
	return n

func _button(id: String, caption: String, dominant: bool) -> Button:
	var button:=Button.new()
	button.name=id
	button.text=caption
	button.focus_mode=Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size",15)
	button.add_theme_color_override("font_color",INK)
	button.add_theme_color_override("font_hover_color",INK)
	var focus:=StyleBoxFlat.new()
	focus.draw_center=false
	focus.border_color=GOLD
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(5)
	button.add_theme_stylebox_override("focus",focus)
	for state in ["normal","hover","pressed"]:
		var style:=StyleBoxFlat.new()
		style.bg_color=Color("#435848") if dominant else Color("#303a30")
		if state=="hover": style.bg_color=style.bg_color.lightened(0.12)
		if state=="pressed": style.bg_color=style.bg_color.darkened(0.12)
		style.border_color=Color("#9f895c") if dominant else Color("#586754")
		style.set_corner_radius_all(4)
		style.set_border_width_all(1)
		button.add_theme_stylebox_override(state,style)
	return button
