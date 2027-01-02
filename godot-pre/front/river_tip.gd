extends Control
## One view of the latest committed snapshot. No simulation or input ownership.
const BRASS = Color("#e7bf79")
const IVORY = Color("#fff2cf")
const JADE = Color("#95d6bb")
const RED = Color("#ffa17a")
var title: Font
var face: Font
var report := {}
var delay := 0.0
var pointer := Vector2.ZERO

func _ready():
	mouse_filter=MOUSE_FILTER_IGNORE
	size=Vector2(302,186)
	hide()
	set_process(false)

func survey(data,at):
	if data.is_empty():
		report={}
		hide()
		set_process(false)
		return
	if data.id!=report.get("id",-1):
		hide()
		delay=0.14
	report=data
	pointer=at
	set_process(true)
	queue_redraw()

func _process(dt):
	var area=get_parent().size
	if not Rect2(Vector2.ZERO,area).has_point(pointer) or area.x<size.x or area.y<size.y:
		hide()
		return
	var p=pointer+Vector2(20,20)
	if p.x+size.x>area.x:p.x=pointer.x-size.x-20
	if p.y+size.y>area.y:p.y=pointer.y-size.y-20
	position=p.clamp(Vector2.ZERO,area-size).round()
	delay-=dt
	if delay<=0:show()

func line_at(x,y,t,fs,c,limit=265,serif=false):
	draw_string(title if serif else face,Vector2(x,y),t,HORIZONTAL_ALIGNMENT_LEFT,limit,fs,c)

func _draw():
	if report.is_empty():return
	var r=report
	var rim=Rect2(3,3,296,180)
	draw_rect(rim.grow(3),Color("#07141096"))
	draw_rect(rim,Color("#102422fa"))
	draw_rect(rim,BRASS,false,1)
	draw_rect(Rect2(4,4,294,44),Color("#203c37"))
	draw_rect(Rect2(16,12,27,28),Color("#984731" if r.own else "#506570"))
	line_at(20,33,"本" if r.own else "邻",18,IVORY,25,true)
	line_at(51,34,r.place,21,IVORY,150,true)
	line_at(209,32,"第 %d 季"%r.q,14,BRASS,87)
	line_at(17,69,"%s    /    %s    ·    %d 人"%[r.realm,r.region,r.people],15,JADE)
	line_at(17,95,"存粮  %.2f 吨"%r.tons,18,IVORY)
	line_at(164,95,"仓容  %.2f 吨"%r.cap if r.cap>0 else "仓容未知",16,BRASS)
	var hue=RED if r.cover>=0 and r.cover<1 else JADE
	draw_rect(Rect2(18,106,266,5),Color("#465953"))
	if r.cap>0:
		draw_rect(Rect2(18,106,266*clampf(r.tons/r.cap,0,1),5),hue)
	for i in range(1,4):draw_line(Vector2(18+i*66.5,105),Vector2(18+i*66.5,112),Color("#122621"),2)
	line_at(17,136,"静态口粮 %.2f 季"%r.cover if r.cover>=0 else "口粮未知",16,hue)
	line_at(179,136,"控制 %.1f%%"%r.control,16,IVORY)
	draw_line(Vector2(18,147),Vector2(284,147),Color("#7f7252"))
	line_at(17,170,r.foot,15,BRASS)
