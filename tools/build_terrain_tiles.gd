extends SceneTree
## Run with --headless --path ColGame --script res://tools/build_terrain_tiles.gd
## Original artwork stays untouched. Mirrored sheets have matching outer edges.
const OUTPUT := "res://assets/terrain/"

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	var grass_only := "--grass-only" in OS.get_cmdline_user_args()
	for pair in [["草地（新）", "grass"], ["石头墙", "stone"], ["高塔地板", "wood"]]:
		if grass_only and pair[1] != "grass":
			continue
		var source := Image.load_from_file("res://assets/Arts/场景/%s.png" % pair[0])
		if source == null:
			push_error("Missing terrain source: " + pair[0])
			quit(1)
			return
		source.convert(Image.FORMAT_RGBA8)
		source.resize(128, 128, Image.INTERPOLATE_LANCZOS)
		var sheet := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		for y in 2:
			for x in 2:
				var piece := source.duplicate() as Image
				if x == 1: piece.flip_x()
				if y == 1: piece.flip_y()
				sheet.blit_rect(piece, Rect2i(0, 0, 128, 128), Vector2i(x, y) * 128)
		assert(sheet.save_png(OUTPUT + pair[1] + ".png") == OK)
	if grass_only:
		print("Grass TileMap sheet prepared")
		quit()
		return
	var tower := Image.load_from_file("res://assets/Arts/场景/高塔.png")
	# The isolated rear ladder above the deck; discard the large transparent margins.
	var size := Vector2(tower.get_size())
	var ladder := tower.get_region(Rect2i(Vector2i(size * Vector2(0.385, 0.046)), Vector2i(size * Vector2(0.23, 0.14))))
	ladder.resize(48, 32, Image.INTERPOLATE_LANCZOS)
	assert(ladder.save_png(OUTPUT + "ladder.png") == OK)
	print("Terrain PNG sheets prepared")
	quit()
