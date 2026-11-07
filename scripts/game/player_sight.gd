extends RefCounted
## One sample of a player's direct view, used for both lighting and point queries.

var origin: Vector2
var near_origin: Vector2
var near_radius: float
var direction: Vector2
var radius: float
var elevated: bool
var _cone_cos: float

func sample(actor: PlayerActor, arena: ColGameArena, feet: Vector2, tick: int) -> void:
	elevated = actor.has_elevated_vision(tick)
	direction = actor.facing.normalized()
	origin = feet
	near_origin = feet
	near_radius = 0.0
	radius = actor.rules.elevated_view_distance if elevated else actor.rules.view_distance
	_cone_cos = cos(deg_to_rad(actor.rules.view_cone_degrees * 0.5))
	if not elevated:
		var center := actor.aim_center(feet, tick)
		near_origin = center
		near_radius = actor.rules.view_near_distance
		origin = arena.clamp_sight_offset(center, -direction * actor.rules.view_origin_setback)
		radius += center.distance_to(origin)

func sees(arena: ColGameArena, point: Vector2) -> bool:
	if near_radius > 0 and near_origin.distance_squared_to(point) < near_radius * near_radius and arena.has_clear_sight(near_origin, point):
		return true
	var offset := point - origin
	if offset.length_squared() > radius * radius:
		return false
	if not elevated and not offset.is_zero_approx() and direction.dot(offset.normalized()) < _cone_cos:
		return false
	return arena.has_clear_sight(origin, point, 0, elevated)
