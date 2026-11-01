@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	for threat in ai.perception.threats:
		if BotNavigation.threatens(threat, ai.point):
			var direction: Vector2 = threat.direction
			ai.choose_goal(ai.navigation.choose_step(ai, direction.orthogonal() * ai.side), "evade")
			ai.evade_until = ai.tick + 24
			return RUNNING
	if ai.actor.height_layer == 0:
		for hazard in ai.perception.hazards(ai.tick):
			if ai.point.distance_to(hazard) < 48:
				ai.choose_goal(ai.navigation.choose_step(ai, hazard.direction_to(ai.point)), "avoid_environment")
				return RUNNING
	if ai.tick < ai.evade_until and ai.point.distance_to(ai._goal) > 12:
		return RUNNING
	return FAILURE
