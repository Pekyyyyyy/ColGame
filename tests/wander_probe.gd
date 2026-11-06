extends "res://tests/ai_probe.gd"
## Real Beehave priority/physics checks plus deterministic destination sampling.

func _ready() -> void:
	game = ColGameMatch.new()
	game.rules = GameRules.new()
	add_child(game)
	game.build([1, 2, 3, 4, 5, 6, 7, 8], 1)
	game.start_tick = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check_bot_wander()
	_check_wander_interrupts()
	_check_monster_wander()
	_check_sampling()
	game.free()
	print("WANDER PASS: ", checks, " assertions; center bias/randomness/physics/preemption/PCG/clearance/retry/rollback")
	get_tree().quit()

func _check_bot_wander() -> void:
	fresh()
	game.actors[1].death_tick = 0
	var actor := game.actors[0]
	var origin := Vector2(128, 128)
	place(actor, origin)
	var brain := brain_for(actor)
	var movement := brain.gather(0)
	var goal := brain._goal
	verify(brain.decision == "wander" and movement.length() > 0.9, "Quiet bot still waits or spins in place")
	verify(goal.distance_to(game.arena.center) < origin.distance_to(game.arena.center), "First quiet route does not favor the center")
	var queries := game.arena.path_queries
	for now in range(1, 41):
		brain.gather(now)
		verify(brain._goal == goal, "Quiet bot resampled its route before arrival")
	var facing := brain.aim
	brain.gather(42)
	verify(brain.aim.is_equal_approx(facing), "Quiet bot continuously rotates while following a fixed goal")
	verify(game.arena.path_queries - queries <= 1, "Quiet bot repeatedly recomputes destination paths")
	for now in range(43, 403):
		actor.command.movement = brain.gather(now)
		actor.command.aim = brain.aim
		step(now)
	var final: Vector2 = actor.direct_state.transform.origin
	verify(final.distance_to(origin) > 128 and final.distance_to(game.arena.center) < origin.distance_to(game.arena.center) - 128, "Quiet bot commands did not produce real inward movement")
	verify(game.arena.can_land(final, actor.rules.body_radius), "Wandering bot ended inside static geometry")

func _check_wander_interrupts() -> void:
	fresh()
	var actor := game.actors[0]
	var enemy := game.actors[1]
	place(enemy, Vector2(100, 100))
	var brain := brain_for(actor)
	brain.gather(0)
	verify(brain.decision == "wander", "Fixture did not enter wandering")
	place(enemy, Vector2(610, 520))
	brain.gather(6)
	verify(not brain.perception.target.is_empty() and brain.decision not in ["wander", "wander_wait"], "Visible enemy failed to interrupt wandering")
	fresh()
	place(enemy, Vector2(100, 100))
	brain = brain_for(actor)
	brain.gather(0)
	brain.hear({"id": "wander:step:2:0", "type": "step", "actor": 2, "tick": 0, "position": Vector2(400, 520), "intensity": 0.45})
	for now in range(1, 25):
		brain.gather(now)
	verify(brain.perception.memories.has(2) and brain.decision == "investigate", "Arrived sound failed to interrupt wandering")
	game.rules.zone_enabled = true
	place(actor, Vector2(1024, 1024))
	brain.gather(9000)
	verify(brain.decision == "return_to_zone", "Wandering suppressed urgent zone evacuation")
	fresh()
	enemy.death_tick = 0
	place(actor, Vector2(128, 128))
	brain = brain_for(actor)
	for now in range(0, 127):
		brain.gather(now) # Deliberately keep the real body immobile.
	verify(brain.decision == "regroup", "A blocked wander route bypassed bounded stuck recovery")

func _check_monster_wander() -> void:
	_quiet_monsters()
	game.start_tick = -480
	var monster := game.monsters[0]
	var origin := Vector2(128, 128)
	monster.direct_state.transform = Transform2D(0, origin)
	game.world.frame.monsters[0] = MonsterStrategy.initial(origin)
	var saved := game.world.rollback_state
	game.world._update_monster(monster, 0)
	game.world._update_monster(monster, 6)
	var expected := game.world.rollback_state
	var mind: Dictionary = game.world.frame.monsters[0]
	verify(mind.decision == "wander" and mind.velocity.length() > 0 and mind.velocity.length() <= 64.01, "Quiet monster did not wander at its capped speed")
	verify(mind.goal.distance_to(game.arena.center) < origin.distance_to(game.arena.center), "Monster wander does not favor the center")
	game.world.rollback_state = saved
	game.world._update_monster(monster, 0)
	game.world._update_monster(monster, 6)
	verify(game.world.rollback_state == expected, "Restoring a snapshot changed random wander destinations")
	for now in range(7, 367):
		step(now)
	mind = game.world.frame.monsters[0]
	verify(monster.direct_state.transform.origin.distance_to(game.arena.center) < origin.distance_to(game.arena.center) - 96, "Monster wandering did not produce real inward movement")
	verify(mind.wander.serial > 1, "Monster never selected another destination after moving")
	_quiet_monsters()
	game.start_tick = -480
	mind = game.world.frame.monsters[0]
	game.world._update_monster(monster, 366)
	MonsterStrategy.hear(mind, _monster_sound(367, Vector2(700, 520)), 100, 367)
	game.world._update_monster(monster, 367)
	verify(mind.phase == "investigate" and mind.target_id == 2 and mind.wander.until == -1, "Sound did not preempt and invalidate monster wander")
	MonsterStrategy.pause(mind, 368)
	MonsterStrategy.hear(mind, _monster_sound(369), 100, 369)
	game.world._update_monster(monster, 369)
	verify(mind.velocity == Vector2.ZERO and mind.decision == "stop_pursuit", "Wander bypassed monster stop-pursuit")
	_quiet_monsters()
	game.world._update_monster(monster, 0)
	verify(game.world.frame.monsters[0].velocity == Vector2.ZERO, "Wander bypassed strong release")
	game.world._update_monster(monster, 240)
	verify(game.world.frame.monsters[0].decision == "wander" and game.world.frame.monsters[0].velocity.length() <= 51.21, "Calm wandering ignored the movement limit")
	game.world._update_monster(monster, 1920)
	verify(game.world.frame.monsters[0].velocity == Vector2.ZERO, "Wander bypassed the unload phase")
	game.rules.zone_enabled = true
	game.start_tick = -225 * 60
	game.world._update_monster(monster, 1921)
	verify(game.world.frame.monsters[0].decision == "endgame_wait" and game.world.frame.monsters[0].velocity == Vector2.ZERO, "Wander bypassed the final zone stop")

func _check_sampling() -> void:
	var arena := ColGameArena.new()
	var layout := ArenaLayout.new()
	arena.configure(layout, true)
	arena.prepare_navigation(14)
	var rules := GameRules.new()
	rules.zone_enabled = false
	var origin := Vector2(128, 128)
	var unique: Dictionary = {}
	var inward := 0
	for seed in 64:
		var state := AIWander.initial(origin)
		var goal := AIWander.update(state, arena, origin, rules, 0, 0, seed * 8191, 14)
		unique[goal] = true
		inward += int(goal.distance_to(arena.center) < origin.distance_to(arena.center) - 32)
	verify(inward >= 60 and unique.size() >= 48, "Wander lacks inward bias or individual random variation")
	var blocked := AIWander.initial(origin)
	for now in range(60):
		AIWander.update(blocked, arena, origin, rules, now, now, 1, 14, PackedVector2Array([origin]))
	verify(blocked.waiting and blocked.serial == 1, "No-route fallback retried expensive sampling every tick")
	rules.zone_enabled = true
	for seed in 16:
		var state := AIWander.initial(arena.center)
		var goal := AIWander.update(state, arena, arena.center, rules, 210 * 60, 0, seed, 14)
		verify(goal.distance_to(arena.center) <= rules.safe_radius(210 * 60 + AIWander.LEG_TICKS), "A wander goal crosses the predicted shrinking circle")
	rules.zone_enabled = false
	var library: MapLibraryGenerator = load("res://resources/maps/map_library_generator.tres")
	var routes := 0
	for map_index in library.map_paths.size():
		layout = load(library.map_paths[map_index]) as ArenaLayout
		verify(layout != null and layout.validation_error(8).is_empty(), "Wander map fixture is invalid")
		arena.configure(layout, true)
		arena.prepare_navigation(14)
		for index in layout.player_spawns.size():
			origin = layout.player_spawns[index]
			var state := AIWander.initial(origin)
			var goal := AIWander.update(state, arena, origin, rules, 0, 0, map_index * 104729 + index * 8191, 14)
			verify(not state.waiting, "Prebuilt map spawn failed to find any wander route")
			var path := PackedVector2Array([origin, goal]) if arena.has_clear_path(origin, goal, 16) else arena.find_path(origin, goal)
			var from := origin
			for point in path:
				verify(arena.has_clear_path(from, point, 16), "Wander route cuts through a rock, wall or platform")
				from = point
			routes += 1
	print("WANDER MAPS: ", routes, " routes over ", library.map_paths.size(), " prebuilt maps")
	arena.free()
