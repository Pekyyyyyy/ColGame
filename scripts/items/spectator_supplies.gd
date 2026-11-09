extends RefCounted
## Commands are sampled by netfox. Pending flights, cooldowns and sequence IDs
## all live in the world's rollback snapshot, including on the authority.

static func resolve(world: WorldSimulation, tick: int) -> void:
	for flight in world.frame.airdrops.duplicate():
		if tick >= flight.lands:
			world.frame.pickups.append({"position": flight.position, "kind": flight.kind})
			world.frame.airdrops.erase(flight)
			world.frame.supply_users[flight.owner].note = FieldItemRules.label(flight.kind) + "已落地"
	for actor in world.game.actors:
		var input: PlayerCommand = actor.command
		if input.is_ai or input.supply_sequence <= 0:
			continue
		var record: Dictionary = world.frame.supply_users.get(actor.actor_id, {})
		if input.supply_sequence <= record.get("sequence", 0):
			continue
		record.sequence = input.supply_sequence
		world.frame.supply_users[actor.actor_id] = record
		if actor.death_tick < 0 or tick <= actor.death_tick or world.game.start_tick < 0 or tick < world.game.start_tick or world.game.ended:
			continue
		if actor.rules.player_lives > 1 and actor.lives_left > 0:
			continue
		if tick < record.get("ready", 0):
			continue
		if not world.game.arena.camera_sees(input.supply_camera, input.supply_point):
			record.note = "请选择镜头范围内的地面"
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = ("%d:%d:%d:%d" % [Session.round_seed, world.game.round_id, actor.actor_id, input.supply_sequence]).hash()
		var rules := world.items.rules
		var landing := _landing(world, input, rng)
		if not landing.is_finite():
			record.note = "附近没有可达落点，请换个位置"
			continue
		var kind := rng.randi_range(FieldItemRules.Kind.CAN, FieldItemRules.Kind.BELL)
		var lands := tick + maxi(1, roundi(rules.supply_flight * 60))
		world.frame.airdrops.append({"owner": actor.actor_id, "kind": kind, "position": landing, "start": tick, "lands": lands})
		record.ready = tick + maxi(1, roundi(rules.supply_cooldown * 60))
		record.note = "补给正在下落"

static func _landing(world: WorldSimulation, input: PlayerCommand, rng: RandomNumberGenerator) -> Vector2:
	var arena: ColGameArena = world.game.arena
	for attempt in 17:
		var offset := Vector2.ZERO
		if attempt < 16:
			offset = Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * world.items.rules.supply_scatter
		var p := input.supply_point + offset
		if not arena.camera_sees(input.supply_camera, p) or not arena.can_land(p, world.game.rules.body_radius):
			continue
		if world.frame.pickups.any(func(item): return p.distance_squared_to(item.position) < 16.0 * 16.0):
			continue
		if world.frame.airdrops.any(func(item): return p.distance_squared_to(item.position) < 16.0 * 16.0):
			continue
		var path := arena.find_path(arena.spawn_position(0), p)
		if not path.is_empty() and path[-1].distance_to(p) <= world.items.rules.pickup_reach and arena.has_clear_path(path[-1], p, world.game.rules.body_radius):
			return p
	return Vector2.INF
