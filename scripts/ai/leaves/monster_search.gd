@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var world = blackboard.get_value("world")
	var monster = blackboard.get_value("monster")
	var mind: Dictionary = blackboard.get_value("mind")
	var now: int = blackboard.get_value("tick")
	var point: Vector2 = monster.direct_state.transform.origin
	var evidence := MonsterStrategy.selected(mind, now, point)
	if evidence.get("kind", "") == "can_step" and now - int(evidence.tick) > 180:
		evidence = evidence.duplicate()
		evidence.position = Vector2(evidence.position).snapped(Vector2(64, 64))
	if mind.round_start < 0:
		if evidence.is_empty() or evidence.source != "sound" or not MonsterStrategy.can_start(mind, evidence, now):
			return FAILURE
		MonsterStrategy.start_round(mind, evidence, now)
		mind.short_attacked = false
	var settings := MonsterStrategy.limits(world, mind, now)
	var investigating: bool = not evidence.is_empty() and evidence.source == "sound" and now - int(mind.round_start) < settings.investigate
	if investigating and (not mind.search_started or int(evidence.tick) > int(mind.get("search_evidence_tick", -1))):
		if mind.search_started and evidence.tick > mind.get("search_evidence_tick", -1):
			mind.search_origin = evidence.position
		mind.goal = evidence.position
		if evidence.get("kind", "") != "can_step" and monster.index % 2 == 1 and mind.round_kind == "pressure" and settings.radius > 48:
			mind.goal = AIEvidence.predict(evidence, now, 0.8, 80, world.game.arena, 16)
			# Prefer the first reachable bend on the route into the predicted lane.
			var forward_path: PackedVector2Array = world.game.arena.find_path(evidence.position, mind.goal)
			for index in range(1, forward_path.size() - 1):
				if forward_path[index].distance_to(evidence.position) <= 80 and forward_path[index - 1].direction_to(forward_path[index]).dot(forward_path[index].direction_to(forward_path[index + 1])) < 0.9:
					mind.goal = forward_path[index]
					break
		var path: PackedVector2Array = world.game.arena.find_path(point, mind.goal)
		if path.is_empty() or (evidence.get("height", 0) == 0 and path[path.size() - 1].distance_to(mind.goal) > 32):
			# A failed route may break sound hold, but never grant a fresh budget.
			var best := -INF
			for alternative in mind.evidence.values():
				if alternative.id == evidence.id or alternative.source != "sound" or not MonsterStrategy.within_investigation_range(mind, point, alternative):
					continue
				var route: PackedVector2Array = world.game.arena.find_path(point, alternative.position)
				if route.is_empty() or route[route.size() - 1].distance_to(alternative.position) > 32:
					continue
				var score := MonsterStrategy.sound_score(alternative, now)
				if score > best:
					best = score
					mind.target_id = alternative.id
					mind.goal = alternative.position
					path = route
			if best == -INF:
				MonsterStrategy.pause(mind, now)
				return SUCCESS
		# Resolve a high-point clue to the ground endpoint; never inspect occupants.
		mind.goal = path[path.size() - 1]
		if point.distance_to(mind.goal) > 19.2:
			mind.phase = "investigate"
			mind.decision = "intercept" if mind.goal != evidence.position else "investigate"
			world.move_monster(monster, mind, minf(settings.speed, 96.0) if now - int(evidence.tick) > 180 else settings.speed)
			return SUCCESS
	if evidence.is_empty() and not mind.search_started:
		MonsterStrategy.pause(mind, now)
		return SUCCESS
	MonsterStrategy.begin_search(mind, evidence.position if not evidence.is_empty() else mind.search_origin)
	if not evidence.is_empty():
		mind.search_evidence_tick = evidence.tick
	if settings.search <= 60:
		mind.phase = "listen"
		mind.tail_until = now + 60
		mind.decision = "listen_tail"
		return SUCCESS
	var step := mini(1, int(mind.search_used) / maxi(1, (int(settings.search) - 60) / 2))
	if step != mind.search_step:
		mind.search_step = step
		var direction := Vector2.from_angle(monster.index * PI * 0.5 + step * PI)
		var rectangle: Rect2 = world.game.arena.bounds.grow(-18)
		var goal: Vector2 = (mind.search_origin + direction * settings.radius).clamp(rectangle.position, rectangle.end)
		var path: PackedVector2Array = world.game.arena.find_path(point, goal)
		mind.goal = path[path.size() - 1] if not path.is_empty() else point
	mind.decision = "search"
	world.move_monster(monster, mind, minf(settings.speed, 96.0))
	return SUCCESS
