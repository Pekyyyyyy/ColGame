@tool
extends ActionLeaf

var _candidate_id := 0
var _candidate_since := -1
var _last_candidate_tick := -1000

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	var target: Dictionary = ai.perception.target
	if target.height != ai.actor.height_layer or ai.tick < ai.actor.cooldown_until:
		return FAILURE
	if target.action in [ActorState.Action.CHARGE, ActorState.Action.DASH, ActorState.Action.CLIMB]:
		return FAILURE
	var distance: float = ai.point.distance_to(target.position)
	var flight: float = distance / ai.actor.rules.dash_speed
	var predicted: Vector2 = ai.predicted_target(ai.actor.rules.charge_ticks / 60.0 + flight)
	var reach: float = ai.actor.rules.dash_speed * ai.actor.rules.dash_ticks / 60.0
	if distance > ai.profile.attack_distance or ai.point.distance_to(predicted) > reach + ai.actor.rules.body_radius:
		return FAILURE
	if not ai.navigation.traversable(ai, ai.point, predicted):
		return FAILURE
	if ai.actor.rules.rear_hit_required and not ai.actor.rules.is_rear_hit(target.facing, ai.point - target.position):
		return FAILURE
	if ai.actor.height_layer == 0:
		for hazard in ai.perception.hazards(ai.tick):
			if Geometry2D.get_closest_point_to_segment(hazard, ai.point, predicted).distance_to(hazard) < 46:
				return FAILURE
	var velocity: Vector2 = target.velocity
	var facing: Vector2 = target.facing
	var to_self: Vector2 = target.position.direction_to(ai.point)
	var opportunity := 0.0
	opportunity += 2.0 if velocity.length() < 24 else 0.0
	opportunity += 2.0 if target.recover_until > ai.tick else 0.0
	opportunity += 1.0 if facing.dot(to_self) < 0.3 else 0.0
	opportunity += 1.0 if velocity.dot(to_self) > 35 else 0.0
	# A sustained close-range sighting is a viable intercept too. Without this,
	# two moving, facing opponents can orbit forever while waiting for a mistake.
	opportunity += 1.0 if distance <= ai.profile.attack_distance and ai.tick - target.since >= 90 else 0.0
	for other in ai.perception.visible:
		if other.id != target.id and other.height == ai.actor.height_layer and other.position.distance_to(ai.point) < 150:
			opportunity -= 1.5
	if opportunity < 1.0:
		return FAILURE
	# Hesitation starts when an attack becomes viable, not when a distant target
	# was first seen. Otherwise two approaching bots still commit on the same tick.
	if _candidate_id != target.id or ai.tick - _last_candidate_tick > ai.profile.think_interval * 2:
		_candidate_id = target.id
		_candidate_since = ai.tick
	_last_candidate_tick = ai.tick
	if ai.tick - _candidate_since < ai.profile.attack_observe_ticks + (ai.actor.slot % 4) * 7:
		return FAILURE
	ai.aim = ai.point.direction_to(predicted)
	ai._hold_aim = true
	ai.request_dash = true
	ai.choose_goal(ai.point, "attack")
	_last_candidate_tick = -1000
	return SUCCESS
