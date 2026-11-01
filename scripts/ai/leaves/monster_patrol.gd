@tool
extends ActionLeaf
## Kept at this path for existing scene references; no autonomous patrol.
func tick(_actor: Node, blackboard: Blackboard) -> int:
	var mind: Dictionary = blackboard.get_value("mind")
	mind.phase = "alert"
	mind.decision = "alert"
	return SUCCESS
