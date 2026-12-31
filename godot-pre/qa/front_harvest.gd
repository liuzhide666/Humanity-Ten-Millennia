extends SceneTree
# Independent integer ledger. Read elevation from shipped JSON, population and store
# from the beginning of each quarter; no access to the simulator's hidden history.
var errors=0
var checked=0
func _initialize():run.call_deferred()
func run():
	if OS.get_environment("HTM_ISOLATED_QA")!="1":quit(2);return
	var meta=JSON.parse_string(FileAccess.get_file_as_string("res://assets/packs/china_map/china_216_meta.json"))
	var elevation={}
	for d in meta.nodes:elevation[int(d.id)]=clampi(int(d.elevation_m),0,2000)
	var w=ClassDB.instantiate("HtmWorld")
	for rev in [0,2]:
		w.v4_china_open(0)
		var start=w.v4_china_snapshot_bin()
		var shortfalls=0
		var sites={}
		for season in range(160):
			var state=JSON.parse_string(w.v4_china_step(1) if rev==0 else w.v4_china_step_r2(1))
			if str(state.conservation_err_g)!="0" or state.quarter!=season+1:errors+=1
			var end=w.v4_china_snapshot_bin()
			var empty=0
			var low=9223372036854775807
			var high=0
			var total=0
			for n in 216:
				var pos=16+n*32
				var id=start.decode_u32(pos)
				var pop=start.decode_s64(pos+8)
				var grain=start.decode_s64(pos+16)
				var autumn=season%4==2
				var grams=(16000 if autumn else 4500) if rev==0 else (32800-3*elevation[id] if autumn else 5600)
				var base=(pop*grams*3)/4
				var gross=base-(base*7)/100
				var supply=grain+gross-gross/5
				if supply<6500*pop:
					shortfalls+=1
					sites[id]=true
				var rest=maxi(0,supply-6500*pop)
				var expected=rest-(min(32000000,rest)*18+max(0,rest-32000000)*120)/1000
				var actual=end.decode_s64(pos+16)
				checked+=1
				if expected!=actual or end.decode_u32(pos)!=id:
					if errors<3:print("mismatch ",id," q=",season+1," expected=",expected," got=",actual)
					errors+=1
				if actual==0:empty+=1
				low=mini(low,actual)
				high=maxi(high,actual)
				total+=actual
			if (season+1) in [4,12,40,80,160]:
				print("curve=",rev," q=",season+1," empty=",empty," min_g=",low," max_g=",high," total_g=",total," cumulative_shortfalls=",shortfalls," affected_sites=",sites.size())
			start=end
	if checked!=69120:errors+=1
	print("independent ledger checks=",checked," failures=",errors)
	quit(int(errors!=0))
