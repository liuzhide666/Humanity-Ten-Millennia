extends SceneTree
func _initialize():
	var meta=JSON.parse_string(FileAccess.get_file_as_string("res://assets/packs/china_map/china_216_meta.json"))
	var nodes=[]
	for site in meta.nodes:
		if site.initial_polity_id==1:
			nodes.append(int(site.id))
	print("Owned ",nodes)
	var outcomes=[]
	for plan in [[],[4],[4,5],[5],[0],[4,0,3]]:
		var w=ClassDB.instantiate("HtmWorld")
		w.v4_china_open(0)
		for op in plan:
			var order=JSON.parse_string(w.v4_river_order(1,1001,op,0))
			if not order.ok:
				print(order)
		var total=0
		var shortfalls=0
		var endsite
		for q in range(1,41):
			var res=JSON.parse_string(w.v4_china_step_r3(1))
			var snap=w.v4_china_snapshot_bin()
			if res.quarter!=q or str(res.conservation_err_g)!="0":
				quit(1)
				return
			var left=0
			for id in nodes:
				var site=JSON.parse_string(w.v4_china_site(id))
				var stats=site.farm
				total+=int(stats.harvest)
				if stats.eaten<stats.need:shortfalls+=1
				left+=snap.decode_s64(32*(id-1000))
				if id==1001:endsite=site
			if q in [4,40]:
				print("plan=",plan," q=",q," total_harvest_g=",total," stock_g=",left," deficit_count=",shortfalls," labor=",endsite.corvee," agrarian=",endsite.agriculture)
		outcomes.append(total)
	if outcomes[1]>=outcomes[2] or outcomes[2]>=outcomes[0] or outcomes[0]>=outcomes[3]:
		quit(1)
		return
	quit(0)
