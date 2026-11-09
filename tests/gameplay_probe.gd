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
	game.free()
	game = ColGameMatch.new()
	game.rules = game.rules.duplicate()
	add_child(game)
	game.build([1, 2, 3], 1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check_impact_response()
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
	# These isolated contact fixtures exercise a final life; respawns have their own probe.
	game.rules.player_lives = 1
	game.bot_acoustics = preload("res://scripts/ai/bot_acoustics.gd").new()
	game.start_tick = 0
	game.rules.environment_enabled = false
	game.rules.zone_enabled = false
	game.rules.rear_hit_required = false
	game.events.clear()
	game.world.frame.waves.clear()
	for body in game.actors + game.monsters:
		body.knockback_start = -1
		body.knockback_until = -1
		body.vault_start = -1
		body.vault_end = -1
	for pad in game.world.frame.pads:
		pad.end = -1
		pad.cooldowns.clear()
		pad.users.clear()
		pad.closing = false
	for trap in game.world.frame.traps:
		trap.phase = "idle"
		trap.until = -1
	for actor in game.actors:
		place(actor, Vector2(600 + actor.slot * 35, 1040))
		actor.death_tick = -1
		actor.confirmed_dead = false
		actor.lives_left = 1
		actor.confirmed_lives_left = 1
		actor.charge_until = -1
		actor.dash_until = -1
		actor.impact_tick = -1
		actor.impact_vector = Vector2.ZERO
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
	var body_cues: Array = game.events[b.death_tick].filter(func(e): return e.type == "impact")
	verify(body_cues.size() == 1 and body_cues[0].surface == "body" and body_cues[0].target == b.actor_id, "First body contact must record one material-specific cue")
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
	verify(a.impact_tick < 0 and b.impact_tick < 0, "Ordinary pushing must not trigger dash feedback")
	verify(game.events.values().all(func(batch): return batch.all(func(e): return e.type != "impact")), "Ordinary pushing generated impact audio")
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

func _check_impact_response() -> void:
	var a := game.actors[0]
	var b := game.actors[1]
	for aim in [Vector2.RIGHT, Vector2(0.6, 0.8)]:
		reset()
		place(a, Vector2(810, 250))
		a.command.aim = aim
		a.command.movement = Vector2.RIGHT
		a.command.dash_sequence = 1
		for tick in range(80):
			step(tick)
			if a.impact_tick == tick: break
		var hit := a.impact_tick
		verify(hit >= game.rules.charge_ticks, "Dash did not register a wall impact")
		var cues: Array = game.events[hit].filter(func(e): return e.type == "impact")
		verify(cues.size() == 1 and cues[0].surface == "wall" and cues[0].normal.x < -0.99, "Wall cue lost material or contact direction")
		verify(absf(cues[0].intensity - aim.x) < 0.01, "Glancing impact did not carry reduced feedback strength")
		var exit_speed: Vector2 = a.direct_state.linear_velocity
		verify(absf(exit_speed.x + aim.x * game.rules.dash_speed * game.rules.dash_rebound) < 1.0, "Wall rebound lost its normal component")
		verify(absf(exit_speed.y - aim.y * game.rules.dash_speed * game.rules.dash_slide) < 1.0, "Glance lost its tangent")
		var wall_x: float = a.direct_state.transform.origin.x
		var retreat := 0.0
		var forward_tick := -1
		a.command.aim = Vector2.UP
		for tick in range(hit + 1, hit + 25):
			step(tick)
			retreat = maxf(retreat, wall_x - a.direct_state.transform.origin.x)
			if forward_tick < 0 and a.direct_state.linear_velocity.x > 0:
				forward_tick = tick
		verify(retreat > 2 and forward_tick > hit and forward_tick <= hit + 20, "Held input cancelled recoil or left steering locked")
		verify(a.facing == Vector2.UP and a.impact_tick == hit and a.cooldown_until == hit + game.rules.dash_cooldown_ticks, "Wall contact repeated or locked aim")
		print("IMPACT wall aim=", aim, " exit=", exit_speed, " retreat=", retreat, " reverse_ticks=", forward_tick - hit)
	reset()
	place(a, Vector2(55, 55))
	a.command.aim = Vector2(-1, -1).normalized()
	a.command.dash_sequence = 1
	for tick in range(75):
		step(tick)
		if a.impact_tick == tick: break
	verify(a.impact_tick >= game.rules.charge_ticks and a.direct_state.linear_velocity.x > 0 and a.direct_state.linear_velocity.y > 0, "Inside corner did not rebound away from both walls")
	reset()
	game.rules.rear_hit_required = true
	place(a, Vector2(500, 520))
	place(b, Vector2(560, 520))
	a.command.dash_sequence = 1
	b.command.aim = Vector2.LEFT
	for tick in range(75):
		step(tick)
		if b.impact_tick == tick: break
	var contact := b.impact_tick
	verify(contact >= game.rules.charge_ticks and b.death_tick < 0 and b.impact_vector.x > 0.99, "Frontal hit should push a surviving player away")
	var hit_x: float = b.direct_state.transform.origin.x
	var hit_speed: float = b.direct_state.linear_velocity.x
	verify(hit_speed >= game.rules.dash_speed * game.rules.dash_knockback - 0.1, "Solver and authored knockback failed to reach the target speed")
	b.command.movement = Vector2.LEFT
	for tick in range(contact + 1, contact + 11): step(tick)
	var pushed: float = b.direct_state.transform.origin.x - hit_x
	verify(pushed > game.rules.body_radius and b.impact_tick == contact, "Countersteering erased knockback or contact fired twice")
	verify(b.impact_feedback(contact + 10) == Vector2.ZERO, "Impact feedback outlived its window")
	print("IMPACT player exit=", hit_speed, " pushed_after_10_ticks=", pushed)
	reset()
	# A defeated player skids to the wall without pushing or killing the bystander.
	place(a, Vector2(770, 300))
	place(b, Vector2(832, 300))
	place(game.actors[2], Vector2(890, 300))
	a.command.dash_sequence = 1
	for tick in range(75):
		step(tick)
		if b.death_tick == tick: break
	contact = b.death_tick
	hit_x = b.direct_state.transform.origin.x
	verify(contact >= game.rules.charge_ticks, "Knockout fixture missed the victim")
	var furthest_x := hit_x
	for tick in range(contact + 1, contact + 15):
		step(tick)
		furthest_x = maxf(furthest_x, b.direct_state.transform.origin.x)
		verify(b.collision_layer == 0 and (b.collision_mask & 6) == 0, "A defeated player still collides with actors")
	print("IMPACT knockout start=", hit_x, " furthest=", furthest_x, " settled=", b.direct_state.transform.origin.x)
	verify(furthest_x > hit_x + 2 and furthest_x < 842, "Knockout skid froze or crossed the wall")
	verify(b.direct_state.linear_velocity.is_zero_approx() and b.collision_mask == 0 and game.actors[2].death_tick < 0, "Knockout skid did not settle safely")
	reset()
	place(a, Vector2(500, 520))
	game.monsters[0].direct_state.transform = Transform2D(0, Vector2(528, 520))
	a.dash_until = 25
	a.dash_direction = Vector2.RIGHT
	for tick in range(5):
		step(tick)
		if a.impact_tick == tick: break
	verify(a.impact_tick >= 0 and a.direct_state.linear_velocity.x < 0 and game.monsters[0].direct_state.linear_velocity.x > 0, "Monster contact must recoil and push in opposite directions")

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
	verify(game.world.frame.pads[0].end == -1, "The shared window must end on expiry")
	for actor in game.actors:
		verify(game.world.platform_cooldown_until(0, actor.actor_id) == expires + 1200, "Each occupant must enter cooldown")
		verify(actor.transit_height == 0 and actor.transit_until == expires + 60, "Every participant must be forced down")
		verify(game.arena.has_clear_path(actor.transit_to, actor.transit_to, game.rules.body_radius), "Reserved landing is inside a thin wall")
		for other in game.actors:
			if actor != other: verify(actor.transit_to.distance_to(other.transit_to) > 23, "Landing slots overlapped")
	for tick in range(expires + 1, expires + 62): step(tick)
	verify(game.actors.all(func(actor): return actor.height_layer == 0 and actor.platform_index == -1), "All forced descents must finish")
	place(a, game.arena.ladder_position(0, 0))
	a.command.interact_sequence += 1
	step(expires + 62)
	verify(a.transit_until < 0, "Cannot climb during personal cooldown")

func _check_environment() -> void:
	reset()
	game.rules.environment_enabled = true
	var a := game.actors[0]
	place(a, game.arena.traps[0])
	step(0)
	verify(a.death_tick < 0 and game.world.frame.traps[0].phase == "warning", "Trap must warn before damage")
	verify(not game.events[0].any(func(event): return event.type == "trap"), "Trap warning disclosed its location as a sound event")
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
	verify(is_equal_approx(game.rules.safe_radius(120 * 60), 480) and is_equal_approx(game.rules.safe_radius(180 * 60), 256), "Safe-zone stage radii differ from design")
	place(a, game.arena.center + Vector2.RIGHT * 500)
	for tick in range(7200, 7375): game.world.collect_deaths(tick)
	verify(a.outside_since == 7200, "Outside timer not continuous")
	place(a, game.arena.center)
	game.world.collect_deaths(7375)
	verify(a.outside_since == -1, "Returning at 2.9 seconds must reset timer")
	place(a, game.arena.center + Vector2.RIGHT * 500)
	a.height_layer = 1
	for tick in range(7380, 7560):
		verify(not game.world.collect_deaths(tick).any(func(d): return d.victim == a.actor_id), "Premature outside death")
	verify(game.world.collect_deaths(7560).any(func(d): return d.victim == a.actor_id), "High-point projection must still time out outside")
	place(a, game.arena.center + Vector2.RIGHT * 256)
	game.world.collect_deaths(164 * 60)
	verify(a.outside_since == -1, "The final eight-meter boundary must count as inside")
	place(a, game.arena.center)
	verify(not game.world.collect_deaths(240 * 60).any(func(d): return d.victim == a.actor_id) and a.outside_since == -1, "Final zone must still protect the center")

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
