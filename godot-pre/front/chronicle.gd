extends RefCounted
## Rebuild the world through the original Rust orders. No native state is deserialized.
const PATH = "user://shanhe-41519.record"
const LIMIT = 180000
var logbook := []

func write(world, date, realm, site, lens, quarter):
	var bytes = world.v4_china_snapshot_bin()
	if bytes.size()!=6928 or logbook.size()>LIMIT:return false
	var f=FileAccess.open(PATH+".new",FileAccess.WRITE)
	if f==null:return false
	f.store_var([41519,date,realm,site,lens,int(quarter),logbook,bytes],false)
	f.flush()
	var ok=f.get_error()==OK
	f.close()
	if not ok:return false
	var dir=DirAccess.open("user://")
	if dir.file_exists(PATH):
		if dir.file_exists(PATH+".bak") and dir.remove(PATH+".bak")!=OK:return false
		if dir.rename(PATH,PATH+".bak")!=OK:return false
	if dir.rename(PATH+".new",PATH)==OK:return true
	if dir.file_exists(PATH+".bak"):dir.rename(PATH+".bak",PATH)
	return false

func restore(path):
	var f=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>16*1024*1024:return {}
	var saved=f.get_var(false)
	f.close()
	if not saved is Array or saved.size()!=8:return {}
	for i in 6:
		if not saved[i] is int:return {}
	if saved[0]!=41519 or saved[1] not in range(6) or saved[2]<1 or saved[2]>16:return {}
	if saved[3]<1001 or saved[3]>1216 or saved[4] not in range(10) or saved[5]<0 or saved[5]>24000:return {}
	if not saved[6] is Array or saved[6].size()>LIMIT or not saved[7] is PackedByteArray:return {}
	var w=ClassDB.instantiate("HtmWorld")
	var result=JSON.parse_string(w.v4_china_open(saved[1]))
	if not result is Dictionary or not result.get("ok",false):return {}
	for record in saved[6]:
		if not record is Array or record.size()!=2 or not record[0] is int or not record[1] is int:return {}
		if record[0]==0 and record[1]>=1 and record[1]<=40:
			result=JSON.parse_string(w.v4_china_step(record[1]))
		elif record[0]>=1001 and record[0]<=1216 and record[1] in range(6):
			result=JSON.parse_string(w.v4_china_order(saved[2],record[0],record[1]))
		else:return {}
		if not result is Dictionary or not result.get("ok",false) or str(result.conservation_err_g)!="0":return {}
	if int(result.quarter)!=saved[5] or w.v4_china_snapshot_bin()!=saved[7]:return {}
	logbook=saved[6]
	return {"engine":w,"state":result,"date":saved[1],"actor":saved[2],"pid":saved[3],"lens":saved[4]}
