extends Node2D
## Tests the layout boundary and real consumers, without prescribing a PCG algorithm.

const EchoPulse = preload("res://scripts/presentation/echo_pulse.gd")

var received: Array[ArenaLayout] = []
var started := 0

func _ready() -> void:
	_check_data()
	await _check_runtime()
	await _check_session()
	print("MAP PASS: resource isolation, wire format, custom geometry/physics/navigation/echo/spawns, generation failure, loading hash/round guard, retry and cleanup")
	get_tree().quit()

func _check_data() -> void:
	var generator := ArenaGenerator.new()
	var settings := {"zone": true}
	var context := ArenaGenerationContext.new(456, 1, 8, settings)
	context.settings.zone = false
	assert(settings.zone, "Generation context mutated room settings")
	var first := generator.generate(context)
	assert(first.validation_error(8).is_empty())
	var data: Dictionary = bytes_to_var(var_to_bytes(first.to_data()))
	var decoded := ArenaLayout.from_data(data)
	assert(decoded != null and decoded.fingerprint() == first.fingerprint(), "Wire round-trip changed layout")
	data.obstacle_rects.clear()
	assert(not decoded.obstacle_rects.is_empty(), "Decoded layout retained wire array aliases")
	first.obstacle_rects.clear()
	assert(generator.generate(context).obstacle_rects.size() == 8, "Generator changed its shared template")
	data.version = 0
	assert(ArenaLayout.from_data(data) == null, "Unsupported format accepted")
	var invalid := ArenaLayout.new()
	assert(not invalid.validation_error(4).is_empty(), "Missing spawn points accepted")
	data = decoded.to_data()
	data.traps = ["invalid"]
	assert(ArenaLayout.from_data(data) == null, "Wrong point type accepted")

func _check_runtime() -> void:
	var layout := ArenaLayout.new()
	layout.bounds = Rect2(100, 200, 640, 480)
	layout.player_spawns = [Vector2(140, 240), Vector2(700, 640), Vector2(700, 240)]
	layout.obstacle_rects = [Rect2(360, 340, 24, 160)]
	layout.platforms = [Rect2(420, 400, 128, 128)]
	layout.traps = [Vector2(220, 500)]
	layout.monster_spawns = [Vector2(600, 300), Vector2(620, 600), Vector2(240, 600)]
	layout.monster_patrol_points = [Vector2(180, 300), Vector2(600, 620)]
	assert(layout.validation_error(2).is_empty())
	var game := ColGameMatch.new()
	game.rules = GameRules.new()
	add_child(game)
	game.build([1, -1], 1, false, layout)
	assert(game.arena.bounds == layout.bounds and game.arena.center == Vector2(420, 440))
	assert(game.actors[0].position == layout.player_spawns[0] and game.actors[1].position == layout.player_spawns[1])
	assert(game.actors[0].facing.is_equal_approx(layout.player_spawns[0].direction_to(game.arena.center)))
	assert(game.monsters.size() == 3 and game.world.frame.monsters.size() == 3)
	assert(game.world.frame.pads.size() == 1 and game.world.frame.traps.size() == 1)
	assert(game.arena.ladder_position(0, 0) == Vector2(484, 360))
	assert(game.actors[1].command.brain != null)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := game.get_world_2d().space
	RapierPhysicsServer2D.space_step(space, 1.0 / 60.0)
	RapierPhysicsServer2D.space_flush_queries(space)
	game.start_tick = 0
	game.actors[1].command.brain.start_tick = 0
	game.actors[1].command.brain.gather(0)
	var wander_goal := game.actors[1].command.brain._goal
	assert(game.actors[1].command.brain.decision == "wander" and wander_goal.distance_to(game.arena.center) < layout.player_spawns[1].distance_to(game.arena.center), "Bot without evidence must wander toward the custom map center")
	var ray := PhysicsRayQueryParameters2D.create(Vector2(320, 400), Vector2(420, 400), 1)
	var hit := game.get_world_2d().direct_space_state.intersect_ray(ray)
	assert(not hit.is_empty() and hit.position.is_equal_approx(Vector2(360, 400)), "Collider ignored generated obstacle")
	assert(not game.arena.has_clear_path(ray.from, ray.to))
	var path := game.arena.find_path(ray.from, ray.to)
	assert(path.size() > 2, "Navigation did not route around generated obstacle")
	for point in path:
		assert(not layout.obstacle_rects[0].grow(game.rules.body_radius).has_point(point))
	var echo: Array = EchoPulse.trace_path(game.get_world_2d().direct_space_state, ray.from, Vector2.RIGHT, 240, 2, [])
	assert(echo.size() >= 2 and echo[0].to.is_equal_approx(Vector2(360, 400)), "Sound ignored generated obstacle")
	game.world._update_monster(game.monsters[0], 1)
	assert(game.world.frame.monsters[0].velocity == Vector2.ZERO, "Opening strong release must suppress wandering")
	game.world._update_monster(game.monsters[0], 480)
	assert(game.world.frame.monsters[0].decision == "wander" and game.world.frame.monsters[0].velocity.length() > 0, "Quiet monster must wander on a custom map during pressure")
	game.actors[0].direct_state.transform = Transform2D(0, game.arena.center)
	game.start_tick = 0
	game.world.collect_deaths(225 * 60)
	assert(game.actors[0].outside_since == -1, "Zone retained fixed center")
	layout.obstacle_rects.clear()
	assert(game.arena.obstacle_rects.size() == 1, "Caller mutated live map")
	remove_child(game)
	game.queue_free()
	await get_tree().process_frame
	layout.monster_spawns.clear()
	layout.monster_patrol_points.clear()
	layout.platforms.clear()
	layout.traps.clear()
	game = ColGameMatch.new()
	add_child(game)
	game.build([1, 2], 2, false, layout)
	var walls := game.arena.get_children().filter(func(child): return child is StaticBody2D)
	assert(walls.size() == 4 and game.monsters.is_empty(), "New map retained previous geometry or monsters")
	assert(game.world.frame.pads.is_empty() and game.world.frame.traps.is_empty())
	remove_child(game)
	game.queue_free()
	await get_tree().process_frame

func _check_session() -> void:
	Session.round_requested.connect(func(_ids, _number, layout): received.append(layout))
	Session.simulation_requested.connect(func(_tick): started += 1)
	Session.simulation_stopped.connect(NetworkTime.stop)
	var generator := ArenaGenerator.new()
	generator.template = null
	Session.map_generator = generator
	Session.map_seed = 987
	Session.start_solo("Map probe")
	Session.start_round()
	assert(Session.phase == "lobby" and received.is_empty(), "Failed generation entered loading")
	generator.template = load("res://resources/maps/prebuilt/default_arena.tres")
	Session.start_round()
	assert(Session.phase == "loading" and received.size() == 1 and Session.round_seed == 987)
	Session.round_loaded(Session.round_id - 1, received[-1].fingerprint())
	assert(Session.phase == "loading" and Session._loaded.is_empty(), "Stale round acknowledgement accepted")
	Session.round_loaded(Session.round_id, "wrong map")
	while Session.phase == "settling":
		await get_tree().process_frame
	assert(Session.phase == "lobby" and started == 0 and Session._layout_hash.is_empty(), "Mismatched map started simulation")
	Session.start_round()
	assert(received.size() == 2)
	Session.round_loaded(Session.round_id, received[-1].fingerprint())
	assert(Session.phase == "playing" and started == 1)
	Session.leave()
	assert(Session._layout_hash.is_empty() and Session._loaded.is_empty() and Session.round_seed == 0)
