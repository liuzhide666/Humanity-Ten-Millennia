extends RefCounted
## Read the authorized V5 shadow docket for one visible pilot site.
## Terrain, stock, population and scientific RNG are never inputs or outputs here.
const Sites := preload("res://view/council_map_projection.gd")
const SITE := "105"
const SCOPE := "RESEARCH_PLANS_NOT_PHYSICAL_CONSTRUCTION"

static func _home_history(packet:Dictionary,q:int) -> Dictionary:
	var history:Variant=packet.get("history")
	if not history is Array:return {}
	var result:Dictionary={}
	for row in history:
		if not row is Dictionary or Sites._integer(row.get("q"))!=q:continue
		if not result.is_empty() or row.get("source")!="FrozenWorldView/quarter":return {}
		var local:Variant=row.get("ledger")
		var council:Variant=row.get("council")
		if not local is Dictionary or local.get("source")!="QuarterObservations.SettlementQuarterView":
			return {}
		if Sites._integer(local.get("settlement"),1)!=105 or Sites._integer(local.get("quarter"))!=q:
			return {}
		if not council is Dictionary or council.get("scope")!=SCOPE:return {}
		result=row
	return result

static func _start_receipt(packet:Dictionary,required:int,at_quarter:int) -> Dictionary:
	var receipts:Variant=packet.get("receipts")
	if not receipts is Array:return {}
	var receipt:Dictionary={}
	for candidate in receipts:
		if not candidate is Dictionary or candidate.get("action")!="irrigation" or candidate.get("status")!="ShadowApplied":continue
		var begin:Variant=Sites._integer(candidate.get("q"),1,at_quarter)
		if begin==null or Sites._integer(candidate.get("id"),1)==null or Sites._integer(candidate.get("submitted_q"),0,begin-1)==null or not receipt.is_empty():
			return {}
		receipt=candidate
	if receipt.is_empty():return {}
	var begin:int=receipt.q
	var start:=_home_history(packet,begin)
	if start.is_empty() or not start.get("decisions") is Array or not start.decisions.has(receipt):return {}
	var review:Variant=start.council.get("active")
	if not review is Dictionary or review.get("kind")!="Irrigation" or Sites._integer(review.get("started_q"),1)!=begin:
		return {}
	if Sites._integer(review.get("work"))!=0 or Sites._integer(review.get("required"),1)!=required:return {}
	return receipt

static func _completed_by_review(packet:Dictionary,recorded:Dictionary,required:int,finished:int,current:int)->bool:
	# V5 advances shadow review by 1, or by 2 with the existing construction
	# priority and labor condition. No work is done in the starting quarter.
	var receipt:=_start_receipt(packet,required,current)
	if receipt.is_empty() or finished-int(receipt.q)<ceili(float(required)/2.0):return false
	var final_row:=_home_history(packet,finished)
	var previous:=_home_history(packet,finished-1)
	var latest:=_home_history(packet,current)
	if final_row.is_empty() or previous.is_empty() or latest.is_empty():return false
	var events:Variant=final_row.get("civic_events")
	if not events is Array or not events.has("ReviewComplete:Irrigation"):return false
	var finished_map:Variant=final_row.council.get("completed")
	var latest_map:Variant=latest.council.get("completed")
	if not finished_map is Dictionary or not latest_map is Dictionary:return false
	if Sites._integer(finished_map.get("Irrigation"),1)!=finished or latest_map!=recorded:return false
	var prior:Variant=previous.council.get("active")
	if not prior is Dictionary or prior.get("kind")!="Irrigation" or Sites._integer(prior.get("started_q"),1)!=int(receipt.q):
		return false
	var work:Variant=Sites._integer(prior.get("work"),0,required-1)
	return work!=null and required-int(work)<=2 and Sites._integer(prior.get("required"),1)==required

static func project(packet:Dictionary) -> Dictionary:
	var site:Dictionary=Sites.single_site_polities(packet).get(SITE,{})
	var q:Variant=Sites._integer(packet.get("quarter"))
	var pid:Variant=Sites._integer(site.get("id"),1)
	var player:Variant=Sites._integer(packet.get("player"),1)
	var polity:Variant=site.get("council")
	var result:Dictionary={"site":SITE,"phase":"unknown","quarter":q,"polity":pid,"owned":false,
		"proposable":false,"reason":"缺少同聚落、同季、可核查的隔离议事记录"}
	if q==null or pid!=5 or player==null or not polity is Dictionary or polity.get("scope")!=SCOPE:
		return result
	result.owned=pid==player
	var closed:Variant=polity.get("completed")
	var active:Variant=polity.get("active")
	var config:Variant=packet.get("parameters")
	var docket:Variant=config.get("docket") if config is Dictionary else null
	if not closed is Dictionary or (active!=null and not active is Dictionary) or not docket is Dictionary:
		return result
	var works:Variant=docket.get("works")
	var durations:Variant=docket.get("duration_work")
	var prices:Variant=docket.get("vote_cost")
	if not works is Array or not durations is Array or not prices is Array: return result
	var slot:int=works.find("irrigation")
	if slot<0 or slot>=durations.size() or slot>=prices.size(): return result
	var required:Variant=Sites._integer(durations[slot],1)
	var fee:Variant=Sites._integer(prices[slot])
	if required==null or fee==null:return result
	result["required"]=required
	result["fee"]=fee
	if closed.has("Irrigation"):
		var reviewed:Variant=Sites._integer(closed.get("Irrigation"),1,q)
		if not result.owned or reviewed==null or (active is Dictionary and active.get("kind")=="Irrigation"):return result
		if not _completed_by_review(packet,closed,required,reviewed,q):return result
		result.merge({"phase":"reviewed","closed_q":reviewed,"work":required,"reason":"水利议案审完。地图仅显示示意，不代表灌水或收成。"},true)
		return result
	if active is Dictionary and active.get("kind")=="Irrigation":
		var started:Variant=Sites._integer(active.get("started_q"),1,q)
		var work:Variant=Sites._integer(active.get("work"),0,required-1)
		if not result.owned or started==null or work==null or Sites._integer(active.get("required"),1)!=required:return result
		if work>2*(q-started):return result
		var receipt:=_start_receipt(packet,required,q)
		var current:=_home_history(packet,q)
		if receipt.is_empty() or int(receipt.q)!=started or current.is_empty() or current.council.get("active")!=active:
			return result
		result.merge({"phase":"reviewing","started_q":started,"work":work,"reason":"同一席正在审查；按季结算，尚无物质变化。"},true)
		return result
	result.merge({"phase":"survey","work":0,"reason":"未立案；画的是拟议地段。"},true)
	if not result.owned:
		result.reason="非本方 S5，只能查看，不可替它提案。"
	elif active!=null:
		result.reason="同一席已有其他计划在审。"
	elif packet.get("paused")!=false:
		result.reason="议事已暂停；先接管。"
	else:
		var outcome:Variant=packet.get("outcome")
		var limit:Variant=Sites._integer(outcome.get("end_q")) if outcome is Dictionary else null
		var effort:Variant=config.get("effort")
		var cap:Variant=Sites._integer(effort.get("cap")) if effort is Dictionary else null
		var regen:Variant=Sites._integer(effort.get("per_quarter")) if effort is Dictionary else null
		var charged:Variant=Sites._integer(site.get("effort"))
		if limit==null or cap==null or regen==null or charged==null:
			result.reason="缺少剩余季或议事成本资料，暂不可提案。"
		elif q>=limit:
			result.reason="本局研究窗口已结束。"
		elif mini(cap,charged+regen)<fee:
			result.reason="下季表决前治理点不足。"
		else:
			result.proposable=true
	return result

static func short_caption(phase:String) -> String:
	return {"survey":"丈量候案","reviewing":"水利在审","reviewed":"水利已审","unknown":"水利未知"}.get(phase,"水利未知")
