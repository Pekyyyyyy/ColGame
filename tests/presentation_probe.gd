extends "res://scripts/main.gd"
## Render actual pages and gameplay at four aspect ratios, including eight-player results.

func _ready() -> void:
	super._ready()
	get_window().mode = Window.MODE_WINDOWED
	var sizes := [Vector2i(960, 540), Vector2i(1920, 1080), Vector2i(1024, 768), Vector2i(1728, 720)]
	var players: Dictionary = {}
	var scores: Dictionary = {}
	for id in range(1, 9):
		players[id] = {"name": "Player %d" % id, "ready": true, "is_ai": id > 1}
		scores[id] = 0
	var room := {"phase": "lobby", "players": players, "host": true, "offline": true, "local_id": 1, "settings": Session.DEFAULT_SETTINGS}
	for size in sizes:
		get_window().size = size
		for page_name in ["menu", "setup", "room", "result"]:
			match page_name:
				"menu": ui.show_menu()
				"setup": ui.show_setup()
				"room": ui.show_room(room)
				"result": ui.show_result({"survivors": [1], "scores": scores, "elapsed": 60.0, "deaths": {}})
			await _settle_layout()
			var bounds := ui.panel.get_global_rect()
			assert(ui.root.get_global_rect().encloses(bounds), "Page clipped: " + page_name)
			assert(bounds.get_center().distance_to(ui.root.size * 0.5) < 2.0, "Page not centered")
			get_viewport().get_texture().get_image().save_png("res://build/%s-%dx%d.png" % [page_name, size.x, size.y])
	game = ColGameMatch.new()
	game.name = "Match"
	add_child(game)
	game.build([1, 2], 1)
	game.actors[0].position = Vector2(800, 300)
	game.actors[0]._view_position = Vector2(800, 300)
	game.actors[0].facing = Vector2.RIGHT
	game.actors[1].position = Vector2(700, 300)
	game.actors[1]._view_position = Vector2(700, 300)
	var perception := LocalPerception.new()
	game.add_child(perception)
	perception.initialize(game)
	perception.set_process(false)
	perception.light.position = Vector2(800, 300)
	await get_tree().physics_frame
	await get_tree().physics_frame
	RapierPhysicsServer2D.space_step(game.get_world_2d().space, 1.0 / 60.0)
	RapierPhysicsServer2D.space_flush_queries(game.get_world_2d().space)
	await _settle_layout()
	var event := {"id": "preview:charge:1", "type": "charge", "actor": 1, "position": Vector2(800, 300), "intensity": 1.0, "tick": 0}
	perception.play_event(event)
	perception.play_event(event)
	assert(perception.waves.size() == 1, "Duplicate sound emitted duplicate rays")
	assert(perception.waves[0].paths.size() == 128 and perception.waves[0].visual_count == 32)
	perception._advance_echoes(0.20)
	assert(perception.enemy_marks.has(2), "Hidden enemy contact cue was not produced")
	var contact_position: Vector2 = perception.enemy_marks[2].position
	for size in sizes:
		get_window().size = size
		ui.show_room({"phase": "playing", "players": players})
		ui.show_status({"alive": 2, "total": 2, "seconds": 243, "dead": false, "cooldown": 1.0, "zone": "安全区稳定"})
		perception.queue_redraw()
		await _settle_layout()
		assert(ui.notice_label.get_global_rect().end.y <= ui.root.size.y, "HUD clipped")
		var center := game.get_viewport().get_canvas_transform() * Vector2(800, 300)
		assert(center.distance_to(game.get_viewport_rect().size * 0.5) < 2.0, "Camera must follow the observed player")
		get_viewport().get_texture().get_image().save_png("res://build/echo-%dx%d.png" % [size.x, size.y])
	game.actors[1].view.position += Vector2(50, 0)
	assert(perception.enemy_marks[2].position == contact_position, "Contact snapshot tracked hidden movement")
	game.actors[1].view.position -= Vector2(50, 0)
	perception._advance_echoes(0.26)
	assert(not perception.enemy_marks.has(2), "Enemy echo did not expire")
	perception.waves.clear()
	event.id = "preview:charge:2"
	perception.play_event(event)
	perception._advance_echoes(0.20)
	assert(perception.enemy_marks.has(2), "Independent wave was incorrectly rate-limited")
	_check_density_budget(perception)
	perception.waves.clear()
	perception.enemy_marks.clear()
	perception.play_event({"id": "blocked", "type": "charge", "actor": 2, "position": Vector2(920, 300), "intensity": 1.0, "tick": 0})
	perception._advance_echoes(0.67)
	assert(perception.displayed_waves().is_empty() and perception.enemy_marks.is_empty(), "Inaudible remote wave leaked through wall")
	print("PRESENTATION PASS: main/settings/room/eight-player result resize; hidden contact snapshot/expiry/new wave; sparse draw budget independent of detection")
	_close_round()
	get_tree().quit()

func _settle_layout() -> void:
	for index in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw

func _check_density_budget(perception: LocalPerception) -> void:
	perception.waves.clear()
	var event := {"id": "density", "type": "step", "actor": 1, "position": Vector2(800, 300), "intensity": 0.45, "tick": 0}
	for id in range(1, 9):
		event.id = "density:step:%d" % id
		perception.play_event(event)
	assert(perception.waves.size() == 8 and perception.displayed_waves().size() == 4, "Drawing budget must preserve all gameplay waves")
	assert(perception.waves[0].paths.size() == 128 and perception.waves[0].visual_count == 16)
	event.type = "charge"
	event.intensity = 1.0
	for id in range(1, 13):
		event.id = "density:charge:%d" % id
		perception.play_event(event)
	assert(perception.waves.size() == 20 and perception.displayed_waves().size() == 8)
	for wave in perception.displayed_waves():
		assert(wave.kind == "charge", "Quiet steps displaced strong events")
