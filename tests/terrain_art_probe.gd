extends Node
## Render real arena geometry offscreen; also run headless for structural checks.
func _ready() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1200, 1200)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	for map_name in ["default_arena", "05-corner-gravel"]:
		var layout := load("res://resources/maps/prebuilt/%s.tres" % map_name) as ArenaLayout
		var before := layout.fingerprint()
		var arena := ColGameArena.new()
		arena.position = Vector2(24, 24) - layout.bounds.position
		arena.configure(layout, true)
		viewport.add_child(arena)
		assert(layout.fingerprint() == before)
		var art := arena.get_node("TerrainArt")
		var ground := art.get_node("Grass/Tiles") as TileMapLayer
		assert(ground.get_used_cells().size() > 0 and not ground.collision_enabled and not ground.navigation_enabled)
		assert(ground.tile_set.get_source_count() == 3)
		assert(art.find_children("Deck*", "", true, false).is_empty(), "Legacy platform tiles overlap the platform illustration")
		assert(art.get_child_count() == 1 + layout.obstacle_rects.size() + layout.obstacle_polygons.size())
		for frame in 3: await get_tree().process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			assert(viewport.get_texture().get_image().save_png("res://build/terrain-%s.png" % map_name) == OK)
		arena.free()
	var disabled := ColGameArena.new()
	disabled.configure(load("res://resources/maps/prebuilt/default_arena.tres"), false)
	viewport.add_child(disabled)
	assert(disabled.get_node("TerrainArt").get_child_count() == 1 + disabled.obstacle_rects.size())
	print("TERRAIN ART PASS: original layout, TileMap layers, polygon masks, platform toggle")
	get_tree().quit()
