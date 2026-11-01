@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	if ai.tick >= ai.regroup_until or ai.self_defence():
		return FAILURE
	ai.choose_goal(ai.point, "regroup")
	return RUNNING
