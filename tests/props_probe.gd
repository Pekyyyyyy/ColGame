extends Node2D
## Render real prop presentation and check confirmed destruction and HUD transitions.
const Art = preload("res://scripts/presentation/world_prop_art.gd")
var game := ColGameMatch.new()

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	game.rules = GameRules.new()
	game.rules.zone_enabled = false
	var layout := ArenaLayout.new()
	layout.player_spawns.assign([Vector2(380, 460), Vector2(1000, 900)])
	layout.traps.assign([Vector2(460, 460), Vector2(570, 460), Vector2(680, 460), Vector2(790, 460)])
	add_child(game)
	game.build([1, 2], 20, false, layout)
	var world := game.world
	world.props.set_process(false)
	world.frame.pickups.assign([{"kind": Art.CAN, "position": Vector2(400, 350)}, {"kind": Art.BELL, "position": Vector2(500, 350)}])
	world.frame.devices.assign([
		{"kind": Art.CAN, "position": Vector2(600, 350), "velocity": Vector2(160, 0), "next_sound": 48, "expires": -1},
		{"kind": Art.BELL, "position": Vector2(700, 350), "velocity": Vector2.ZERO, "next_sound": 30, "expires": 1200},
	])
	for index in 4:
		world.frame.traps[index] = {"phase": ["idle", "warning", "active", "reset"][index], "until": [0, 24, 12, 300][index]}
	var cue := {"id": "20:item_break:-1000:0", "type": "item_break", "tick": 0, "actor": -1000, "position": Vector2(800, 350), "intensity": 0.25, "item_kind": Art.BELL}
	game._confirm_event(cue)
	game._confirm_event(cue)
	assert(world.props.remnants.size() == 1, "A confirmed destruction created duplicate remnants")
	assert(Art.texture(Art.BELL, &"shake", 0) != Art.texture(Art.BELL, &"shake", 18), "Bell shake did not advance")
	assert(Art.texture(Art.BELL, &"shake", 0).get_size() == Art.texture(Art.BELL, &"shake", 18).get_size(), "Bell animation changed its canvas size")
	var snapshot := world.rollback_state
	var camera := Camera2D.new()
	camera.position = Vector2(600, 400)
	camera.zoom = Vector2.ONE * 2.4
	add_child(camera)
	for entry in [
		[Vector2(400, 350), "响饵罐 · 拾取"], [Vector2(500, 350), "探路铃 · 拾取"],
		[Vector2(600, 350), "响饵罐 · 滚动"], [Vector2(700, 350), "探路铃 · 摇摆"],
		[Vector2(800, 350), "探路铃 · 损坏"], [Vector2(380, 460), "角色比例"],
		[Vector2(460, 460), "陷阱 · 待机"], [Vector2(570, 460), "陷阱 · 预警"],
		[Vector2(680, 460), "陷阱 · 触发"], [Vector2(790, 460), "陷阱 · 冷却"],
	]:
		var label := Label.new()
		label.text = entry[1]
		label.position = entry[0] + Vector2(-38, 30)
		label.size.x = 76
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 8)
		add_child(label)
	await settle()
	get_viewport().get_texture().get_image().save_png("res://build/props-art.png")
	assert(world.rollback_state == snapshot, "Rendering changed rollback item or trap state")
	world.props._process(0.5)
	assert(world.props.remnants.is_empty(), "Broken artwork failed to expire")
	var ui := ColGameUI.new()
	add_child(ui)
	ui.show_room({"phase": "playing", "players": {}})
	for kind in [Art.CAN, Art.BELL, FieldItemRules.Kind.EMPTY]:
		ui.show_status({"alive": 2, "total": 2, "seconds": 243, "dead": false, "cooldown": 1.0, "item_kind": kind, "item_name": FieldItemRules.label(kind)})
		assert(ui.item_icon.visible == (kind != FieldItemRules.Kind.EMPTY), "HUD retained a stale inventory icon")
		assert(ui.item_icon.texture == Art.texture(kind), "HUD did not use the matching item artwork")
		var item_frame := (ui.item_slot.texture as AtlasTexture).atlas.resource_path
		assert(item_frame.ends_with("/E/E1.png" if kind == FieldItemRules.Kind.EMPTY else "/E/E5.png"), "The E slot did not show inventory availability")
		await settle()
		assert(ui.item_icon.get_global_rect().size.y >= 40.0, "HUD item icon is too small to read")
		assert(ui.item_caption.visible == (kind == FieldItemRules.Kind.EMPTY), "Item caption was not replaced by the held-item icon")
		assert(ui.item_caption.get_node("InteractionCaption").is_visible_in_tree() == (kind == FieldItemRules.Kind.EMPTY), "Interaction caption overlapped the held-item icon")
		if kind == Art.BELL:
			get_viewport().get_texture().get_image().save_png("res://build/props-hud.png")
	for stage in 5:
		var progress := stage / 4.0
		ui.show_status({"cooldown": progress, "item_kind": Art.BELL, "item_progress": progress})
		assert((ui.item_slot.texture as AtlasTexture).atlas.resource_path.ends_with("/E/E%d.png" % (stage + 1)), "The E slot skipped a preparation frame")
		assert((ui.dash_slot.texture as AtlasTexture).atlas.resource_path.ends_with("/Space/S%d.png" % (stage + 1)), "The Space slot skipped a cooldown frame")
	print("PROPS PASS: authored artwork/state gallery, stable bell frames, confirmed destruction, cosmetic snapshot isolation, HUD inventory")
	get_tree().quit()

func settle() -> void:
	for index in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
