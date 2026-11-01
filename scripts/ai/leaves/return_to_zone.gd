@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	if ai.safe_radius <= 0 or ai.safe_radius > 10000:
		return FAILURE
	if ai.decision == "return_to_zone" and ai.point.distance_to(ai._goal) > 18 and ai._goal.distance_to(ai.arena.center) < ai.safe_radius - minf(16, ai.safe_radius * 0.25):
		return RUNNING
	# No route search is needed while even the furthest ordinary route is safe.
	if ai.point.distance_to(ai.arena.center) + 64 < ai.actor.rules.safe_radius(ai.tick - ai.actor.get_parent().start_tick + 360):
		return FAILURE
	var goal: Vector2 = ai.zone_goal()
	var distance: float = ai.route_length(goal)
	if distance == INF:
		return FAILURE
	var travel_ticks := ceili(distance / ai.actor.rules.move_speed * 60) + 30
	if ai.actor.height_layer == 1:
		travel_ticks += ai.actor.rules.climb_ticks
	var future: float = ai.actor.rules.safe_radius(ai.tick - ai.actor.get_parent().start_tick + travel_ticks + 72)
	if ai.point.distance_to(ai.arena.center) <= future - minf(16, future * 0.25):
		return FAILURE
	if ai.actor.height_layer == 1:
		ai.request_interact = true
		ai.choose_goal(ai.point, "leave_platform")
	else:
		ai.choose_goal(goal, "return_to_zone")
	return RUNNING
