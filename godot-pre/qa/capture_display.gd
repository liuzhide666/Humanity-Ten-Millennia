extends Node
## Optional actual GPU/software-world pixels. No image produced by this QA
## probe is labeled hardware-certified or human capture.

var _vp: Window
var _dir: String
var _adapter: String
var _display: String

func configure(vp: Window,resolution: Vector2i,path: String) -> bool:
	_display=DisplayServer.get_name()
	_adapter=RenderingServer.get_video_adapter_name()
	if _display.to_lower()=="headless" or _adapter.strip_edges().is_empty():
		print("GRAPHICS_BLOCKED ",JSON.stringify({"display":_display,"adapter":_adapter,"reason":"no authenticated window and active GPU/software renderer"}))
		return false
	if not path.is_absolute_path() or not DirAccess.dir_exists_absolute(path):
		print("GRAPHICS_BLOCKED ",JSON.stringify({"reason":"requires pre-created isolated output directory"}))
		return false
	_vp=vp
	_dir=path
	_vp.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	_vp.size=resolution
	print("GRAPHICS_RENDERER ",JSON.stringify({"display":_display,"adapter":_adapter,"software_hint":_adapter.to_lower().contains("llvmpipe")
		or _adapter.to_lower().contains("lavapipe") or _adapter.to_lower().contains("swiftshader") or _adapter.to_lower().contains("software"),
		"requested":str(resolution)}))
	return true

func capture(id: String) -> bool:
	await RenderingServer.frame_post_draw
	var image: Image=_vp.get_texture().get_image()
	if image==null or image.is_empty() or image.get_size()!=Vector2i(_vp.get_visible_rect().size):
		print("CAPTURE_BAD ",id," renderer yielded no same-size actual frame")
		return false
	var colors: Dictionary={}
	for row in range(1,72):
		for col in range(1,128):
			var sample:=image.get_pixel(int(float(image.get_width()*col)/128.0),int(float(image.get_height()*row)/72.0))
			colors[sample.to_html(false)]=true
	if colors.size()<8:
		print("CAPTURE_BAD ",id," almost uniform frame; refused")
		return false
	var file:=_dir.path_join(id+".png")
	if FileAccess.file_exists(file):
		print("CAPTURE_BAD ",id," refuses overwrite")
		return false
	var ok:=image.save_png(file)==OK
	if ok: print("CAPTURE_FRAME ",JSON.stringify({"name":id+".png","size":str(image.get_size()),"sample_color_count":colors.size()}))
	return ok
