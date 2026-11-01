@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	if not ai.perception.target.is_empty():
		return FAILURE
	return SUCCESS if BotAttack.attempt(ai, ai.perception.selected, true) else FAILURE
