extends PanelContainer
## A view over one native V5 snapshot. Only an explicit draft crosses the boundary.
signal draft_requested(revision:String,sector_id:int,target:int)
const Sources=preload("res://view/compact_summary_data.gd")
const Docket=preload("res://view/civic_docket.gd")
const Brief=preload("res://view/council_report.gd")
const Registry=preload("res://view/council_map_projection.gd")
const SITES=["河湾","黄土台地","沼泽边缘","山麓","冲积扇","高地草原"]
const GOLD=Color("#ebc27e")
const BONE=Color("#f3ead5")
const JADE=Color("#9bceb7")
const CINNABAR=Color("#f09c79")
const MUTE=Color("#b3beb3")
const FIELDS=["opening_g","production_g","inflow_g","outflow_g","consumption_g","spoilage_g","closing_g","opening_population","births","deaths","net_migration","closing_population"]
var snap:Dictionary
var actor_id:int
var site:int
var log_rows:Array=[]
var ordinal:=0
var page:=0
var header:=Label.new()
var paper:=VBoxContainer.new()
var pages:Array[Button]=[]
var tabs:=HBoxContainer.new()
var prev:=Button.new()
var next:=Button.new()
var marks:=Label.new()
var slider:=HSlider.new()
var sector:=OptionButton.new()
var amount:=SpinBox.new()
var lines:=VBoxContainer.new()
var queue:=Button.new()
var peer:=OptionButton.new()
var front:=OptionButton.new()
var apart:=VBoxContainer.new()
var footer:=Label.new()
var scroll:=ScrollContainer.new()
var labor_page:=VBoxContainer.new()
var region_page:=VBoxContainer.new()
var nav:=HBoxContainer.new()

static func audit(l:Dictionary,id:int,q:int)->Dictionary:
	if l.get("source")!="QuarterObservations.SettlementQuarterView" or l.get("reconciled")!=true: return {}
	if Sources._int(l.get("quarter"))!=q or Sources._int(l.get("settlement"))!=id:return {}
	var v:Dictionary={}
	for field in FIELDS:
		var n:Variant=Sources._int(l.get(field),-Sources.MAX_EXACT if field=="net_migration" else 0)
		if n==null:return {}
		v[field]=n
	var net:int=v.inflow_g-v.outflow_g
	var total:int=v.opening_g+v.production_g+net-v.consumption_g-v.spoilage_g
	var pop:int=v.opening_population+v.births-v.deaths+v.net_migration
	if total!=v.closing_g or pop!=v.closing_population: return {}
	return {"grain":total,"people":pop,"market":net,"v":v}

# Integer largest remainder with per-sector floors and saturation, matching Council::apportion.
static func split_labor(old:Array,k:int,target:int)->Array:
	if old.size()!=6 or k<0 or k>5 or target<100 or target>8000:return []
	var out:=[100,100,100,100,100,100]
	var weights:=[]
	var active:Array=range(6)
	var sum:=0
	for x in old:
		if Sources._int(x,100,8000)==null:return []
		weights.append(int(x)-100)
		sum+=int(x)
	if sum!=10000:return []
	active.erase(k)
	out[k]=target
	var left:=9500-target
	while not active.is_empty():
		var denom:=0
		for i in active:denom+=int(weights[i])
		if denom==0:
			weights.fill(1)
			denom=active.size()
		var capped:=-1
		for i in active:
			if left*weights[i]>7900*denom:
				capped=i
				break
		if capped>=0:
			out[capped]=8000
			active.erase(capped)
			left-=7900
			continue
		var balance:=left
		var remainder:=[]
		for i in active:
			var num:int=left*weights[i]
			@warning_ignore("integer_division")
			var share:=num/denom
			out[i]+=share
			balance-=share
			remainder.append([num%denom,i])
		remainder.sort_custom(func(a,b): return a[0]>b[0] or (a[0]==b[0] and a[1]<b[1]))
		for i in balance:out[remainder[i][1]]+=1
		break
	return out

func csv()->String:
	var data:=PackedStringArray(["quarter,settlement,audited,"+",".join(FIELDS)])
	for item in log_rows:
		var rec:=audit(item.get("ledger",{}),site,int(item.q))
		var values:=PackedStringArray([str(int(item.q)),str(site),"YES" if not rec.is_empty() else "UNKNOWN"])
		for key in FIELDS:values.append("" if rec.is_empty() else str(rec.v[key]))
		data.append(",".join(values))
	return "\n".join(data)+"\n"

func export_rows()->void:
	if log_rows.is_empty():return
	var file:FileAccess
	# Write only under the preview data directory and never accept a path from a replay.
	var path:="user://grain-%s-%d.csv"%[str(snap.hash).sha256_text().left(10),Time.get_ticks_usec()]
	if FileAccess.file_exists(path):return
	file=FileAccess.open(path,FileAccess.WRITE)
	footer.text="无法确认导出，原记录未变。"
	if not file:return
	var raw:=csv()
	file.store_string(raw)
	file.flush()
	var success:=file.get_error()==OK
	file.close()
	if success and FileAccess.get_file_as_string(path)==raw:
		footer.text="已导出 %d 季 · %s"%[log_rows.size(),ProjectSettings.globalize_path(path)]
		footer.tooltip_text=footer.text

func _text(host:Control,t:String,c:Color=BONE,sz:int=16,w:float=0)->Label:
	var a:=Label.new()
	a.text=t
	a.add_theme_color_override("font_color",c)
	a.add_theme_font_size_override("font_size",sz)
	if w>0:a.custom_minimum_size.x=w
	else:
		a.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		a.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	host.add_child(a)
	return a

func _button(host:Control,b:Button,t:String,cb:Callable,id:String)->Button:
	b.name=id
	b.text=t
	b.pressed.connect(cb)
	host.add_child(b)
	return b

func _row(host:Control)->HBoxContainer:
	var r:=HBoxContainer.new()
	r.add_theme_constant_override("separation",14)
	host.add_child(r)
	return r

func _ready()->void:
	hide()
	name="ValleyAccounts"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	offset_left=48
	offset_right=-48
	offset_top=50
	offset_bottom=-46
	var skin:=StyleBoxFlat.new()
	skin.bg_color=Color("172724")
	skin.border_color=Color("b59055")
	skin.set_border_width_all(2)
	skin.set_content_margin_all(22)
	add_theme_stylebox_override("panel",skin)
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",13)
	add_child(col)
	var title:=_row(col)
	header.add_theme_color_override("font_color",GOLD)
	header.add_theme_font_size_override("font_size",23)
	header.size_flags_horizontal=SIZE_EXPAND_FILL
	title.add_child(header)
	_button(title,Button.new(),"逐季导出 CSV",export_rows,"ExportAccounts")
	_button(title,Button.new(),"返回地图   Esc",dismiss,"CloseAccounts")
	col.add_child(tabs)
	for i in 5:
		var b:=_button(tabs,Button.new(),["壹   粮仓收支","贰   人口流变","叁   六地对读","肆   劳作筹议","伍   粮情推演"][i],_select.bind(i),["GrainFlow","PopulationFlow","CompareSites","ShowLabor","Outlook"][i])
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		b.toggle_mode=true
		pages.append(b)
	col.add_child(nav)
	_button(nav,prev,"上一季",step.bind(-1),"PreviousEntry")
	marks.custom_minimum_size.x=128
	marks.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	nav.add_child(marks)
	slider.size_flags_horizontal=SIZE_EXPAND_FILL
	slider.step=1
	nav.add_child(slider)
	slider.value_changed.connect(func(v): ordinal=int(v); rebuild())
	_button(nav,next,"下一季",step.bind(1),"NextEntry")
	_button(nav,Button.new(),"本季",step.bind(9999),"LatestEntry")
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=SIZE_EXPAND_FILL
	scroll.follow_focus=true
	col.add_child(scroll)
	var body:=VBoxContainer.new()
	body.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(body)
	for box in [paper,labor_page,region_page,lines,apart]:box.add_theme_constant_override("separation",12)
	body.add_child(paper)
	body.add_child(labor_page)
	body.add_child(region_page)
	var controls:=_row(labor_page)
	_text(controls,"影子劳作目标",GOLD,17,130)
	for label in Docket.LABOR:sector.add_item(label)
	controls.add_child(sector)
	amount.min_value=1
	amount.max_value=80
	amount.step=.01
	amount.suffix="%"
	controls.add_child(amount)
	sector.item_selected.connect(func(i): amount.value=snap.polities[actor_id-1].council.labor_bps[i]/100.0; draw_labor())
	amount.value_changed.connect(func(_v): draw_labor())
	_button(controls,queue,"拟为本季草案   ·   1 点",_propose,"QueueLabor")
	labor_page.add_child(lines)
	var pins:=_row(region_page)
	for picker in [front,peer]:
		for i in 6:picker.add_item("S%d   %s"%[i+1,SITES[i]])
		pins.add_child(picker)
		picker.item_selected.connect(func(_i):draw_pair())
	_button(pins,Button.new(),"互换",swap,"SwapPeers")
	region_page.add_child(apart)
	footer.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	footer.add_theme_color_override("font_color",MUTE)
	col.add_child(footer)

func _propose()->void:
	if amount.get_line_edit().has_focus():amount.apply()
	if not queue.disabled:draft_requested.emit(str(snap.hash),sector.selected,roundi(amount.value*100))

func dismiss()->void:hide()

func present(s:Dictionary)->void:
	var same:bool=not snap.is_empty() and snap.player==s.player and snap.scenario==s.scenario
	snap=s
	actor_id=int(s.player)
	site=-1
	var registry:=Registry.single_site_polities(s)
	for key in registry:
		if int(registry[key].id)==actor_id:site=int(key)
	log_rows=s.history
	header.text="民 生 簿    /    S%d  %s    ·    Q%d"%[actor_id,SITES[actor_id-1],s.quarter]
	if not same:
		front.select(actor_id-1)
		peer.select(actor_id%6)
	ordinal=maxi(0,log_rows.size()-1)
	slider.max_value=ordinal
	slider.set_value_no_signal(ordinal)
	amount.set_value_no_signal(s.polities[actor_id-1].council.labor_bps[sector.selected]/100.0)
	show()
	_select(page if same else 0)
	pages[page].grab_focus()

func step(by:int)->void:
	slider.value=clampi(ordinal+by,0,maxi(0,log_rows.size()-1))

func _select(i:int)->void:
	page=i
	for j in pages.size():pages[j].set_pressed_no_signal(i==j)
	nav.visible=i<2 and not log_rows.is_empty()
	paper.visible=i in [0,1,4]
	labor_page.visible=i==3
	region_page.visible=i==2
	scroll.scroll_vertical=0
	footer.text="已观测 · 本方原生季度账    /    估算与议事目标不写入科学账户。"
	rebuild()

func _clear(c:Control)->void:
	for n in c.get_children():
		c.remove_child(n)
		n.queue_free()

func draw_labor()->void:
	if snap.is_empty():return
	_clear(lines)
	var old:Array=snap.polities[actor_id-1].council.labor_bps
	var plan:=split_labor(old,sector.selected,roundi(amount.value*100))
	var ledger:=Sources.own_ledger(snap)
	var real:Array=ledger.get("workers",[])
	var cap:Dictionary=snap.parameters.effort
	queue.disabled=plan.is_empty() or old.map(func(n):return int(n))==plan or snap.paused or snap.quarter>=snap.outcome.end_q or minf(cap.cap,snap.polities[actor_id-1].effort+cap.per_quarter)<1
	if plan.is_empty():return
	_text(lines,"部门                        实际人当量               现行意向                 拟议意向                 变化（百分点）",MUTE)
	for i in 6:
		var row:=_row(lines)
		_text(row,Docket.LABOR[i],GOLD,16,135)
		_text(row,"%.2f"%real[i] if real.size()==6 and real[i]!=null else "未知",MUTE,16,145)
		_text(row,"%.2f%%"%(old[i]/100.0),BONE,16,140)
		_text(row,"%.2f%%"%(plan[i]/100.0),JADE,16,144)
		var diff:int=plan[i]-int(old[i])
		_text(row,"%+.2f"%(diff/100.0),CINNABAR if diff<0 else JADE)
	_text(lines,"合计 100%    ·    每部门保留 1%，按原有余量比例调配，其余尾数按最大余数分配。",GOLD)
	_text(lines,"营建达 15% 且选择营建优先，审查每季多 1 份。知识达 12%，在研课题每季多 1 点。拟案后仍须确认，不改变实际劳动力或产量。",MUTE)

func swap()->void:
	var before:=peer.selected
	peer.select(front.selected)
	front.select(before)
	draw_pair()

func draw_pair()->void:
	_clear(apart)
	var registry:=Registry.single_site_polities(snap)
	var data:Dictionary={}
	for key in registry:data[int(registry[key].id)-1]=registry[key]
	if not data.has(front.selected) or not data.has(peer.selected) or peer.selected==front.selected:
		_text(apart,"请选择两个不同且归属明确的聚落。",GOLD)
		return
	var a:Dictionary=data[front.selected]
	var b:Dictionary=data[peer.selected]
	_text(apart,"Q%d    同季对读    /    左侧聚落减右侧聚落    ·    当前两地选择会在重开本页时保留"%snap.quarter,GOLD)
	for field in [["人口 · 人","population",1.0],["库存 · 吨","grain_g",1000000.0],["市场净流入 · 吨","market_net_g",1000000.0],["控制度 · 影子百分点","control_bps",100.0],["储备目标 · 影子百分点","reserve_bps",100.0]]:
		_pair(field[0],a.get(field[1]),b.get(field[1]),field[2])
	for i in 5:
		if a.get("institutions_bps",[]).size()!=5 or b.get("institutions_bps",[]).size()!=5:break
		_pair("制度 · "+Brief.DIMENSIONS[i]+"  %",a.institutions_bps[i],b.institutions_bps[i],100.0)
	_text(apart,"市场净流量没有双边去向信息。两地差值不能证明发生过交易。",MUTE)

func _pair(label:String,a:Variant,b:Variant,unit:float)->void:
	var row:=_row(apart)
	_text(row,label,GOLD,16,254)
	for val in [a,b]:
		_text(row,"未知" if val==null else "%.3f"%(val/unit),BONE,16,140)
	_text(row,"—" if a==null or b==null else "%+.3f"%((a-b)/unit),JADE)

func rebuild()->void:
	if snap.is_empty():return
	if page==2:draw_pair();return
	if page==3:draw_labor();return
	_clear(paper)
	if page==4:
		var fc:Variant=snap.polities[actor_id-1].get("forecast")
		if not fc is Dictionary or fc.get("settlement_id")!=site:
			_text(paper,"预测依据未知。",GOLD)
			return
		_text(paper,"估算    /    粮食单项上界    ·    Q%d 起算"%snap.quarter,GOLD,21)
		_text(paper,"固定人口、沿用最近一季产量与市场净流。以理论营养需求计，不把上季实耗当作未来需求。",MUTE)
		for i in [4,8,12]:
			var p:Dictionary=fc.get("h%d"%i,{})
			var known:bool=p.get("projected_grain_g")!=null and p.get("projected_deficit_quarters")!=null
			_text(paper,"Q%d   /   %d 季后      "%[snap.quarter+i,i]+("估算余粮 %.3f 吨    ·    缺口 %d 季"%[p.projected_grain_g/1e6,p.projected_deficit_quarters] if known else "未知"),BONE,19)
		_text(paper,"研究假设 · 生产 → 市场 → 消费 → 仓内损耗 2%、超容损耗 15%。缺口季数不等于饥荒人数。",MUTE)
		draw_accuracy()
		return
	if log_rows.is_empty():
		_text(paper,"尚无已结季度。",GOLD)
		return
	var item:Dictionary=log_rows[ordinal]
	var q:=int(item.q)
	marks.text="Q%d   /   %d"%[q,snap.quarter]
	prev.disabled=ordinal==0
	next.disabled=ordinal==log_rows.size()-1
	var r:=audit(item.get("ledger",{}),site,q)
	if r.is_empty():
		_text(paper,"本季未能核对来源、归属或收支，暂不绘图。",GOLD)
		return
	var v:Dictionary=r.v
	var values:Array=[v.opening_g,v.production_g,r.market,-v.consumption_g,-v.spoilage_g,v.closing_g] if page==0 else [v.opening_population,v.births,-v.deaths,v.net_migration,v.closing_population]
	var titles:Array=["期初","生产","市场净流","消费","损耗","期末"] if page==0 else ["期初","出生","死亡","净迁移","期末"]
	var peak:=1
	var current:=0
	for i in values.size()-1:
		current+=int(values[i])
		peak=maxi(peak,current)
	_text(paper,("粮仓收支    /    吨" if page==0 else "人口变动    /    人")+"    ·    Q%d    ·    逐项复算相符"%q,GOLD,20)
	current=0
	for i in values.size():
		var total:=i==0 or i==values.size()-1
		var lo:=0 if total else current
		current=lo+int(values[i])
		var c:=GOLD if total else (JADE if values[i]>=0 else CINNABAR)
		var row:=_row(paper)
		_text(row,titles[i],BONE,17,112)
		var bar:=Control.new()
		bar.custom_minimum_size.y=30
		bar.size_flags_horizontal=SIZE_EXPAND_FILL
		row.add_child(bar)
		bar.draw.connect(_paint.bind(bar,lo,current,peak,c))
		var num:=("%.6f" if total else "%+.6f")%(values[i]/1e6) if page==0 else ("%d" if total else "%+d")%values[i]
		_text(row,num,c,17,146).horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	_text(paper,("流入 %.6f 吨    /    流出 %.6f 吨    /    下季理论需求 %s"%[v.inflow_g/1e6,v.outflow_g/1e6,Sources.tonnes_for_display(item.ledger.get("theoretical_next_demand_g"))]) if page==0 else "迁移为人口账直接分项，与粮食变化仅为同期观测，因果关系未知。",MUTE)
	_text(paper,"调节季标查看原始历史。各行横条从上一行结余起算，正负号标记方向。",MUTE,14)

func _paint(bar:Control,start:int,finish:int,peak:int,c:Color)->void:
	var unit:=bar.size.x/float(peak)
	bar.draw_rect(Rect2(0,7,bar.size.x,14),Color("273f39"))
	bar.draw_rect(Rect2(mini(start,finish)*unit,7,absi(finish-start)*unit,14),c)
	bar.draw_line(Vector2(finish*unit,3),Vector2(finish*unit,25),BONE,1.5)

# Mirror V5's nearest-even rule without multiplying an unbounded stock by the rate.
@warning_ignore("integer_division")
static func loss(stock:int,rate:int)->int:
	var portion:=(stock%10000)*rate
	var grams:=(stock/10000)*rate+portion/10000
	return grams+int(portion%10000>5000 or (portion%10000==5000 and grams%2==1))

static func forecast(ledger:Dictionary,id:int,q:int,n:int)->Dictionary:
	if n not in [4,8,12]:return {}
	var r:=audit(ledger,id,q)
	var cap:Variant=Sources._int(ledger.get("capacity_g"))
	var need:Variant=Sources._int(ledger.get("theoretical_next_demand_g"))
	if r.is_empty() or cap==null or need==null:return {}
	if r.people>Sources.MAX_EXACT/187062500.0:return {}
	@warning_ignore("integer_division")
	var expected:int=(r.people*187062500+3399)/3400
	if need!=expected:return {}
	var stock:int=r.grain
	var deficits:=0
	for i in n:
		stock=maxi(0,stock+r.v.production_g+r.market)
		if stock<need:deficits+=1
		stock=maxi(0,stock-need)
		stock-=loss(mini(stock,cap),200)+loss(maxi(0,stock-cap),1500)
	return {"stock":stock,"deficits":deficits}

func backtest(n:int)->Dictionary:
	var score:={"used":0,"missing":0,"signed_g":0.0,"abs_g":0.0,"peak_g":-1,"peak_q":0}
	if n not in [4,8,12]:return score
	var indexed:={}
	for row in log_rows:
		var q:Variant=Sources._int(row.get("q"),1,int(snap.quarter))
		if q!=null:indexed[q]={} if indexed.has(q) else row.get("ledger",{})
	for q in range(1,int(snap.quarter)-n+1):
		var start:=forecast(indexed.get(q,{}),site,q,n)
		var end:=audit(indexed.get(q+n,{}),site,q+n)
		if start.is_empty() or end.is_empty():
			score.missing+=1
			continue
		var diff:int=start.stock-end.grain
		score.used+=1
		score.signed_g+=diff
		score.abs_g+=absi(diff)
		if absi(diff)>score.peak_g:
			score.peak_g=absi(diff)
			score.peak_q=q+n
	return score

func draw_accuracy()->void:
	_text(paper,"旧季推演回看    /    本方单一聚落，单位为吨",GOLD,20)
	_text(paper,"回到各季末，仅用当季已知数据重算。偏差 = 估算库存 − 后来实际库存。正数表示高估。",MUTE)
	for n in [4,8,12]:
		var x:=backtest(n)
		var body:="暂无可核对的完整区间"
		if x.used>0:
			body="平均偏差 %+.3f    平均绝对误差 %.3f    最大偏离 %.3f（到期 Q%d）"%[x.signed_g/1e6/x.used,x.abs_g/1e6/x.used,x.peak_g/1e6,x.peak_q]
		_text(paper,"%d 季后    ·    有效 %d    缺数 %d    /    %s"%[n,x.used,x.missing,body],BONE,16)
	_text(paper,"每个区间仅核对起点与终点，未到期不参与统计。区间相互重叠，不能当成独立样本。",MUTE,14)
