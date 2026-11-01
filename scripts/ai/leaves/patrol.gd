@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	if ai.point.distance_to(ai._goal) < 35 or ai.decision not in ["patrol", "waiting"]:
		ai._patrol_slot = (ai._patrol_slot + 1) % ai.arena.layout.player_spawns.size()
	var destination: Vector2 = ai.arena.spawn_position(ai._patrol_slot)
	var radius: float = maxf(0, ai.safe_radius - ai.profile.zone_margin - 32)
	if destination.distance_to(ai.arena.center) > radius:
		destination = ai.arena.center + ai.arena.center.direction_to(destination) * radius
	ai.choose_goal(destination, "patrol")
	return RUNNING
