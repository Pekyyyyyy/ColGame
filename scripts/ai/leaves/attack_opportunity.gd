@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	return SUCCESS if BotAttack.attempt(ai, ai.perception.target, false) else FAILURE
