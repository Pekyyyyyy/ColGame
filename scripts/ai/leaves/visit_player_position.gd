@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	if ai.tick >= ai.visit_until:
		return FAILURE
	var platform: int = ai.actor.platform_index if ai.actor.height_layer == 1 else -1
	var goal: Vector2 = ai.visit_position
	if platform == ai.visit_platform:
		# A player still at the destination occupies a full collision circle.
		if ai.point.distance_to(goal) <= ai.actor.rules.body_radius * 2.0 + 4.0:
			ai.visit_until = -1
			ai.navigation.reset_progress()
			return FAILURE
	elif platform >= 0:
		goal = ai.point
		ai.request_interact = true
	else:
		var world: WorldSimulation = ai.actor.get_parent().world
		if world.usable_ladder(ai.actor, ai.tick).x == ai.visit_platform:
			goal = ai.point
			ai.request_interact = true
		else:
			var best_cost := INF
			for side in 2:
				var ladder: Vector2 = ai.arena.ladder_position(ai.visit_platform, side)
				var cost: float = ai.route_length(ladder)
				if cost < best_cost:
					goal = ladder
					best_cost = cost
			if best_cost == INF:
				return FAILURE
	ai.choose_goal(goal, "visit_player_position")
	return RUNNING
