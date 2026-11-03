extends RefCounted
class_name BotPerception
## The only adapter that samples actors. All tactical evidence passes a reaction queue.
var visible: Array[Dictionary] = []
var target: Dictionary = {}
var selected: Dictionary = {}
var memories: Dictionary = {}
var threats: Array[Dictionary] = []
var known_traps: Dictionary = {}
var known_pads: Dictionary = {}
var visible_monsters: Array[Vector2] = []
var visible_cans: Array = []
var _identified_cans: Dictionary = {}
var _visible_traps: Dictionary = {}
var _monster_marks: Dictionary = {}
var _sounds: Array[Dictionary] = []
var _seen_events: Dictionary = {}
var _pending: Array[Dictionary] = []
var _confirmed_dead: Dictionary = {}
var _last_target := 0
var _selected_at := -1
var _next_selection := -1
var reaction_override := -1 # Test seam; normal play always uses the difficulty profile.

func hear(event: Dictionary, _self_id: int) -> void:
	if event.type in ["item_break", "item_kick"]:
		return
	if _seen_events.has(event.id):
		return
	_seen_events[event.id] = event.tick
	var sound := event.duplicate(true)
	sound.cursor = event.tick
	_sounds.append(sound)

func update(actor: PlayerActor, actors: Array[PlayerActor], arena: ColGameArena, tick: int, profile: BotProfile) -> void:
	var delay := reaction_override if reaction_override >= 0 else profile.reaction_ticks(actor.slot)
	var frame := {"ready": tick + delay, "tick": tick, "visible": [], "dead": [], "traps": {}, "pads": {}, "monsters": [], "threats": [], "cans": []}
	var game = actor.get_parent()
	game.bot_acoustics.capture(game, tick)
	for item in game.world.frame.devices:
		if item.kind == FieldItemRules.Kind.CAN and can_see(actor, arena, item.position, tick):
			frame.cans.append({"id": item.id, "kind": "can", "position": item.position, "tick": tick})
	for other in actors:
		var location: Vector2 = other.direct_state.transform.origin
		if other == actor:
			continue
		var seen_now := can_see(actor, arena, location, tick)
		if other.confirmed_dead or (seen_now and other.death_tick >= 0):
			frame.dead.append(other.actor_id)
			continue
		if not seen_now:
			continue
		frame.visible.append({"id": other.actor_id, "position": location, "facing": other.facing, "action": other.action, "height": other.height_layer, "platform": other.platform_index, "tick": tick, "source": "vision", "since": tick, "recover_until": -1})
		if other.height_layer == actor.height_layer and other.action in [ActorState.Action.CHARGE, ActorState.Action.DASH]:
			frame.threats.append({"origin": location, "direction": other.facing, "length": actor.rules.dash_speed * actor.rules.dash_ticks / 60.0, "width": actor.rules.body_radius * 2 + 12, "charge": other.action == ActorState.Action.CHARGE})
	if actor.rules.environment_enabled:
		for index in arena.traps.size():
			var location: Vector2 = arena.traps[index]
			if can_see(actor, arena, location, tick):
				frame.traps[index] = {"position": location, "phase": game.world.frame.traps[index].phase, "tick": tick}
		for monster in game.monsters:
			var location: Vector2 = monster.direct_state.transform.origin
			if not can_see(actor, arena, location, tick):
				continue
			frame.monsters.append(location)
			var mind: Dictionary = game.world.frame.monsters[monster.index]
			if actor.height_layer == 0 and mind.phase in ["warning", "attack"]:
				frame.threats.append({"origin": location, "direction": mind.direction, "length": 38.4, "width": 12.8 + actor.rules.body_radius + 8, "charge": false})
	if actor.rules.high_points_enabled:
		for index in arena.platforms.size():
			if (actor.platform_index == index and actor.height_layer == 1) or actor.direct_state.transform.origin.distance_to(arena.ladder_position(index, 0)) < 35 or actor.direct_state.transform.origin.distance_to(arena.ladder_position(index, 1)) < 35:
				frame.pads[index] = game.world.frame.pads[index].duplicate()
	_pending.append(frame)
	_listen(actor, tick, delay)
	while not _pending.is_empty() and int(_pending.front().ready) <= tick:
		_apply(_pending.pop_front(), actor)
	for id in memories.keys():
		if tick - int(memories[id].tick) >= profile.memory_ticks:
			memories.erase(id)
	for id in _identified_cans.keys():
		if tick - _identified_cans[id].tick >= actor.rules.item_rules.bell_hold:
			_identified_cans.erase(id)
	for id in _seen_events.keys():
		if tick - int(_seen_events[id]) > profile.memory_ticks + 120:
			_seen_events.erase(id)
	if tick >= _next_selection:
		_next_selection = tick + profile.think_interval
		_select(actor, arena, tick, profile)
	target = {}
	selected = memories.get(_last_target, {})
	for observation in visible:
		if observation.id == _last_target:
			target = memories.get(_last_target, {})
			break

func _apply(frame: Dictionary, actor: PlayerActor) -> void:
	if frame.has("evidence"):
		var observation: Dictionary = frame.evidence
		var kind: String = observation.get("kind", "player")
		if kind == "can":
			_recognize_can(observation)
		elif kind == "monster":
			_monster_marks[observation.id] = observation
		elif kind == "player" and observation.id != actor.actor_id and not _confirmed_dead.has(observation.id):
			var known: Dictionary = _identified_cans.get(observation.get("device", 0), {})
			if not known.is_empty() and known.position.distance_to(observation.position) <= 16:
				return
			AIEvidence.remember(memories, observation)
		return
	visible.clear()
	for id in frame.dead:
		_confirmed_dead[id] = true
		memories.erase(id)
	for observation in frame.visible:
		var previous: Dictionary = memories.get(observation.id, {})
		if previous.get("source", "") == "vision" and int(observation.tick) - int(previous.tick) <= 2:
			observation.since = previous.get("since", observation.tick)
			observation.recover_until = previous.get("recover_until", -1)
			if previous.get("action", -1) == ActorState.Action.DASH and observation.action != ActorState.Action.DASH:
				observation.recover_until = observation.tick + actor.rules.dash_cooldown_ticks
		AIEvidence.remember(memories, observation)
		visible.append(observation)
	threats.assign(frame.threats)
	visible_monsters.assign(frame.monsters)
	visible_cans.assign(frame.get("cans", []))
	for can in visible_cans:
		_recognize_can(can)
	_visible_traps = frame.traps
	known_traps.merge(frame.traps, true)
	known_pads.merge(frame.pads, true)

func _recognize_can(observation: Dictionary) -> void:
	if _identified_cans.get(observation.id, {}).get("tick", -1) > observation.tick:
		return
	_identified_cans[observation.id] = observation
	for id in memories.keys():
		var clue: Dictionary = memories[id]
		if clue.get("device", 0) == observation.id and clue.position.distance_to(observation.position) <= 16:
			memories.erase(id)

func _select(actor: PlayerActor, arena: ColGameArena, tick: int, profile: BotProfile) -> void:
	var scores: Dictionary = {}
	var best := -INF
	var best_id := 0
	for observation in memories.values():
		var score := _score(actor, arena, observation, tick)
		scores[observation.id] = score
		if score > best:
			best = score
			best_id = observation.id
	if scores.has(_last_target) and scores[_last_target] != -INF:
		var pressure: bool = AIRhythm.sample(tick - actor.get_parent().start_tick).phase == "pressure"
		var hold := profile.pressure_target_hold_ticks if pressure else profile.target_hold_ticks
		var margin := maxf(absf(scores[_last_target]) * 0.2, profile.target_switch_margin)
		if tick - _selected_at < hold or best < scores[_last_target] + margin:
			return
	if _last_target != best_id:
		_last_target = best_id
		_selected_at = tick

func _score(actor: PlayerActor, arena: ColGameArena, observation: Dictionary, tick: int) -> float:
	var point: Vector2 = actor.direct_state.transform.origin
	var destination: Vector2 = observation.position
	var same_height: bool = observation.get("height", -1) == actor.height_layer
	if not same_height and observation.get("platform", -1) >= 0:
		var first := arena.ladder_position(observation.platform, 0)
		var second := arena.ladder_position(observation.platform, 1)
		destination = first if point.distance_to(first) < point.distance_to(second) else second
	var path := arena.find_path(point, destination) if actor.height_layer == 0 else PackedVector2Array([point, destination])
	if path.is_empty() or path[path.size() - 1].distance_to(destination) > 40:
		return -INF
	var length := 0.0
	var previous := point
	var danger := 0.0
	var known_hazards := hazards(tick)
	for waypoint in path:
		length += previous.distance_to(waypoint)
		for threat in threats:
			if BotNavigation.threatens(threat, waypoint):
				danger = 1.0
		for hazard in known_hazards:
			if Geometry2D.get_closest_point_to_segment(hazard, previous, waypoint).distance_to(hazard) < 48:
				danger = 1.0
		previous = waypoint
	var opportunity := 1.0 if same_height and arena.has_clear_path(point, destination, actor.rules.body_radius, actor.height_layer) else 0.0
	var recovery := 1.0 if observation.get("recover_until", -1) > tick else 0.0
	return 3 * AIEvidence.confidence(tick - int(observation.tick)) + 2 * opportunity + recovery - 2 * danger - length / 256.0

func best_memory(_point: Vector2, tick: int, profile: BotProfile) -> Dictionary:
	if not selected.is_empty() and tick - int(selected.tick) < profile.memory_ticks:
		return selected
	return {}

func hazards(tick: int) -> PackedVector2Array:
	var result := PackedVector2Array(visible_monsters)
	for index in known_traps:
		if not _visible_traps.has(index) or _visible_traps[index].phase != "reset":
			result.append(known_traps[index].position)
	for mark in _monster_marks.values():
		if tick - int(mark.tick) <= 90:
			result.append(mark.position)
	return result

static func can_see(actor: PlayerActor, arena: ColGameArena, location: Vector2, tick: int) -> bool:
	var enhanced := actor.has_elevated_vision(tick)
	var offset: Vector2 = location - actor.direct_state.transform.origin
	var distance := actor.rules.elevated_view_distance if enhanced else actor.rules.view_distance
	var view_cos := -1.0 if enhanced else cos(deg_to_rad(actor.rules.view_cone_degrees * 0.5))
	return offset.length() <= distance and (offset.is_zero_approx() or actor.facing.dot(offset.normalized()) >= view_cos) and arena.has_clear_sight(location - offset, location, 0, enhanced)

func _listen(actor: PlayerActor, tick: int, delay: int) -> void:
	var pending: Array[Dictionary] = []
	var game = actor.get_parent()
	for event in _sounds:
		if not event.has("audible"):
			event.audible = event.actor == actor.actor_id
			event.delivered = false
		var end_tick := int(event.tick) + ceili(float(event.get("range", actor.rules.echo_distance)) / event.get("speed", actor.rules.echo_speed) * 60.0)
		var frames: Array = game.bot_acoustics.sample(game, event, tick)
		if event.type == "bell":
			var reception := BotAcoustics.bell_reception(frames, actor.actor_id, tick, actor.rules.item_rules.bell_hold)
			if reception.received and actor.height_layer == 0:
				for hit in reception.hits:
					if event.get("sent", {}).has(hit.id):
						continue
					if not event.has("sent"):
						event.sent = {}
					event.sent[hit.id] = true
					hit.source = "echo"
					_pending.append({"ready": tick + delay, "evidence": hit})
			if tick < end_tick:
				pending.append(event)
			continue
		for frame in frames:
			var sample_tick: int = frame.tick
			if sample_tick <= int(event.cursor):
				continue
			var hits: Array = frame.hits
			if hits.any(func(hit): return hit.id == actor.actor_id):
				event.audible = true
			if not event.audible:
				continue
			if not event.delivered and event.actor != actor.actor_id and event.type in ["step", "charge", "can_step", "item_use"]:
				event.delivered = true
				var clue := {"id": event.actor, "position": event.position, "tick": event.tick, "source": "sound", "height": event.get("height", -1), "sound_type": "charge" if event.type == "charge" else "step"}
				if event.type == "can_step":
					_anonymize(clue, event)
				_pending.append({"ready": tick + delay, "evidence": clue})
			for hit in hits:
				if hit.id == actor.actor_id:
					continue
				var observation := {"id": hit.id, "kind": hit.kind, "position": hit.position, "tick": sample_tick, "source": "echo", "height": hit.get("height", -1)}
				if hit.id <= -1000 and hit.kind == "player":
					_anonymize(observation, event)
				_pending.append({"ready": tick + delay, "evidence": observation})
		event.cursor = tick
		if tick < end_tick:
			pending.append(event)
	_sounds = pending

func _anonymize(clue: Dictionary, event: Dictionary) -> void:
	clue.device = clue.id
	# Each unverified pulse is a separate clue, never a persistent player's identity.
	clue.id = -1000000 - hash([event.id, clue.id])
