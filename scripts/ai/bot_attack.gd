extends RefCounted
class_name BotAttack

static func attempt(ai, target: Dictionary, blind: bool, frontal_only := false) -> bool:
	if target.is_empty() or target.get("height", -1) != ai.actor.height_layer or ai.tick < ai.actor.cooldown_until:
		return false
	var frontal: bool = not blind and target.has("facing") and target.facing.dot(target.position.direction_to(ai.point)) > 0.7
	if frontal != frontal_only or ai.tick < ai.disengage_until:
		return false
	if ai.tick < ai.regroup_until and not ai.self_defence():
		return false
	if target.id == ai.disengage_target and ai.tick < ai.reengage_until and not ai.self_defence():
		return false
	if target.get("action", -1) in [ActorState.Action.DASH, ActorState.Action.CLIMB]:
		return false
	var distance: float = ai.point.distance_to(target.position)
	var reach: float = ai.actor.rules.dash_speed * ai.actor.rules.dash_ticks / 60.0
	if distance > ai.profile.attack_distance:
		return false
	var flight: float = distance / ai.actor.rules.dash_speed
	var commitment: float = ai.actor.rules.charge_ticks / 60.0 + flight
	var velocity: Vector2 = target.get("velocity", Vector2.ZERO)
	var future: Vector2 = target.position + velocity * commitment
	if ai.point.distance_to(future) > reach + ai.actor.rules.body_radius:
		return false
	if not ai.arena.has_clear_path(target.position, future, ai.actor.rules.body_radius, ai.actor.height_layer):
		return false
	var predicted := AIEvidence.predict(target, ai.tick, ai.profile.prediction_time(), 64, ai.arena, ai.actor.rules.body_radius)
	if not ai.navigation.traversable(ai, ai.point, predicted):
		return false
	if ai.actor.rules.rear_hit_required and not frontal and (not target.has("facing") or not ai.actor.rules.is_rear_hit(target.facing, ai.point - target.position)):
		return false
	for threat in ai.perception.threats:
		if BotNavigation.threatens(threat, ai.point) or BotNavigation.threatens(threat, predicted):
			return false
	if ai.actor.height_layer == 0:
		for hazard in ai.perception.hazards(ai.tick):
			if Geometry2D.get_closest_point_to_segment(hazard, ai.point, predicted).distance_to(hazard) < 46:
				return false
	for other in ai.perception.visible:
		if other.id != target.id and other.height == ai.actor.height_layer and ai.point.distance_to(other.position) < distance and Geometry2D.get_closest_point_to_segment(other.position, ai.point, predicted).distance_to(other.position) < ai.actor.rules.body_radius * 2:
			return false
	if ai.actor.outside_since >= 0 and ai.tick - ai.actor.outside_since + commitment * 60 + 30 >= ai.actor.rules.outside_ticks:
		return false
	if blind:
		if ai.tick - int(target.tick) > 30:
			return false
		# Both sides of a narrow lane must constrain movement at the clue point.
		var side: Vector2 = ai.point.direction_to(target.position).orthogonal() * 48
		if ai.arena.has_clear_path(target.position, target.position + side, ai.actor.rules.body_radius, ai.actor.height_layer) or ai.arena.has_clear_path(target.position, target.position - side, ai.actor.rules.body_radius, ai.actor.height_layer):
			return false
	if frontal and not ai.actor.rules.rear_hit_required and target.get("recover_until", -1) <= ai.tick:
		# Stagger opposing charges when a frontal hit can eliminate either player.
		if ai.attack_candidate != target.id or ai.tick - ai.attack_candidate_tick > ai.profile.think_interval * 2:
			ai.attack_candidate_since = ai.tick
		ai.attack_candidate = target.id
		ai.attack_candidate_tick = ai.tick
		if ai.tick - ai.attack_candidate_since < 12 + (ai.actor.slot % 4) * 9:
			ai.set_aim(ai.point.direction_to(predicted))
			ai.choose_goal(ai.point, "line_up_frontal")
			return true
	if ai.tick < ai.attack_retry_at:
		return false
	ai.attack_retry_at = ai.tick + ai.profile.attack_retry_ticks
	ai.attack_candidate = target.id
	if not frontal and ai.random.randf() >= ai.profile.attack_probability(ai.rhythm.phase == "pressure", blind):
		return false
	ai.set_aim(ai.point.direction_to(predicted))
	ai.request_dash = true
	ai._attack_score = ai.actor.get_parent().scores.get(ai.actor.actor_id, 0)
	ai.choose_goal(ai.point, "blind_attack" if blind else "attack")
	return true
