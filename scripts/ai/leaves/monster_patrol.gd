@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var world = blackboard.get_value("world")
	var monster = blackboard.get_value("monster")
	var mind: Dictionary = blackboard.get_value("mind")
	var point: Vector2 = monster.direct_state.transform.origin
	if point.distance_to(mind.goal) < 20:
		mind.patrol = (mind.patrol + 1) % world.game.arena.layout.monster_patrol_points.size()
		mind.goal = world.game.arena.layout.monster_patrol_points[mind.patrol]
	world.move_monster(monster, mind, 57.6)
	return SUCCESS
