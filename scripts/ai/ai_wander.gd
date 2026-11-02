extends RefCounted
class_name AIWander
## Shared destination sampling, not behavior selection. Owners retain all state;
## monsters store it in the world snapshot and bots run only during input capture.
const CANDIDATES := 8
const LEG_TICKS := 480
const RETRY_TICKS := 60

static func initial(point: Vector2) -> Dictionary:
	return {"goal": point, "origin": point, "until": -1, "serial": 0, "waiting": false}

static func update(state: Dictionary, arena: ColGameArena, point: Vector2, rules: GameRules, elapsed: int, now: int, seed: int, body_radius: float, hazards: PackedVector2Array = PackedVector2Array()) -> Vector2:
	if now < state.until and (state.waiting or point.distance_to(state.goal) > 18):
		return state.goal
	var random := RandomNumberGenerator.new()
	random.seed = seed + int(state.serial) * 104729
	var goal := _pick(arena, point, rules, elapsed, body_radius, hazards, state.origin, random)
	state.serial += 1
	state.origin = point
	state.goal = goal
	state.waiting = point.distance_to(goal) < 24
	state.until = now + (RETRY_TICKS if state.waiting else LEG_TICKS)
	return goal

static func _pick(arena: ColGameArena, point: Vector2, rules: GameRules, elapsed: int, body_radius: float, hazards: PackedVector2Array, previous: Vector2, random: RandomNumberGenerator) -> Vector2:
	var distance := clampf(rules.ai_wander_distance, 64, 256)
	var center_bias := clampf(rules.ai_wander_center_bias, 0, 1)
	var future_radius := rules.safe_radius(elapsed + LEG_TICKS)
	var safe_limit := maxf(0, future_radius - minf(32, future_radius * 0.2))
	var current_radius := point.distance_to(arena.center)
	# Outside a shrinking circle, accept intermediate steps inward as well.
	var destination_limit := maxf(safe_limit, current_radius - 16)
	var path_limit := maxf(safe_limit, current_radius)
	var base_angle := random.randf_range(-PI, PI)
	if current_radius > distance:
		base_angle = point.direction_to(arena.center).angle() + random.randf_range(-0.3, 0.3)
	var best := point
	var best_score := INF
	var inner := arena.bounds.grow(-body_radius - 3)
	for index in CANDIDATES:
		var direction := Vector2.from_angle(base_angle + index * TAU / CANDIDATES + random.randf_range(-0.2, 0.2))
		var candidate := (point + direction * distance * random.randf_range(0.65, 1.0)).clamp(inner.position, inner.end)
		var path := PackedVector2Array([point, candidate])
		if not arena.has_clear_path(point, candidate, body_radius + 2):
			path = arena.find_path(point, candidate, hazards)
		if path.is_empty():
			continue
		candidate = path[path.size() - 1]
		if point.distance_to(candidate) < 32 or candidate.distance_to(arena.center) > destination_limit:
			continue
		var length := 0.0
		var from := point
		var valid := true
		for waypoint in path:
			if waypoint.distance_to(arena.center) > path_limit or not arena.has_clear_path(from, waypoint, body_radius + 2):
				valid = false
				break
			for hazard in hazards:
				if hazard.distance_to(Geometry2D.get_closest_point_to_segment(hazard, from, waypoint)) < 48:
					valid = false
			length += from.distance_to(waypoint)
			from = waypoint
		if not valid or length > distance * 3:
			continue
		# Stop pulling toward a single point in the central area. Random samples
		# and a short backtracking penalty keep nearby agents exploring.
		var score := maxf(0, candidate.distance_to(arena.center) - distance) * 3 * center_bias
		score += length * 0.2 + random.randf() * distance * 0.55
		score += maxf(0, distance * 0.65 - candidate.distance_to(previous))
		if score < best_score:
			best_score = score
			best = candidate
	return best
