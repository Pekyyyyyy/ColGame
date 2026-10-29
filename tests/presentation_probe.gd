extends "res://scripts/main.gd"
## Render real presentation at changing aspect ratios, without running a match.

func _ready() -> void:
	super._ready()
	get_window().mode = Window.MODE_WINDOWED
	var sizes := [Vector2i(960, 540), Vector2i(1920, 1080), Vector2i(1024, 768), Vector2i(1728, 720)]
	for size in sizes:
		get_window().size = size
		await _settle_layout()
		var bounds := ui.panel.get_global_rect()
		assert(ui.root.get_global_rect().encloses(bounds), "Menu clipped after resize")
		assert(bounds.get_center().distance_to(ui.root.size * 0.5) < 2.0, "Menu not centered")
		get_viewport().get_texture().get_image().save_png("res://build/menu-%dx%d.png" % [size.x, size.y])
	game = ColGameMatch.new()
	game.name = "Match"
	add_child(game)
	game.build([1, 2], 1)
	game.actors[0].position = Vector2(780, 430)
	game.actors[0]._view_position = Vector2(780, 430)
	game.actors[0].facing = Vector2.LEFT
	game.actors[1].position = Vector2(780, 290)
	game.actors[1]._view_position = Vector2(780, 290)
	var perception := LocalPerception.new()
	game.add_child(perception)
	perception.initialize(game)
	perception.set_process(false)
	perception.light.position = Vector2(780, 430)
	perception.light.rotation = PI
	await get_tree().physics_frame
	await get_tree().physics_frame
	RapierPhysicsServer2D.space_step(game.get_world_2d().space, 1.0 / 60.0)
	RapierPhysicsServer2D.space_flush_queries(game.get_world_2d().space)
	await _settle_layout()
	var event := {"id": "preview:dash:1", "type": "dash", "actor": 1, "position": Vector2(780, 430), "intensity": 1.0, "tick": 0}
	perception.play_event(event)
	perception.play_event(event)
	assert(perception.waves.size() == 1, "Duplicate sound emitted duplicate rays")
	assert(perception.waves[0].paths.size() == 32)
	perception._advance_echoes(0.42)
	assert(perception.enemy_marks.has(2), "Hidden enemy contact cue was not produced")
	var contact_position: Vector2 = perception.enemy_marks[2].position
	for size in sizes:
		get_window().size = size
		ui.show_room({"phase": "playing"})
		ui.show_status({"alive": 2, "total": 2, "seconds": 120, "dead": false, "cooldown": 1.0})
		perception.queue_redraw()
		await _settle_layout()
		assert(ui.notice_label.get_global_rect().end.y <= ui.root.size.y, "HUD clipped")
		var center := game.get_viewport().get_canvas_transform() * Vector2(640, 360)
		assert(center.distance_to(game.get_viewport_rect().size * 0.5) < 2.0, "Arena not centered")
		get_viewport().get_texture().get_image().save_png("res://build/echo-%dx%d.png" % [size.x, size.y])
	get_window().size = Vector2i(1280, 720)
	await _settle_layout()
	# A mark remains at the contact position when the target moves away.
	game.actors[1].view.position += Vector2(50, 0)
	assert(perception.enemy_marks[2].position == contact_position)
	game.actors[1].view.position -= Vector2(50, 0)
	perception._advance_echoes(0.4)
	assert(perception.enemy_marks.is_empty(), "Enemy echo did not expire")
	# Restart the actual visual pulse for the preview, including timed contact.
	perception.waves.clear()
	perception._next_enemy_mark.clear()
	event.id = "preview:dash:2"
	perception.play_event(event)
	for index in 36:
		perception._advance_echoes(0.05)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/echo-frame-%02d.png" % index)
	_check_density_budget(perception)
	print("PRESENTATION PASS: responsive layout, hidden-enemy contact/expiry, sparse traces and step budget")
	_close_round()
	get_tree().quit()

func _settle_layout() -> void:
	for index in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw

func _check_density_budget(perception: LocalPerception) -> void:
	perception.waves.clear()
	perception._next_step.clear()
	var event := {"id": "density", "type": "step", "actor": 1, "position": Vector2(780, 430), "intensity": 0.45, "tick": 0}
	for id in range(1, 9):
		event.actor = id
		event.id = "density:step:%d" % id
		perception.play_event(event)
	assert(perception.waves.size() == 4)
	assert(perception.waves[0].paths.size() == 16)
	var newest = perception.waves.back()
	event.id = "density:repeated-step"
	perception.play_event(event)
	assert(perception.waves.back() == newest, "Footstep visual rate limit failed")
	assert(perception.seen.has(event.id), "Visual throttling bypassed event deduplication")
	event.type = "dash"
	event.intensity = 1.0
	for id in range(1, 13):
		event.actor = id
		event.id = "density:dash:%d" % id
		perception.play_event(event)
	assert(perception.waves.size() == 8)
	for wave in perception.waves:
		assert(wave.kind == "dash", "Quiet steps displaced strong events")
