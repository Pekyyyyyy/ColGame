extends RefCounted
class_name BotAcoustics
## Host input-gathering cache, never rollback state or shared tactical memory.
## A wave hits physical bodies once; each listener still filters by its own arrival.
const EchoPulse = preload("res://scripts/presentation/echo_pulse.gd")
const HISTORY_TICKS := 120
var _tick := -1
var _history: Dictionary = {}
var _previous: Dictionary = {}
var _streams: Dictionary = {}
var wave_steps := 0

func capture(game, tick: int) -> void:
	if tick == _tick:
		return
	if tick < _tick:
		_history.clear()
		_previous.clear()
		_streams.clear()
	_tick = tick
	var contacts: Array = []
	for actor in game.actors:
		if not actor.confirmed_dead:
			_add_contact(contacts, actor.actor_id, actor.direct_state.transform.origin, actor.rules.body_radius, "player", actor.height_layer)
	for item in game.world.frame.devices:
		_add_contact(contacts, item.id, item.position, game.world.items.radius_of(item), "can" if item.kind == FieldItemRules.Kind.CAN else "bell", 0)
		contacts.back().disguise_radius = game.rules.body_radius
	if game.rules.environment_enabled:
		for monster in game.monsters:
			_add_contact(contacts, -100 - monster.index, monster.direct_state.transform.origin, 14.0, "monster", 0)
	_history[tick] = contacts
	for old in _history.keys():
		if old < tick - HISTORY_TICKS:
			_history.erase(old)
	for key in _streams.keys():
		if _streams[key].emitted < tick - 180:
			_streams.erase(key)

func _add_contact(contacts: Array, id: int, point: Vector2, radius: float, kind: String, height: int) -> void:
	contacts.append({"id": id, "position": point, "previous": _previous.get(id, point), "radius": radius, "kind": kind, "height": height})
	_previous[id] = point

func sample(game, event: Dictionary, tick: int) -> Array:
	var key: String = event.id + str(event.position)
	if not _streams.has(key):
		var pulse = EchoPulse.new()
		pulse.paths = game.world._wave_paths(event)
		pulse.emitter_id = event.actor
		pulse.kind = event.type
		pulse.speed = event.get("speed", game.rules.echo_speed)
		pulse.distance = event.get("range", game.rules.echo_distance)
		_streams[key] = {"pulse": pulse, "cursor": event.tick, "emitted": event.tick, "frames": []}
	var stream: Dictionary = _streams[key]
	var end_tick := int(event.tick) + ceili(stream.pulse.distance / stream.pulse.speed * 60.0)
	var available := mini(_tick, tick)
	for sample_tick in range(maxi(int(stream.cursor) + 1, available - HISTORY_TICKS), mini(available, end_tick) + 1):
		if not _history.has(sample_tick):
			continue
		stream.pulse.age = (sample_tick - 1 - int(event.tick)) / 60.0
		var hits: Array = stream.pulse.advance(1.0 / 60.0, _history[sample_tick])
		wave_steps += 1
		if not hits.is_empty():
			stream.frames.append({"tick": sample_tick, "hits": hits})
	stream.cursor = maxi(stream.cursor, available)
	return stream.frames

## Return original contacts, including earlier hits still visible when the listener is reached.
## Both HUD and bot evidence use this gate. A late packet cannot restart a mark's lifetime.
static func bell_reception(frames: Array, listener_id: int, now: int, hold: int) -> Dictionary:
	var result := {"received": false, "hits": []}
	for frame in frames:
		if frame.hits.any(func(hit): return hit.id == listener_id):
			result.received = true
			break
	if not result.received:
		return result
	for frame in frames:
		for hit in frame.hits:
			if hit.id != listener_id and now - (frame.tick - hit.age * 60.0) < hold:
				var snapshot: Dictionary = hit.duplicate()
				snapshot.tick = frame.tick
				snapshot.contact = frame.tick - hit.age * 60.0
				result.hits.append(snapshot)
	return result
