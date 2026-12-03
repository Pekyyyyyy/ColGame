extends Node2D

const SHOT := 124
var frame := 0
var game: ColGameMatch
var label := Label.new()
var stats := Label.new()
var launch_x := 0.0
var impacts := 0

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280,720)
	RenderingServer.set_default_clear_color(Color("17242e"))
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(label)
	ui.add_child(stats)
	label.position = Vector2(40, 28)
	label.add_theme_font_size_override("font_size", 26)
	stats.position = Vector2(40, 68)
	stats.add_theme_color_override("font_color", Color("99ddce"))
	stats.add_theme_font_size_override("font_size", 21)

func setup(multiplier: float) -> void:
	if game:
		game.free()
	game = ColGameMatch.new()
	game.rules = game.rules.duplicate()
	game.rules.environment_enabled = false
	game.rules.zone_enabled = false
	game.rules.rear_hit_required = true
	game.rules.dash_knockback = multiplier
	var layout := ArenaLayout.new()
	layout.player_spawns.assign([Vector2(210, 490), Vector2(294, 490)])
	add_child(game)
	game.build([1, 2], frame + 1, false, layout)
	game.world.frame.pickups.clear()
	game.start_tick = frame
	game.actors[0].command.aim = Vector2.RIGHT
	game.actors[1].command.aim = Vector2.LEFT
	var view := LocalPerception.new()
	game.add_child(view)
	view.initialize(game)
	view.set_process(false)
	view._predicted_dash = 99
	for child in view.get_children():
		if child is CanvasModulate:
			child.visible = false
	view.light.enabled = false
	var camera := Camera2D.new()
	game.add_child(camera)
	camera.position = Vector2(310, 477)
	camera.zoom = Vector2.ONE * 3.4
	camera.make_current()
	camera.force_update_scroll()
	view.listener.position = camera.position
	label.text = "平地正撞    /    击退倍率  %.1f" % multiplier
	stats.text = "滑行减速度 40 米/秒²    ·    腾空高度 1 米"
	launch_x = 0

func _physics_process(_delta: float) -> void:
	if frame == SHOT * 2:
		print("Measured comparison: ", impacts, " real dash contacts")
		get_tree().quit(0 if impacts == 2 else 1)
		set_physics_process(false)
		return
	var local_tick := frame % SHOT
	if local_tick == 0:
		setup(1.0 if frame == 0 else 1.6)
	NetworkTime._tick = frame
	if local_tick > 3:
		if local_tick == 10:
			game.actors[0].command.dash_sequence = 1
		var bodies: Array[Node] = [game.world]
		bodies.append_array(game.actors)
		ColGamePhysicsDriver.advance_space(bodies, get_world_2d().space, 1.0/60.0, frame)
		game._resolve_contacts(frame)
		for actor in game.actors:
			actor._view_position = actor.direct_state.transform.origin
		var v := game.actors[1]
		for event in game.events[frame]:
			if event.type == "impact":
				game._confirm_event(event)
				launch_x = v._view_position.x
				impacts += 1
		if launch_x != 0:
			stats.text = "滑行减速度 40 米/秒²    ·    击飞距离 %.2f 米" % ((v._view_position.x - launch_x) / 32)
	frame += 1
	if frame == 199:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/launch-scene.png")
