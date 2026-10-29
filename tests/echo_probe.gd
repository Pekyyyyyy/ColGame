extends Node2D
const EchoPulse = preload("res://scripts/presentation/echo_pulse.gd")

func _ready() -> void:
	var game := ColGameMatch.new()
	add_child(game)
	game.build([1, 2], 1)
	game.actors[0].position = Vector2(800, 430)
	game.actors[1].position = Vector2(825, 430)
	await get_tree().physics_frame
	await get_tree().physics_frame
	RapierPhysicsServer2D.space_step(get_world_2d().space, 1.0 / 60.0)
	RapierPhysicsServer2D.space_flush_queries(get_world_2d().space)
	var space := get_world_2d().direct_space_state
	var excluded: Array[RID] = []
	for actor in game.actors:
		excluded.append(actor.get_rid())
	var path := EchoPulse.trace_path(space, Vector2(800, 430), Vector2.RIGHT, 240.0, 3, excluded)
	assert(path.size() == 2, "Expected a wall reflection, not a player reflection")
	assert(path[0].to.distance_to(Vector2(850, 430)) < 0.1)
	assert(path[1].to.distance_to(Vector2(660, 430)) < 0.1)
	assert(absf(path[1].end - 240.0) < 0.1, "Reflection reset travelled distance")
	var diagonal := EchoPulse.trace_path(space, Vector2(800, 350), Vector2(1, 1).normalized(), 160.0, 2, excluded)
	assert(diagonal[0].to.distance_to(Vector2(850, 400)) < 0.1)
	assert((diagonal[1].to - diagonal[1].from).normalized().distance_to(Vector2(-1, 1).normalized()) < 0.01)
	var corridor := EchoPulse.trace_path(space, Vector2(800, 430), Vector2.RIGHT, 2000.0, 3, excluded)
	assert(corridor.size() == 4, "Multiple reflections were not traced")
	for segment in corridor:
		assert(segment.to.x >= 43.9 and segment.to.x <= 850.1, "Sound crossed a wall")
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
	print("ECHO PASS: wall reflection, moving-body contact, arrival timing, absorption, no through-wall reveal, deduplication")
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
	var pulse = _pulse(straight)
	assert(pulse.advance(0.5, [enemy]).is_empty(), "Enemy revealed before wave arrival")
	var hits: Array = pulse.advance(0.4, [enemy])
	assert(hits.size() == 1 and hits[0].point.distance_to(Vector2(82, 0)) < 0.1)
	assert(pulse.advance(0.1, [enemy]).is_empty(), "A ray repeated the same enemy cue")
	for point in pulse.visible_lines()[0]:
		assert(point.x <= 82.1, "A stopped ray continued through the enemy")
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
	var reflected := EchoPulse.trace_path(space, Vector2(800, 430), Vector2.RIGHT, 240.0, 3, excluded)
	var blocked = _pulse(reflected)
	assert(blocked.advance(2.0, [_target(2, Vector2(970, 430), Vector2(970, 430))]).is_empty(), "Revealed an enemy through the wall")
	var bounce = _pulse(reflected)
	assert(bounce.advance(0.9, [_target(2, Vector2(700, 430), Vector2(700, 430))]).is_empty())
	assert(bounce.advance(1.1, [_target(2, Vector2(700, 430), Vector2(700, 430))]).size() == 1, "Reflected wave missed an enemy")
