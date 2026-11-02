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
	if game.rules.environment_enabled:
		for monster in game.monsters:
			_add_contact(contacts, -100 - monster.index, monster.direct_state.transform.origin, 14.0, "monster", 0)
		for index in game.arena.traps.size():
			_add_contact(contacts, -200 - index, game.arena.traps[index], 19.2, "trap", 0)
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
		pulse.speed = game.rules.echo_speed
		pulse.distance = game.rules.echo_distance
		_streams[key] = {"pulse": pulse, "cursor": event.tick, "emitted": event.tick, "frames": []}
	var stream: Dictionary = _streams[key]
	var end_tick := int(event.tick) + ceili(game.rules.echo_distance / game.rules.echo_speed * 60.0)
	for sample_tick in range(maxi(int(stream.cursor) + 1, tick - HISTORY_TICKS), mini(tick, end_tick) + 1):
		if not _history.has(sample_tick):
			continue
		stream.pulse.age = (sample_tick - 1 - int(event.tick)) / 60.0
		var hits: Array = stream.pulse.advance(1.0 / 60.0, _history[sample_tick])
		wave_steps += 1
		if not hits.is_empty():
			stream.frames.append({"tick": sample_tick, "hits": hits})
	stream.cursor = tick
	return stream.frames
