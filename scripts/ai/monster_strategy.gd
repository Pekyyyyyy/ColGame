extends RefCounted
class_name MonsterStrategy
## Gameplay data and queries only. Beehave selects actions; frame owns all memory.
const WARNING_TICKS := 48
const ATTACK_TICKS := 12
const RECOVER_TICKS := 48
const CALM_INVESTIGATION_RANGE := 96.0 # 3 meters
static func initial(point: Vector2) -> Dictionary:
	return {"phase": "alert", "until": -1, "goal": point, "direction": Vector2.RIGHT,
		"velocity": Vector2.ZERO, "heard_tick": -1, "next_sound": 0,
		"evidence": {}, "target_id": 0, "sound_hold_until": -1, "consumed": {},
		"round_start": -1, "round_kind": "", "search_used": 0, "search_started": false,
		"search_origin": point, "search_step": -1, "tail_until": -1,
		"pause_until": -1, "calm_cycle": -999, "last_tick": -1,
		"gap_until": -1, "gap_origin": point, "request_tick": -1, "last_target": 0,
		"contact": {}, "rhythm": {}, "last_stage": "", "decision": "alert",
		"progress_point": point, "progress_tick": -1, "blocked_attempts": 0,
		"wander": AIWander.initial(point)}

static func committed(mind: Dictionary) -> bool:
	return mind.phase in ["warning", "attack", "recover"]

static func sound_score(evidence: Dictionary, now: int) -> float:
	return (2.0 if evidence.get("kind", "step") == "charge" else 1.0) * AIEvidence.confidence(now - int(evidence.tick)) / (1.0 + float(evidence.get("distance", 0)) / 192.0)

static func hear(mind: Dictionary, event: Dictionary, distance: float, now: int) -> void:
	if event.type not in ["step", "charge", "item_use", "can_step"] or now - int(event.tick) >= 480:
		return
	var observation := {"id": event.actor, "position": event.position, "tick": event.tick,
		"height": event.get("height", -1), "kind": event.type, "source": "sound", "distance": distance}
	if not AIEvidence.remember(mind.evidence, observation):
		return
	if event.type == "can_step":
		var previous: Dictionary = mind.get("lure", {})
		if previous.get("arrival", -1) != now or distance < previous.distance:
			mind.lure = {"id": event.actor, "arrival": now, "distance": distance}
	if committed(mind):
		return
	var lure: Dictionary = mind.get("lure", {})
	if now - int(lure.get("arrival", -1000)) < 180 and mind.evidence.has(lure.id):
		mind.target_id = lure.id
		mind.heard_tick = mind.evidence[lure.id].tick
		return
	var current: Dictionary = mind.evidence.get(mind.target_id, {})
	var candidate: Dictionary = mind.evidence[event.actor]
	var stronger := current.is_empty() or sound_score(candidate, now) > sound_score(current, now)
	if not current.is_empty() and is_equal_approx(sound_score(candidate, now), sound_score(current, now)):
		stronger = candidate.tick > current.tick or candidate.tick == current.tick and candidate.distance < current.get("distance", INF)
	var interrupt: bool = event.type == "charge" and (current.is_empty() or sound_score(candidate, now) >= sound_score(current, now) * 1.2)
	if mind.target_id == event.actor or current.is_empty() or (stronger and (now >= mind.sound_hold_until or interrupt)):
		if mind.target_id != event.actor:
			mind.sound_hold_until = now + 60
		mind.target_id = event.actor
		mind.heard_tick = event.tick
		if not mind.search_started:
			mind.goal = event.position

static func limits(world, mind: Dictionary, now: int) -> Dictionary:
	var rhythm := AIRhythm.sample(now - world.game.start_tick)
	var radius: float = world.game.rules.safe_radius(now - world.game.start_tick)
	var calm: bool = rhythm.phase == "calm" or mind.round_kind == "calm"
	return {"open": rhythm.phase == "pressure" or (rhythm.phase == "calm" and rhythm.remaining <= AIRhythm.CALM),
		"stopped": radius <= 64, "global": rhythm.phase != "pressure" or radius <= 192,
		"investigate": 120 if calm else 360 if radius <= 192 else 720,
		"total": 180 if calm else 480 if radius <= 192 else 960,
		"search": 60 if calm else 120 if radius <= 192 else 240,
		"radius": 0.0 if calm else 48.0 if radius <= 192 else 96.0,
		"speed": 51.2 if calm else 96.0 if radius <= 192 else 115.2}

static func close_round(mind: Dictionary) -> void:
	mind.round_start = -1
	mind.round_kind = ""
	mind.search_started = false
	mind.search_used = 0
	mind.tail_until = -1
	if not committed(mind):
		mind.phase = "alert"

static func pause(mind: Dictionary, now: int) -> void:
	close_round(mind)
	mind.pause_until = maxi(mind.pause_until, now + 180)
	mind.phase = "pause"
	mind.decision = "stop_pursuit"

static func start_round(mind: Dictionary, evidence: Dictionary, now: int) -> void:
	if mind.round_start >= 0:
		return
	if mind.decision in ["wander", "wander_wait"]:
		mind.progress_tick = -1
		mind.blocked_attempts = 0
		mind.detour_until = -1
	mind.round_start = now
	mind.round_kind = mind.rhythm.phase
	mind.search_used = 0
	mind.search_started = false
	mind.tail_until = -1
	mind.consumed[evidence.id] = evidence.tick
	if mind.round_kind == "calm":
		mind.calm_cycle = mind.rhythm.cycle

static func can_start(mind: Dictionary, evidence: Dictionary, now: int) -> bool:
	if evidence.is_empty() or now < mind.pause_until or now - int(evidence.tick) > 120:
		return false
	if mind.rhythm.phase == "calm" and mind.calm_cycle == mind.rhythm.cycle:
		return false
	return int(evidence.tick) > int(mind.consumed.get(evidence.id, -1))

static func prepare(world, monster, now: int) -> void:
	var mind: Dictionary = world.frame.monsters[monster.index]
	if mind.last_tick == now:
		return
	var elapsed := maxi(0, now - int(mind.last_tick)) if mind.last_tick >= 0 else 0
	mind.last_tick = now
	if mind.phase == "search" and mind.decision == "search":
		mind.search_used += elapsed
	mind.rhythm = AIRhythm.sample(now - world.game.start_tick)
	var stage: String = "%s:%d" % [mind.rhythm.phase, mind.rhythm.cycle]
	if mind.rhythm.phase == "release" and mind.last_stage != stage:
		close_round(mind)
	mind.last_stage = stage
	for id in mind.evidence.keys():
		if now - int(mind.evidence[id].tick) >= 480:
			mind.evidence.erase(id)
	var point: Vector2 = monster.direct_state.transform.origin
	var nearest: Dictionary = {}
	var nearest_group: Array[Dictionary] = []
	var distance := 48.001
	for actor in world.game.actors:
		if actor.confirmed_dead:
			mind.evidence.erase(actor.actor_id)
		var location: Vector2 = actor.direct_state.transform.origin
		if actor.death_tick >= 0 or actor.height_layer != 0:
			continue
		var candidate := point.distance_to(location)
		if candidate > 48:
			continue
		if not world.game.arena.has_clear_path(point, location):
			continue
		if candidate < distance - 0.01:
			nearest_group.clear()
			distance = candidate
		if absf(candidate - distance) <= 0.01:
			nearest_group.append({"id": actor.actor_id, "position": location, "tick": now, "height": 0, "source": "contact"})
	if mind.rhythm.phase == "pressure":
		for item in world.frame.devices:
			if item.kind != FieldItemRules.Kind.CAN:
				continue
			var reach := point.distance_to(item.position)
			if reach > minf(48.0, distance) or not world.game.arena.has_clear_path(point, item.position):
				continue
			if reach < distance - 0.01:
				nearest_group.clear()
				distance = reach
			nearest_group.append({"id": item.id, "position": item.position, "tick": now, "height": 0, "source": "contact"})
	nearest_group.sort_custom(func(a, b): return a.id < b.id)
	if not nearest_group.is_empty():
		nearest = nearest_group[0]
		for candidate in nearest_group:
			if candidate.id > mind.last_target:
				nearest = candidate
				break
	mind.contact = nearest
	if nearest.is_empty():
		mind.request_tick = -1
	elif mind.request_tick < 0:
		mind.request_tick = now
	if not nearest.is_empty():
		AIEvidence.remember(mind.evidence, nearest)

static func within_investigation_range(mind: Dictionary, point: Vector2, evidence: Dictionary) -> bool:
	return (mind.rhythm.phase != "calm" and mind.round_kind != "calm") or point.distance_squared_to(evidence.position) <= CALM_INVESTIGATION_RANGE * CALM_INVESTIGATION_RANGE

static func selected(mind: Dictionary, now: int, point: Vector2) -> Dictionary:
	var lure: Dictionary = mind.get("lure", {})
	if not committed(mind) and now - int(lure.get("arrival", -1000)) < 180 and mind.evidence.has(lure.id) and within_investigation_range(mind, point, mind.evidence[lure.id]):
		mind.target_id = lure.id
	var current: Dictionary = mind.evidence.get(mind.target_id, {})
	if not current.is_empty() and now - int(current.tick) < 480 and within_investigation_range(mind, point, current):
		return current
	var best: Dictionary = {}
	for evidence in mind.evidence.values():
		if evidence.source == "sound" and within_investigation_range(mind, point, evidence) and (best.is_empty() or sound_score(evidence, now) > sound_score(best, now)):
			best = evidence
	if not best.is_empty():
		mind.target_id = best.id
	return best

static func blocked_by_chain(world, monster, now: int, include_gap: bool) -> bool:
	var mind: Dictionary = world.frame.monsters[monster.index]
	var settings := limits(world, mind, now)
	var point: Vector2 = monster.direct_state.transform.origin
	for other in world.game.monsters:
		var other_mind: Dictionary = world.frame.monsters[other.index]
		if other != monster and committed(other_mind) and (settings.global or point.distance_to(other.direct_state.transform.origin) <= 96):
			return true
		if include_gap and now < other_mind.gap_until and (other == monster or settings.global or point.distance_to(other_mind.gap_origin) <= 96):
			return true
	return false

static func can_attack(world, monster, now: int) -> bool:
	var mind: Dictionary = world.frame.monsters[monster.index]
	var settings := limits(world, mind, now)
	if settings.stopped or mind.contact.is_empty():
		return false
	var calm: bool = mind.rhythm.phase == "calm"
	if not calm:
		if not settings.open or now < mind.pause_until or mind.tail_until >= 0:
			return false
		if mind.round_start < 0 and not can_start(mind, mind.contact, now):
			return false
		if mind.round_start >= 0 and (now - int(mind.round_start) >= settings.total or mind.round_kind == "calm" and mind.get("short_attacked", false)):
			return false
	if blocked_by_chain(world, monster, now, true):
		return false
	var count: int = world.game.monsters.size()
	var last: int = world.frame.get("last_monster_attacker", -1)
	for other in world.game.monsters:
		if other == monster:
			continue
		var peer: Dictionary = world.frame.monsters[other.index]
		if peer.request_tick < 0 or committed(peer) or now < peer.gap_until:
			continue
		if not calm and (now < peer.pause_until or peer.tail_until >= 0):
			continue
		if not settings.global and monster.direct_state.transform.origin.distance_to(other.direct_state.transform.origin) > 96:
			continue
		if peer.request_tick < mind.request_tick or (peer.request_tick == mind.request_tick and posmod(other.index - last - 1, count) < posmod(monster.index - last - 1, count)):
			return false
	return true

static func begin_search(mind: Dictionary, point: Vector2) -> void:
	if not mind.search_started:
		mind.search_started = true
		mind.search_origin = point
		mind.search_step = -1
	mind.phase = "search"
