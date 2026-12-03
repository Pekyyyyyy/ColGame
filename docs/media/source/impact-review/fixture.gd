extends Node2D
const CHAPTER := 120
var frames := 0
var game: ColGameMatch
var label := Label.new()
var seen := 0
func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(960, 540)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(label)
	label.position = Vector2(34, 30)
	label.add_theme_font_size_override("font_size", 30)
func scene_setup(index: int) -> void:
	if game:
		game.free()
	game = ColGameMatch.new()
	game.rules = game.rules.duplicate()
	game.rules.environment_enabled = false
	game.rules.zone_enabled = false
	game.rules.high_points_enabled = false
	game.rules.rear_hit_required = true
	var layout := ArenaLayout.new()
	layout.player_spawns.assign([Vector2(728 if index != 1 else 792, 340), Vector2(824 if index == 2 else 420, 340)])
	if index < 2:
		layout.obstacle_rects.assign([Rect2(830, 120, 22, 520)])
	add_child(game)
	game.build([1,2], index + 1, false, layout)
	game.start_tick = 0
	game.world.frame.pickups.clear()
	game.actors[0].command.aim = Vector2(0.35, 0.937).normalized() if index == 1 else Vector2.RIGHT
	game.actors[1].command.aim = Vector2.LEFT
	var view := LocalPerception.new()
	game.add_child(view)
	view.initialize(game)
	view._predicted_dash = 999 # Isolate impact audio in the A/B recording.
	label.text = ("原版" if "--before" in OS.get_cmdline_user_args() else "调整后") + "   /   " + ["正面撞墙", "擦墙", "撞到角色"][index]
func _physics_process(_delta: float) -> void:
	var local := frames % CHAPTER
	if local == 0:
		if frames == CHAPTER * 3:
			print("PREVIEW: ", seen, " actual contacts")
			get_tree().quit(0 if seen == 3 else 1)
			set_physics_process(false)
			return
		scene_setup(frames / CHAPTER)
	NetworkTime._tick = frames
	if local > 3:
		var bodies: Array[Node] = [game.world]
		bodies.append_array(game.actors)
		if local == 8:
			game.actors[0].command.dash_sequence = 1
		ColGamePhysicsDriver.advance_space(bodies, get_world_2d().space, 1.0/60, frames)
		for actor in game.actors:
			actor._view_position = actor.direct_state.transform.origin
		game._resolve_contacts(frames)
		for cue in game.events.get(frames, []):
			if cue.type == "impact":
				print("contact frame=", frames, " strength=", cue.intensity, " surface=", cue.surface)
				seen += 1
				game._confirm_event(cue)
	frames += 1
