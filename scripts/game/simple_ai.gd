extends RefCounted
class_name SimpleAI
## Host-only input adapter. Beehave owns branch selection; rollback replays inputs.
const TREE := preload("res://scenes/ai/bot_tree.tscn")
var start_tick := 2147483647
var request_dash := false
var request_interact := false
var aim := Vector2.RIGHT
var actor: PlayerActor
var arena: ColGameArena
var profile: BotProfile
var perception := BotPerception.new()
var navigation := BotNavigation.new()
var tree: BeehaveTree
var tick := 0
var point := Vector2.ZERO
var safe_radius := 100000.0
var side := 1.0
var decision := "waiting"
var evade_until := -1
var search_id := 0
var search_started := -1
var search_slot := 0
var search_origin := Vector2.ZERO
var searched: Dictionary = {}
var _actors: Array[PlayerActor]
var _next_think := -1
var _patrol_slot := 0
var _goal := Vector2.ZERO
var _hold_aim := false

func _init(owner_actor: PlayerActor, actors: Array[PlayerActor], owner_arena: ColGameArena) -> void:
	actor = owner_actor
	_actors = actors
	arena = owner_arena
	profile = preload("res://resources/ai/default_bot_profile.tres").duplicate()
	side = 1.0 if actor.slot % 2 == 0 else -1.0
	_patrol_slot = (actor.slot + 3) % arena.layout.player_spawns.size()
	_goal = arena.spawn_position(_patrol_slot)
	aim = actor.facing
	tree = TREE.instantiate()
	tree.actor = actor
	actor.add_child(tree)
	tree.blackboard.set_value("controller", self)

func gather(current_tick: int) -> Vector2:
	request_dash = false
	request_interact = false
	if current_tick < start_tick or actor.death_tick >= 0:
		return Vector2.ZERO
	tick = current_tick
	point = actor.direct_state.transform.origin
	safe_radius = actor.rules.safe_radius(tick - actor.get_parent().start_tick)
	perception.update(actor, _actors, arena, tick, profile)
	if tick >= _next_think:
		_next_think = tick + profile.think_interval
		_hold_aim = false
		tree.blackboard.set_value("tick", tick)
		tree.tick()
		tree.blackboard.set_value("decision", decision)
		tree.blackboard.set_value("goal", _goal)
		tree.blackboard.set_value("target_id", perception.target.get("id", 0))
	if not perception.target.is_empty() and not _hold_aim:
		aim = point.direction_to(predicted_target(profile.prediction_seconds))
	elif not _hold_aim and point.distance_to(_goal) > 10:
		aim = point.direction_to(_goal)
	if actor.transit_until >= 0 or actor.charge_until >= 0:
		return Vector2.ZERO
	if tick < actor.dash_until:
		return actor.dash_direction
	return navigation.direction(self)

func choose_goal(location: Vector2, reason: String) -> void:
	_goal = clamp_goal(location)
	decision = reason

func clamp_goal(location: Vector2) -> Vector2:
	var rectangle: Rect2 = arena.bounds.grow(-actor.rules.body_radius - 3)
	if actor.height_layer == 1 and actor.platform_index >= 0:
		rectangle = arena.platforms[actor.platform_index].grow(-actor.rules.body_radius - 3)
	return location.clamp(rectangle.position, rectangle.end)

func predicted_target(seconds: float) -> Vector2:
	var target := perception.target
	if target.is_empty():
		return _goal
	var velocity: Vector2 = target.velocity
	var predicted: Vector2 = target.position + velocity.limit_length(actor.rules.move_speed) * seconds
	if not arena.has_clear_path(target.position, predicted, actor.rules.body_radius, target.height):
		return target.position
	return predicted

func zone_goal() -> Vector2:
	var future_radius := actor.rules.safe_radius(tick - actor.get_parent().start_tick + 180)
	var radius := maxf(0, minf(safe_radius, future_radius) - profile.zone_margin)
	var radial := arena.center.direction_to(point)
	var best := arena.center
	var best_score := INF
	for angle in [0.0, 0.5, -0.5, 1.0, -1.0, PI]:
		var location := clamp_goal(arena.center + radial.rotated(angle) * radius)
		var path := arena.find_path(point, location, perception.hazards(tick))
		if path.is_empty() or path[path.size() - 1].distance_to(location) > 36:
			continue
		var distance := 0.0
		var previous := point
		for waypoint in path:
			distance += previous.distance_to(waypoint)
			previous = waypoint
		var score := distance + navigation.risk(self, location)
		if score < best_score:
			best_score = score
			best = location
	return best

func hear(event: Dictionary) -> void:
	if actor.death_tick < 0:
		perception.hear(event, actor.actor_id)
