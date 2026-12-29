extends SceneTree
func _initialize():
	var bridge=ClassDB.instantiate("HtmWorld")
	for aid in ["baseline","S1-001","S1-046","S1-406","trade"]:
		var s=JSON.parse_string(bridge.call("v2_causal_open","600001"))
		var cmd={"ExecuteStage1Action":{"action_id":aid,"settlement_id":101,"peer_polity":3}}
		if aid=="trade":cmd={"EstablishTradeRoute":{"peer_polity":2,"good":"TIMBER"}}
		if aid!="baseline":s=JSON.parse_string(bridge.call("v2_causal_command",JSON.stringify(cmd)))
		for i in 5:
			if i>0:s=JSON.parse_string(bridge.call("v2_causal_step",1))
			if not s.get("ok",false) or s.quarter!=i or int(s.grain_err_g)!=0:
				print("FAIL ",aid," ",s.get("error","check conservation"))
				quit(1)
				return
			var n=s.nodes.filter(func(node):return node.id==101)[0]
			var row={"case":aid,"q":i,"digest":s.digest,"grain_err_g":s.grain_err_g,"grain_g":n.grain_g,"corvee":s.polities[0].stage1.corvee,"treasury":s.polities[0].treasury,"routes":s.trade_routes if aid=="trade" else []}
			print("MAP_PATH ",JSON.stringify(row))
	quit()
