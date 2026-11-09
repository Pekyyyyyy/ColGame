@tool
extends ActionLeaf

@export var frontal_only := false

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	return SUCCESS if BotAttack.attempt(ai, ai.perception.target, false, frontal_only) else FAILURE
