@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var world = blackboard.get_value("world")
	var monster = blackboard.get_value("monster")
	var mind: Dictionary = blackboard.get_value("mind")
	var now: int = blackboard.get_value("tick")
	var point: Vector2 = monster.direct_state.transform.origin
	if mind.phase not in ["investigate", "search"]:
		return FAILURE
	if mind.phase == "investigate":
		if point.distance_to(mind.goal) < 20 or now - int(mind.heard_tick) > 360:
			mind.phase = "search"
			mind.until = now + 180
			mind.search_origin = point
			mind.search_tick = now
			mind.search_step = -1
		else:
			world.move_monster(monster, mind, 102.4)
			return SUCCESS
	if now >= mind.until:
		mind.phase = "patrol"
		mind.goal = world.game.arena.layout.monster_patrol_points[mind.patrol]
		return FAILURE
	var age := now - int(mind.search_tick)
	var step := age / 45
	if age % 45 < 15:
		return SUCCESS
	if step != int(mind.search_step):
		mind.search_step = step
		var direction := Vector2.from_angle(step * PI * 0.5 + monster.index * PI * 0.25)
		var goal: Vector2 = mind.search_origin + direction * 52
		var rectangle: Rect2 = world.game.arena.bounds.grow(-18)
		goal = goal.clamp(rectangle.position, rectangle.end)
		var path: PackedVector2Array = world.game.arena.find_path(point, goal)
		mind.goal = path[path.size() - 1] if not path.is_empty() else point
	world.move_monster(monster, mind, 57.6)
	return SUCCESS
