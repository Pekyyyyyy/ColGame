extends Node2D
## Repeatable CPU workload, not a frame-rate claim: four participants, two live bots, prebuilt geometry,
## all sound contacts retained, physics and one extra world rollback per tick.

func _ready() -> void:
	var library: MapLibraryGenerator = load("res://resources/maps/map_library_generator.tres").duplicate(true)
	var layout: ArenaLayout
	var fixture := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--layout-file="):
			fixture = argument.trim_prefix("--layout-file=")
	if not fixture.is_empty() and FileAccess.file_exists(fixture):
		layout = ArenaLayout.from_data(bytes_to_var(FileAccess.get_file_as_bytes(fixture)))
	else:
		layout = library.generate(ArenaGenerationContext.new(20261030, 1, 8, Session.DEFAULT_SETTINGS))
		if not fixture.is_empty() and layout != null:
			var file := FileAccess.open(fixture, FileAccess.WRITE)
			file.store_buffer(var_to_bytes(layout.to_data()))
	assert(layout != null)
	var game := ColGameMatch.new()
	game.rules = load("res://resources/default_rules.tres").duplicate(true)
	add_child(game)
	game.build([2, 3, -1, -2], 1, false, layout)
	game.start_tick = -480
	for actor in game.actors:
		if actor.command.brain:
			actor.command.brain.start_tick = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	var timings := {"input": [], "world": [], "physics": [], "snapshot": [], "total": []}
	for tick in 900:
		var started := Time.get_ticks_usec()
		for actor in game.actors:
			if actor.command.brain:
				actor.command.movement = actor.command.brain.gather(tick)
				actor.command.aim = actor.command.brain.aim
		var input_end := Time.get_ticks_usec()
		var before := game.world.frame.duplicate(true)
		game.world._physics_rollback_tick(1.0 / 60, tick)
		game.world.frame = before
		game.world._physics_rollback_tick(1.0 / 60, tick)
		var world_end := Time.get_ticks_usec()
		for actor in game.actors:
			actor._physics_rollback_tick(1.0 / 60, tick)
		for monster in game.monsters:
			monster._physics_rollback_tick(1.0 / 60, tick)
		RapierPhysicsServer2D.space_step(get_world_2d().space, 1.0 / 60)
		RapierPhysicsServer2D.space_flush_queries(get_world_2d().space)
		# Keep every participant active and generate a reproducible busy sound load.
		if tick % 48 == 0:
			for actor in game.actors:
				game.world.emit_sound("charge", tick, actor.actor_id, actor.direct_state.transform.origin, 1.0, tick + 10000)
		for event in game.world.pending_events:
			game.sound_event.emit(event)
		var physics_end := Time.get_ticks_usec()
		var snapshot: PackedByteArray = game.world.rollback_state
		assert(not snapshot.is_empty())
		var snapshot_end := Time.get_ticks_usec()
		if tick >= 60:
			timings.input.append(input_end - started)
			timings.world.append(world_end - input_end)
			timings.physics.append(physics_end - world_end)
			timings.snapshot.append(snapshot_end - physics_end)
			timings.total.append(snapshot_end - started)
	var result := {}
	for section in timings:
		var values: Array = timings[section]
		values.sort()
		var total := 0.0
		for value in values:
			total += value
		result[section] = {"mean_ms": snappedf(total / values.size() / 1000.0, 0.001), "p95_ms": values[int(values.size() * 0.95)] / 1000.0, "max_ms": values.back() / 1000.0}
	result["layout"] = layout.fingerprint()
	result["path_queries"] = game.arena.path_queries
	result["path_cache_hits"] = game.arena.path_cache_hits
	result["wave_steps"] = game.bot_acoustics.wave_steps
	print("PERFORMANCE PASS: ", JSON.stringify(result))
	game.free()
	get_tree().quit()
