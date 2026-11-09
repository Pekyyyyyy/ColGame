extends Node2D
## Drive real dash, knockback and Rapier contacts; no fabricated impact events.
var game: ColGameMatch
var failures: Array[String] = []

func _ready() -> void:
	await run_case(ArenaLayout.ObstacleKind.LOW, false, false)
	await run_case(ArenaLayout.ObstacleKind.LOW, true, false)
	await run_case(ArenaLayout.ObstacleKind.HIGH, false, false)
	await run_case(ArenaLayout.ObstacleKind.LOW, false, true)
	await monster_case(ArenaLayout.ObstacleKind.LOW)
	await monster_case(ArenaLayout.ObstacleKind.HIGH)
	await check_ordinary_contact()
	await replay_flight(true)
	await replay_flight(false)
	await check_launch_tuning()
	if failures.is_empty():
		print("TERRAIN PASS: solid walking/dash, player and monster knockback, blocked far side, airborne restore/replay")
	for detail in failures:
		push_error(detail)
	get_tree().quit(0 if failures.is_empty() else 1)

func setup(kind: int, lethal: bool, blocked_exit: bool, with_monster := false) -> void:
	if game:
		game.free()
	game = ColGameMatch.new()
	game.rules = GameRules.new()
	# Observe the final knockout through landing without a later respawn.
	game.rules.player_lives = 1
	game.rules.zone_enabled = false
	game.rules.environment_enabled = with_monster
	game.rules.rear_hit_required = not lethal
	var layout := ArenaLayout.new()
	layout.player_spawns.assign([Vector2(200, 400), Vector2(258, 400), Vector2(500, 600)])
	if with_monster:
		layout.player_spawns[1] = Vector2(500, 260)
		layout.monster_spawns.assign([Vector2(267, 400)])
		layout.monster_patrol_points.assign([Vector2(267, 540)])
	layout.obstacle_polygons.append(ArenaGeometry.rectangle_polygon(Rect2(284, 320, 40, 160)))
	layout.obstacle_flags.append(kind)
	if blocked_exit:
		layout.obstacle_polygons.append(ArenaGeometry.rectangle_polygon(Rect2(326, 320, 12, 160)))
		layout.obstacle_flags.append(ArenaLayout.ObstacleKind.HIGH)
	var decoded := ArenaLayout.from_data(layout.to_data())
	if decoded == null or decoded.fingerprint() != layout.fingerprint() or decoded.obstacle_flags != layout.obstacle_flags:
		failures.append("Typed geometry lost in layout round trip")
	add_child(game)
	game.build([1, 2, 3], 1, false, decoded)
	# Hold the monster's intent still while the real body receives its dash impulse.
	game.rules.environment_enabled = false
	game.start_tick = 0
	game.world.frame.pickups.clear()
	await get_tree().physics_frame
	await get_tree().physics_frame
	game.actors[1].command.aim = Vector2.LEFT

func step(tick: int) -> void:
	var bodies: Array[Node] = [game.world]
	bodies.append_array(game.actors)
	bodies.append_array(game.monsters)
	ColGamePhysicsDriver.advance_space(bodies, get_world_2d().space, 1.0 / 60, tick)
	game._resolve_contacts(tick)

func check_launch_tuning() -> void:
	var normal := await flat_launch(1.6, 40, 32, false)
	var mild := await flat_launch(1.0, 40, 32, false)
	var braking := await flat_launch(1.6, 80, 32, false)
	var level := await flat_launch(1.6, 40, 0, false)
	var lethal := await flat_launch(1.6, 40, 32, true)
	if normal.x < mild.x * 1.5 or braking.x > normal.x * 0.65:
		failures.append("Transfer and braking did not independently change the flight distance")
	if absf(normal.y - 32) > 0.5 or level.y != 0 or absf(level.x - normal.x) > 0.05 or normal.distance_to(lethal) > 0.1:
		failures.append("Cosmetic height changed physics or a lethal hit lost its launch")

# Returns actual horizontal displacement and maximum artwork height, in world units.
func flat_launch(transfer: float, braking: float, height: float, lethal: bool) -> Vector2:
	await setup(ArenaLayout.ObstacleKind.HIGH, lethal, false)
	game.rules.dash_knockback = transfer
	game.rules.knockback_braking = braking
	game.rules.knockback_height = height
	var victim := game.actors[1]
	for actor in [game.actors[0], victim]:
		actor.direct_state.transform = Transform2D(0, actor.direct_state.transform.origin + Vector2(0, 290))
	game.actors[0].command.aim = Vector2.RIGHT
	game.actors[0].command.dash_sequence = 1
	var origin := Vector2.INF
	var peak := 0.0
	for tick in 150:
		step(tick)
		if victim.knockback_start == tick:
			origin = victim.direct_state.transform.origin
			victim.command.movement = Vector2.LEFT
		peak = maxf(peak, victim.air_lift(tick))
		if origin.is_finite() and tick == victim.knockback_until:
			var dx: float = victim.direct_state.transform.origin.x - origin.x
			if victim.direct_state.linear_velocity.length() > 1 or victim.air_lift(tick) > 0 or (victim.death_tick >= 0) != lethal:
				failures.append("Flight did not land and stop on its scheduled tick")
			print("LAUNCH transfer=", transfer, " braking=", braking, " height=", height, " lethal=", lethal, " distance=", dx, " peak=", peak, " ticks=", tick - victim.knockback_start)
			return Vector2(dx, peak)
	failures.append("Flat-ground fixture missed its launch or landing")
	return Vector2.ZERO

func run_case(kind: int, lethal: bool, blocked_exit: bool) -> void:
	await setup(kind, lethal, blocked_exit)
	game.actors[0].command.dash_sequence = 1
	game.actors[0].command.aim = Vector2.RIGHT
	var victim := game.actors[1]
	var crossed := false
	var wall_hits := 0
	for tick in 120:
		step(tick)
		crossed = crossed or victim.vault_end > tick
		for event in game.events[tick]:
			if event.type == "impact" and event.surface == "wall" and event.actor == victim.actor_id:
				wall_hits += 1
	var point: Vector2 = victim.direct_state.transform.origin
	print("TERRAIN kind=",kind," lethal=",lethal," blocked_exit=",blocked_exit," final=",point," vaulted=",crossed," wall_hits=",wall_hits)
	if victim.impact_tick < 0 or (victim.death_tick >= 0) != lethal:
		failures.append("Fixture did not apply expected dash hit")
	if kind == ArenaLayout.ObstacleKind.LOW and not blocked_exit:
		if not crossed or point.x < 324 + game.rules.body_radius or victim.vault_end != -1 or not game.arena.can_land(point, game.rules.body_radius):
			failures.append("Knocked actor failed to clear the low footprint and land")
	elif crossed or point.x > 284 - game.rules.body_radius + 1:
		failures.append("Knockback crossed a solid wall or an obstructed landing")
	if kind == ArenaLayout.ObstacleKind.HIGH and wall_hits != 1:
		failures.append("High wall did not receive exactly one secondary impact")

func monster_case(kind: int) -> void:
	await setup(kind, false, false, true)
	var monster := game.monsters[0]
	game.actors[0].command.dash_sequence = 1
	game.actors[0].command.aim = Vector2.RIGHT
	var wall_hits := 0
	for tick in 100:
		step(tick)
		for event in game.events[tick]:
			if event.type == "impact" and event.surface == "wall" and event.actor == -100:
				wall_hits += 1
	var x: float = monster.direct_state.transform.origin.x
	print("MONSTER terrain=",kind," final_x=",x," wall_hits=",wall_hits)
	if kind == ArenaLayout.ObstacleKind.LOW and (monster.vault_start < 0 or x < 324 + MonsterActor.BODY_RADIUS or monster.vault_end != -1):
		failures.append("Monster did not vault and land")
	if kind == ArenaLayout.ObstacleKind.HIGH and (monster.vault_start >= 0 or x > 271 or wall_hits != 1):
		failures.append("Monster did not collide with the high wall")

func check_ordinary_contact() -> void:
	await setup(ArenaLayout.ObstacleKind.LOW, false, false)
	var walker := game.actors[1]
	walker.command.movement = Vector2.RIGHT
	walker.command.aim = Vector2.RIGHT
	for tick in 110:
		if tick == 42:
			walker.command.dash_sequence = 1
		step(tick)
	if walker.vault_start >= 0 or walker.direct_state.transform.origin.x > 274 or walker.impact_tick < 42:
		failures.append("Walking or initiating a dash bypassed low ground collision")

func replay_flight(over_obstacle: bool) -> void:
	await setup(ArenaLayout.ObstacleKind.LOW, false, false)
	game.actors[0].command.dash_sequence = 1
	game.actors[0].command.aim = Vector2.RIGHT
	var victim := game.actors[1]
	if not over_obstacle:
		for actor in [game.actors[0], victim]:
			actor.direct_state.transform = Transform2D(0, actor.direct_state.transform.origin + Vector2(0, 290))
	var space := get_world_2d().space
	var manager := StateManager2D.new()
	manager.root_node = game
	game.add_child(manager)
	for tick in 120:
		step(tick)
		var checkpoint := tick == victim.knockback_start
		if over_obstacle:
			checkpoint = victim.vault_end >= 0 and tick == victim.vault_start + 2
		if not checkpoint:
			continue
		var snapshot: Variant = manager.export_state(space, "RustBincode")
		var airborne := {}
		for path in victim.TERRAIN_STATE:
			airborne[path] = victim.get_indexed(NodePath(path))
		var end := victim.vault_end + 2 if over_obstacle else tick + 8
		var reference := _continue_flight(victim, tick + 1, end)
		manager.import_state(space, snapshot)
		for path in airborne:
			victim.set_indexed(NodePath(path), airborne[path])
		var replay := _continue_flight(victim, tick + 1, end)
		for i in reference.size():
			if reference[i].distance_to(replay[i]) > 0.001:
				failures.append("Restoring airborne step %d (vault=%s) changed %s to %s" % [i, over_obstacle, reference[i], replay[i]])
				break
		return
	failures.append("No airborne checkpoint for replay")

func _continue_flight(victim: PlayerActor, first: int, end: int) -> PackedVector3Array:
	var trace := PackedVector3Array()
	for tick in range(first, end + 1):
		victim._physics_rollback_tick(1.0 / 60, tick)
		RapierPhysicsServer2D.space_step(get_world_2d().space, 1.0 / 60)
		RapierPhysicsServer2D.space_flush_queries(get_world_2d().space)
		var point: Vector2 = victim.direct_state.transform.origin
		trace.append(Vector3(point.x, point.y, victim.air_lift(tick)))
	return trace
