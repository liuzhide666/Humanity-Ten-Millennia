extends RefCounted
## Keep the eight original fields readable. New records also cover metadata and
## command history, including orders whose effects are outside HTMV4BIN.
const PATH = "user://shanhe-41519.record"
const AUTO = "user://shanhe-41519-auto.record"
const LIMIT = 180000
const MAX_BYTES = 16*1024*1024
var logbook := []
var verified := {}

func checksum(data):
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return context.finish()

func unpack(path):
	if not FileAccess.file_exists(path):return []
	var f=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()<4 or f.get_length()>MAX_BYTES:return []
	var length=f.get_32()
	if length<1 or length!=f.get_length()-4:return []
	var saved=bytes_to_var(f.get_buffer(length))
	if not saved is Array or saved.size() not in [8,9]:return []
	if saved.size()==9:
		var digest=saved.pop_back()
		if not digest is PackedByteArray or digest!=checksum(var_to_bytes(saved)):return []
	for i in 6:
		if not saved[i] is int:return []
	if saved[0]!=41519 or saved[1] not in range(6) or saved[2]<1 or saved[2]>16:return []
	if saved[3]<1001 or saved[3]>1216 or saved[4] not in range(10) or saved[5]<0 or saved[5]>24000:return []
	if not saved[6] is Array or saved[6].size()>LIMIT or not saved[7] is PackedByteArray or saved[7].size()!=6928:return []
	return saved

func write(world, date, realm, site, lens, quarter, path=PATH):
	var bytes = world.v4_china_snapshot_bin()
	if bytes.size()!=6928 or logbook.size()>LIMIT:return false
	var record=[41519,date,realm,site,lens,int(quarter),logbook,bytes]
	record.append(checksum(var_to_bytes(record)))
	var f=FileAccess.open(path+".new",FileAccess.WRITE)
	if f==null:return false
	f.store_var(record,false)
	f.flush()
	var ok=f.get_error()==OK
	f.close()
	if not ok or unpack(path+".new").is_empty():return false
	var dir=DirAccess.open("user://")
	if dir.file_exists(path):
		# Never evict the last valid backup to rotate an unreadable primary.
		var prior=unpack(path)
		var valid=not prior.is_empty()
		if valid and (path==PATH or checksum(var_to_bytes(prior))!=verified.get(path)):
			valid=not replay(prior).is_empty()
		if valid:
			if dir.file_exists(path+".bak") and dir.remove(path+".bak")!=OK:return false
			if dir.rename(path,path+".bak")!=OK:return false
		elif dir.rename(path,path+".invalid")!=OK:return false
	if dir.rename(path+".new",path)==OK:
		verified[path]=record[8]
		return true
	if dir.file_exists(path+".bak"):dir.rename(path+".bak",path)
	return false

func restore(path):
	var saved=unpack(path)
	if saved.is_empty():return {}
	var result=replay(saved)
	if not result.is_empty():logbook=saved[6]
	return result

func replay(saved):
	var w=ClassDB.instantiate("HtmWorld")
	var result=JSON.parse_string(w.v4_china_open(saved[1]))
	if not result is Dictionary or not result.get("ok",false):return {}
	for record in saved[6]:
		if not record is Array or record.size() not in [2,3] or not record[0] is int or not record[1] is int:return {}
		if record.size()==3:
			if record[0]!=-4 or not record[2] is int or not w.has_method("v4_river_order"):return {}
			result=JSON.parse_string(w.v4_river_order(saved[2],record[1],6,record[2]))
		elif record[0] in [0,-2,-3] and record[1]>=1 and record[1]<=40:
			if result.quarter>=24000:return {}
			if record[0]==-3:
				if not w.has_method("v4_china_step_r3"):return {}
				result=JSON.parse_string(w.v4_china_step_r3(record[1]))
			elif record[0]==-2:
				if not w.has_method("v4_china_step_r2"):return {}
				result=JSON.parse_string(w.v4_china_step_r2(record[1]))
			else:
				result=JSON.parse_string(w.v4_china_step(record[1]))
		elif record[0]>=1001 and record[0]<=1216 and record[1] in range(10,16):
			if not w.has_method("v4_river_order"):return {}
			result=JSON.parse_string(w.v4_river_order(saved[2],record[0],record[1]-10,0))
		elif record[0]>=1001 and record[0]<=1216 and record[1] in range(6):
			result=JSON.parse_string(w.v4_china_order(saved[2],record[0],record[1]))
		else:return {}
		if not result is Dictionary or not result.get("ok",false) or str(result.conservation_err_g)!="0":return {}
	if int(result.quarter)!=saved[5] or w.v4_china_snapshot_bin()!=saved[7]:return {}
	return {"engine":w,"state":result,"date":saved[1],"actor":saved[2],"pid":saved[3],"lens":saved[4]}
