extends SceneTree
func _initialize():
	var meta=JSON.parse_string(FileAccess.get_file_as_string("res://assets/packs/china_map/china_216_meta.json"))
	var w=ClassDB.instantiate("HtmWorld")
	w.v4_china_open(0)
	var seen={}
	for q in range(1,161):
		var before=w.v4_china_snapshot_bin()
		var r=JSON.parse_string(w.v4_china_step_r3(1))
		var end=w.v4_china_snapshot_bin()
		for i in 216:
			if end.decode_s64(32+32*i)>0:continue
			var owner=before.decode_u16(20+i*32)
			if seen.has(owner):continue
			var report=JSON.parse_string(w.v4_china_site(1001+i))
			if report.farm.eaten>=report.farm.need:continue
			var source=-1
			var spare=0
			for j in 216:
				if i==j or before.decode_u16(20+32*j)!=owner:continue
				var free=before.decode_s64(32+32*j)-13000*before.decode_s64(24+32*j)
				if free>1000000 and free>spare:
					spare=free
					source=j
			if source<0:continue
			var alt=ClassDB.instantiate("HtmWorld")
			alt.v4_china_open(0)
			for step in q-1:alt.v4_china_step_r3(1)
			if before!=alt.v4_china_snapshot_bin():quit(1);return
			var result=JSON.parse_string(alt.v4_river_order(owner,source+1001,6,i+1001))
			if not result.ok:continue
			alt.v4_china_step_r3(1)
			var alt_report=JSON.parse_string(alt.v4_china_site(i+1001))
			print("realm=",report.realm," id=",owner," season=",q," source=",meta.nodes[source].name_zh," ",1001+source," dest=",meta.nodes[i].name_zh," ",1001+i," need=",report.farm.need," eaten=",report.farm.eaten," helped=",alt_report.farm.eaten," starting_stock=",before.decode_s64(32+32*i))
			seen[owner]=true
	quit(0)
