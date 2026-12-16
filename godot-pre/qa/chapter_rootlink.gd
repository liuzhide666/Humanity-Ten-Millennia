extends SceneTree
## Run in a fresh temporary QA profile only. The sibling is a newly created decoy.
const Book=preload("res://view/council_archive.gd")
func _initialize()->void:
	if OS.get_environment("HTM_ISOLATED_QA")!="1" or OS.get_name()!="Linux":
		quit(31)
		return
	var home:=DirAccess.open("user://")
	if home==null or home.dir_exists("isolated-council-v5") or home.dir_exists("archive-sibling-qa"):
		quit(32)
		return
	if home.make_dir("archive-sibling-qa")!=OK:
		quit(33)
		return
	if home.create_link(ProjectSettings.globalize_path("user://archive-sibling-qa"),ProjectSettings.globalize_path(Book.ROOT))!=OK or not home.is_link("isolated-council-v5"):
		quit(34)
		return
	var request:={"scenario":"agriculture","seed":147,"player":2,"turns":0,"commands":[]}
	var key=Book.save_request(request,"a".repeat(64))
	var sibling:=DirAccess.open("user://archive-sibling-qa")
	var list:=OptionButton.new()
	Book.populate(list,"")
	var ok:bool=key=="" and sibling.get_directories().is_empty() and list.item_count==0 and Book.read_entry(key).is_empty()
	list.free()
	print("PASS " if ok else "FAIL ","isolated root is a symbolic link; sibling untouched")
	quit(0 if ok else 1)
