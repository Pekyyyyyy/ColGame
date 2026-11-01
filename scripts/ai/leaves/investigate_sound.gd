@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	var memory: Dictionary = ai.perception.best_memory(ai.point, ai.tick, ai.profile)
	if memory.is_empty() or ai.searched.get(memory.id, -1) >= memory.tick:
		return FAILURE
	if ai.search_id != memory.id or ai.search_origin.distance_to(memory.position) > 40:
		ai.search_id = memory.id
		ai.search_origin = memory.position
		ai.search_started = -1
		ai.search_slot = 0
	if ai.search_started < 0:
		ai.choose_goal(memory.position, "investigate")
		if ai.point.distance_to(memory.position) <= 26:
			ai.search_started = ai.tick
		return RUNNING
	if ai.tick - ai.search_started >= ai.profile.search_ticks:
		ai.searched[memory.id] = memory.tick
		ai.search_started = -1
		return FAILURE
	var age: int = ai.tick - ai.search_started
	var section := age / 45
	if age % 45 < 18:
		ai.choose_goal(ai.point, "listen")
		ai.aim = Vector2.from_angle(section * PI * 0.5 + ai.actor.slot)
		ai._hold_aim = true
	elif ai.search_slot != section + 1:
		ai.search_slot = section + 1
		var direction := Vector2.from_angle(section * PI * 0.5 + ai.actor.slot)
		ai.choose_goal(ai.navigation.choose_step(ai, direction, 55), "search")
	return RUNNING
