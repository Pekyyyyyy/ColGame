extends RefCounted
class_name SimpleAI
## Host-only input producer. Replay uses recorded commands, never new decisions.
## Perception remembers positions, not a live reference to an unseen opponent.

const THINK_INTERVAL := 12
const MEMORY_TICKS := 180
const DASH_RANGE := 125.0

var start_tick := 2147483647
var request_dash := false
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


func _init(actor: PlayerActor, actors: Array[PlayerActor], arena: ColGameArena) -> void:
	_actor = actor
	_actors = actors
	_arena = arena
	_patrol_slot = (actor.slot + 3) % 8
	_goal = arena.spawn_position(_patrol_slot)


func gather(tick: int) -> Vector2:
	request_dash = false
	if tick < start_tick or _actor.death_tick >= 0:
		return Vector2.ZERO
	var position: Vector2 = _actor.direct_state.transform.origin
	if tick >= _next_think:
		_next_think = tick + THINK_INTERVAL
		var target := _visible_target(position)
		if target:
			var target_position: Vector2 = target.direct_state.transform.origin
			_last_known_position = target_position
			_memory_until = tick + MEMORY_TICKS
			var offset: Vector2 = position - target_position
			if offset.length() <= DASH_RANGE and _actor.rules.is_rear_hit(target.facing, offset) and tick >= maxi(_actor.cooldown_until, _next_dash):
				request_dash = true
				_next_dash = tick + _actor.rules.dash_cooldown_ticks
				return -offset.normalized()
			_goal = target_position - target.facing * (_actor.rules.body_radius * 2.0 + 24.0)
		elif tick < _memory_until and position.distance_to(_last_known_position) > 30.0:
			_goal = _last_known_position
		else:
			if position.distance_to(_goal) < 48.0 or _memory_until >= 0:
				_patrol_slot = (_patrol_slot + 3) % 8
			_memory_until = -1
			_goal = _arena.spawn_position(_patrol_slot)
		_goal = _goal.clamp(Vector2(72, 92), Vector2(1208, 628))
		_path = _arena.find_path(position, _goal)
		_waypoint = 0
	# Keep the current dash direction until the physics action ends.
	if tick < _actor.dash_until:
		return _actor.facing
	if _arena.has_clear_path(position, _goal, _actor.rules.body_radius + 4.0):
		return position.direction_to(_goal) if position.distance_to(_goal) > 12.0 else Vector2.ZERO
	while _waypoint < _path.size() and position.distance_to(_path[_waypoint]) < 18.0:
		_waypoint += 1
	return position.direction_to(_path[_waypoint]) if _waypoint < _path.size() else Vector2.ZERO


func _visible_target(position: Vector2) -> PlayerActor:
	var nearest: PlayerActor
	var best_distance := _actor.rules.view_distance
	var view_cos := cos(deg_to_rad(_actor.rules.view_cone_degrees * 0.5))
	for other in _actors:
		if other == _actor or other.death_tick >= 0:
			continue
		var other_position: Vector2 = other.direct_state.transform.origin
		var offset: Vector2 = other_position - position
		if offset.length() > best_distance or _actor.facing.dot(offset.normalized()) < view_cos:
			continue
		if _arena.has_clear_path(position, other_position):
			nearest = other
			best_distance = offset.length()
	return nearest


func hear(event: Dictionary) -> void:
	if event.actor == _actor.actor_id or event.type == "death" or _actor.death_tick >= 0:
		return
	if _actor.direct_state.transform.origin.distance_to(event.position) <= _actor.rules.hearing_distance * event.intensity:
		_last_known_position = event.position
		_memory_until = event.tick + MEMORY_TICKS
