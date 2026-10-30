extends RefCounted
class_name SimpleAI
## Host-only command producer. Rollback consumes recorded input, not new decisions.
const THINK_INTERVAL := 12
const MEMORY_TICKS := 180
var start_tick := 2147483647
var request_dash := false
var request_interact := false
var aim := Vector2.RIGHT
var _actor: PlayerActor
var _actors: Array[PlayerActor]
var _arena: ColGameArena
var _next_think := -1
var _next_dash := -1
var _memory_until := -1
var _last_known_position := Vector2.ZERO
var _path := PackedVector2Array()
var _waypoint := 0
var _patrol_slot := 0
var _goal := Vector2.ZERO
var _sounds: Array = []

func _init(actor: PlayerActor, actors: Array[PlayerActor], arena: ColGameArena) -> void:
	_actor = actor
	_actors = actors
	_arena = arena
	_patrol_slot = (actor.slot + 3) % 8
	_goal = arena.spawn_position(_patrol_slot)
	aim = actor.facing

func gather(tick: int) -> Vector2:
	request_dash = false
	request_interact = false
	if tick < start_tick or _actor.death_tick >= 0:
		return Vector2.ZERO
	var point: Vector2 = _actor.direct_state.transform.origin
	var game = _actor.get_parent()
	var pending: Array = []
	for event in _sounds:
		var head: float = (tick - event.tick) / 60.0 * _actor.rules.echo_speed
		if head <= _actor.rules.echo_distance:
			pending.append(event)
		if WorldSimulation.arrival_distance(game.world._wave_paths(event), point, _actor.rules.body_radius, 0, minf(head, _actor.rules.echo_distance)) >= 0:
			_last_known_position = event.position
			_memory_until = tick + MEMORY_TICKS
			pending.erase(event)
	_sounds = pending
	var target := _visible_target(point)
	if target:
		aim = point.direction_to(target.direct_state.transform.origin)
	if tick >= _next_think:
		_next_think = tick + THINK_INTERVAL
		var safe_radius: float = _actor.rules.safe_radius(tick - game.start_tick)
		if point.distance_to(ColGameArena.CENTER) > maxf(0, safe_radius - 64):
			_goal = ColGameArena.CENTER
		elif target:
			var target_position: Vector2 = target.direct_state.transform.origin
			_last_known_position = target_position
			_memory_until = tick + MEMORY_TICKS
			_goal = target_position
			if target.height_layer != _actor.height_layer and target.platform_index >= 0:
				_goal = _arena.ladder_position(target.platform_index, 0)
				request_interact = point.distance_to(_goal) < 34
			elif target.action == ActorState.Action.CHARGE and point.distance_to(target_position) < 180:
				_goal = point + aim.orthogonal() * 100
			elif point.distance_to(target_position) <= 140 and tick >= maxi(_actor.cooldown_until, _next_dash) and _actor.charge_until < 0:
				if not _actor.rules.rear_hit_required or _actor.rules.is_rear_hit(target.facing, point - target_position):
					request_dash = true
					_next_dash = tick + _actor.rules.charge_ticks + _actor.rules.dash_ticks + _actor.rules.dash_cooldown_ticks
				else:
					_goal = target_position - target.facing * 45
		elif tick < _memory_until and point.distance_to(_last_known_position) > 24:
			_goal = _last_known_position
		else:
			if point.distance_to(_goal) < 35:
				_patrol_slot = (_patrol_slot + 3) % 8
			_goal = _arena.spawn_position(_patrol_slot)
		if _actor.height_layer == 1 and _actor.platform_index >= 0:
			if safe_radius < 260 or not target:
				request_interact = true
			_goal = _goal.clamp(_arena.platforms[_actor.platform_index].position + Vector2.ONE * 14, _arena.platforms[_actor.platform_index].end - Vector2.ONE * 14)
		_goal = _goal.clamp(Vector2.ONE * 24, Vector2.ONE * (ColGameArena.SIZE - 24))
		_path = _arena.find_path(point, _goal)
		_waypoint = 0
	if not target:
		aim = point.direction_to(_goal) if point.distance_to(_goal) > 2 else aim
	if _actor.transit_until >= 0 or _actor.charge_until >= 0:
		return Vector2.ZERO
	if tick < _actor.dash_until:
		return _actor.dash_direction
	var direction := point.direction_to(_goal)
	if not _arena.has_clear_path(point, _goal, _actor.rules.body_radius + 2, _actor.height_layer):
		while _waypoint < _path.size() and point.distance_to(_path[_waypoint]) < 16:
			_waypoint += 1
		direction = point.direction_to(_path[_waypoint]) if _waypoint < _path.size() else Vector2.ZERO
	if _actor.height_layer == 0 and _actor.rules.environment_enabled:
		for index in _arena.traps.size():
			var trap: Vector2 = _arena.traps[index]
			if game.world.frame.traps[index].phase == "reset":
				continue
			if point.distance_to(trap) < 65 and direction.dot(point.direction_to(trap)) > 0:
				direction = point.direction_to(trap).orthogonal()
	return direction if point.distance_to(_goal) > 10 else Vector2.ZERO

func _visible_target(point: Vector2) -> PlayerActor:
	var nearest: PlayerActor
	var enhanced := _actor.has_elevated_vision(NetworkTime.tick)
	var best_distance := _actor.rules.elevated_view_distance if enhanced else _actor.rules.view_distance
	var view_cos := -1.0 if enhanced else cos(deg_to_rad(_actor.rules.view_cone_degrees * 0.5))
	for other in _actors:
		if other == _actor or other.death_tick >= 0:
			continue
		var offset: Vector2 = other.direct_state.transform.origin - point
		if offset.length() > best_distance or _actor.facing.dot(offset.normalized()) < view_cos:
			continue
		if _arena.has_clear_path(point, point + offset, 0, 1 if enhanced else 0):
			nearest = other
			best_distance = offset.length()
	return nearest

func hear(event: Dictionary) -> void:
	if event.actor != _actor.actor_id and event.type in ["step", "charge"] and _actor.death_tick < 0:
		_sounds.append(event.duplicate())
