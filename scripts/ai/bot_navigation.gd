extends RefCounted
class_name BotNavigation
var _path := PackedVector2Array()
var _waypoint := 0
var _path_goal := Vector2.INF
var _next_path := -1
var _progress_point := Vector2.INF
var _progress_tick := -1
var _escape_until := -1
var _escape_goal := Vector2.ZERO
var repaths := 0
var _failed_routes := 0

func reset_progress() -> void:
	_progress_tick = -1
	_escape_until = -1
	_failed_routes = 0
	_next_path = -1

func direction(ai) -> Vector2:
	var point: Vector2 = ai.point
	var goal: Vector2 = ai._goal
	if ai.tick < _escape_until:
		goal = _escape_goal
	var distance := point.distance_to(goal)
	if distance < 10:
		_progress_tick = ai.tick
		_progress_point = point
		return Vector2.ZERO
	# Following a legal detour can increase distance to the final destination.
	# Measure actual movement for every branch, including zone evacuation.
	var progressed := point.distance_to(_progress_point) >= 9.6
	if _progress_tick < 0 or progressed:
		_progress_tick = ai.tick
		_progress_point = point
		_failed_routes = 0
	elif ai.tick - _progress_tick >= 60:
		_failed_routes += 1
		if _failed_routes >= 2:
			_failed_routes = 0
			ai.begin_regroup()
			_progress_tick = ai.tick
			return Vector2.ZERO
		# A local detour frees an actor blocked by bodies or a bad waypoint.
		_escape_goal = choose_step(ai, point.direction_to(goal).orthogonal() * ai.side, 70)
		_escape_until = ai.tick + 42
		_progress_tick = ai.tick
		_progress_point = point
		_next_path = -1
		goal = _escape_goal
	var hazards: PackedVector2Array = ai.perception.hazards(ai.tick) if ai.actor.height_layer == 0 else PackedVector2Array()
	var clear: bool = ai.arena.has_clear_path(point, goal, ai.actor.rules.body_radius + 2, ai.actor.height_layer)
	for hazard in hazards:
		if Geometry2D.get_closest_point_to_segment(hazard, point, goal).distance_to(hazard) < 46:
			clear = false
	var following_path: bool = not clear and ai.actor.height_layer == 0
	if following_path:
		if ai.tick >= _next_path or goal.distance_to(_path_goal) > 24:
			_path = ai.arena.find_path(point, goal, hazards)
			_path_goal = goal
			_waypoint = 0
			_next_path = ai.tick + 30
			repaths += 1
		while _waypoint < _path.size() and point.distance_to(_path[_waypoint]) < 18:
			_waypoint += 1
		if _waypoint < _path.size():
			goal = _path[_waypoint]
		else:
			return Vector2.ZERO
	var desired := point.direction_to(goal)
	var best_direction := Vector2.ZERO
	var best_score := -INF
	for angle in [0.0, 0.45, -0.45, 0.9, -0.9, 1.57, -1.57]:
		var candidate := desired.rotated(angle)
		var end := point + candidate * 34
		if not traversable(ai, point, end):
			continue
		# The global route may have to lead away from the circle around a wall.
		# Zone cost must not steer us off that route; local threats still apply.
		var score := candidate.dot(desired) * 30 - risk(ai, end, not following_path)
		if score > best_score:
			best_score = score
			best_direction = candidate
	return best_direction

func choose_step(ai, desired: Vector2, length: float = 90) -> Vector2:
	var best: Vector2 = ai.point
	var best_score := -INF
	for index in 16:
		var direction := desired.normalized().rotated(index * TAU / 16.0)
		var candidate: Vector2 = ai.clamp_goal(ai.point + direction * length)
		if not traversable(ai, ai.point, candidate):
			continue
		var score := direction.dot(desired.normalized()) * 28 - risk(ai, candidate)
		# Prefer leaving an attack corridor, then the less crowded safe side.
		for threat in ai.perception.threats:
			if threatens(threat, candidate):
				score -= 500
		if score > best_score:
			best_score = score
			best = candidate
	return best

func cover_position(ai, target: Vector2, distance: float) -> Vector2:
	var away: Vector2 = target.direction_to(ai.point)
	var best := choose_step(ai, away)
	var best_score := INF
	for angle in [-1.2, -0.6, 0.0, 0.6, 1.2]:
		var location: Vector2 = ai.clamp_goal(target + away.rotated(angle) * distance)
		var cost: float = ai.route_length(location) + risk(ai, location)
		if not ai.arena.has_clear_path(target, location, ai.actor.rules.body_radius, ai.actor.height_layer):
			cost -= 64
		if cost < best_score:
			best_score = cost
			best = location
	return best

func traversable(ai, from: Vector2, to: Vector2) -> bool:
	var radius: float = ai.actor.rules.body_radius + 2
	if not ai.arena.bounds.grow(-radius).has_point(to):
		return false
	if ai.actor.height_layer == 1:
		return ai.actor.platform_index >= 0 and ai.arena.platforms[ai.actor.platform_index].grow(-radius).has_point(to)
	return ai.arena.has_clear_path(from, to, radius, 0)

func risk(ai, location: Vector2, include_zone: bool = true) -> float:
	var cost := 0.0
	var radius: float = ai.safe_radius
	if include_zone and radius < 10000:
		cost += maxf(0, location.distance_to(ai.arena.center) - maxf(0, radius - 20)) * 8
	if ai.actor.height_layer == 0:
		for hazard in ai.perception.hazards(ai.tick):
			cost += maxf(0, 65 - location.distance_to(hazard)) * 5
	for threat in ai.perception.threats:
		if threatens(threat, location):
			cost += 400
	return cost

static func threatens(threat: Dictionary, point: Vector2) -> bool:
	var origin: Vector2 = threat.origin
	var direction: Vector2 = threat.direction
	var offset := point - origin
	if offset.dot(direction) < -8 or offset.dot(direction) > float(threat.length) + 24:
		return false
	var width: float = threat.width
	# Charging players can still turn; allow a modest cone around current aim.
	if threat.charge:
		width += maxf(0, offset.dot(direction)) * 0.35
	return absf(offset.cross(direction)) < width
