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
	var flank: bool = ai.style == BotProfile.Style.FLANK
	if ai.actor.rules.rear_hit_required:
		flank = not ai.actor.rules.is_rear_hit(target.facing, -toward)
	if target.height != ai.actor.height_layer:
		ai.choose_goal(ai.point, "observe_other_height")
	elif target.id == ai.disengage_target and ai.tick < ai.reengage_until:
		ai.choose_goal(ai.navigation.cover_position(ai, target.position, ai.profile.disengage_distance), "disengage_cooldown")
	elif cooling and (not pressure or ai.actor.cooldown_until - ai.tick > 60 or ai.tick < ai._miss_retreat_until):
		var too_close := distance < recovery_distance
		var direction: Vector2 = -toward if too_close else toward.orthogonal() * ai.side
		var location: Vector2 = ai.navigation.choose_step(ai, direction)
		if too_close and ai.style != BotProfile.Style.KITE and ai.tick >= ai._miss_retreat_until:
			location = ai.navigation.cover_position(ai, target.position, recovery_distance)
		ai.choose_goal(location, "recover_distance")
	elif flank:
		ai.choose_goal(_flank_goal(ai, target, toward), "flank")
	elif distance > ai.profile.attack_distance - 16:
		var location: Vector2 = ai.predicted_target(ai.profile.prediction_time()) if ai.style == BotProfile.Style.INTERCEPT else target.position
		ai.choose_goal(location - toward * 80, "intercept" if ai.style == BotProfile.Style.INTERCEPT else "approach")
	else:
		ai.choose_goal(ai.navigation.choose_step(ai, toward.orthogonal() * ai.side - toward * 0.1, 40), "combat_spacing")
	return RUNNING

func _flank_goal(ai, target: Dictionary, toward: Vector2) -> Vector2:
	var radius := maxf(48.0, ai.actor.rules.body_radius * 3.0)
	var rear: Vector2 = target.position - target.facing * radius
	var away: Vector2 = target.facing if toward.is_zero_approx() else -toward
	var best: Vector2 = ai.point
	var best_cost := INF
	for side in [ai.side, -ai.side]:
		# Short steps around the target keep it in view and avoid cutting across its body.
		var location: Vector2 = ai.clamp_goal(target.position + away.rotated(side * PI / 3.0) * radius)
		if location.distance_to(target.position) < ai.actor.rules.body_radius * 2.0:
			continue
		var travel: float = ai.point.distance_to(location)
		if not ai.navigation.traversable(ai, ai.point, location):
			if ai.actor.height_layer == 1:
				continue
			travel = ai.route_length(location)
		var cost: float = travel + ai.navigation.risk(ai, location) + location.distance_to(rear) * 1.5
		if cost < best_cost:
			best = location
			best_cost = cost
	return best if best_cost < INF else ai.navigation.choose_step(ai, away.orthogonal() * ai.side, radius)
