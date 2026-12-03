extends Node
var count := 0
var offscreen := SubViewport.new()
var prefix := ""
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	prefix = args[0]
	var source := "res://build/misheard/take.tscn" if prefix == "first" else "res://build/misheard-feature/reversal.tscn"
	if prefix in ["lookout","axe"]: source = "res://build/misheard-feature/"+prefix+".tscn"
	offscreen.size = Vector2i(1920,1080)
	offscreen.size_2d_override = Vector2i(1280,720)
	offscreen.size_2d_override_stretch = true
	offscreen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(offscreen)
	offscreen.add_child(load(source).instantiate())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/misheard-feature/"+prefix))
	RenderingServer.frame_post_draw.connect(capture)
func capture() -> void:
	if not is_instance_valid(offscreen): return
	var img := offscreen.get_texture().get_image()
	if count==0: print("CAPTURE ", img.get_size())
	img.save_jpg("res://build/misheard-feature/%s/%04d.jpg" % [prefix,count],0.96)
	count+=1
