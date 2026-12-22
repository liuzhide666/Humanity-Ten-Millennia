extends Button
## Pure UI control. No native-controller or command references.
signal focus_requested(site: String,issue: int,revision: Array)

const WIDTH:=248
const GUTTER:=16
var _site:=""
var _issue:int=0
var _stamp:Array=[]
var _press_token:int=0
var _armed:Dictionary={}
var _model:Dictionary={}
var _retry_seconds:=0.0

func _ready() -> void:
	name="FocusActiveCrisis"
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left=-WIDTH-GUTTER
	offset_right=-GUTTER
	offset_top=14
	offset_bottom=58
	alignment=HORIZONTAL_ALIGNMENT_LEFT
	add_theme_font_size_override("font_size",14)
	add_theme_color_override("font_color",Color("#f5dfb8"))
	add_theme_color_override("font_hover_color",Color("#fff4df"))
	var stroke:=StyleBoxFlat.new()
	stroke.draw_center=false
	stroke.border_color=Color("#ffda94")
	stroke.set_border_width_all(2)
	stroke.set_corner_radius_all(5)
	add_theme_stylebox_override("focus",stroke)
	for state in ["normal","hover","pressed"]:
		var panel:=StyleBoxFlat.new()
		panel.bg_color=Color("#47392e")
		if state=="hover": panel.bg_color=panel.bg_color.lightened(.11)
		if state=="pressed": panel.bg_color=panel.bg_color.darkened(.1)
		panel.border_color=Color("#b98654")
		panel.set_border_width_all(1)
		panel.border_width_left=4
		panel.content_margin_left=13
		panel.content_margin_right=10
		panel.set_corner_radius_all(5)
		add_theme_stylebox_override(state,panel)
	button_down.connect(_start)
	button_up.connect(_end)
	pressed.connect(_activate)
	set_process(false)
	hide()

func present(data: Dictionary,revision: Array) -> void:
	if data.is_empty() or revision.is_empty():
		_site=""
		_issue=0
		_stamp=[]
		_model={}
		_armed={}
		_retry_seconds=0.0
		set_process(false)
		hide()
		return
	_site=data.site
	_issue=data.issue
	_model=data
	_stamp=revision.duplicate(true)
	_update_caption()
	show()

func _update_caption() -> void:
	if _model.is_empty(): return
	var detail:String="局势已更新 · 再点一次定位" if _retry_seconds>0.0 else _model.label
	var text_next:String=str(_model.title)+"\n"+detail
	if text!=text_next: text=text_next
	var tip:String=_model.tooltip
	if _retry_seconds>0.0: tip+=" 本次按下时看到的季度或危机已改变，未执行定位。"
	if tooltip_text!=tip: tooltip_text=tip

func _process(dt: float) -> void:
	_retry_seconds=maxf(0.0,_retry_seconds-dt)
	if _retry_seconds==0.0:
		set_process(false)
		_update_caption()

func _start() -> void:
	_press_token+=1
	_retry_seconds=0.0
	set_process(false)
	_update_caption()
	_armed={}
	if visible and not _site.is_empty() and _issue>0 and not _stamp.is_empty():
		_armed={"site":_site,"issue":_issue,"revision":_stamp.duplicate(true)}

func _end() -> void:
	# Release signal ordering differs by input path. Cancel
	# only when this was the same physical press, after the current dispatch.
	_disarm_later.call_deferred(_press_token)

func _disarm_later(serial: int) -> void:
	if serial==_press_token: _armed={}

func _activate() -> void:
	var shot:=_armed
	_armed={}
	if shot.is_empty() or not visible: return
	if shot.site!=_site or shot.issue!=_issue or shot.revision!=_stamp:
		_retry_seconds=1.35
		set_process(true)
		_update_caption()
		return
	focus_requested.emit(shot.site,shot.issue,shot.revision)
