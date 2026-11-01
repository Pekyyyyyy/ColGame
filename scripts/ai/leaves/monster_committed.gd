@tool
extends ActionLeaf
## All persistent monster state lives in the rollback frame, never in leaf fields.
func tick(_actor: Node, blackboard: Blackboard) -> int:
	var mind: Dictionary = blackboard.get_value("mind")
	var now: int = blackboard.get_value("tick")
	if mind.phase == "warning" and now >= mind.until:
		mind.phase = "attack"
		mind.until = now + 12
	elif mind.phase == "attack" and now >= mind.until:
		mind.phase = "recover"
		mind.until = now + 48
	elif mind.phase == "recover" and now >= mind.until:
		mind.phase = "investigate" if now - int(mind.heard_tick) < 180 else "search"
		mind.until = now + 180
		mind.search_origin = mind.goal
		mind.search_step = -1
		mind.search_tick = now
	return SUCCESS if mind.phase in ["warning", "attack", "recover"] else FAILURE
