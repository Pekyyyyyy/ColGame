extends RefCounted
class_name AIEvidence
## Value-only evidence; timestamps are observation/emission time, not delivery time.
static func confidence(age: int) -> float:
	if age < 0 or age >= 480:
		return 0.0
	return lerpf(1.0, 0.3, age / 180.0) if age <= 180 else lerpf(0.3, 0.0, (age - 180) / 300.0)

static func remember(records: Dictionary, observation: Dictionary) -> bool:
	var id: int = observation.id
	var previous: Dictionary = records.get(id, {})
	if not previous.is_empty() and int(previous.tick) >= int(observation.tick):
		return false
	var result := observation.duplicate(true)
	var samples: Array = previous.get("samples", []).duplicate(true)
	if not previous.is_empty() and (samples.is_empty() or int(previous.tick) - int(samples.back().tick) >= 12):
		samples.append({"position": previous.position, "tick": previous.tick, "height": previous.get("height", -1), "action": previous.get("action", -1)})
	while not samples.is_empty() and int(result.tick) - int(samples.front().tick) > 72:
		samples.pop_front()
	result.samples = samples
	result.velocity = Vector2.ZERO
	if result.get("height", -1) >= 0 and result.get("action", -1) not in [ActorState.Action.DASH, ActorState.Action.CLIMB]:
		for sample in samples:
			var interval: int = result.tick - sample.tick
			var offset: Vector2 = result.position - sample.position
			if interval < 12 or interval > 72 or offset.length() < 16:
				continue
			if sample.height != result.height or sample.action in [ActorState.Action.DASH, ActorState.Action.CLIMB]:
				continue
			var velocity := offset / (interval / 60.0)
			if velocity.length() > 96.0 * 1.1:
				continue
			var consistent := true
			for recent in samples:
				var segment: Vector2 = result.position - recent.position
				if recent.tick > sample.tick and segment.length() > 4 and segment.normalized().dot(velocity.normalized()) < 0.8:
					consistent = false
			if consistent:
				result.velocity = velocity.limit_length(96.0)
				break
	records[id] = result
	return true

static func predict(evidence: Dictionary, now: int, seconds: float, maximum: float, arena: ColGameArena, radius: float) -> Vector2:
	var point: Vector2 = evidence.position
	if now - int(evidence.tick) > 90 or seconds <= 0:
		return point
	var end: Vector2 = point + (Vector2(evidence.get("velocity", Vector2.ZERO)) * seconds).limit_length(maximum)
	if not arena.has_clear_path(point, end, radius, maxi(0, evidence.get("height", 0))):
		return point
	return end
