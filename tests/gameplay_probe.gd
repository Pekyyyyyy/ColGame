extends Node2D
## Rule fixtures drive the real Rapier bodies and the same tick ordering as netfox.
var game: ColGameMatch
var checks := 0

func _ready() -> void:
	game = ColGameMatch.new()
	game.rules = GameRules.new()
	add_child(game)
	game.build([1, 2, 3, 4, 5, 6, 7, 8], 1)
	game.start_tick = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check_dash()
	_check_contacts()
	_check_platforms()
	_check_environment()
	_check_zone()
	_check_full_round()
	print("GAMEPLAY PASS: ", checks, " assertions; charge/first contact/mutual kills/heights/shared pads/traps/monster hearing/zone")
	get_tree().quit()

func verify(condition: bool, message: String) -> void:
	if not condition:
		push_error("GAMEPLAY: " + message)
		get_tree().quit(1)
		assert(condition, message)
	checks += 1

func place(actor: PlayerActor, point: Vector2) -> void:
	actor.direct_state.transform = Transform2D(0, point)
	actor.direct_state.linear_velocity = Vector2.ZERO
	actor.before_step_position = point

func reset() -> void:
	game.bot_acoustics = preload("res://scripts/ai/bot_acoustics.gd").new()
	game.start_tick = 0
	game.rules.environment_enabled = false
	game.rules.zone_enabled = false
	game.rules.rear_hit_required = false
	game.events.clear()
	game.world.frame.waves.clear()
	for pad in game.world.frame.pads:
		pad.end = -1
		pad.cooldown = -1
		pad.closing = false
	for trap in game.world.frame.traps:
		trap.phase = "idle"
		trap.until = -1
	for actor in game.actors:
		place(actor, Vector2(600 + actor.slot * 35, 1040))
		actor.death_tick = -1
		actor.confirmed_dead = false
		actor.charge_until = -1
		actor.dash_until = -1
		actor.cooldown_until = -1
		actor.charge_count = 0
		actor.dash_count = 0
		actor.applied_dash_sequence = 0
		actor.applied_interact_sequence = 0
		actor.transit_until = -1
		actor.height_layer = 0
		actor.platform_index = -1
		actor.outside_since = -1
		actor.next_sound_tick = 0
		actor.action = ActorState.Action.IDLE
		actor.command.movement = Vector2.ZERO
		actor.command.aim = Vector2.RIGHT
		actor.command.dash_sequence = 0
		actor.command.interact_sequence = 0
		actor._set_collision(true)
	for monster in game.monsters:
		monster.direct_state.transform = Transform2D(0, Vector2(64, 600 + monster.index * 80))
		monster.direct_state.linear_velocity = Vector2.ZERO
		game.world.frame.monsters[monster.index] = MonsterStrategy.initial(monster.direct_state.transform.origin)
	game.world.frame.erase("last_monster_attacker")

func step(tick: int) -> void:
	game.world._physics_rollback_tick(1.0 / 60, tick)
	for actor in game.actors:
		actor._physics_rollback_tick(1.0 / 60, tick)
	for monster in game.monsters:
		monster._physics_rollback_tick(1.0 / 60, tick)
	RapierPhysicsServer2D.space_step(get_world_2d().space, 1.0 / 60)
	RapierPhysicsServer2D.space_flush_queries(get_world_2d().space)
	game._resolve_contacts(tick)

func _check_dash() -> void:
	reset()
	var a := game.actors[0]
	place(a, Vector2(500, 520))
	a.command.movement = Vector2.DOWN
	a.command.aim = Vector2.RIGHT
	step(0)
	verify(a.facing == Vector2.RIGHT and a.direct_state.linear_velocity.y > 0, "Aim must be independent from movement")
	var source: Vector2 = a.direct_state.transform.origin
	a.command.dash_sequence = 1
	for tick in range(1, 43): step(tick)
	verify(a.dash_count == 0 and a.charge_count == 1 and a.direct_state.transform.origin.distance_to(source) < 0.1, "Charge must last 42 ticks without translation")
	verify(game.events[1].any(func(e): return e.type == "charge"), "Charge cue must bypass footstep gate")
	step(43)
	verify(a.dash_count == 1 and a.dash_direction == Vector2.RIGHT, "Charge must launch one dash")
	a.command.aim = Vector2.UP
	for tick in range(44, 67): step(tick)
	verify(a.dash_direction == Vector2.RIGHT and absf(a.direct_state.transform.origin.y - source.y) < 0.1, "Dash must lock a straight direction")
	verify(a.direct_state.transform.origin.x - source.x <= 154.0 and a.direct_state.transform.origin.x - source.x >= 145.0, "Dash distance exceeds 4.8 m or is too short")
	step(67)
	verify(a.cooldown_until == 307, "Miss cooldown must start at dash end")
	a.command.dash_sequence = 2
	step(68)
	verify(a.charge_count == 1, "Cannot charge during cooldown")
	reset()
	place(a, Vector2(500, 520))
	a.command.movement = Vector2.RIGHT
	for tick in range(60):
		a.command.movement = Vector2.RIGHT if tick % 4 < 2 else Vector2.ZERO
		step(tick)
	var emitted: Array = []
	for tick in game.events:
		for event in game.events[tick]:
			if event.type == "step" and event.actor == a.actor_id: emitted.append(tick)
	verify(emitted.size() >= 1 and emitted.size() <= 2, "Stop/start bypassed moving sound gate")
	if emitted.size() == 2: verify(emitted[1] - emitted[0] >= 48, "Footsteps less than .8 seconds apart")

func _check_contacts() -> void:
	reset()
	var a := game.actors[0]
	var b := game.actors[1]
	var c := game.actors[2]
	place(a, Vector2(500, 520))
	place(b, Vector2(560, 520))
	place(c, Vector2(600, 520))
	b.command.aim = Vector2.LEFT
	a.command.dash_sequence = 1
	for tick in range(100): step(tick)
	verify(b.death_tick >= 42 and c.death_tick < 0, "Dash must kill only its first target")
	verify(a.cooldown_until == b.death_tick + 240, "Hit cooldown must start on contact")
	reset()
	game.rules.rear_hit_required = true
	place(a, Vector2(500, 520))
	place(b, Vector2(560, 520))
	b.command.aim = Vector2.LEFT
	a.command.dash_sequence = 1
	for tick in range(90): step(tick)
	verify(b.death_tick < 0 and a.cooldown_until > 240, "Optional rear rule must reject frontal kill but still end dash")
	reset()
	place(a, Vector2(500, 520))
	place(b, Vector2(560, 520))
	a.command.dash_sequence = 1
	b.command.dash_sequence = 1
	b.command.aim = Vector2.LEFT
	for tick in range(70): step(tick)
	verify(a.death_tick == b.death_tick and a.death_tick >= 42, "Same-time head-on attacks must mutually eliminate")
	reset()
	place(a, Vector2(500, 520))
	place(b, Vector2(524, 520))
	a.command.movement = Vector2.RIGHT
	for tick in range(60): step(tick)
	verify(a.death_tick < 0 and b.death_tick < 0, "Ordinary pushing must not kill")
	reset()
	place(a, Vector2(800, 300))
	a.command.dash_sequence = 1
	for tick in range(90): step(tick)
	verify(a.direct_state.transform.origin.x < 842 and a.cooldown_until < 307, "Thin wall must terminate dash early")
	reset()
	place(a, Vector2(410, 220))
	place(b, Vector2(460, 220))
	b.height_layer = 1
	b.platform_index = 0
	a.command.dash_sequence = 1
	for tick in range(85): step(tick)
	verify(b.death_tick < 0, "Cross-height dash must not kill")

func _check_platforms() -> void:
	reset()
	var a := game.actors[0]
	var b := game.actors[1]
	place(a, game.arena.ladder_position(0, 0))
	a.command.interact_sequence = 1
	step(0)
	for tick in range(1, 30): step(tick)
	verify(a.height_layer == 0 and a.action == ActorState.Action.CLIMB, "Climb first half must use source height")
	step(30)
	verify(a.height_layer == 1, "Climb second half must use destination height")
	for tick in range(31, 62): step(tick)
	var expires: int = game.world.frame.pads[0].end
	verify(expires == 420 and a.transit_until < 0, "First arrival must start 6 second shared window")
	place(b, game.arena.ladder_position(0, 1))
	b.command.interact_sequence = 1
	for tick in range(62, 125): step(tick)
	verify(game.world.frame.pads[0].end == expires and b.height_layer == 1, "Second arrival must not reset window")
	# Fill the platform with eight participants; forced descent must reserve unique slots.
	for actor in game.actors:
		actor.platform_index = 0
		actor.height_layer = 1
		actor.transit_until = -1
		place(actor, Vector2(405 + (actor.slot % 4) * 28, 205 + (actor.slot / 4) * 40))
	for monster in game.monsters:
		monster.direct_state.transform = Transform2D(0, game.arena.landing_positions(0, 0)[monster.index])
	step(expires)
	verify(game.world.frame.pads[0].end == -1 and game.world.frame.pads[0].cooldown == expires + 1200, "Window expiry must immediately start shared cooldown")
	for actor in game.actors:
		verify(actor.transit_height == 0 and actor.transit_until == expires + 60, "Every participant must be forced down")
		verify(game.arena.has_clear_path(actor.transit_to, actor.transit_to, game.rules.body_radius), "Reserved landing is inside a thin wall")
		for other in game.actors:
			if actor != other: verify(actor.transit_to.distance_to(other.transit_to) > 23, "Landing slots overlapped")
	for tick in range(expires + 1, expires + 62): step(tick)
	verify(game.actors.all(func(actor): return actor.height_layer == 0 and actor.platform_index == -1), "All forced descents must finish")
	place(a, game.arena.ladder_position(0, 0))
	a.command.interact_sequence += 1
	step(expires + 62)
	verify(a.transit_until < 0, "Cannot climb during shared cooldown")

func _check_environment() -> void:
	reset()
	game.rules.environment_enabled = true
	var a := game.actors[0]
	place(a, game.arena.traps[0])
	step(0)
	verify(a.death_tick < 0 and game.world.frame.traps[0].phase == "warning", "Trap must warn before damage")
	for tick in range(1, 48): step(tick)
	place(a, Vector2(500, 520))
	step(48)
	verify(a.death_tick < 0 and game.world.frame.traps[0].phase == "active", "Escaping trap warning must survive")
	place(a, game.arena.traps[0])
	step(49)
	verify(a.death_tick == 49 and a.death_cause == "陷阱", "Active trap must kill occupants")
	for tick in range(50, 360): step(tick)
	a.death_tick = -1
	step(360)
	verify(a.death_tick < 0 and game.world.frame.traps[0].phase == "warning", "Reset must start full warning even with occupant")
	# Direct acoustics: Euclidean proximity alone must not hear across a wall.
	reset()
	var monster := game.monsters[0]
	monster.direct_state.transform = Transform2D(0, Vector2(900, 300))
	game.world.emit_sound("charge", 0, 1, Vector2(800, 300), 1.0, 1)
	for tick in range(42): game.world._update_hearing(tick)
	verify(game.world.frame.monsters[0].heard_tick == -1, "Monster heard through a sealed ray path")
	game.world.frame.waves.clear()
	monster.direct_state.transform = Transform2D(0, Vector2(600, 520))
	game.world.emit_sound("step", 50, 1, Vector2(500, 520), 0.45, 50)
	game.world._update_hearing(51)
	verify(game.world.frame.monsters[0].heard_tick == -1, "Monster heard before wave arrival")
	for tick in range(52, 70): game.world._update_hearing(tick)
	verify(game.world.frame.monsters[0].goal == Vector2(500, 520), "Monster must remember emitted position")
	var saved := game.world.frame
	game.world._physics_rollback_tick(1.0 / 60, 70)
	game.world.frame.monsters[0].goal = Vector2.ZERO
	verify(saved.monsters[0].goal == Vector2(500, 520), "Environment history was mutated through shared dictionary")
	var packed := game.world.rollback_state
	game.world.frame.monsters[0].goal = Vector2.ONE
	game.world.rollback_state = packed
	verify(game.world.frame.monsters[0].goal == Vector2.ZERO, "Environment wire state failed round-trip")
	verify(packed.size() < 1100, "Environment snapshot exceeds datagram budget")
	reset()
	game.rules.environment_enabled = true
	monster.direct_state.transform = Transform2D(0, Vector2(500, 520))
	place(a, Vector2(532, 520))
	game.start_tick = -480 # This fixture exercises contact attacks during high pressure.
	step(0)
	verify(game.world.frame.monsters[0].phase == "warning" and a.death_tick < 0, "Monster contact must warn without immediate kill")
	place(a, Vector2(500, 565))
	for tick in range(1, 61): step(tick)
	verify(a.death_tick < 0 and game.world.frame.monsters[0].phase == "recover", "Monster must lock aim, miss, then recover")

func _check_zone() -> void:
	reset()
	game.rules.zone_enabled = true
	var a := game.actors[0]
	verify(is_equal_approx(game.rules.safe_radius(120 * 60), 384) and is_equal_approx(game.rules.safe_radius(180 * 60), 192), "Safe-zone stage radii differ from design")
	place(a, Vector2(1000, 500))
	for tick in range(7200, 7375): game.world.collect_deaths(tick)
	verify(a.outside_since == 7200, "Outside timer not continuous")
	place(a, game.arena.center)
	game.world.collect_deaths(7375)
	verify(a.outside_since == -1, "Returning at 2.9 seconds must reset timer")
	place(a, Vector2(1000, 500))
	a.height_layer = 1
	for tick in range(7380, 7560):
		verify(not game.world.collect_deaths(tick).any(func(d): return d.victim == a.actor_id), "Premature outside death")
	verify(game.world.collect_deaths(7560).any(func(d): return d.victim == a.actor_id), "High-point projection must still time out outside")
	place(a, game.arena.center)
	a.outside_since = -1
	game.world.collect_deaths(14400)
	verify(a.outside_since == 14400 and game.rules.safe_radius(14400) == 0, "Zero radius must exclude circle center")
	verify(game.world.collect_deaths(14580).any(func(d): return d.victim == a.actor_id), "Final zone must close at 243 seconds")

func _check_full_round() -> void:
	reset()
	game.rules.environment_enabled = true
	game.rules.zone_enabled = true
	var brains: Array[SimpleAI] = []
	for actor in game.actors:
		if actor.slot >= 4:
			actor.death_tick = 0
			actor.confirmed_dead = true
			continue
		place(actor, game.arena.spawn_position(actor.slot))
		actor.facing = actor.position.direction_to(game.arena.center)
		var brain := SimpleAI.new(actor, game.actors, game.arena)
		brain.start_tick = 0
		brains.append(brain)
		game.sound_event.connect(brain.hear)
	for monster in game.monsters:
		monster.direct_state.transform = Transform2D(0, Vector2(400 + monster.index * 352, 576))
		game.world.frame.monsters[monster.index].phase = "patrol"
		game.world.frame.monsters[monster.index].goal = monster.direct_state.transform.origin
	var ending_tick := -1
	for tick in range(14581):
		for index in 4:
			var command := game.actors[index].command
			command.movement = brains[index].gather(tick)
			command.aim = brains[index].aim
			command.dash_sequence += int(brains[index].request_dash)
			command.interact_sequence += int(brains[index].request_interact)
		step(tick)
		for event in game.events[tick]: game._confirm_event(event)
		game.events.erase(tick)
		if game._alive_count() <= 1:
			ending_tick = tick
			break
	verify(ending_tick >= 0 and ending_tick <= 14580, "Default four-participant match failed to reach result")
	print("FULL ROUND: ", ending_tick / 60.0, " seconds, survivors=", game._alive_count(), ", deaths=", game.death_records)
