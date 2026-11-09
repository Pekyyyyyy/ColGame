extends "res://tests/gameplay_probe.gd"
## Real Rapier motion, including layer transitions and full-space restore.

func _ready() -> void:
	game = ColGameMatch.new()
	game.rules = GameRules.new()
	add_child(game)
	game.build([1, 2, 3, 4, 5, 6, 7, 8], 1)
	game.start_tick = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check_solid_base()
	_check_ladders_against_base()
	_check_ladder_motion()
	_check_interrupted_climb()
	_check_personal_cooldowns()
	_check_climber_hits()
	await _check_replay()
	await _preview()
	game.free()
	await _check_landing_geometry()
	print("PLATFORM PASS: ", checks, " assertions; physical base/rim/both ladders/interruption/hits/landing geometry/full-space replay")
	get_tree().quit()

func _check_solid_base() -> void:
	reset()
	var actor := game.actors[0]
	var platform := game.arena.platforms[0]
	place(actor, game.arena.ladder_position(0, 0) - Vector2(0, 70))
	actor.command.movement = Vector2.DOWN
	for tick in 200: step(tick)
	verify(actor.direct_state.transform.origin.y <= platform.position.y - game.rules.body_radius + 0.5, "Ground walking penetrated the platform base")
	verify(not game.arena.has_clear_path(platform.get_center() - Vector2(0, 150), platform.get_center() + Vector2(0, 150)), "Ground route crosses a platform")
	verify(game.arena.has_clear_sight(platform.get_center() - Vector2(0, 150), platform.get_center()), "Platform base incorrectly hides upper occupants")
	reset()
	place(actor, game.arena.ladder_position(0, 1) + Vector2(0, 50))
	actor.command.aim = Vector2.UP
	actor.command.dash_sequence = 1
	for tick in 110: step(tick)
	verify(actor.direct_state.transform.origin.y >= platform.end.y + game.rules.body_radius - 0.5, "Dash tunneled through the platform base")
	var monster := game.monsters[0]
	monster.direct_state.transform = Transform2D(0, game.arena.ladder_position(0, 0))
	for tick in 60:
		monster.direct_state.linear_velocity = Vector2(0, 200)
		RapierPhysicsServer2D.space_step(get_world_2d().space, 1.0 / 60)
		RapierPhysicsServer2D.space_flush_queries(get_world_2d().space)
	verify(monster.direct_state.transform.origin.y < platform.position.y - 13, "Ground monster penetrated the platform")

func _check_ladders_against_base() -> void:
	var actor := game.actors[0]
	for side in 2:
		reset()
		var foot := game.arena.ladder_position(0, side)
		var inward := Vector2.DOWN if side == 0 else Vector2.UP
		var held := FieldItemRules.Kind.EMPTY if side == 0 else FieldItemRules.Kind.CAN
		actor.held_item = held
		place(actor, foot - inward * 50)
		actor.command.movement = inward
		for tick in 150: step(tick)
		var point: Vector2 = actor.direct_state.transform.origin
		var edge := foot + inward * ArenaLayout.LADDER_FOOT_OFFSET
		verify(absf(point.distance_to(edge) - game.rules.body_radius) < 1.0, "Walk did not reach the platform base at ladder %d: %s" % [side, point])
		verify(game.world.platform_status(actor, 150).can_climb, "Ladder %d loses its E prompt against the base at %s" % [side, point])
		actor.command.interact_sequence += 1
		for tick in range(150, 151 + game.rules.climb_ticks): step(tick)
		verify(actor.platform_index == 0 and actor.ladder_side == side and actor.has_elevated_vision(150 + game.rules.climb_ticks), "E did not finish climbing from the platform face")
		verify(actor.held_item == held, "E at the platform face consumed the held item")
	actor.held_item = FieldItemRules.Kind.EMPTY

func _check_ladder_motion() -> void:
	for side in 2:
		reset()
		var actor := game.actors[0]
		var foot := game.arena.ladder_position(0, side)
		var top := game.arena.ladder_position(0, side, true)
		place(actor, foot)
		verify(game.world.platform_status(actor, 0).interaction == "E 攀登高台", "Ladder hint missing")
		actor.command.interact_sequence = 1
		step(0)
		for tick in range(1, 61):
			if tick == 15:
				actor.command.interact_sequence += 1
				actor.command.dash_sequence += 1
			step(tick)
			verify(actor.direct_state.transform.origin.distance_to(foot.lerp(top, tick / 60.0)) < 0.25, "Climb collided with its own rim or snapped")
			verify(actor.height_layer == int(tick >= 30), "Climber used the wrong damage layer")
		verify(actor.transit_until < 0 and actor.action == ActorState.Action.IDLE, "Climb failed to finish at exactly one second")
		verify(game.world.frame.pads[0].end == 420 and actor.has_elevated_vision(60), "Arrival did not grant the shared vision window")
		step(61)
		verify(actor.transit_until < 0 and actor.charge_count == 0, "Input pressed during climbing leaked into the next action")
		actor.command.movement = Vector2.UP if side == 0 else Vector2.DOWN
		for tick in range(62, 160): step(tick)
		verify(game.arena.platforms[0].grow(-game.rules.body_radius + 0.5).has_point(actor.direct_state.transform.origin), "Upper walking escaped the platform rim")
		actor.command.movement = Vector2.ZERO
		actor.command.interact_sequence += 1
		step(160)
		var source := actor.transit_from
		var landing := actor.transit_to
		for tick in range(161, 221):
			step(tick)
			verify(actor.direct_state.transform.origin.distance_to(source.lerp(landing, (tick - 160) / 60.0)) < 0.25, "Descent collided with platform geometry")
		verify(actor.platform_index == -1 and actor.height_layer == 0 and game.arena.can_land(actor.direct_state.transform.origin, game.rules.body_radius), "Descent did not end at a clear ground point")
		verify(game.world.frame.pads[0].end == 420, "Voluntary exit reset the shared window")

func _check_interrupted_climb() -> void:
	for expiry in [15, 45]:
		reset()
		var actor := game.actors[0]
		place(actor, game.arena.ladder_position(0, 0))
		game.world.frame.pads[0].end = expiry
		actor.command.interact_sequence = 1
		for tick in range(expiry): step(tick)
		var previous: Vector2 = actor.direct_state.transform.origin
		var source_height := actor.height_layer
		step(expiry)
		verify(actor.transit_height == 0 and actor.transit_source_height == source_height, "Forced reversal invented a different source layer")
		for tick in range(expiry + 1, expiry + 61):
			step(tick)
			verify(actor.height_layer == (source_height if tick < expiry + 30 else 0), "Forced descent used the wrong height")
			verify(actor.direct_state.transform.origin.distance_to(previous) < 2, "Forced descent jumped on reversal")
			verify(not actor.has_elevated_vision(tick), "Expired platform retained enhanced vision")
			previous = actor.direct_state.transform.origin
		verify(actor.platform_index == -1 and game.world.platform_cooldown_until(0, actor.actor_id) == expiry + 1200, "Forced exit changed the cooldown or failed to finish")

func _check_personal_cooldowns() -> void:
	reset()
	var first := game.actors[0]
	var second := game.actors[1]
	place(first, game.arena.ladder_position(0, 0))
	first.command.interact_sequence += 1
	for tick in range(61): step(tick)
	var expiry: int = game.world.frame.pads[0].end
	first.command.interact_sequence += 1
	for tick in range(61, 122): step(tick)
	verify(first.platform_index == -1, "First player did not leave the tower early")
	step(expiry)
	var first_ready := expiry + game.rules.platform_cooldown_ticks
	verify(game.world.platform_cooldown_until(0, first.actor_id) == first_ready, "Early departure must still count as a use")
	place(first, game.arena.ladder_position(0, 0))
	verify(not game.world.platform_status(first, expiry).can_climb, "First player can climb during cooldown")
	place(second, game.arena.ladder_position(0, 1))
	verify(game.world.platform_status(second, expiry).can_climb, "Unused player inherited the tower cooldown")
	second.command.interact_sequence += 1
	for tick in range(expiry + 1, expiry + 62): step(tick)
	var second_expiry: int = game.world.frame.pads[0].end
	verify(second.has_elevated_vision(expiry + 61), "Unused player could not use the same tower")
	step(second_expiry)
	verify(game.world.platform_cooldown_until(0, first.actor_id) == first_ready, "Second use reset the first player's cooldown")
	verify(game.world.platform_cooldown_until(0, second.actor_id) == second_expiry + game.rules.platform_cooldown_ticks, "Second player did not get a separate cooldown")
	place(first, game.arena.ladder_position(1, 0))
	verify(game.world.platform_status(first, second_expiry).can_climb, "Another tower inherited the cooldown")
	for tick in range(second_expiry + 1, second_expiry + 62): step(tick)
	place(first, game.arena.ladder_position(0, 0))
	verify(not game.world.platform_status(first, first_ready - 1).can_climb, "Cooldown ended one tick early")
	verify(game.world.platform_status(first, first_ready).can_climb, "Tower did not reopen for the first player on time")
	place(second, game.arena.ladder_position(0, 1))
	verify(not game.world.platform_status(second, first_ready).can_climb, "Second player's cooldown ended with the first player's")

func _check_climber_hits() -> void:
	for attack_tick in [15, 55]:
		reset()
		var climber := game.actors[0]
		var attacker := game.actors[1]
		place(climber, game.arena.ladder_position(0, 0))
		climber.command.interact_sequence = 1
		for tick in range(attack_tick): step(tick)
		attacker.height_layer = climber.height_layer
		attacker.platform_index = 0 if attacker.height_layer == 1 else -1
		place(attacker, climber.direct_state.transform.origin - Vector2(35, 0))
		attacker.dash_until = attack_tick + 10
		attacker.dash_direction = Vector2.RIGHT
		for tick in range(attack_tick, attack_tick + 7): step(tick)
		verify(climber.death_tick >= attack_tick, "Climber became invulnerable to a same-height dash at tick %d (attacker %s, climber %s)" % [attack_tick, attacker.direct_state.transform.origin, climber.direct_state.transform.origin])
		verify(climber.transit_until < 0 and climber.platform_index < 0, "Eliminated climber retained a transit/landing reservation")

func _check_replay() -> void:
	reset()
	game.prepare_network()
	NetworkTime.after_sync.emit()
	await get_tree().process_frame
	var actor := game.actors[0]
	place(actor, game.arena.ladder_position(0, 0))
	actor.command.interact_sequence = 1
	var charger := game.actors[1]
	place(charger, Vector2(810, 250))
	charger.command.dash_sequence = 1
	for tick in 20: step(tick)
	# Use the actual replication property list; missing transition fields then fail.
	var saved: Array[Dictionary] = []
	var participants: Array = [game.world] + game.actors + game.monsters
	for participant in participants:
		var properties := {}
		for path in participant.synchronizer.state_properties:
			properties[path] = participant.get_indexed(NodePath(path))
		saved.append(properties)
	var physics: Variant = game.driver.manager.export_state(get_world_2d().space, "RustBincode")
	var original := _replay_transit(actor)
	verify(charger.impact_tick >= 42, "Replay fixture missed its wall impact")
	game.driver.manager.import_state(get_world_2d().space, physics)
	for index in participants.size():
		for path in saved[index]: participants[index].set_indexed(NodePath(path), saved[index][path])
	var replayed := _replay_transit(actor)
	verify(original == replayed, "Replay changed the climb, wall recoil or recovery trajectory")
	game.driver.shutdown()

func _replay_transit(actor: PlayerActor) -> Array:
	var result: Array = []
	for tick in range(20, 130):
		if tick == 75: game.world.interact(actor, tick)
		step(tick)
		var charger := game.actors[1]
		result.append([actor.direct_state.transform.origin, actor.height_layer, actor.transit_until, actor.action, game.world.rollback_state, charger.direct_state.transform.origin, charger.direct_state.linear_velocity, charger.impact_tick, charger.impact_vector])
	return result

func _check_landing_geometry() -> void:
	var layout := preload("res://resources/maps/prebuilt/default_arena.tres").duplicate(true) as ArenaLayout
	layout.platforms[0] = Rect2(384, 20, 128, 128)
	layout.obstacle_rects.append(Rect2(390, 172, 28, 32))
	layout.obstacle_rects.append(Rect2(384, 210, 128, 160))
	var blocked_foot := layout.ladder_position(1, 0)
	layout.obstacle_rects.append(Rect2(blocked_foot + Vector2(-20, 8), Vector2(40, 2)))
	game = ColGameMatch.new()
	game.rules = GameRules.new()
	add_child(game)
	game.build([1, 2, 3], 2, false, layout)
	await get_tree().physics_frame
	await get_tree().physics_frame
	reset()
	var actor := game.actors[0]
	place(actor, blocked_foot + Vector2(0, 24))
	verify(not game.world.platform_status(actor, 0).can_climb, "A separate wall between player and ladder must still block interaction")
	place(actor, layout.platforms[0].get_center())
	actor.height_layer = 1
	actor.platform_index = 0
	actor.ladder_side = 0
	game.world.frame.pads[0].end = 10
	step(10)
	verify(actor.transit_until == 70 and game.arena.can_land(actor.transit_to, game.rules.body_radius), "Forced descent selected an out-of-bounds or obstructed landing")
	verify(actor.transit_to == Vector2(433, 188), "Landing did not skip the blocked preferred side and first fallback slot")
	for tick in range(11, 71): step(tick)
	verify(actor.direct_state.transform.origin.distance_to(actor.transit_to) < 0.25, "Static geometry prevented arrival at the selected clear landing")
	reset()
	place(actor, layout.platforms[0].get_center())
	actor.height_layer = 1
	actor.platform_index = 0
	place(game.actors[1], Vector2(433, 188))
	place(game.actors[2], Vector2(478, 188))
	game.world.frame.pads[0].end = 10
	step(10)
	verify(game.world.frame.pads[0].closing and actor.transit_until < 0, "Blocked exits started an unsafe descent")
	step(1210)
	verify(game.world.frame.pads[0].end == -1 and game.world.frame.pads[0].closing and not actor.has_elevated_vision(1210), "Blocked platform reopened after cooldown")
	place(game.actors[1], Vector2(600, 520))
	place(game.actors[2], Vector2(650, 520))
	step(1211)
	verify(actor.transit_until == 1271, "Forced exit did not retry after a landing became free")
	for tick in range(1212, 1273): step(tick)
	verify(actor.platform_index == -1 and not game.world.frame.pads[0].closing, "Platform remained locked after its last occupant exited")
	game.free()

func _preview() -> void:
	if not "--screenshot" in OS.get_cmdline_user_args(): return
	reset()
	var actor := game.actors[0]
	place(actor, game.arena.ladder_position(0, 1))
	actor.command.interact_sequence = 1
	for tick in 61: step(tick)
	for participant in game.actors: participant._capture_display()
	var perception := LocalPerception.new()
	game.add_child(perception)
	perception.initialize(game)
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/platform-preview.png")
