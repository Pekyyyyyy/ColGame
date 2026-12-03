extends Node2D
## Drive the real AI and damage simulation alongside the monster's animated view.
var game := ColGameMatch.new()
var monster: MonsterActor
var tick := 0
var running := false
var walk_frames: Dictionary = {}
var poses: Dictionary = {}
var warning_start := -1
var caption := Label.new()

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	var layout := ArenaLayout.new()
	layout.player_spawns.assign([Vector2(680, 520), Vector2(940, 850)])
	layout.monster_spawns.assign([Vector2(500, 520)])
	layout.monster_patrol_points.assign([Vector2(800, 520)])
	game.rules = GameRules.new()
	game.rules.zone_enabled = false
	add_child(game)
	game.build([1, 2], 1, false, layout, {1:{"character":3}})
	game.start_tick = -480
	game.world.frame.pickups.clear()
	monster = game.monsters[0]
	var camera := Camera2D.new()
	add_child(camera)
	camera.position = Vector2(590, 495)
	camera.zoom = Vector2.ONE * 4
	camera.make_current()
	var overlay := CanvasLayer.new()
	add_child(overlay)
	overlay.add_child(caption)
	caption.hide()
	caption.position = Vector2(36, 30)
	caption.add_theme_font_size_override("font_size", 26)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var target := game.actors[0]
	target.command.aim = Vector2.LEFT
	MonsterStrategy.hear(game.world.frame.monsters[0], {"type": "charge", "actor": target.actor_id,
		"position": target.position, "tick": 0}, 180, 0)
	running = true

func _physics_process(_delta: float) -> void:
	if not running:
		return
	NetworkTime._tick = tick
	var target := game.actors[0]
	target.command.movement = Vector2.LEFT * 0.5 if target.direct_state.transform.origin.distance_to(monster.direct_state.transform.origin) > 34 else Vector2.ZERO
	var bodies: Array[Node] = [game.world]
	bodies.append_array(game.actors)
	bodies.append(monster)
	ColGamePhysicsDriver.advance_space(bodies, get_world_2d().space, 1.0 / 60.0, tick)
	game._resolve_contacts(tick)
	for actor in game.actors:
		actor._view_position = actor.direct_state.transform.origin
	for event in game.events[tick]:
		if event.type == "death":
			game._confirm_event(event)
	monster._process(0)
	var mind: Dictionary = game.world.frame.monsters[0]
	var art := monster.sprite
	match mind.phase:
		"warning":
			if warning_start < 0:
				warning_start = tick
			assert(art.animation == &"attack" and art.frame <= 2 and target.death_tick < 0)
			poses[art.frame] = true
			caption.text = "举斧预警"
		"attack":
			assert(art.animation == &"attack" and art.frame == 3 and target.death_tick == warning_start + MonsterStrategy.WARNING_TICKS)
			poses[art.frame] = true
			caption.text = "挥斧"
		"recover":
			assert(art.animation == &"attack" and art.frame == 4)
			poses[art.frame] = true
			caption.text = "收招"
		_:
			if art.animation == &"move":
				walk_frames[art.frame] = true
			caption.text = "追踪" if art.animation == &"move" else "待机"
	if poses.has(4) and not MonsterStrategy.committed(mind):
		assert(walk_frames.size() == 4 and poses.size() == 5, "The actual chase or attack skipped authored poses")
		_check_replay_and_lift()
		print("MONSTER ANIMATION PASS: walk cycle, windup, hit frame, recovery, facing, rewind and airborne pose")
		get_tree().quit()
		running = false
	elif tick > 480:
		push_error("Monster did not complete the attack")
		get_tree().quit(1)
	tick += 1

func _check_replay_and_lift() -> void:
	var state_before := game.world.rollback_state
	var art := monster.sprite
	var saved := {"phase": "warning", "velocity": Vector2.ZERO, "direction": Vector2.LEFT, "until": 48}
	art.present(saved, 35, Vector2.ZERO, false, 0, Vector2.ZERO)
	assert(art.frame == 2 and art.flip_h)
	art.present(saved, 0, Vector2.ZERO, false, 0, Vector2.ZERO)
	assert(art.frame == 0, "Rewind retained a future pose")
	saved.phase = "wander"
	art.present(saved, 0, Vector2.ZERO, false, 0, Vector2.ZERO)
	assert(art.animation == &"base" and art.flip_h)
	saved.velocity = Vector2.RIGHT * 80
	art.present(saved, 10, Vector2.RIGHT * 80, true, 18, Vector2.RIGHT)
	assert(art.animation == &"base" and art.position == Vector2.UP * 18)
	art.present(saved, 10, Vector2.RIGHT * 80, false, 0, Vector2.ZERO)
	assert(art.animation == &"move" and not art.flip_h and art.position == Vector2.ZERO)
	assert(game.world.rollback_state == state_before, "Presentation mutated the simulated world")
