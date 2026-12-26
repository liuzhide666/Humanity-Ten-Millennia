extends SceneTree
const M=preload("res://view/epoch_model.gd")
var errors=0
var seen={}
func check(t:bool,what:String):
	if not t:
		printerr("FAIL ",what)
		errors+=1
func _initialize():run.call_deferred()
func play(start,path,id,expected):
	var s=start
	for index in 32:
		var plan=path[index%path.size()]
		if s.ending!="":break
		var r=M.step(s,plan)
		if r.is_empty():
			printerr("FAIL ",id," q",index+1," ",plan,M.reason(s,plan)," food ",s.food," goods ",s.goods," ideas ",s.ideas," voice ",s.voice)
			errors+=1
			return
		for k in plan:seen[k]=true
		var f=r.log.back().food
		check(f[0]-f[1]+f[2]+f[3]-f[4]-f[5]-f[6]==f[7],"food balance")
		check(r.food>=0 and r.goods>=0 and r.ideas>=0 and r.food<=M.capacity(r),"inventory bounds")
		s=r
	check(s.ending==expected,"ending "+id+" expected "+expected)
	check(M.decode(start,M.encode(s))==s,"roundtrip")
	check(M.step(s,[]).is_empty(),"terminal")
	print("PATH ",JSON.stringify([id,s.ending,s.round,s.food,s.hunger,s.lost,s.era,s.friends,s.voice,s.song,M.encode(s),JSON.stringify(s).sha256_text()]))
func run():
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._enter_granary()
	await process_frame
	var raw=game.lab.state
	var start=M.open(raw)
	play(start,[["field","song"],["field","song"],["field","guard"],["field","standdown"]],"singers","河歌长传")
	play(start,[["field","song"],["field","mediate"]],"oral","河歌长传")
	var route=[["field","study"],["wheel","field"],["field","guard"],["standdown","study"],
	["field","canal"],["kiln","study"],["field","envoy"],["field","pact"],["kiln","teach"],["bronze","field"],
	["field","guard"],["standdown","council"],["field","feast"],["kiln","study"],["field","pact"],["field","charter"]]
	route.append_array([["kiln","song"],["field","song"],["field","memory"],["field","school"],["kiln","mediate"],["workshop","forage"]])
	for j in 10:route.append(["field","mediate"])
	play(start,route,"cities","诸城共约")
	play(start,[[]],"idle","诸户离散")
	var reached={}
	for site in range(1,7):
		var b=raw.duplicate(true)
		b.player=site
		var origin=M.open(b)
		check(origin.site==site,"site")
		var state=origin
		for j in 32:
			var plans=[]
			var keys=M.ORDERS.keys()
			for k in keys:
				if M.reason(state,[k])=="":plans.append(k)
			if state.ending!="":break
			var k=plans[(j*7+site)%plans.size()]
			var orders=[k]
			for opt in keys:
				if M.reason(state,[k,opt])=="":orders.append(opt);break
			var rev=orders.duplicate()
			rev.reverse()
			var a=M.step(state,orders)
			check(a==M.step(state,rev),"order invariant")
			for action in orders:reached[action]=true
			state=a
		check(M.decode(origin,M.encode(state))==state,"six sites replay")
	var missing=M.ORDERS.keys().filter(func(k):return not reached.has(k) and not seen.has(k))
	check(missing.is_empty(),"missing orders "+str(missing))
	print("MISSING ",missing)
	var hung=start
	hung=M.step(M.step(hung,["feast"]),["study"])
	check(hung.case=="poor","shortage starts case")
	var solved=M.step(hung,["field"])
	var ignored=M.step(M.step(hung,[]),[])
	check(solved.resolved==1 and solved.cool==3,"case resolved")
	check(ignored.resolved==0 and ignored.cool==3,"case expired")
	var bill=M.step(start,["ration"])
	check(M.step(bill,["field"]).law=="","insufficient votes")
	check(M.step(bill,["mediate"]).law=="ration","social action changes vote")
	var low=M.step(M.step(start,["envoy"]),["pact"])
	for i in 3:low=M.step(low,[])
	check(low.pact==0 and low.friends==0 and low.trust<30,"default breaks trust")
	check(M.step(start,["field","kiln"]).is_empty(),"same domain conflict")
	var changed=raw.duplicate(true)
	changed.player=1
	check(M.decode(M.open(changed),M.encode(solved)).is_empty(),"actor binding")
	print("ORDERS ",M.ORDERS.size()," visited ",reached.size())
	await process_frame
	await process_frame
	game.drain_and_quit(int(errors!=0))
