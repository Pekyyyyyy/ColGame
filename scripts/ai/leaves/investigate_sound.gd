@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	var memory: Dictionary = ai.perception.best_memory(ai.point, ai.tick, ai.profile)
	if ai.investigation_started < 0:
		if memory.is_empty() or ai.searched.get(memory.id, -1) >= memory.tick:
			return FAILURE
		ai.investigation_started = ai.tick
		ai.search_started = -1
		ai.search_used = 0
		ai.search_origin = memory.position
		ai.search_id = memory.id
		ai.search_slot = -1
	if ai.tick - ai.investigation_started >= ai.profile.investigation_ticks or ai.search_used >= ai.profile.search_ticks:
		ai.begin_regroup()
		return RUNNING
	if ai.search_started < 0:
		if memory.is_empty():
			ai.begin_regroup()
			return RUNNING
		var goal: Vector2 = memory.position
		if ai.style == BotProfile.Style.INTERCEPT:
			goal = AIEvidence.predict(memory, ai.tick, ai.profile.prediction_time(), 64, ai.arena, ai.actor.rules.body_radius)
		ai.choose_goal(goal, "investigate")
		# Sound alone never reveals a hidden charge direction.
		if memory.get("sound_type", "") == "charge":
			ai.set_aim(ai.point.direction_to(memory.position))
		if ai.point.distance_to(goal) <= 24:
			ai.search_started = ai.tick
			ai.search_origin = memory.position
			ai.search_slot = -1
		return RUNNING
	# Two checks around the frozen source; new steps cannot restart the search clock.
	var section := mini(1, int(ai.search_used) / maxi(1, int(ai.profile.search_ticks) / 2))
	if ai.search_used % maxi(1, int(ai.profile.search_ticks) / 2) < 18:
		ai.choose_goal(ai.point, "listen")
		ai.set_aim(Vector2.from_angle(section * PI + ai.actor.slot))
	elif ai.search_slot != section:
		ai.search_slot = section
		var direction := Vector2.from_angle(section * PI + ai.actor.slot)
		var destination: Vector2 = ai.clamp_goal(ai.search_origin + direction * 64)
		ai.choose_goal(destination if ai.route_length(destination) != INF else ai.point, "search")
	return RUNNING
