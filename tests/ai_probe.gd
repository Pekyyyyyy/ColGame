extends "res://tests/gameplay_probe.gd"
## Behavioral contracts against real commands, physics, Beehave and rollback data.

func _ready() -> void:
	game = ColGameMatch.new()
	game.rules = GameRules.new()
	add_child(game)
	game.build([1, 2, 3, 4, 5, 6, 7, 8], 1)
	game.start_tick = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check_perception()
	_check_combat()
	_check_hearing_and_search()
	_check_navigation_and_platform()
	_check_monster_replay()
	_check_duel()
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
	a.cooldown_until = 240
	var brain := brain_for(a)
	var movement := brain.gather(0)
	verify(brain.decision == "recover_distance" and movement.x < -0.5 and not brain.request_dash, "Cooling bot walked into opponent")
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
	b.direct_state.linear_velocity = Vector2(96, 0)
	brain = brain_for(a)
	for now in range(0, 61, 6):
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
	b.facing = Vector2.LEFT
	brain = brain_for(a)
	for now in range(0, 61, 6):
		brain.gather(now)
		verify(not brain.request_dash, "Rear-hit mode accepted a frontal attack")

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
	verify(brain.decision == "patrol", "Search did not expire")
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
	game.world.frame.pads[0].cooldown = 600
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
		brain.gather(now)
	verify(brain.navigation._escape_until > 60, "Blocked bot never attempted a local detour")

func _check_monster_replay() -> void:
	fresh()
	game.rules.environment_enabled = true
	for actor in game.actors:
		actor.death_tick = 0
	var monster := game.monsters[0]
	monster.direct_state.transform = Transform2D(0, Vector2(500, 520))
	var mind: Dictionary = game.world.frame.monsters[0]
	mind.phase = "investigate"
	mind.goal = Vector2(500, 520)
	mind.heard_tick = 0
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
	verify(game.world.frame.monsters[0].phase == "patrol", "Monster search never returned to patrol")

func _check_duel() -> void:
	fresh()
	var a := game.actors[0]
	var b := game.actors[1]
	place(b, Vector2(650, 520))
	b.facing = Vector2.LEFT
	var brains := [brain_for(a), brain_for(b)]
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
	verify(a.dash_count + b.dash_count > 0 and evades > 0, "Duel did not exercise real attacks and evasion")
	verify(a.death_tick < 0 or b.death_tick < 0, "Opening duel still ended in a mirrored mutual kill")
