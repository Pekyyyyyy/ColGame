@tool
extends ActionLeaf
## No player evidence means no autonomous travel.
func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	ai.choose_goal(ai.point, "alert")
	ai.set_aim(Vector2.from_angle(ai.tick / 60.0 * 0.6 + ai.actor.slot))
	return RUNNING
