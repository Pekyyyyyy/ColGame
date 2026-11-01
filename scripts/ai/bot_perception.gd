extends RefCounted
class_name BotPerception
## Only this adapter reads other actors. Leaves receive observed value snapshots.
var visible: Array[Dictionary] = []
var target: Dictionary = {}
var memories: Dictionary = {}
var threats: Array[Dictionary] = []
var known_traps: Dictionary = {}
var visible_monsters: Array[Vector2] = []
var _sounds: Array[Dictionary] = []
var _seen_events: Dictionary = {}
var _listener_history: Dictionary = {}
var _last_target := 0

func hear(event: Dictionary, self_id: int) -> void:
	if event.actor == self_id or event.type not in ["step", "charge"] or _seen_events.has(event.id):
		return
	_seen_events[event.id] = event.tick
	var sound := event.duplicate(true)
	sound.cursor = event.tick
	_sounds.append(sound)
	if _sounds.size() > 64:
		_sounds.pop_front()

func update(actor: PlayerActor, actors: Array[PlayerActor], arena: ColGameArena, tick: int, profile: BotProfile) -> void:
	var point: Vector2 = actor.direct_state.transform.origin
	_listener_history[tick] = point
	for old_tick in _listener_history.keys():
		if old_tick < tick - 120:
			_listener_history.erase(old_tick)
	_listen(actor, tick, profile)
	visible.clear()
	threats.clear()
	visible_monsters.clear()
	for id in memories.keys():
		if tick - int(memories[id].tick) > profile.memory_ticks:
			memories.erase(id)
	for other in actors:
		if other == actor or other.death_tick >= 0:
			continue
		var location: Vector2 = other.direct_state.transform.origin
		if not can_see(actor, arena, location, tick):
			continue
		var previous: Dictionary = memories.get(other.actor_id, {})
		var observed := {"id": other.actor_id, "position": location, "velocity": other.direct_state.linear_velocity, "facing": other.facing, "action": other.action, "height": other.height_layer, "platform": other.platform_index, "tick": tick, "source": "vision", "since": tick, "recover_until": -1}
		if not previous.is_empty() and previous.source == "vision":
			observed.recover_until = previous.recover_until
			if tick - int(previous.tick) <= profile.think_interval * 2:
				observed.since = previous.since
				if previous.action == ActorState.Action.DASH and other.action != ActorState.Action.DASH:
					observed.recover_until = tick + actor.rules.dash_cooldown_ticks
		memories[other.actor_id] = observed
		visible.append(observed)
		if other.height_layer == actor.height_layer and other.action in [ActorState.Action.CHARGE, ActorState.Action.DASH]:
			var length := actor.rules.dash_speed * actor.rules.dash_ticks / 60.0
			threats.append({"origin": location, "direction": other.facing, "length": length, "width": actor.rules.body_radius * 2 + 12, "charge": other.action == ActorState.Action.CHARGE})
	var game = actor.get_parent()
	if actor.rules.environment_enabled and actor.height_layer == 0:
		for index in arena.traps.size():
			if can_see(actor, arena, arena.traps[index], tick):
				known_traps[index] = {"position": arena.traps[index], "reset_until": game.world.frame.traps[index].until if game.world.frame.traps[index].phase == "reset" else -1}
		for monster in game.monsters:
			var location: Vector2 = monster.direct_state.transform.origin
			if not can_see(actor, arena, location, tick):
				continue
			visible_monsters.append(location)
			var mind: Dictionary = game.world.frame.monsters[monster.index]
			if mind.phase in ["warning", "attack"]:
				threats.append({"origin": location, "direction": mind.direction, "length": 38.4, "width": 12.8 + actor.rules.body_radius + 8, "charge": false})
	target = {}
	var best := INF
	for observed in visible:
		var score := point.distance_to(observed.position)
		if observed.height != actor.height_layer:
			score += 80
		if observed.id == _last_target:
			score -= profile.target_switch_margin
		if score < best:
			best = score
			target = observed
	if not target.is_empty():
		_last_target = target.id

func best_memory(point: Vector2, tick: int, profile: BotProfile) -> Dictionary:
	var result: Dictionary = {}
	var best := INF
	for memory in memories.values():
		if tick - int(memory.tick) > profile.memory_ticks:
			continue
		var score := point.distance_to(memory.position) + (tick - int(memory.tick)) * 0.8
		if memory.id == _last_target:
			score -= 40
		if score < best:
			best = score
			result = memory
	return result

func hazards(tick: int) -> PackedVector2Array:
	var result := PackedVector2Array(visible_monsters)
	for trap in known_traps.values():
		if tick >= int(trap.reset_until):
			result.append(trap.position)
	return result

static func can_see(actor: PlayerActor, arena: ColGameArena, location: Vector2, tick: int) -> bool:
	var enhanced := actor.has_elevated_vision(tick)
	var offset: Vector2 = location - actor.direct_state.transform.origin
	var distance := actor.rules.elevated_view_distance if enhanced else actor.rules.view_distance
	var view_cos := -1.0 if enhanced else cos(deg_to_rad(actor.rules.view_cone_degrees * 0.5))
	return offset.length() <= distance and (offset.is_zero_approx() or actor.facing.dot(offset.normalized()) >= view_cos) and arena.has_clear_path(location - offset, location, 0, 1 if enhanced else 0)

func _listen(actor: PlayerActor, tick: int, profile: BotProfile) -> void:
	var pending: Array[Dictionary] = []
	var world: WorldSimulation = actor.get_parent().world
	for event in _sounds:
		var heard := false
		var end_tick := int(event.tick) + ceili(actor.rules.echo_distance / actor.rules.echo_speed * 60.0)
		# Confirmed events can arrive late: test the listener's historical position,
		# never the whole already-traversed wave against its current position.
		for sample_tick in range(maxi(int(event.cursor) + 1, tick - 120), mini(tick, end_tick) + 1):
			if not _listener_history.has(sample_tick):
				continue
			var head := (sample_tick - int(event.tick)) / 60.0 * actor.rules.echo_speed
			if WorldSimulation.arrival_distance(world._wave_paths(event), _listener_history[sample_tick], actor.rules.body_radius, maxf(0, head - actor.rules.echo_speed / 60.0), minf(head, actor.rules.echo_distance)) >= 0:
				heard = true
				var previous: Dictionary = memories.get(event.actor, {})
				if previous.is_empty() or int(previous.tick) < int(event.tick):
					memories[event.actor] = {"id": event.actor, "position": event.position, "tick": event.tick, "source": "sound"}
				break
		event.cursor = tick
		if not heard and tick < end_tick:
			pending.append(event)
	_sounds = pending
	for id in _seen_events.keys():
		if tick - int(_seen_events[id]) > profile.memory_ticks + 120:
			_seen_events.erase(id)
