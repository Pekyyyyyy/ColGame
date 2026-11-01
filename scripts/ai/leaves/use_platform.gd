@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	if not ai.actor.rules.high_points_enabled:
		return FAILURE
	var target: Dictionary = ai.perception.target
	if ai.actor.height_layer == 1 and ai.actor.platform_index >= 0:
		var pad: Dictionary = ai.actor.get_parent().world.frame.pads[ai.actor.platform_index]
		if pad.end - ai.tick < ai.actor.rules.climb_ticks + 30 or target.is_empty() or target.height != 1:
			ai.request_interact = true
			ai.choose_goal(ai.point, "leave_platform")
			return RUNNING
		return FAILURE
	if target.is_empty() or target.height == ai.actor.height_layer or target.platform < 0:
		return FAILURE
	var pad: Dictionary = ai.actor.get_parent().world.frame.pads[target.platform]
	if ai.tick < pad.cooldown or (pad.end >= 0 and pad.end - ai.tick < ai.actor.rules.climb_ticks + 90):
		return FAILURE
	var best := Vector2.ZERO
	var cost := INF
	for side in 2:
		var ladder: Vector2 = ai.arena.ladder_position(target.platform, side)
		if ladder.distance_to(ai.arena.center) > ai.safe_radius - 20:
			continue
		var path: PackedVector2Array = ai.arena.find_path(ai.point, ladder, ai.perception.hazards(ai.tick))
		if path.is_empty() or path[path.size() - 1].distance_to(ladder) > 36:
			continue
		var distance := 0.0
		var previous: Vector2 = ai.point
		for waypoint in path:
			distance += previous.distance_to(waypoint)
			previous = waypoint
		if distance < cost:
			cost = distance
			best = ladder
	if cost == INF:
		return FAILURE
	ai.choose_goal(best, "approach_ladder")
	ai.request_interact = ai.point.distance_to(best) < 33
	return RUNNING
