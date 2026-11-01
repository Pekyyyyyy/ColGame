extends RefCounted
class_name BotPerception
## The only adapter that samples actors. All tactical evidence passes a reaction queue.
const EchoPulse = preload("res://scripts/presentation/echo_pulse.gd")
var visible: Array[Dictionary] = []
var target: Dictionary = {}
var selected: Dictionary = {}
var memories: Dictionary = {}
var threats: Array[Dictionary] = []
var known_traps: Dictionary = {}
var known_pads: Dictionary = {}
var visible_monsters: Array[Vector2] = []
var _visible_traps: Dictionary = {}
var _monster_marks: Dictionary = {}
var _sounds: Array[Dictionary] = []
var _seen_events: Dictionary = {}
var _listener_history: Dictionary = {}
var _target_history: Dictionary = {}
var _previous_positions: Dictionary = {}
var _pending: Array[Dictionary] = []
var _confirmed_dead: Dictionary = {}
var _last_target := 0
var _selected_at := -1
var _next_selection := -1
var reaction_override := -1 # Test seam; normal play always uses the difficulty profile.

func hear(event: Dictionary, _self_id: int) -> void:
	if _seen_events.has(event.id):
		return
	_seen_events[event.id] = event.tick
	var sound := event.duplicate(true)
	sound.cursor = event.tick
	_sounds.append(sound)
	if _sounds.size() > 64:
		_sounds.pop_front()

func update(actor: PlayerActor, actors: Array[PlayerActor], arena: ColGameArena, tick: int, profile: BotProfile) -> void:
	var delay := reaction_override if reaction_override >= 0 else profile.reaction_ticks(actor.slot)
	var frame := {"ready": tick + delay, "tick": tick, "visible": [], "dead": [], "traps": {}, "pads": {}, "monsters": [], "threats": []}
	var contacts: Array = []
	var game = actor.get_parent()
	_listener_history[tick] = actor.direct_state.transform.origin
	for other in actors:
		var location: Vector2 = other.direct_state.transform.origin
		if not other.confirmed_dead:
			contacts.append({"id": other.actor_id, "position": location, "previous": _previous_positions.get(other.actor_id, location), "radius": other.rules.body_radius, "height": other.height_layer})
			_previous_positions[other.actor_id] = location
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
			contacts.append({"id": -200 - index, "kind": "trap", "position": location, "previous": location, "radius": 19.2})
			if can_see(actor, arena, location, tick):
				frame.traps[index] = {"position": location, "phase": game.world.frame.traps[index].phase, "tick": tick}
		for monster in game.monsters:
			var location: Vector2 = monster.direct_state.transform.origin
			var id: int = -100 - monster.index
			contacts.append({"id": id, "kind": "monster", "position": location, "previous": _previous_positions.get(id, location), "radius": 14.0})
			_previous_positions[id] = location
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
	_target_history[tick] = contacts
	_pending.append(frame)
	_listen(actor, tick, delay)
	while not _pending.is_empty() and int(_pending.front().ready) <= tick:
		_apply(_pending.pop_front(), actor)
	for old_tick in _listener_history.keys():
		if old_tick < tick - 120:
			_listener_history.erase(old_tick)
			_target_history.erase(old_tick)
	for id in memories.keys():
		if tick - int(memories[id].tick) >= profile.memory_ticks:
			memories.erase(id)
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
		if kind == "trap":
			known_traps[-200 - int(observation.id)] = {"position": observation.position, "phase": "unknown", "tick": observation.tick}
		elif kind == "monster":
			_monster_marks[observation.id] = observation
		elif observation.id != actor.actor_id and not _confirmed_dead.has(observation.id):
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
	_visible_traps = frame.traps
	known_traps.merge(frame.traps, true)
	known_pads.merge(frame.pads, true)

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
	for waypoint in path:
		length += previous.distance_to(waypoint)
		for threat in threats:
			if BotNavigation.threatens(threat, waypoint):
				danger = 1.0
		for hazard in hazards(tick):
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
	return offset.length() <= distance and (offset.is_zero_approx() or actor.facing.dot(offset.normalized()) >= view_cos) and arena.has_clear_path(location - offset, location, 0, 1 if enhanced else 0)

func _listen(actor: PlayerActor, tick: int, delay: int) -> void:
	var pending: Array[Dictionary] = []
	var world: WorldSimulation = actor.get_parent().world
	for event in _sounds:
		if not event.has("pulse"):
			var pulse = EchoPulse.new()
			pulse.paths = world._wave_paths(event)
			pulse.emitter_id = event.actor
			pulse.speed = actor.rules.echo_speed
			pulse.distance = actor.rules.echo_distance
			pulse.audible = event.actor == actor.actor_id
			event.pulse = pulse
			event.delivered = false
		var pulse = event.pulse
		var end_tick := int(event.tick) + ceili(actor.rules.echo_distance / actor.rules.echo_speed * 60.0)
		for sample_tick in range(maxi(int(event.cursor) + 1, tick - 120), mini(tick, end_tick) + 1):
			if not _target_history.has(sample_tick):
				continue
			pulse.age = (sample_tick - 1 - int(event.tick)) / 60.0
			var hits: Array = pulse.advance(1.0 / 60.0, _target_history[sample_tick])
			if hits.any(func(hit): return hit.id == actor.actor_id):
				pulse.audible = true
			if not pulse.audible:
				continue
			if not event.delivered and event.actor != actor.actor_id and event.type in ["step", "charge"]:
				event.delivered = true
				_pending.append({"ready": tick + delay, "evidence": {"id": event.actor, "position": event.position, "tick": event.tick, "source": "sound", "height": event.get("height", -1), "sound_type": event.type}})
			for hit in hits:
				if hit.id == actor.actor_id:
					continue
				var observation := {"id": hit.id, "kind": hit.kind, "position": hit.position, "tick": sample_tick, "source": "echo", "height": -1}
				for contact in _target_history[sample_tick]:
					if contact.id == hit.id:
						observation.height = contact.get("height", -1)
				_pending.append({"ready": tick + delay, "evidence": observation})
		event.cursor = tick
		if tick < end_tick:
			pending.append(event)
	_sounds = pending
