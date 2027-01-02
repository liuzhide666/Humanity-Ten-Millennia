extends SceneTree
func _initialize():
	var meta=JSON.parse_string(FileAccess.get_file_as_string("res://assets/packs/china_map/china_216_meta.json"))
	var commands=0
	var quarters=0
	var rejects=0
	var ledgers=0
	var total=0
	for date in 6:
		for actor in range(1,17):
			var w=ClassDB.instantiate("HtmWorld")
			var start=JSON.parse_string(w.v4_china_open(date)).quarter
			var journal=preload("res://front/chronicle.gd").new()
			var local=[]
			var away=0
			for site in meta.nodes:
				if site.initial_polity_id==actor:local.append(int(site.id))
				else:away=int(site.id)
			if local.size()<2:quit(3);return
			for q in 40:
				var pid=local[q%local.size()]
				var to=local[(q+1)%local.size()]
				var pre=w.v4_china_snapshot_bin()
				var invalid=JSON.parse_string(w.v4_river_order(actor,pid,6,away))
				if invalid.ok or w.v4_china_snapshot_bin()!=pre:quit(2);return
				rejects+=1
				var op=[6,4,0,3,5,1,2][q%7]
				var state=JSON.parse_string(w.v4_river_order(actor,pid,op,to if op==6 else 0))
				if state.ok:
					commands+=1
					journal.logbook.append([-4,pid,to] if op==6 else [pid,10+op])
				else:
					if pre!=w.v4_china_snapshot_bin():quit(4);return
					rejects+=1
				var result=JSON.parse_string(w.v4_china_step_r3(1))
				if not result.ok or result.quarter!=start+q+1 or str(result.conservation_err_g)!="0":print(date,actor,q,start,result.quarter,result.conservation_err_g);quit(5);return
				quarters+=1
				journal.logbook.append([-3,1])
				var bytes=w.v4_china_snapshot_bin()
				for id in local:
					var farm=JSON.parse_string(w.v4_china_site(id)).farm
					if farm.start+farm.harvest-farm.tax-farm.spoiled-farm.eaten!=bytes.decode_s64(32*(id-1000)):quit(6);return
					ledgers+=1
			var history=journal.replay([41519,date,actor,local[0],9,int(start)+40,journal.logbook,w.v4_china_snapshot_bin()])
			if history.is_empty():quit(7);return
			for id in local:
				if history.engine.v4_china_site(id)!=w.v4_china_site(id):quit(8);return
			total+=1
	print("verified=",total," quarters=",quarters," accepted=",commands," rejected=",rejects," ledgers=",ledgers)
	quit(0)
