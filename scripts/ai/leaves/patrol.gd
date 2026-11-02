@tool
extends ActionLeaf
## Lowest-priority exploration. Beehave owns interruption and re-entry.
var _wander: Dictionary = {}

func before_run(_actor: Node, blackboard: Blackboard) -> void:
	var ai = blackboard.get_value("controller")
	if _wander.is_empty():
		_wander = AIWander.initial(ai.point)
	_wander.until = -1

func interrupt(actor: Node, blackboard: Blackboard) -> void:
	blackboard.get_value("controller").navigation.reset_progress()
	super.interrupt(actor, blackboard)

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	if ai.actor.height_layer != 0:
		ai.choose_goal(ai.point, "alert")
		return RUNNING
	var serial: int = _wander.serial
	var seed: int = ai.actor.get_parent().round_id * 1000003 + (ai.actor.slot + 1) * 8191
	var goal := AIWander.update(_wander, ai.arena, ai.point, ai.actor.rules,
		ai.tick - ai.actor.get_parent().start_tick, ai.tick, seed,
		ai.actor.rules.body_radius, ai.perception.hazards(ai.tick))
	if _wander.serial != serial:
		ai.navigation.reset_progress()
	ai.choose_goal(goal, "wander_wait" if _wander.waiting else "wander")
	return RUNNING
