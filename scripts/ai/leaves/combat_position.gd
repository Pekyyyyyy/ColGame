@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	var target: Dictionary = ai.perception.target
	var toward: Vector2 = ai.point.direction_to(target.position)
	var distance: float = ai.point.distance_to(target.position)
	var pressure: bool = ai.rhythm.phase == "pressure"
	var recovery_distance: float = ai.profile.retreat_distance - (24 if pressure else 0)
	var cooling: bool = ai.tick < ai.actor.cooldown_until
	if target.height != ai.actor.height_layer:
		ai.choose_goal(ai.point, "observe_other_height")
	elif target.id == ai.disengage_target and ai.tick < ai.reengage_until:
		ai.choose_goal(ai.navigation.cover_position(ai, target.position, ai.profile.disengage_distance), "disengage_cooldown")
	elif cooling and (not pressure or ai.actor.cooldown_until - ai.tick > 60 or ai.tick < ai._miss_retreat_until):
		var direction: Vector2 = -toward if distance < recovery_distance else toward.orthogonal() * ai.side
		var location: Vector2 = ai.navigation.choose_step(ai, direction)
		if ai.style != BotProfile.Style.KITE and ai.tick >= ai._miss_retreat_until:
			location = ai.navigation.cover_position(ai, target.position, recovery_distance)
		ai.choose_goal(location, "recover_distance")
	elif ai.style == BotProfile.Style.FLANK or ai.actor.rules.rear_hit_required and not ai.actor.rules.is_rear_hit(target.facing, ai.point - target.position):
		var best: Vector2 = target.position
		var score := INF
		for side in [-1, 1]:
			var location: Vector2 = ai.clamp_goal(target.position + toward.orthogonal() * side * 64)
			var cost: float = ai.route_length(location) + ai.navigation.risk(ai, location)
			if cost < score:
				best = location
				score = cost
		ai.choose_goal(best, "flank")
	elif distance > ai.profile.attack_distance - 16:
		var location: Vector2 = ai.predicted_target(ai.profile.prediction_time()) if ai.style == BotProfile.Style.INTERCEPT else target.position
		ai.choose_goal(location - toward * 80, "intercept" if ai.style == BotProfile.Style.INTERCEPT else "approach")
	else:
		ai.choose_goal(ai.navigation.choose_step(ai, toward.orthogonal() * ai.side - toward * 0.1, 40), "combat_spacing")
	return RUNNING
