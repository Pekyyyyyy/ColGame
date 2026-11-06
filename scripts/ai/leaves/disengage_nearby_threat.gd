@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	return SUCCESS if ai.try_disengage(ai.nearby_threat()) else FAILURE
