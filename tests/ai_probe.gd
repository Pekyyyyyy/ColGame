extends "res://tests/gameplay_probe.gd"
## Behavioral contracts against real commands, physics, Beehave and rollback data.

func _ready() -> void:
	game = ColGameMatch.new()
	game.rules = GameRules.new()
	add_child(game)
	game.build([1, 2, 3, 4, 5, 6, 7, 8], 1)
	game.world.frame.pickups.clear()
	game.start_tick = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check_perception()
	_check_combat()
	_check_hearing_and_search()
	_check_navigation_and_platform()
	_check_monster_replay()
	_check_duel()
	_check_v13_contracts()
	_check_shared_acoustics()
	_check_visual_trap_discovery()
	var debugger := get_tree().root.get_node("BeehaveGlobalDebugger")
	game.free()
	verify(debugger._registered_trees.is_empty(), "Round exit leaked Beehave debugger registrations")
	print("AI PASS: ", checks, " assertions; perception/cooldown/evade/attack/search/navigation/platform/monster rollback/duel/lifecycle")
	get_tree().quit()

func fresh() -> void:
	reset()
	for actor in game.actors:
		for child in actor.get_children():
			if child is BeehaveTree:
				child.free()
		actor.death_tick = 0 if actor.slot >= 2 else -1
		actor.facing = Vector2.RIGHT
	place(game.actors[0], Vector2(500, 520))
	place(game.actors[1], Vector2(610, 520))

func brain_for(actor: PlayerActor) -> SimpleAI:
	var brain := SimpleAI.new(actor, game.actors, game.arena)
	brain.start_tick = 0
	brain.perception.reaction_override = 0 # Baseline fixtures isolate tactical rules.
	brain.style = BotProfile.Style.PURSUIT
	# Legacy combat probes isolate attack behavior from the match-time conflict curve.
	brain.profile.early_conflict_chance = 1.0
	brain.profile.late_conflict_chance = 1.0
	return brain

func _check_perception() -> void:
	fresh()
	var a := game.actors[0]
	var b := game.actors[1]
	var c := game.actors[2]
	c.death_tick = -1
	place(c, Vector2(630, 550))
	var brain := brain_for(a)
	verify(brain.tree is BeehaveTree and brain.tree.process_thread == BeehaveTree.ProcessThread.MANUAL, "AI is not using manual Beehave")
	verify(not brain.tree.is_physics_processing() and not brain.tree.is_processing(), "Behavior tree also ticks outside command gathering")
	brain.gather(0)
	verify(brain.perception.target.id == b.actor_id, "Initial visible target selection failed")
	place(c, Vector2(590, 550))
	brain.gather(6)
	verify(brain.perception.target.id == b.actor_id, "Minor distance change switched target")
	var remembered: Vector2 = brain.perception.memories[b.actor_id].position
	place(b, Vector2(100, 100))
	c.death_tick = 0
	brain.gather(12)
	verify(brain.perception.target.is_empty(), "Hidden enemy remained a live target")
	verify(brain.perception.memories[b.actor_id].position == remembered, "Hidden movement leaked into memory")
	place(b, Vector2(900, 900))
	b.cooldown_until = 9999
	brain.gather(18)
	verify(brain.perception.memories[b.actor_id].position == remembered, "Hidden world state changed observation")
	var another := brain_for(c)
	verify(another.perception.memories.is_empty(), "Bots share perception memory")

func _check_combat() -> void:
	fresh()
	var a := game.actors[0]
	var b := game.actors[1]
	place(b, Vector2(568, 520))
	a.cooldown_until = 240
	var brain := brain_for(a)
	var movement := brain.gather(0)
	verify(brain.decision == "recover_distance" and movement.x < -0.5 and not brain.request_dash, "Cooling bot walked into opponent")
	place(b, Vector2(610, 520))
	movement = brain.gather(6)
	verify(brain.decision == "recover_distance" and absf(movement.x) < 0.1 and not brain.request_dash, "Cooling bot did not strafe at a safe distance")
	fresh()
	place(a, Vector2(500, 25))
	place(b, Vector2(600, 25))
	b.facing = Vector2.LEFT
	b.action = ActorState.Action.DASH
	brain = brain_for(a)
	movement = brain.gather(0)
	verify(brain.decision == "evade" and movement.y > 0.5, "Bot did not evade the dash toward the open side")
	verify(brain._goal.y > 25 and game.arena.bounds.has_point(brain._goal), "Dodge selected a wall or outside point")
	a.charge_until = 42
	movement = brain.gather(6)
	verify(movement == Vector2.ZERO and brain.decision == "committed", "Danger canceled an already committed charge")
	fresh()
	brain = brain_for(a)
	brain.attack_retry_at = 24
	b.facing = Vector2.LEFT
	for now in range(0, 61, 6):
		place(b, Vector2(610 + now * 1.6, 520))
		brain.gather(now)
		verify(not brain.request_dash, "Bot charged a target predicted beyond maximum range")
	fresh()
	brain = brain_for(a)
	var attacks := 0
	for now in range(100):
		a.command.movement = brain.gather(now)
		a.command.aim = brain.aim
		a.command.dash_sequence += int(brain.request_dash)
		attacks += int(brain.request_dash)
		step(now)
	verify(attacks == 1 and a.dash_count == 1 and b.death_tick >= 0, "Stationary opportunity did not produce one real charged kill")
	fresh()
	game.rules.rear_hit_required = true
	place(b, Vector2(558, 520))
	b.facing = Vector2.LEFT
	b.command.aim = Vector2.LEFT
	brain = brain_for(a)
	brain.profile.early_conflict_chance = 0.0
	brain.gather(0)
	verify(brain.request_dash and brain.decision == "attack", "Clear frontal impact did not take priority over disengage and flanking")
	a.command.aim = brain.aim
	a.command.dash_sequence += 1
	for now in range(100):
		step(now)
		if b.knockback_start >= 0:
			break
	verify(a.dash_count == 1 and b.knockback_start >= 0 and b.death_tick < 0, "Frontal attack did not knock the target back without eliminating it")
	fresh()
	game.rules.rear_hit_required = true
	place(b, Vector2(558, 520))
	b.facing = Vector2.UP
	b.command.aim = Vector2.UP
	brain = brain_for(a)
	attacks = 0
	for now in range(200):
		a.command.movement = brain.gather(now)
		a.command.aim = brain.aim
		if brain.request_dash:
			verify(game.rules.is_rear_hit(b.facing, a.direct_state.transform.origin - b.direct_state.transform.origin), "Flanking bot attacked before reaching the rear arc")
			a.command.dash_sequence += 1
			attacks += 1
		step(now)
		if b.death_tick >= 0:
			break
	verify(attacks == 1 and b.death_tick >= 0, "Flanking bot did not circle a stationary opponent for a rear hit")

func _check_hearing_and_search() -> void:
	fresh()
	var a := game.actors[0]
	place(a, Vector2(600, 520))
	place(game.actors[1], Vector2(100, 100))
	var brain := brain_for(a)
	var event := {"id": "ai:step:2:0", "type": "step", "actor": 2, "tick": 0, "position": Vector2(500, 520), "intensity": 0.45}
	brain.hear(event)
	for now in range(8):
		brain.gather(now)
	verify(brain.perception.memories.is_empty(), "Sound was heard before wave arrival")
	for now in range(8, 13):
		brain.gather(now)
	verify(brain.perception.memories.has(2) and brain.perception.memories[2].position == event.position, "Heard event did not preserve old source position")
	place(a, event.position)
	brain.gather(18)
	brain.gather(24)
	verify(brain.decision == "listen", "Arrival did not enter silent observation")
	brain.gather(42)
	verify(brain.decision == "search" and brain._goal.distance_to(event.position) > 20, "Search did not choose a nearby point")
	brain.gather(250)
	verify(brain.decision == "regroup", "Search did not finish with a regroup window")
	fresh()
	place(a, Vector2(600, 520))
	place(game.actors[1], Vector2(100, 100))
	brain = brain_for(a)
	brain.hear(event)
	brain.gather(30)
	verify(brain.perception.memories.is_empty(), "A past wave was applied to a new listener position")
	fresh()
	place(a, Vector2(600, 520))
	place(game.actors[1], Vector2(100, 100))
	brain = brain_for(a)
	for now in range(20):
		brain.gather(now)
	brain.hear(event)
	brain.gather(20)
	verify(brain.perception.memories.has(2) and brain.perception.memories[2].tick == 0, "Late confirmation lost a historically audible sound")

func _check_navigation_and_platform() -> void:
	fresh()
	var a := game.actors[0]
	var b := game.actors[1]
	var arena := game.arena
	var from := Vector2(450, 520)
	var to := Vector2(700, 520)
	var hazard := Vector2(575, 520)
	var ordinary := arena.find_path(from, to)
	var queries := arena.path_queries
	verify(ordinary == arena.find_path(from, to) and arena.path_queries == queries, "Repeated static route did not use the path cache")
	var modified := ordinary
	modified[0] += Vector2(100, 100)
	verify(ordinary == arena.find_path(from, to), "A caller mutated a cached path")
	var avoiding := arena.find_path(from, to, PackedVector2Array([hazard]))
	verify(ordinary == arena.find_path(from, to), "Per-bot hazard weights leaked onto the shared navigation grid")
	var clearance := INF
	for index in range(1, avoiding.size()):
		clearance = minf(clearance, hazard.distance_to(Geometry2D.get_closest_point_to_segment(hazard, avoiding[index - 1], avoiding[index])))
	verify(clearance >= 40, "Hazard-aware route passed through the trap")
	place(a, Vector2(448, 330))
	a.facing = Vector2.UP
	place(b, Vector2(448, 260))
	b.height_layer = 1
	b.platform_index = 0
	game.world.frame.pads[0].end = 600
	var brain := brain_for(a)
	brain.gather(0)
	verify(brain.decision == "approach_ladder" and brain._goal == arena.ladder_position(0, 1) and brain.request_interact, "Bot failed to select the nearer usable ladder")
	game.world.frame.pads[0].cooldowns[a.actor_id] = 600
	brain.gather(6)
	verify(not brain.request_interact and not brain.request_dash, "Unavailable platform caused an invalid climb or cross-height attack")
	fresh()
	b.death_tick = 0
	game.rules.zone_enabled = true
	place(a, Vector2(1024, 1024))
	brain = brain_for(a)
	brain.gather(9000)
	verify(brain.decision == "return_to_zone" and brain._goal.distance_to(arena.center) < brain.safe_radius, "Bot failed to select a safe zone entrance")
	fresh()
	b.death_tick = 0
	brain = brain_for(a)
	for now in range(80):
		brain.tick = now
		brain.point = a.direct_state.transform.origin
		brain.choose_goal(Vector2(700, 520), "investigate")
		brain.navigation.direction(brain)
	verify(brain.navigation._escape_until > 60, "Blocked bot never attempted a local detour")

func _check_monster_replay() -> void:
	fresh()
	game.rules.environment_enabled = true
	for actor in game.actors:
		actor.death_tick = 0
	var monster := game.monsters[0]
	monster.direct_state.transform = Transform2D(0, Vector2(500, 520))
	var mind: Dictionary = game.world.frame.monsters[0]
	game.start_tick = -480
	MonsterStrategy.hear(mind, {"actor": 1, "position": Vector2(500, 520), "tick": 0, "type": "step", "height": 0}, 40, 0)
	var saved := game.world.rollback_state
	game.world._update_monster(monster, 0)
	game.world._update_monster(monster, 20)
	verify(mind.phase == "search" and mind.velocity.length() > 0 and mind.goal != Vector2(500, 520), "Monster search still waits in place")
	var expected := game.world.rollback_state
	game.world.rollback_state = saved
	game.world._update_monster(monster, 0)
	game.world._update_monster(monster, 20)
	verify(game.world.rollback_state == expected, "Monster behavior depends on non-rollback tree state")
	game.world._update_monster(monster, 181)
	verify(game.world.frame.monsters[0].decision == "listen_tail", "Monster search skipped its listening tail")
	game.world._update_monster(monster, 241)
	verify(game.world.frame.monsters[0].phase == "pause", "Monster search did not enter stop-pursuit buffer")

func _check_duel() -> void:
	fresh()
	var a := game.actors[0]
	var b := game.actors[1]
	place(b, Vector2(650, 520))
	b.facing = Vector2.LEFT
	var brains := [brain_for(a), brain_for(b)]
	for brain in brains:
		brain.perception.reaction_override = -1
	var evades := 0
	var decisions: Dictionary = {}
	for now in range(600):
		for index in 2:
			var actor: PlayerActor = game.actors[index]
			var brain: SimpleAI = brains[index]
			actor.command.movement = brain.gather(now)
			actor.command.aim = brain.aim
			actor.command.dash_sequence += int(brain.request_dash)
			evades += int(brain.decision == "evade")
			decisions[brain.decision] = decisions.get(brain.decision, 0) + 1
		step(now)
		if a.death_tick >= 0 or b.death_tick >= 0:
			break
	print("AI DUEL: attacks=", a.dash_count + b.dash_count, ", evades=", evades, ", decisions=", decisions)
	verify(a.dash_count + b.dash_count > 0, "Duel did not exercise real charged attacks")
	# Later exchanges can legally trade kills. This contract targets the first
	# mirrored charge, not a guaranteed winner after arbitrary random movement.
	verify(a.death_tick < 0 or b.death_tick < 0 or a.dash_count + b.dash_count > 2, "Opening duel still ended in a mirrored mutual kill")

func _check_shared_acoustics() -> void:
	fresh()
	var listener := game.actors[0]
	var emitter := game.actors[1]
	var remote := game.actors[2]
	remote.death_tick = -1
	place(remote, Vector2(980, 980))
	listener.facing = Vector2.LEFT
	remote.facing = Vector2.DOWN
	var first := brain_for(listener)
	var second := brain_for(remote)
	var event := game.world.emit_sound("step", 0, emitter.actor_id, emitter.direct_state.transform.origin, 0.45, 123)
	first.hear(event)
	second.hear(event)
	var shared := true
	for now in 31:
		first.gather(now)
		var computed: int = game.bot_acoustics.wave_steps
		second.gather(now)
		shared = shared and computed == game.bot_acoustics.wave_steps
	verify(shared, "Each listener recomputed the same wave/body contacts")
	verify(first.perception.memories.has(emitter.actor_id), "A listener missed its arrived wave")
	verify(not second.perception.memories.has(emitter.actor_id), "Shared acoustics exposed a wave that never reached the listener")
	var late := brain_for(listener)
	late.hear(event)
	late.gather(31)
	verify(late.perception.memories.has(emitter.actor_id) and late.perception.memories[emitter.actor_id].tick == 0, "Delayed delivery lost historical arrival or refreshed the evidence timestamp")

func _check_visual_trap_discovery() -> void:
	fresh()
	game.rules.environment_enabled = true
	var listener := game.actors[0]
	var trap := game.arena.traps[0]
	place(listener, trap + Vector2(64, 0))
	var brain := brain_for(listener)
	brain.hear(game.world.emit_sound("step", 0, listener.actor_id, listener.direct_state.transform.origin, 0.45, 1))
	for tick in 15: brain.gather(tick)
	verify(not brain.perception.known_traps.has(0), "A footstep discovered an unseen trap behind the bot")
	listener.facing = Vector2.LEFT
	brain.gather(15)
	verify(brain.perception.known_traps[0].position == trap, "Direct sight did not reveal the trap")
	listener.facing = Vector2.RIGHT
	game.world.frame.traps[0].phase = "warning"
	brain.gather(16)
	verify(brain.perception.known_traps[0].phase == "idle", "An unseen trap updated the bot's last visual observation")
	place(listener, trap + Vector2(14, 11))
	brain.gather(17)
	verify(brain.perception.known_traps[0].phase == "warning", "Bot missed a nearby trap inside the rear-shifted cone")

func _check_v13_contracts() -> void:
	_check_reaction_and_evidence()
	_check_regroup_and_budget()
	_check_conflict_curve()
	_check_monster_pressure()
	_check_monster_spacing()
	_check_calm_defence()

func _check_reaction_and_evidence() -> void:
	fresh()
	var a := game.actors[0]
	var b := game.actors[1]
	var brain := brain_for(a)
	brain.perception.reaction_override = -1
	brain.profile.difficulty = BotProfile.Difficulty.STANDARD
	var delay := brain.profile.reaction_ticks(a.slot)
	for now in range(delay):
		brain.gather(now)
		verify(brain.decision in ["wander", "wander_wait"] and brain.perception.target.is_empty() and not brain.request_dash, "New enemy information bypassed the reaction delay")
	brain.gather(delay)
	verify(not brain.perception.target.is_empty(), "Delayed vision never became available")
	var before := brain.aim
	brain.set_aim(Vector2.LEFT)
	brain.gather(delay + 1)
	verify(absf(before.angle_to(brain.aim)) <= deg_to_rad(6.01), "Standard aim exceeded 360 degrees per second")
	var samples: Dictionary = {}
	AIEvidence.remember(samples, {"id": 2, "position": Vector2(500, 520), "height": 0, "tick": 0})
	verify(samples[2].velocity == Vector2.ZERO, "Single observation invented a trajectory")
	AIEvidence.remember(samples, {"id": 2, "position": Vector2(548, 520), "height": 0, "tick": 30})
	verify(samples[2].velocity.is_equal_approx(Vector2(96, 0)), "Prediction did not use measured displacement")
	var predicted := AIEvidence.predict(samples[2], 30, 0.6, 64, game.arena, a.rules.body_radius)
	verify(predicted.is_equal_approx(Vector2(605.6, 520)), "Standard prediction exceeded the configured horizon")
	verify(AIEvidence.predict(samples[2], 121, 0.6, 64, game.arena, a.rules.body_radius) == Vector2(548, 520), "Stale evidence kept extrapolating")
	AIEvidence.remember(samples, {"id": 2, "position": Vector2(900, 900), "height": 0, "tick": 10})
	verify(samples[2].position == Vector2(548, 520), "Late old evidence overwrote a newer observation")
	AIEvidence.remember(samples, {"id": 2, "position": Vector2(540, 520), "height": 0, "tick": 42})
	verify(samples[2].velocity == Vector2.ZERO, "A reversal retained a precise trajectory")
	fresh()
	a.facing = Vector2.LEFT
	brain = brain_for(a)
	brain.hear({"id": "self:echo", "actor": a.actor_id, "position": a.direct_state.transform.origin, "type": "step", "tick": 0, "intensity": 0.45, "height": 0})
	for now in range(20):
		brain.gather(now)
	verify(brain.perception.memories.has(b.actor_id) and brain.perception.memories[b.actor_id].source == "echo", "An audible wave contact did not reveal a legal fixed snapshot")
	var old: Vector2 = brain.perception.memories[b.actor_id].position
	place(b, Vector2(900, 900))
	brain.gather(60)
	verify(brain.perception.memories[b.actor_id].position == old, "Echo memory followed a hidden player")
	brain.gather(500)
	verify(not brain.perception.memories.has(b.actor_id), "Eight-second evidence did not expire")

func _check_regroup_and_budget() -> void:
	fresh()
	var a := game.actors[0]
	place(game.actors[1], Vector2(100, 100))
	var brain := brain_for(a)
	a.dash_count = 1
	a.cooldown_until = 240
	brain.gather(0)
	brain.gather(60)
	verify(brain.decision == "regroup" and brain.regroup_until == 180, "Miss plus one second without vision did not start a two-second regroup")
	AIEvidence.remember(brain.perception.memories, {"id": 2, "position": Vector2(650, 520), "tick": 70, "source": "sound", "height": 0})
	brain.gather(72)
	verify(brain.decision == "regroup" and brain.regroup_until == 180, "Footsteps interrupted or extended regroup")
	brain.gather(180)
	brain.gather(186)
	verify(brain.regroup_until == 180, "The same miss repeatedly restarted regroup")
	fresh()
	place(game.actors[1], Vector2(100, 100))
	brain = brain_for(a)
	for now in range(0, 607, 6):
		if now % 60 == 0:
			AIEvidence.remember(brain.perception.memories, {"id": 2, "position": Vector2(700, 520), "tick": now, "source": "sound", "height": 0})
		brain.gather(now)
	verify(brain.decision == "regroup", "New evidence extended the ten-second investigation budget")
	fresh()
	brain = brain_for(a)
	brain.random.seed = 2
	brain.gather(0)
	var first_retry := brain.attack_retry_at
	verify(first_retry == 12, "A valid opportunity did not establish a 0.2-second retry window")
	for now in range(1, first_retry):
		brain.gather(now)
		verify(not brain.request_dash, "An opportunity was sampled again before the retry window ended")
	brain.profile.difficulty = BotProfile.Difficulty.STANDARD
	verify(is_equal_approx(brain.profile.attack_probability(true, true), 0.15) and is_equal_approx(brain.profile.attack_probability(false, true), 0.15), "Blind chance incorrectly depends on the pressure stage")

func _check_conflict_curve() -> void:
	fresh()
	var a := game.actors[0]
	var b := game.actors[1]
	var brain := brain_for(a)
	brain.tick = 105 * 60
	verify(is_equal_approx(brain.conflict_chance(), 1.0), "Equal endpoint chances did not hold through the plateau")
	brain.profile = game.rules.bot_profile.duplicate()
	var expected := {
		0: 0.65, 29: 0.65, 30: 0.65, 45: 0.6890625, 60: 0.775, 90: 0.9,
		105: 0.9, 120: 0.9, 135: 0.94, 150: 0.98, 180: 0.98,
	}
	for seconds in expected:
		brain.tick = game.start_tick + int(seconds) * 60
		verify(is_equal_approx(brain.conflict_chance(), expected[seconds]), "Wrong conflict chance at %s seconds" % seconds)
	brain.profile.early_conflict_chance = 0.0
	brain.tick = 0
	var movement := brain.gather(0)
	verify(brain.decision == "disengage" and movement.length() > 0.0 and not brain.request_dash, "Early nearby threat did not trigger one disengage decision")
	verify(brain.disengage_until == brain.tick + 60 and brain.reengage_until == brain.tick + 120, "Disengage did not reserve one second to leave and one second to re-engage")
	place(b, brain._disengage_goal)
	brain.gather(6)
	verify(brain.decision == "disengage", "An active disengage was canceled without a higher-priority threat")

func _monster_sound(now: int, point: Vector2 = Vector2(700, 520), id: int = 2) -> Dictionary:
	return {"actor": id, "position": point, "tick": now, "type": "step", "height": 0}

func _quiet_monsters() -> void:
	fresh()
	game.rules.environment_enabled = true
	for actor in game.actors:
		actor.death_tick = 0
	for monster in game.monsters:
		monster.direct_state.transform = Transform2D(0, Vector2(500, 520 + monster.index * 250))
		game.world.frame.monsters[monster.index] = MonsterStrategy.initial(monster.direct_state.transform.origin)

func _check_monster_pressure() -> void:
	_quiet_monsters()
	var monster := game.monsters[0]
	var mind: Dictionary = game.world.frame.monsters[0]
	var nearby := Vector2(580, 520)
	MonsterStrategy.hear(mind, _monster_sound(0, nearby), 80, 0)
	game.world._update_monster(monster, 0)
	verify(mind.velocity == Vector2.ZERO and mind.round_start < 0, "Opening strong release allowed pursuit")
	game.world._update_monster(monster, 240)
	verify(mind.round_start < 0, "Calm investigation reused evidence older than two seconds")
	MonsterStrategy.hear(mind, _monster_sound(240, nearby), 80, 240)
	game.world._update_monster(monster, 241)
	verify(mind.round_kind == "calm" and mind.velocity.length() <= 51.21, "Calm short investigation was not limited to 1.6 m/s")
	game.world._update_monster(monster, 361)
	verify(mind.decision == "listen_tail", "Short investigation did not end in listening")
	game.world._update_monster(monster, 421)
	verify(mind.phase == "pause" and mind.pause_until == 601, "Short investigation skipped stop-pursuit")
	MonsterStrategy.hear(mind, _monster_sound(480), 80, 480)
	game.world._update_monster(monster, 480)
	verify(mind.phase == "pause" and mind.pause_until == 601, "Pressure transition canceled the personal buffer")
	_quiet_monsters()
	game.start_tick = -480
	mind = game.world.frame.monsters[0]
	for now in range(0, 961):
		mind.progress_tick = now # Isolate pursuit budgets from the separate stuck-route contract.
		if now % 60 == 0:
			MonsterStrategy.hear(mind, _monster_sound(now), 80, now)
		game.world._update_monster(monster, now)
		if now == 0:
			verify(mind.round_start == 0 and is_equal_approx(mind.velocity.length(), 115.2), "High pressure failed to start a 3.6 m/s investigation")
		if now == 720:
			verify(mind.phase == "search" and mind.round_start == 0, "New sounds extended the twelve-second investigation")
		if now == 900:
			verify(mind.decision == "listen_tail", "Cumulative search did not reserve its last second")
	verify(mind.phase == "pause" and mind.pause_until == 1140, "Continuous sound bypassed the sixteen-second total budget")
	MonsterStrategy.hear(mind, _monster_sound(1000), 80, 1000)
	game.world._update_monster(monster, 1000)
	verify(mind.phase == "pause" and mind.velocity == Vector2.ZERO, "New sound interrupted the three-second buffer")
	game.world._update_monster(monster, 1140)
	verify(mind.round_start < 0, "Stop-pursuit reused a stale restart clue")
	_quiet_monsters()
	game.start_tick = -480
	mind = game.world.frame.monsters[0]
	MonsterStrategy.hear(mind, _monster_sound(0), 80, 0)
	game.world._update_monster(monster, 0)
	game.world._update_monster(monster, 480)
	verify(mind.phase == "pause" and not mind.search_started, "Exactly expired evidence created an extra search")
	_quiet_monsters()
	game.start_tick = -480
	mind = game.world.frame.monsters[0]
	MonsterStrategy.hear(mind, _monster_sound(0), 80, 0)
	game.world._update_monster(monster, 0)
	MonsterStrategy.hear(mind, _monster_sound(1440), 80, 1440)
	game.world._update_monster(monster, 1440)
	verify(mind.round_start < 0 and mind.velocity == Vector2.ZERO, "Unload phase retained active pursuit")
	MonsterStrategy.hear(mind, _monster_sound(1679, nearby), 80, 1679)
	game.world._update_monster(monster, 1679)
	verify(mind.round_start < 0 and mind.velocity == Vector2.ZERO, "Release ended before its last tick")
	game.world._update_monster(monster, 1680)
	verify(mind.round_start == 1680 and mind.round_kind == "calm" and mind.velocity.length() > 0.0 and mind.velocity.length() <= 51.21, "Cyclic calm did not open a short investigation")

	var clock := {
		0: ["calm", -1, 480], 479: ["calm", -1, 1],
		480: ["pressure", 0, 1440], 1919: ["pressure", 0, 1],
		1920: ["release", 0, 240], 2159: ["release", 0, 1],
		2160: ["calm", 0, 240], 2399: ["calm", 0, 1],
		2400: ["pressure", 1, 1440], 3840: ["release", 1, 240],
		4080: ["calm", 1, 240], 4320: ["pressure", 2, 1440],
	}
	for elapsed in clock:
		var rhythm := AIRhythm.sample(elapsed)
		verify([rhythm.phase, rhythm.cycle, rhythm.remaining] == clock[elapsed], "Public pressure clock mismatch at tick %d" % elapsed)
	verify(AIRhythm.label(1920, 800.0) == "怪物卸压 · 4 秒" and AIRhythm.label(2160, 800.0) == "怪物舒缓 · 4 秒", "HUD did not show the new phase countdowns")

func _check_calm_defence() -> void:
	_quiet_monsters()
	var monster := game.monsters[0]
	var player := game.actors[0]
	var mind: Dictionary = game.world.frame.monsters[0]
	player.death_tick = -1
	place(player, Vector2(549, 520))
	game.world._update_monster(monster, 0)
	verify(mind.velocity == Vector2.ZERO and not MonsterStrategy.committed(mind), "Opening calm reacted beyond close range")
	place(player, Vector2(548, 520))
	player.height_layer = 1
	game.world._update_monster(monster, 1)
	verify(not MonsterStrategy.committed(mind), "Calm defence targeted a high platform")
	player.height_layer = 0
	game.world._update_monster(monster, 2)
	verify(mind.phase == "warning" and mind.round_start < 0 and mind.velocity == Vector2.ZERO, "Opening calm should defend without beginning pursuit")
	game.world._update_monster(monster, 50)
	verify(mind.phase == "attack" and game.world.collect_deaths(50).any(func(death): return death.victim == player.actor_id and death.cause == "怪物攻击"), "Calm warning did not lead to a damaging attack")
	game.world._update_monster(monster, 62)
	game.world._update_monster(monster, 110)
	game.world._update_monster(monster, 169)
	verify(not MonsterStrategy.committed(mind), "Calm defence bypassed its post-recovery gap")
	game.world._update_monster(monster, 170)
	verify(mind.phase == "warning", "Player remaining nearby did not trigger another calm defence")

	_quiet_monsters()
	game.start_tick = -2159
	mind = game.world.frame.monsters[0]
	mind.pause_until = 180
	mind.calm_cycle = 0
	player.death_tick = -1
	place(player, Vector2(532, 520))
	game.world._update_monster(monster, 0)
	verify(not MonsterStrategy.committed(mind), "Release should block even a close attack")
	game.world._update_monster(monster, 1)
	verify(mind.phase == "warning" and mind.round_start < 0 and mind.pause_until == 180, "Calm close defence was blocked by pursuit pause or a spent round")

	_quiet_monsters()
	mind = game.world.frame.monsters[0]
	MonsterStrategy.hear(mind, _monster_sound(240, Vector2(597, 520)), 97, 240)
	game.world._update_monster(monster, 240)
	verify(mind.round_start < 0 and not MonsterStrategy.committed(mind), "Calm investigated a clue outside the three-meter range")
	MonsterStrategy.hear(mind, _monster_sound(241, Vector2(596, 520)), 96, 241)
	game.world._update_monster(monster, 241)
	verify(mind.round_start == 241 and mind.phase == "investigate", "Calm ignored a clue at the three-meter boundary")
	MonsterStrategy.hear(mind, _monster_sound(242, Vector2(597, 520)), 97, 242)
	game.world._update_monster(monster, 242)
	verify(mind.phase == "pause" and mind.velocity == Vector2.ZERO, "Calm continued investigating after its clue moved out of range")
	player.death_tick = -1
	place(player, Vector2(548, 520))
	game.world._update_monster(monster, 243)
	game.world._update_monster(monster, 291)
	verify(mind.phase == "attack" and game.world.collect_deaths(291).any(func(death): return death.victim == player.actor_id and death.cause == "怪物攻击"), "Calm pursuit range blocked a close damaging attack")


func _check_monster_spacing() -> void:
	_quiet_monsters()
	game.start_tick = -480
	var a := game.actors[0]
	a.death_tick = -1
	place(a, Vector2(532, 520))
	var first := game.monsters[0]
	var second := game.monsters[1]
	second.direct_state.transform = Transform2D(0, Vector2(564, 520))
	var m0: Dictionary = game.world.frame.monsters[0]
	var m1: Dictionary = game.world.frame.monsters[1]
	for now in range(109):
		game.world._update_monster(first, now)
		game.world._update_monster(second, now)
		if now == 0:
			verify(m0.phase == "warning" and m1.decision == "attack_spacing", "Nearby monsters started overlapping attack chains")
	verify(m0.gap_until == 168 and m1.phase != "warning", "Recovery did not create a one-second local gap")
	for now in range(109, 168):
		game.world._update_monster(first, now)
		game.world._update_monster(second, now)
	verify(not MonsterStrategy.committed(m1), "Second monster immediately followed the first recovery")
	game.world._update_monster(first, 168)
	game.world._update_monster(second, 168)
	verify(m1.phase == "warning", "Longest-waiting monster did not win the next attack slot")
	var saved := game.world.rollback_state
	game.world._update_monster(first, 169)
	game.world._update_monster(second, 169)
	var expected := game.world.rollback_state
	game.world.rollback_state = saved
	game.world._update_monster(first, 169)
	game.world._update_monster(second, 169)
	verify(game.world.rollback_state == expected, "Attack coordination uses state outside the rollback snapshot")
	_quiet_monsters()
	game.rules.zone_enabled = true
	game.start_tick = -168 * 60
	a.death_tick = -1
	place(a, Vector2(532, 520))
	game.world._update_monster(first, 0)
	verify(game.world.frame.monsters[0].phase == "warning", "Final eight-meter zone blocked a new pressure attack")
	game.world._update_monster(first, 48)
	verify(game.world.frame.monsters[0].phase == "attack", "Final eight-meter zone canceled an existing warning")
	game.world._update_monster(first, 60)
	game.world._update_monster(first, 108)
	verify(not MonsterStrategy.committed(game.world.frame.monsters[0]), "Final-zone attack did not finish its recovery")
