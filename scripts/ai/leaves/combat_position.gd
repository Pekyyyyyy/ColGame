@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	var target: Dictionary = ai.perception.target
	var toward: Vector2 = ai.point.direction_to(target.position)
	var distance: float = ai.point.distance_to(target.position)
	if target.height != ai.actor.height_layer:
		ai.choose_goal(ai.navigation.choose_step(ai, -toward), "avoid_other_height")
	elif ai.tick < ai.actor.cooldown_until:
		var direction: Vector2 = -toward if distance < ai.profile.retreat_distance else toward.orthogonal() * ai.side
		ai.choose_goal(ai.navigation.choose_step(ai, direction), "recover_distance")
	elif ai.actor.rules.rear_hit_required and not ai.actor.rules.is_rear_hit(target.facing, ai.point - target.position):
		ai.choose_goal(ai.navigation.choose_step(ai, toward.orthogonal() * ai.side + toward * 0.25), "flank")
	elif distance > ai.profile.attack_distance:
		ai.choose_goal(target.position - toward * (ai.profile.attack_distance - 16), "approach")
	else:
		ai.choose_goal(ai.navigation.choose_step(ai, toward.orthogonal() * ai.side - toward * 0.25, 65), "flank")
	return RUNNING
