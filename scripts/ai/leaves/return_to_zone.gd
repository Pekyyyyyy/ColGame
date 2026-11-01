@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	if ai.point.distance_to(ai.arena.center) <= maxf(0, ai.safe_radius - ai.profile.zone_margin):
		return FAILURE
	if ai.actor.height_layer == 1:
		ai.request_interact = true
		ai.choose_goal(ai.point, "leave_platform")
	elif ai.decision != "return_to_zone" or ai._goal.distance_to(ai.arena.center) > maxf(0, ai.safe_radius - 20) or ai.point.distance_to(ai._goal) < 16:
		ai.choose_goal(ai.zone_goal(), "return_to_zone")
	return RUNNING
