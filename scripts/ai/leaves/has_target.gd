@tool
extends ConditionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	return FAILURE if blackboard.get_value("controller").perception.target.is_empty() else SUCCESS
