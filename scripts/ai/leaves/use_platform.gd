@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var ai = blackboard.get_value("controller")
	if not ai.actor.rules.high_points_enabled:
		return FAILURE
	var target: Dictionary = ai.perception.target
	if ai.actor.height_layer == 1 and ai.actor.platform_index >= 0:
		if ai.platform_since < 0:
			ai.platform_since = ai.tick
		var pad: Dictionary = ai.perception.known_pads.get(ai.actor.platform_index, {})
		var expiring: bool = not pad.is_empty() and pad.end >= 0 and pad.end - ai.tick <= 90
		var no_benefit: bool = target.is_empty() or target.get("height", -1) != 1
		if expiring or (no_benefit and ai.tick - ai.platform_since >= 90):
			ai.request_interact = true
			ai.next_platform_tick = ai.tick + 1200
			ai.choose_goal(ai.point, "leave_platform")
			return RUNNING
		if no_benefit:
			ai.choose_goal(ai.point, "observe_platform")
			ai.set_aim(Vector2.from_angle(ai.tick / 60.0))
			return RUNNING
		return FAILURE
	ai.platform_since = -1
	if ai.tick < ai.regroup_until or ai.tick < ai.next_platform_tick:
		return FAILURE
	var platform: int = target.get("platform", -1) if target.get("height", -1) == 1 else -1
	if platform < 0 and target.is_empty() and not ai.perception.selected.is_empty() and ai.tick - int(ai.perception.selected.tick) <= 180:
		# Scout a nearby known platform only to improve an existing player clue.
		var nearest := 192.0
		for index in ai.arena.platforms.size():
			var distance: float = ai.point.distance_to(ai.arena.platforms[index].get_center())
			if distance < nearest and ai.arena.platforms[index].get_center().distance_to(ai.perception.selected.position) <= ai.actor.rules.elevated_view_distance:
				nearest = distance
				platform = index
	if platform < 0:
		return FAILURE
	var pad: Dictionary = ai.perception.known_pads.get(platform, {})
	if not pad.is_empty() and (pad.get("closing", false) or ai.tick < pad.cooldown or (pad.end >= 0 and pad.end - ai.tick < 150)):
		return FAILURE
	var best := Vector2.ZERO
	var cost := INF
	for side in 2:
		var ladder: Vector2 = ai.arena.ladder_position(platform, side)
		var distance: float = ai.route_length(ladder)
		var travel: float = distance / ai.actor.rules.move_speed * 60 + ai.actor.rules.climb_ticks * 2 + 90
		var radius: float = ai.actor.rules.safe_radius(ai.tick - ai.actor.get_parent().start_tick + ceili(travel))
		if ladder.distance_to(ai.arena.center) > radius - 32:
			continue
		if not pad.is_empty() and pad.end >= 0 and pad.end - ai.tick < distance / ai.actor.rules.move_speed * 60 + 150:
			continue
		var score: float = distance + ai.navigation.risk(ai, ladder)
		if score < cost:
			cost = score
			best = ladder
	if cost == INF:
		return FAILURE
	ai.choose_goal(best, "approach_ladder")
	ai.request_interact = ai.point.distance_to(best) < 33
	return RUNNING
