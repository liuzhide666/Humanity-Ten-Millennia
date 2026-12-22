extends RefCounted
## A separate, deterministic campaign. V5 provides identity only.
const Facts=preload("res://view/compact_summary_data.gd")
const Membership=preload("res://view/council_map_projection.gd")
const ERAS=["定居村社","陶作聚落","铸铜诸邦","城邑会盟"]
const BOOKS=["经济","政治","军事","外交","科技","文化","宗教","法律","社会","民生"]
const SITES=["河湾","黄土台地","沼泽边缘","山麓","冲积扇","高地草原"]
const LIMIT=32
# category, title, labor, grain, tools, learning, player-facing rule
const ORDERS={
 "field":[0,"合耕",2,0,0,0,"春夏秋冬增收 5 / 7 / 9 / 4 粮，有渠再加 2"],
 "kiln":[0,"烧制陶器",2,1,0,0,"产器 3，掌握陶轮再加 2"],
 "barter":[0,"以器换粮",1,0,2,0,"交邻邦 2 器，信任、互市与对方余粮决定交易"],
 "workshop":[0,"设铸场",3,3,3,0,"铸铜后可设，下季起每季用 1 粮铸 1 器"],
 "council":[1,"长老共议",3,1,0,0,"立法 · 民望达 50，下季表决，通过后每季多 1 工"],
 "feast":[1,"召集诸户",2,3,0,0,"民望 +12，团结 +3"],
 "charter":[1,"盟誓建邑",3,3,3,2,"须铸铜、民望 60、现法与盟约，升入城邑期"],
 "guard":[2,"征调巡防",3,2,0,0,"巡防重置为 4，疲劳 +2，驻守期间另耗 1 粮"],
 "wall":[2,"垒筑土围",2,1,3,0,"常备 +2，最多两段，不能防洪"],
 "standdown":[2,"归田轮休",1,0,0,0,"撤回巡防，清疲劳，增粮 3，民望 +3"],
 "envoy":[3,"派遣使团",1,0,1,0,"赠邻邦 1 器，信任 +22，互市传统再加 8"],
 "pact":[3,"互保盟约",2,1,1,0,"信任 50 可缔约，含本季援防四季，末季须交 2 粮"],
 "teach":[3,"邀匠互学",2,2,1,0,"缔约时与邻邦交流，学识 +4，信任 +4"],
 "study":[4,"师徒传习",2,1,0,0,"学识 +3，传唱达到 4 再加 1"],
 "wheel":[4,"试制陶轮",2,0,2,3,"开启陶作期，提高烧陶产量"],
 "canal":[4,"引水分渠",3,0,2,3,"合耕增收 2，春汛损失减 4"],
 "bronze":[4,"试炼青铜",3,2,4,5,"须陶轮和水渠，开启铸铜期，守备 +1"],
 "song":[5,"传唱河歌",1,1,0,0,"传唱 +2，团结 +3"],
 "fair":[5,"百工会集",2,1,2,0,"传唱 +3，信任 +8，形成互市传统"],
 "memory":[5,"刻录先例",2,1,1,0,"传唱达 4 可立记事传统，表决门槛降低 10"],
 "river":[6,"奉河祭",1,2,0,0,"改奉河祭，防洪损失减 2，春季献粮 1 换团结 4"],
 "hearth":[6,"守灶火",1,0,1,0,"改奉灶火，冬季献器 1 换团结 6，失祭扣团结 5"],
 "rite":[6,"重申誓仪",1,2,0,0,"已有信俗时团结 +9，传唱 +1"],
 "ration":[7,"均粮约",2,0,0,0,"立法 · 团结达 55，每季口粮 -1、民望 -1"],
 "watch":[7,"轮值令",2,0,1,0,"立法 · 民望达 55，守备 +2，每季多用 1 粮"],
 "repeal":[7,"废除现法",1,0,0,0,"撤销在审案与现法，民望 -3"],
 "welcome":[8,"安置来户",2,3,1,0,"下季起工班与口粮各 +1，最多两户"],
 "mediate":[8,"调停争水",2,0,0,0,"团结 +10，民望 +4，疲劳 -1"],
 "school":[8,"开传习所",3,3,3,0,"陶作期起可设，下季起逢春秋学识 +1"],
 "relief":[9,"济困",1,3,0,0,"团结 +8、民望 +6，不抹去断粮记录"],
 "bin":[9,"架高粮仓",2,0,2,0,"仓容由 24 增至 40，冬季免受潮"],
 "forage":[9,"沿岸采集",1,0,0,0,"粮 +3，连续采集仅 +1"]
}
static func open(raw:Dictionary)->Dictionary:
	var stamp=Facts.identity(raw)
	if stamp.is_empty() or stamp[1]>6:return {}
	var ids=Membership.single_site_polities(raw)
	var a:int=stamp[1]
	var site:=0
	for sid in ids:
		if ids[sid].id==a:site=int(sid)-100
	if site<1 or site>6:return {}
	return {"anchor":JSON.stringify(stamp).sha256_text(),"q":stamp[0],"actor":a,"site":site,"peer":site%6+1,
		"era":0,"round":0,"food":12+2*int(site in [1,5]),"goods":5+2*int(site in [2,4]),
		"ideas":0,"song":0,"voice":55,"unity":54,"guard":0,"walls":0,"tired":0,
		"faith":"","law":"","bill":"","trust":30,"pact":0,"friends":0,"peer_food":14,"peer_goods":3,
		"homes":0,"hunger":0,"lost":0,"craft":[],"foraged":false,"case":"","age":0,"cool":0,"resolved":0,"log":[],"ending":""}

static func labor(s):return 5+s.homes+int(s.law=="council")-int(s.tired>=3)-int(s.unity<30)
static func defense(s):return s.guard+s.walls*2+3*int(s.pact>0)+2*int(s.law=="watch")+int(s.era>=2)+int(s.site==6)
static func threat(s):return 3+floori(s.round/8.0)+int(s.era>=2)
static func price(s):return 4+int(s.trust>=50)+int("fair" in s.craft)+int(s.peer in [1,5])
static func capacity(s):return 40 if "bin" in s.craft else 24
static func threshold(s,k):return (50 if k=="council" else 55)-10*int("memory" in s.craft)
static func event(s):
	if s.ending!="":return s.ending
	return ["春汛 · 无渠无祭最多损粮 5","夏市 · 双方有器且信任达 40，可增学识","秋袭 · 对方 %d，每少一点防御损粮 2"%threat(s),"冬霜 · 无高仓最多损粮 2"][s.round%4]
static func cost(plan):
	var a=[0,0,0,0]
	for k in plan:
		for j in 4:a[j]+=ORDERS[k][2+j]
	return a
static func title(k):return "无" if k=="" else ORDERS[k][1]
static func labels(plan):
	var parts=[]
	for k in plan:parts.append(title(k))
	return "休整" if parts.is_empty() else "、".join(parts)
static func reason(s,plan):
	if s.is_empty():return "观测身份不完整"
	if s.ending!="":return "本局已经结束"
	if plan.size()>2:return "每季仅两席"
	var used=[]
	var legal=false
	for k in plan:
		if not k is String or not ORDERS.has(k):return "未知指令"
		var c=ORDERS[k][0]
		if c in used:return "同领域仅一案"
		used.append(c)
		if k in s.craft:return "已完成"
		if k in ["council","watch","ration","repeal"]:
			if legal:return "立法只占一席"
			legal=true
			if k!="repeal" and (s.bill!="" or k==s.law):return "已有在审或生效法案"
		match k:
			"repeal":
				if s.law=="" and s.bill=="":return "无可废条款"
			"pact":
				if s.trust<50 or s.pact>0:return "须信任 50 且无旧约"
			"teach":
				if s.pact==0:return "须有生效盟约"
			"barter":
				if s.peer_food-price(s)<5:return "邻邦须自留 5 粮，拒绝换出"
			"charter":
				if s.era!=2 or s.voice<60 or s.law=="" or s.pact==0 or "repeal" in plan:return "须铸铜、民望 60、现法与盟约"
			"school":
				if s.era<1:return "须陶作期"
			"bronze":
				if "wheel" not in s.craft or "canal" not in s.craft:return "须陶轮与水渠"
			"workshop":
				if s.era<2:return "须铸铜期"
			"memory":
				if s.song<4:return "须传唱 4"
			"welcome":
				if s.homes>=2:return "安置地已满"
			"wall":
				if s.walls>=2:return "土围已合拢"
			"guard":
				if s.tired>=4:return "巡守疲劳，须轮休"
			"standdown":
				if s.guard==0 and s.tired==0:return "暂无巡守"
			"river","hearth":
				if s.faith==k:return "已奉此礼"
			"rite":
				if s.faith=="":return "请先选信俗"
	var fee=cost(plan)
	for j in 4:
		var n=[labor(s),s.food,s.goods,s.ideas][j]
		if fee[j]>n:return "缺 %d %s · 同季产出下季可用"%[fee[j]-n,["工","粮","器","学识"][j]]
	return ""

const CASES={
 "poor":["空釜之夜","relief","field","断粮之后，有人要先开仓，有人要把粮种留到明春。"],
 "ford":["渡口余烬","wall","guard","巡夜的人回来时，系舟的木桩已被烧断。"],
 "craft":["陶纹之争","memory","fair","陶工要留下师承印记，商旅想让各村共用一种量器。"]
}
static func situation(s):
	if s.case=="":return "四纪目标    陶轮 → 水渠与青铜 → 盟誓建邑"
	var c=CASES[s.case]
	return "%s · 余 %d 季   %s / %s"%[c[0],2-s.age,title(c[1]),title(c[2])]
static func resolve(s,x,a,notes):
	if s.case!="":
		var c=CASES[s.case]
		if c[1] in a or c[2] in a:
			var first=c[1] in a
			if first:x.unity+=7
			else:x.voice+=6
			x.resolved+=1
			notes.append(c[0]+(" · 团结 +7" if first else " · 民望 +6"))
		elif s.age==0:
			x.age=1
			notes.append(c[0]+"未决")
			return
		else:
			x.unity-=7
			x.voice-=6
			notes.append(c[0]+"失期")
		x.case=""
		x.cool=3
	elif s.cool>0:x.cool-=1
	else:
		if x.round>=LIMIT-1:return
		if x.hunger>s.hunger:x.case="poor"
		elif x.lost>s.lost and x.walls<2:x.case="ford"
		elif x.song>=4 and x.era>=1 and "memory" not in x.craft and "fair" not in x.craft:x.case="craft"
		if x.case!="":
			x.age=0
			notes.append(CASES[x.case][0]+"起议")

static func step(s:Dictionary,plan:Array)->Dictionary:
	if reason(s,plan)!="":return {}
	var x=s.duplicate(true)
	var a=plan.duplicate()
	a.sort()
	var c=cost(a)
	x.food-=c[1]
	x.goods-=c[2]
	x.ideas-=c[3]
	var phase=s.round%4
	var notes=[]
	var harvest=3+int(s.site in [1,3,5])
	if "field" in a:harvest+=[5,7,9,4][phase]+2*int("canal" in s.craft)
	if "forage" in a:harvest+=1 if s.foraged else 3
	x.foraged="forage" in a
	var incoming=0
	var loss=0
	x.guard=maxi(0,s.guard-2)
	for k in a:
		if k in ["canal","wheel","bronze","charter","school","fair","memory","workshop","bin"]:x.craft.append(k)
		match k:
			"kiln":x.goods+=3+2*int("wheel" in s.craft)
			"wall":x.walls+=1
			"guard":
				x.guard=4
				x.tired+=2
			"standdown":
				x.guard=0
				x.tired=0
				harvest+=3
				x.voice+=3
			"council","ration","watch":x.bill=k
			"repeal":
				x.law=""
				x.bill=""
				x.voice-=3
			"feast":
				x.voice+=12
				x.unity+=3
			"envoy":
				x.peer_goods+=1
				x.trust+=22+8*int("fair" in s.craft)
			"pact":
				x.pact=4
				x.peer_goods+=1
				x.peer_food+=1
				notes.append("盟约成立")
			"teach":
				x.ideas+=4
				x.trust+=4
				x.peer_goods+=1
				x.peer_food+=2
			"study":x.ideas+=3+int(s.song>=4)
			"song":
				x.song+=2
				x.unity+=3
			"fair":
				x.song+=3
				x.trust+=8
			"hearth","river":x.faith=k
			"rite":
				x.song+=1
				x.unity+=9
			"welcome":x.homes+=1
			"mediate":
				x.unity+=10
				x.voice+=4
				x.tired=maxi(0,x.tired-1)
			"relief":
				x.unity+=8
				x.voice+=6
			"wheel":x.era=1
			"bronze":x.era=2
			"charter":x.era=3
	if x.era!=s.era:notes.append("进入"+ERAS[x.era])
	if "workshop" in s.craft:x.goods+=1
	if "school" in s.craft and phase in [0,2]:x.ideas+=1
	x.food+=harvest
	if "barter" in a:
		incoming=price(s)
		x.food+=incoming
		x.peer_food-=incoming
		x.peer_goods+=2
		notes.append("以器换粮 %d"%incoming)
	var due=5+s.homes+int(x.guard>0)+int(s.law=="watch")-int(s.law=="ration")+int("workshop" in s.craft)
	var eaten=mini(x.food,due)
	x.food-=eaten
	if eaten<due:
		x.hunger+=1
		x.voice-=8
		x.unity-=9
		notes.append("缺粮 %d"%(due-eaten))
	if s.law=="ration":x.voice-=1
	var tribute=0
	match phase:
		0:
			loss=mini(x.food,maxi(0,5-4*int("canal" in x.craft)-2*int(x.faith=="river")))
			if x.faith=="river":
				if x.food>loss:
					tribute+=1
					x.food-=1
					x.unity+=4
				else:
					x.unity-=5
					notes.append("失祭")
			notes.append("春汛损粮 %d"%loss)
		1:
			if x.goods>=1 and x.peer_goods>=1 and x.trust>=40:
				x.ideas+=1
				notes.append("夏市学识 +1")
			else:notes.append("夏市未成行")
		2:
			var gap=maxi(0,threat(s)-defense(x))
			loss=mini(x.food,gap*2)
			x.voice-=gap*2
			if gap>0:x.lost+=1
			notes.append("渡口失守，损粮 %d"%loss if gap else "守住渡口")
		3:
			loss=0 if "bin" in x.craft else mini(2,x.food)
			if x.faith=="hearth":
				if x.goods>0:
					x.goods-=1
					x.unity+=6
				else:
					x.unity-=5
					notes.append("失祭")
			notes.append("冬仓湿损 %d"%loss)
	x.food-=loss
	if x.pact>0:
		x.pact-=1
		if x.pact==0:
			if x.food>=2:
				x.food-=2
				x.peer_food+=2
				tribute+=2
				x.friends+=1
				x.trust+=8
				notes.append("交粮 2，践约")
			else:
				x.trust-=32
				x.voice-=6
				notes.append("毁约，信任 -32")
	resolve(s,x,a,notes)
	if s.bill!="" and "repeal" not in a:
		var votes=x.unity if s.bill=="ration" else x.voice
		var need=threshold(s,s.bill)
		if votes>=need:x.law=s.bill
		notes.append("%s%s %d/%d"%[title(s.bill),"通过" if votes>=need else "失效",votes,need])
		x.bill=""
	x.peer_food=clampi(x.peer_food+[0,1,5,-1][phase],0,24)
	x.peer_goods=maxi(0,x.peer_goods-1)
	for attr in ["trust","voice","unity"]:x[attr]=clampi(x[attr],0,100)
	loss+=maxi(0,x.food-capacity(x))
	x.food=mini(x.food,capacity(x))
	if x.food!=s.food-c[1]+harvest+incoming-eaten-loss-tribute:return {}
	x.round+=1
	if x.unity==0 or x.voice==0:x.ending="诸户离散"
	elif x.round==LIMIT:
		if x.hunger>=5:x.ending="饥年相继"
		elif x.era==3 and x.friends>=2:x.ending="诸城共约"
		elif x.song>=10 and x.unity>=70:x.ending="河歌长传"
		elif x.era>=2 and x.lost<=1:x.ending="铜垒安澜"
		elif x.hunger==0:x.ending="仓实民安"
		else:x.ending="各守乡土"
	x.log.append({"actions":a,"story":" · ".join(notes),"food":[s.food,c[1],harvest,incoming,eaten,loss,tribute,x.food],"due":due})
	return x

static func encode(s:Dictionary)->String:
	var rows=[]
	for item in s.log:rows.append(",".join(item.actions) if not item.actions.is_empty() else "-")
	var body="E1|%s|%s"%[s.anchor,"/".join(rows)]
	return body+"|"+body.sha256_text()

static func decode(initial:Dictionary,code:String)->Dictionary:
	if initial.is_empty() or initial.round!=0 or code.length()>1500:return {}
	var bits=code.split("|")
	if bits.size()!=4 or bits[0]!="E1" or bits[1]!=initial.anchor:return {}
	var body="E1|"+bits[1]+"|"+bits[2]
	if body.sha256_text()!=bits[3]:return {}
	var s=initial.duplicate(true)
	if bits[2]!="":
		var rows=bits[2].split("/")
		if rows.size()>LIMIT:return {}
		for item in rows:
			s=step(s,[] if item=="-" else Array(item.split(",")))
			if s.is_empty():return {}
	return s if encode(s)==code else {}
