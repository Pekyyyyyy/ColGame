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
var _goal := Vector2.ZERO
var _hold_aim := false
var _aim_goal := Vector2.RIGHT
var rhythm: Dictionary = {}
var style := BotProfile.Style.PURSUIT
var random := RandomNumberGenerator.new()
var investigation_started := -1
var search_used := 0
var regroup_until := -1
var platform_since := -1
var next_platform_tick := -1
var attack_retry_at := -1
var attack_candidate := 0
var attack_candidate_since := -1
var attack_candidate_tick := -1000
var _last_gather := -1
var _last_dash_count := 0
var _last_cooldown := -1
var _miss_pending := false
var _miss_regrouped := false
var _miss_retreat_until := -1
var _lost_since := -1
var _attack_score := 0

func _init(owner_actor: PlayerActor, actors: Array[PlayerActor], owner_arena: ColGameArena) -> void:
	actor = owner_actor
	_actors = actors
	arena = owner_arena
	profile = actor.rules.bot_profile.duplicate()
	style = profile.style if profile.style != BotProfile.Style.AUTO else [BotProfile.Style.PURSUIT, BotProfile.Style.INTERCEPT, BotProfile.Style.KITE, BotProfile.Style.FLANK][posmod(actor.slot - 1, 4)]
	random.seed = actor.get_parent().round_id * 104729 + actor.slot * 8191 + 17
	side = 1.0 if actor.slot % 2 == 0 else -1.0
	_goal = actor.position
	aim = actor.facing
	_aim_goal = aim
	tree = TREE.instantiate()
	tree.actor = actor
	actor.add_child(tree)
	tree.blackboard.set_value("controller", self)

var _throw_aim := Vector2.ZERO
var _leave_lure_until := -1
var _leave_lure_goal := Vector2.ZERO

func gather(current_tick: int) -> Vector2:
	request_dash = false
	request_interact = false
	if current_tick < start_tick or actor.death_tick >= 0:
		return Vector2.ZERO
	tick = current_tick
	var elapsed := maxi(1, tick - _last_gather) if _last_gather >= 0 else 1
	_last_gather = tick
	point = actor.direct_state.transform.origin
	safe_radius = actor.rules.safe_radius(tick - actor.get_parent().start_tick)
	rhythm = AIRhythm.sample(tick - actor.get_parent().start_tick)
	perception.update(actor, _actors, arena, tick, profile)
	_update_recovery()
	if decision in ["search", "listen"]:
		search_used += elapsed
	if not perception.target.is_empty():
		investigation_started = -1
		search_started = -1
		search_used = 0
	if tick >= _next_think:
		_next_think = tick + profile.think_interval
		_hold_aim = false
		tree.blackboard.set_value("tick", tick)
		tree.tick()
		_consider_item()
		tree.blackboard.set_value("decision", decision)
		tree.blackboard.set_value("goal", _goal)
		tree.blackboard.set_value("target_id", perception.target.get("id", 0))
		tree.blackboard.set_value("style", BotProfile.Style.keys()[style])
		tree.blackboard.set_value("pressure", rhythm.phase)
		tree.blackboard.set_value("evidence_age", tick - int(perception.selected.tick) if not perception.selected.is_empty() else -1)
		tree.blackboard.set_value("regroup_remaining", maxi(0, regroup_until - tick))
	if not perception.target.is_empty() and not _hold_aim:
		_aim_goal = point.direction_to(predicted_target(profile.prediction_time()))
	elif not _hold_aim and point.distance_to(_goal) > 10:
		_aim_goal = point.direction_to(_goal)
	if actor.preparing_item == FieldItemRules.Kind.CAN and not _throw_aim.is_zero_approx():
		_aim_goal = _throw_aim
	if tick < actor.dash_until:
		aim = actor.dash_direction
	elif not _aim_goal.is_zero_approx():
		aim = Vector2.from_angle(rotate_toward(aim.angle(), _aim_goal.angle(), profile.turn_speed() * elapsed / 60.0))
	if actor.transit_until >= 0 or actor.charge_until >= 0 or actor.item_until >= 0:
		return Vector2.ZERO
	if tick < actor.dash_until:
		return actor.dash_direction
	return navigation.direction(self)

func _consider_item() -> void:
	if actor.item_until >= 0 or actor.height_layer != 0 or actor.transit_until >= 0 or actor.charge_until >= 0 or tick < actor.dash_until:
		return
	if request_interact:
		return
	if not request_dash and not perception.selected.is_empty() and actor.held_item != FieldItemRules.Kind.EMPTY:
		var world: WorldSimulation = actor.get_parent().world
		var use_here := world.usable_ladder(actor, tick).x < 0
		if use_here and actor.held_item == FieldItemRules.Kind.BELL:
			request_interact = true
		elif use_here and not perception.visible_monsters.is_empty():
			var flank := point.direction_to(perception.visible_monsters[0]).orthogonal() * side
			var escape := clamp_goal(point - flank * 80)
			if arena.has_clear_path(point, point + flank * 64, actor.rules.item_rules.can_radius) and arena.has_clear_path(point, escape, actor.rules.body_radius):
				_throw_aim = flank
				_leave_lure_goal = escape
				_leave_lure_until = tick + actor.rules.item_rules.prepare_ticks + 48
				set_aim(flank)
				request_interact = true
	if not request_interact and not perception.target.is_empty() and tick >= actor.cooldown_until and not request_dash:
		for can in perception.visible_cans:
			var lane := point.direction_to(perception.target.position)
			var offset: Vector2 = can.position - point
			if offset.length() <= 60 and offset.dot(lane) > 0 and absf(offset.cross(lane)) <= actor.rules.body_radius:
				set_aim(offset.normalized())
				request_dash = true
				break
	if tick < _leave_lure_until and not request_interact and not request_dash and not self_defence() and point.distance_to(arena.center) < safe_radius:
		choose_goal(_leave_lure_goal, "leave_lure")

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
	return AIEvidence.predict(target, tick, seconds, 64.0, arena, actor.rules.body_radius)

func set_aim(direction: Vector2) -> void:
	_aim_goal = direction
	_hold_aim = true

func self_defence() -> bool:
	for threat in perception.threats:
		if BotNavigation.threatens(threat, point):
			return true
	var target: Dictionary = perception.target
	return not target.is_empty() and point.distance_to(target.position) <= 80 and Vector2(target.get("velocity", Vector2.ZERO)).dot(target.position.direction_to(point)) > 8

func begin_regroup() -> void:
	if regroup_until > tick:
		return
	regroup_until = tick + profile.regroup_ticks
	for memory in perception.memories.values():
		searched[memory.id] = memory.tick
	investigation_started = -1
	search_started = -1
	search_used = 0
	choose_goal(point, "regroup")

func _update_recovery() -> void:
	if actor.dash_count > _last_dash_count:
		_last_dash_count = actor.dash_count
		_miss_regrouped = false
		_miss_pending = false
	if actor.dash_count > 0 and actor.cooldown_until != _last_cooldown and actor.cooldown_until > tick:
		_last_cooldown = actor.cooldown_until
		_miss_pending = actor.get_parent().scores.get(actor.actor_id, 0) <= _attack_score
		_miss_retreat_until = tick + 48
		_lost_since = -1
	if actor.get_parent().scores.get(actor.actor_id, 0) > _attack_score:
		_miss_pending = false
	if perception.target.is_empty():
		if _lost_since < 0:
			_lost_since = tick
	else:
		_lost_since = -1
	if _miss_pending and not _miss_regrouped and tick < actor.cooldown_until and _lost_since >= 0 and tick - _lost_since >= 60 and not self_defence():
		_miss_regrouped = true
		begin_regroup()

func route_length(destination: Vector2) -> float:
	var path := arena.find_path(point, destination, perception.hazards(tick))
	if path.is_empty() or path[path.size() - 1].distance_to(destination) > 36:
		return INF
	var total := 0.0
	var previous := point
	for waypoint in path:
		total += previous.distance_to(waypoint)
		previous = waypoint
	return total

func zone_goal() -> Vector2:
	var future_radius := actor.rules.safe_radius(tick - actor.get_parent().start_tick + 180)
	var margin := minf(profile.zone_margin, future_radius * 0.5)
	var radius := maxf(0, minf(safe_radius, future_radius) - margin)
	var radial := arena.center.direction_to(point)
	var best := arena.center
	var best_score := INF
	for fraction in [1.0, 0.75, 0.5, 0.0]:
		for angle in [0.0, 0.5, -0.5, 1.0, -1.0, PI]:
			var location := clamp_goal(arena.center + radial.rotated(angle) * radius * fraction)
			var path := arena.find_path(point, location, perception.hazards(tick))
			if path.is_empty():
				continue
			# The navigation endpoint, not a point snapped inside a wall, is the goal.
			location = path[path.size() - 1]
			if not arena.has_clear_path(location, location, actor.rules.body_radius + 2):
				continue
			var distance := 0.0
			var previous := point
			for waypoint in path:
				distance += previous.distance_to(waypoint)
				previous = waypoint
			var travel := ceili(distance / actor.rules.move_speed * 60) + 30
			if actor.height_layer == 1:
				travel += actor.rules.climb_ticks
			var arrival_radius := actor.rules.safe_radius(tick - actor.get_parent().start_tick + travel + 72)
			if location.distance_to(arena.center) > arrival_radius - minf(profile.zone_margin, arrival_radius * 0.5):
				continue
			var score := distance + navigation.risk(self, location)
			if not perception.selected.is_empty():
				score += location.distance_to(perception.selected.position) * 0.1
			if score < best_score:
				best_score = score
				best = location
	return best
func hear(event: Dictionary) -> void:
	if actor.death_tick < 0:
		perception.hear(event, actor.actor_id)
