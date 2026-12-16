extends RefCounted
## Immutable player-request notes, not SAVE V2. No snapshot, path or native state is imported.
## Restore means reproducing the run from scratch and matching the result hash in the caller.
const ROOT:="user://isolated-council-v5"
const Cases:=preload("res://view/river_cases.gd")
const LIMIT:=196608
const PROTOCOL:="HTM-PROTO-REPLAY-V5-ISOLATED"

static func local_shelf()->bool:
	var parent:=DirAccess.open("user://")
	return parent!=null and not parent.is_link("isolated-council-v5")

static func valid_id(key:String)->bool:
	return key.length()==64 and key.is_valid_hex_number(false) and key==key.to_lower() and not key.contains("-") and not key.contains("+")

static func path_for(key:String)->String:
	return ROOT.path_join(key).path_join("request.json") if valid_id(key) else ""

static func scalar(value:Variant,lo:int,hi:int)->bool:
	return typeof(value) in [TYPE_FLOAT,TYPE_INT] and value>=lo and value<=hi and int(value)==value

static func normalize(raw:Variant)->Dictionary:
	if not raw is Dictionary or not raw.get("scenario") is String:return {}
	var study:=Cases.case_for(raw.scenario)
	if study.is_empty():return {}
	if not scalar(raw.get("player"),1,6) or not scalar(raw.get("turns"),study.start,study.end) or not scalar(raw.get("seed"),0,4294967295):return {}
	if study.has("seed") and (raw.seed!=study.seed or raw.player!=study.player):return {}
	if not raw.get("commands") is Array or raw.commands.size()>512:return {}
	var commands:=[]
	for item in raw.commands:
		if not item is Dictionary or not item.get("action") is String or item.action.length()>40 or not item.action.is_valid_ascii_identifier(): return {}
		if not scalar(item.get("q"),1,int(raw.turns)):return {}
		if item.action=="takeover_now":
			if not scalar(item.get("submitted_q"),int(item.q),int(item.q)) or item.get("value")!=1:return {}
		elif not scalar(item.get("submitted_q"),study.start,int(item.q)-1):return {}
		if not scalar(item.get("command_id"),1,9007199254740991) or not scalar(item.get("value"),-10000,10000):return {}
		var v:={"action":item.action,"command_id":int(item.command_id),"q":int(item.q),"submitted_q":int(item.submitted_q),"value":int(item.value)}
		for k in ["destination","threshold_bps","situation_id"]:
			if item.has(k):
				if not scalar(item[k],0,10000):return {}
				v[k]=int(item[k])
		if v.size()!=item.size():return {}
		commands.append(v)
	return {"player":int(raw.player),"scenario":raw.scenario,"turns":int(raw.turns),"seed":int(raw.seed),"commands":commands}

static func read_entry(key:String)->Dictionary:
	if not local_shelf():return {}
	var path:=path_for(key)
	var shelf:=DirAccess.open(ROOT)
	if shelf==null or path.is_empty() or shelf.is_link(key):return {}
	var slot:=DirAccess.open(ROOT.path_join(key))
	if slot==null or slot.is_link("request.json") or not FileAccess.file_exists(path):return {}
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()>LIMIT:return {}
	var data:=file.get_as_text()
	if data.sha256_text()!=key:return {}
	var parser:=JSON.new()
	if parser.parse(data)!=OK or not parser.data is Dictionary:return {}
	var record:Dictionary=parser.data
	if record.get("protocol")!=PROTOCOL or not record.get("expected") is String or not valid_id(record.expected):return {}
	var trial:=normalize(record.get("request"))
	if trial.is_empty():return {}
	return {"expected":record.expected,"trial":trial,"time":file.get_modified_time(path)}

static func save_request(req:Dictionary,hash_value:String)->String:
	var trial:=normalize(req)
	if trial.is_empty() or not valid_id(hash_value):return ""
	var body:=JSON.stringify({"request":trial,"protocol":PROTOCOL,"expected":hash_value})
	if body.to_utf8_buffer().size()>LIMIT:return ""
	var key:=body.sha256_text()
	if not local_shelf() or DirAccess.make_dir_recursive_absolute(ROOT)!=OK or not local_shelf():return ""
	var dir:=DirAccess.open(ROOT)
	if not dir:return ""
	# Unique directory is the write lock. Never replace a failed, partial or existing file.
	if dir.make_dir(key)==OK:
		if not local_shelf() or dir.is_link(key):return ""
		var file:=FileAccess.open(path_for(key),FileAccess.WRITE)
		if not file:return ""
		file.store_string(body)
		file.flush()
		var ok:=file.get_error()==OK
		file.close()
		if not ok:return ""
	return key if read_entry(key).get("expected")==hash_value else ""

static func populate(list:OptionButton,focus_key:String)->void:
	list.clear()
	list.disabled=true
	if not local_shelf():return
	var parent:=DirAccess.open(ROOT)
	if parent:
		var entries:=[]
		for key in parent.get_directories():
			var data:=read_entry(key)
			if not data.is_empty():
				data.key=key
				entries.append(data)
		entries.sort_custom(func(a,b):return a.time>b.time if a.time!=b.time else a.key<b.key)
		for data in entries:
			var i:=list.item_count
			var req:Dictionary=data.trial
			list.add_item("%s · S%d · %d 季 · %s"%[Cases.case_for(req.scenario).label,req.player,req.turns,data.expected.left(6)])
			list.set_item_metadata(i,data.key)
			list.set_item_tooltip(i,"从原始命令重演。种子 %d；结果 %s"%[req.seed,data.expected])
			if data.key==focus_key:list.select(i)
	list.disabled=list.item_count==0
