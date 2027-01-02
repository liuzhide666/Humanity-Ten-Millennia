extends SceneTree
var fail=0
func require_yes(ok,msg):
	if not ok:
		fail+=1
		print("FAIL ",msg)
func _initialize():run.call_deferred()
func run():
	var meta=JSON.parse_string(FileAccess.get_file_as_string("res://assets/packs/china_map/china_216_meta.json"))
	var order_count=0
	var times=[]
	var quarters=0
	var stops=[]
	var world=ClassDB.instantiate("HtmWorld")
	for date in 6:
		for realm in meta.initial_polities:
			var x=JSON.parse_string(world.v4_china_open(date))
			require_yes(int(x.quarter)==[0,14800,19200,20920,22576,23192][date],"start year")
			var site=0
			for n in meta.nodes:
				if n.initial_polity_id==realm.id:site=int(n.id);break
			require_yes(site>=1001,"realm")
			var own=JSON.parse_string(world.v4_china_site(site))
			require_yes(own.owner==realm.id,"owner")
			for op in 6:
				var res=JSON.parse_string(world.v4_china_order(int(realm.id),site,op))
				require_yes(res.ok,"order")
				order_count+=int(res.ok)
			var done=JSON.parse_string(world.v4_china_site(site))
			require_yes(done.treasury==own.treasury-48 and done.capacity==own.capacity+4000000 and done.edicts==0 and done.corvee==own.corvee-16,"receipt")
			require_yes(not JSON.parse_string(world.v4_china_order(int(realm.id),site,1)).ok,"extra edict")
			var after=JSON.parse_string(world.v4_china_site(site))
			require_yes(done==after,"rejection mutated state")
			var q=JSON.parse_string(world.v4_china_step_r2(4))
			require_yes(int(q.quarter-x.quarter)==4 and str(q.conservation_err_g)=="0","balance")
	print("native campaigns=96 accepted orders=",order_count," rejection checks=96")
	world.v4_china_open(0)
	var commands=0
	var legacy=ClassDB.instantiate("HtmWorld")
	legacy.v4_china_open(0)
	legacy.v4_china_step(40)
	require_yes(legacy.v4_china_snapshot_bin().decode_s64(32)==0,"legacy grain curve")
	while quarters<24000 and commands<610:
		var start=Time.get_ticks_usec()
		var res=JSON.parse_string(world.v4_china_step_r2(40))
		var bytes=world.v4_china_dirty_delta()
		times.append(Time.get_ticks_usec()-start)
		commands+=1
		if commands==1:
			var packet=world.v4_china_snapshot_bin()
			require_yes(packet.decode_s64(32)>0,"no inevitable first decade famine")
			require_yes(packet.decode_s64(32)!=packet.decode_s64(64),"local harvest curve")
		require_yes(res.quarter>quarters and res.quarter-quarters<=40 and str(res.conservation_err_g)=="0","step")
		require_yes(bytes.size()<=6928,"delta length")
		quarters=int(res.quarter)
		if res.brake!=null:stops.append([res.brake,quarters])
	require_yes(quarters==24000,"ending")
	require_yes(JSON.parse_string(world.v4_china_step_r2(40)).quarter==24000,"overrun")
	require_yes(not JSON.parse_string(world.v4_china_order(1,1001,1)).ok,"end orders")
	var live=ClassDB.instantiate("HtmWorld")
	live.v4_china_open(0)
	require_yes(JSON.parse_string(live.v4_river_order(1,1001,4,0)).ok,"R3 draft")
	var now=0
	for i in 610:
		var packet=JSON.parse_string(live.v4_china_step_r3(40))
		require_yes(packet.ok and packet.quarter>now and str(packet.conservation_err_g)=="0","R3 progression")
		now=int(packet.quarter)
		if now==24000:break
	require_yes(now==24000 and not JSON.parse_string(live.v4_river_order(1,1001,1,0)).ok,"R3 end")
	print("R3 quarters=",now)
	times.sort()
	print("quarters=",quarters," dispatches=",commands," stops=",stops," 40q+summary+delta us p50=",times[times.size()/2]," p95=",times[int(times.size()*0.95)]," max=",times.back())
	print("failures=",fail)
	quit(int(fail>0))
