@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	if ai.actor.transit_until >= 0 or ai.actor.charge_until >= 0 or ai.tick < ai.actor.dash_until:
		ai.choose_goal(ai.point, "committed")
		return RUNNING
	return FAILURE
