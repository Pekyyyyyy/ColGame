extends Node2D
const EchoPulse = preload("res://scripts/presentation/echo_pulse.gd")

func _ready() -> void:
	var game := ColGameMatch.new()
	add_child(game)
	game.build([1, 2], 1)
	game.actors[0].position = Vector2(800, 300)
	game.actors[1].position = Vector2(825, 300)
	await get_tree().physics_frame
	await get_tree().physics_frame
	RapierPhysicsServer2D.space_step(get_world_2d().space, 1.0 / 60.0)
	RapierPhysicsServer2D.space_flush_queries(get_world_2d().space)
	var space := get_world_2d().direct_space_state
	var excluded: Array[RID] = []
	for actor in game.actors:
		excluded.append(actor.get_rid())
	var path := EchoPulse.trace_path(space, Vector2(800, 300), Vector2.RIGHT, 240.0, 3, excluded)
	assert(path.size() == 2, "Expected a wall reflection, not a player reflection")
	assert(path[0].to.distance_to(Vector2(852, 300)) < 0.1)
	assert(path[1].to.distance_to(Vector2(664, 300)) < 0.1)
	assert(absf(path[1].end - 240.0) < 0.1, "Reflection reset travelled distance")
	var diagonal := EchoPulse.trace_path(space, Vector2(800, 250), Vector2(1, 1).normalized(), 160.0, 2, excluded)
	assert(diagonal[0].to.distance_to(Vector2(852, 302)) < 0.1)
	assert((diagonal[1].to - diagonal[1].from).normalized().distance_to(Vector2(-1, 1).normalized()) < 0.01)
	var corridor := EchoPulse.trace_path(space, Vector2(800, 300), Vector2.RIGHT, 2000.0, 3, excluded)
	assert(corridor.size() == 4, "Multiple reflections were not traced")
	for segment in corridor:
		assert(segment.to.x >= 299.9 and segment.to.x <= 852.1, "Sound crossed a wall")
	var pulse = EchoPulse.new()
	pulse.paths = [path]
	pulse.speed = 380.0
	pulse.distance = 240.0
	pulse.trail_length = 30.0
	pulse.bounce_count = 3
	pulse.age = 0.05
	assert(pulse.visible_lines()[1].is_empty(), "Reflection appeared before reaching the wall")
	pulse.age = 0.2
	assert(not pulse.visible_lines()[1].is_empty())
	pulse.age = 1.0
	assert(pulse.finished())
	_check_enemy_hits(space, excluded)
	var ranged = EchoPulse.new()
	ranged.initialize(space, {"id": "range", "type": "step", "actor": 1, "position": Vector2(576, 576), "intensity": 0.45}, GameRules.new(), excluded)
	var contacts: Array = ranged.advance(0.67, [_target(2, Vector2(928, 576), Vector2(928, 576), 11.2), _target(3, Vector2(992, 576), Vector2(992, 576), 11.2)])
	assert(contacts.size() == 1 and contacts[0].id == 2, "12 m total range must reveal 11 m target and exclude 13 m target")
	print("ECHO PASS: wall reflection, moving-body contact, arrival timing, transmitted detections, no through-wall reveal, deduplication")
	get_tree().quit()

func _pulse(path: Array):
	var pulse = EchoPulse.new()
	pulse.paths = [path]
	pulse.speed = 100.0
	pulse.distance = 300.0
	pulse.trail_length = 18.0
	pulse.bounce_count = 3
	pulse.emitter_id = 1
	return pulse

func _target(id: int, from: Vector2, to: Vector2, radius: float = 18.0) -> Dictionary:
	return {"id": id, "previous": from, "position": to, "radius": radius}

func _check_enemy_hits(space: PhysicsDirectSpaceState2D, excluded: Array[RID]) -> void:
	var straight := [{"from": Vector2.ZERO, "to": Vector2(300, 0), "start": 0.0, "end": 300.0, "bounce": 0, "hit": false, "normal": Vector2.ZERO}]
	var enemy := _target(2, Vector2(100, 0), Vector2(100, 0))
	var trap := _target(-200, Vector2(40, 0), Vector2(40, 0), 19.2)
	trap.kind = "trap"
	for kind in ["step", "bell"]:
		var wave = _pulse(straight)
		wave.kind = kind
		var contacts: Array = wave.advance(1.0, [trap, enemy])
		assert(contacts.size() == 1 and contacts[0].id == enemy.id, "Wave must pass through the trap and reveal only the player behind it")
	var pulse = _pulse(straight)
	assert(pulse.advance(0.5, [enemy]).is_empty(), "Enemy revealed before wave arrival")
	var hits: Array = pulse.advance(0.4, [enemy])
	assert(hits.size() == 1 and hits[0].point.distance_to(Vector2(82, 0)) < 0.1)
	assert(pulse.advance(0.1, [enemy]).is_empty(), "A ray repeated the same enemy cue")
	assert(pulse.visible_lines()[0][-1].x > 82.1, "Detectable objects must not absorb the rest of the wave")
	var moving = _pulse(straight)
	# Neither endpoint overlaps: the enemy crosses the wave during this frame.
	assert(moving.advance(1.0, [_target(2, Vector2(50, -50), Vector2(50, 50))]).size() == 1)
	var departed = _pulse(straight)
	assert(departed.advance(1.0, [_target(2, Vector2(100, 0), Vector2(100, 160))]).is_empty(), "Used stale enemy position")
	var emitter = _pulse(straight)
	assert(emitter.advance(1.0, [_target(1, Vector2(50, 0), Vector2(50, 0))]).is_empty())
	var duplicate = _pulse(straight)
	duplicate.paths.append(straight)
	assert(duplicate.advance(1.0, [enemy]).size() == 1, "Multiple rays spammed one enemy")
	var empty_first = _pulse(straight)
	empty_first.paths.push_front([])
	assert(empty_first.advance(1.0, [enemy]).size() == 1, "An empty first ray discarded the other wave paths")
	var reflected := EchoPulse.trace_path(space, Vector2(800, 300), Vector2.RIGHT, 240.0, 3, excluded)
	var blocked = _pulse(reflected)
	assert(blocked.advance(2.0, [_target(2, Vector2(970, 300), Vector2(970, 300))]).is_empty(), "Revealed an enemy through the wall")
	var bounce = _pulse(reflected)
	assert(bounce.advance(0.9, [_target(2, Vector2(700, 300), Vector2(700, 300))]).is_empty())
	assert(bounce.advance(1.1, [_target(2, Vector2(700, 300), Vector2(700, 300))]).size() == 1, "Reflected wave missed an enemy")
