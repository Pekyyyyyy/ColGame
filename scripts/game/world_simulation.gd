extends Node2D
class_name WorldSimulation
## All mutable environment state is copied per tick, then recorded by netfox.
## Acoustic geometry is immutable and cached separately from rollback snapshots.

const EchoPulse = preload("res://scripts/presentation/echo_pulse.gd")
var game: Node2D
var frame: Dictionary = {"pads": [], "traps": [], "monsters": [], "waves": []}
var synchronizer: RollbackSynchronizer
var pending_events: Array = []
var _paths: Dictionary = {}
var _reserved_landings: Array[Vector2] = []
var rollback_state: PackedByteArray:
	get:
		# Immutable compressed values avoid oversized ENet datagrams and shared
		# Dictionary references in netfox history.
		return var_to_bytes(frame).compress(FileAccess.COMPRESSION_DEFLATE)
	set(value):
		frame = bytes_to_var(value.decompress_dynamic(65536, FileAccess.COMPRESSION_DEFLATE))

func initialize(owner_game: Node2D) -> void:
	game = owner_game
	name = "WorldRules"
	for index in game.arena.platforms.size():
		frame.pads.append({"end": -1, "cooldown": -1})
	for index in game.arena.traps.size():
		frame.traps.append({"phase": "idle", "until": -1})
	if game.rules.environment_enabled:
		for index in 2:
			frame.monsters.append({"phase": "patrol", "until": 0, "goal": Vector2(400 + index * 352, 576), "direction": Vector2.RIGHT, "velocity": Vector2.ZERO, "patrol": index, "heard_tick": -1, "strength": -1.0, "distance": INF, "next_sound": 0})

func enable_synchronization() -> void:
	synchronizer = SpaceRollbackSynchronizer.new()
	synchronizer.name = "Rollback"
	synchronizer.root = self
	synchronizer.state_properties = [":rollback_state"]
	synchronizer.enable_prediction = true
	synchronizer.visibility_filter.default_visibility = false
	add_child(synchronizer)

func _rollback_tick(_delta: float, _tick: int, _fresh: bool) -> void:
	pass

func _physics_rollback_tick(_delta: float, tick: int) -> void:
	frame = frame.duplicate(true)
	pending_events = []
	_reserved_landings.clear()
	for actor in game.actors:
		if actor.transit_until >= tick and actor.transit_height == 0:
			_reserved_landings.append(actor.transit_to)
	if game.rules.high_points_enabled:
		for index in frame.pads.size():
			var pad: Dictionary = frame.pads[index]
			if pad.end >= 0 and tick >= pad.end:
				pad.end = -1
				pad.cooldown = tick + game.rules.platform_cooldown_ticks
				for actor in game.actors:
					if actor.death_tick < 0 and actor.platform_index == index:
						_send_down(actor, tick)
			for actor in game.actors:
				if actor.platform_index == index and actor.height_layer == 1 and actor.transit_until < 0 and actor.death_tick < 0 and pad.end < 0 and tick >= pad.cooldown:
					pad.end = tick + game.rules.platform_window_ticks
	_update_hearing(tick)
	for monster in game.monsters:
		_update_monster(monster, tick)

func interact(actor: PlayerActor, tick: int) -> void:
	if not game.rules.high_points_enabled:
		return
	if actor.height_layer == 1 and actor.platform_index >= 0:
		_send_down(actor, tick)
		return
	for index in frame.pads.size():
		if tick < frame.pads[index].cooldown:
			continue
		for side in 2:
			if actor.direct_state.transform.origin.distance_to(game.arena.ladder_position(index, side)) < 35:
				actor.platform_index = index
				actor.ladder_side = side
				actor.begin_transit(game.arena.ladder_position(index, side, true), 1, tick)
				return

func _send_down(actor: PlayerActor, tick: int) -> void:
	if actor.transit_until >= tick and actor.transit_height == 0:
		return
	var options: Array[Vector2] = game.arena.landing_positions(actor.platform_index, actor.ladder_side)
	# If all eight slots are occupied, expand locally along the clear ladder apron.
	for row in range(1, 5):
		for point in game.arena.landing_positions(actor.platform_index, actor.ladder_side):
			options.append(point + Vector2(0, row * 28 * (-1 if point.y < game.arena.platforms[actor.platform_index].get_center().y else 1)))
	for point in options:
		var free := true
		for reserved in _reserved_landings:
			free = free and point.distance_to(reserved) >= game.rules.body_radius * 2.1
		for other in game.actors:
			if other != actor and other.death_tick < 0 and other.height_layer == 0:
				free = free and point.distance_to(other.direct_state.transform.origin) > game.rules.body_radius * 2.1
		for monster in game.monsters:
			free = free and point.distance_to(monster.direct_state.transform.origin) > game.rules.body_radius + 15
		if free:
			_reserved_landings.append(point)
			actor.begin_transit(point, 0, tick)
			return

func emit_sound(kind: String, tick: int, id: int, point: Vector2, strength: float, sequence: int) -> Dictionary:
	var event := {"id": "%d:%s:%d:%d" % [game.round_id, kind, id, sequence], "type": kind, "tick": tick, "actor": id, "position": point, "intensity": strength}
	pending_events.append(event)
	if kind in ["step", "charge"]:
		frame.waves.append({"event": event, "heard": []})
	return event

func _wave_paths(event: Dictionary) -> Array:
	var key: String = event.id + str(event.position)
	if not _paths.has(key):
		var paths: Array = []
		# Gameplay resolution is independent of the sparse drawing budget.
		for index in EchoPulse.PATH_COUNT:
			paths.append(EchoPulse.trace_path(get_world_2d().direct_space_state, event.position, Vector2.from_angle(TAU * index / float(EchoPulse.PATH_COUNT)), game.rules.echo_distance, game.rules.echo_bounces, []))
		_paths[key] = {"tick": event.tick, "paths": paths}
	return _paths[key].paths

func _update_hearing(tick: int) -> void:
	var remaining: Array = []
	for wave in frame.waves:
		var event: Dictionary = wave.event
		var head: float = (tick - event.tick) / 60.0 * game.rules.echo_speed
		if head > game.rules.echo_distance + game.rules.echo_speed / 60.0:
			continue
		remaining.append(wave)
		for monster in game.monsters:
			if wave.heard.has(monster.index):
				continue
			var distance := arrival_distance(_wave_paths(event), monster.direct_state.transform.origin, 14.0, maxf(0, head - game.rules.echo_speed / 60.0), head)
			if distance < 0:
				continue
			wave.heard.append(monster.index)
			var mind: Dictionary = frame.monsters[monster.index]
			if mind.heard_tick == tick and (mind.strength > event.intensity or (mind.strength == event.intensity and mind.distance <= distance)):
				continue
			mind.heard_tick = tick
			mind.strength = event.intensity
			mind.distance = distance
			mind.goal = event.position
			if mind.phase not in ["warning", "attack", "recover"]:
				mind.phase = "investigate"
	frame.waves = remaining
	for key in _paths.keys():
		if _paths[key].tick < tick - 180:
			_paths.erase(key)

static func arrival_distance(paths: Array, point: Vector2, radius: float, tail: float, head: float) -> float:
	var nearest := INF
	for path in paths:
		for segment in path:
			var start := maxf(tail, segment.start)
			var end := minf(head, segment.end)
			if end <= start:
				continue
			var length: float = segment.end - segment.start
			var from: Vector2 = segment.from.lerp(segment.to, (start - segment.start) / length)
			var to: Vector2 = segment.from.lerp(segment.to, (end - segment.start) / length)
			var hit := Geometry2D.segment_intersects_circle(from, to, point, radius)
			if hit >= 0:
				nearest = minf(nearest, lerpf(start, end, hit))
	return nearest if nearest != INF else -1.0

func _update_monster(monster: MonsterActor, tick: int) -> void:
	var mind: Dictionary = frame.monsters[monster.index]
	var point: Vector2 = monster.direct_state.transform.origin
	mind.velocity = Vector2.ZERO
	if mind.phase == "warning" and tick >= mind.until:
		mind.phase = "attack"
		mind.until = tick + 12
	elif mind.phase == "attack" and tick >= mind.until:
		mind.phase = "recover"
		mind.until = tick + 48
	elif mind.phase == "recover" and tick >= mind.until:
		mind.phase = "investigate" if tick - mind.heard_tick < 180 else "search"
		mind.until = tick + 180
	if mind.phase in ["warning", "attack", "recover"]:
		return
	for actor in game.actors:
		var offset: Vector2 = actor.direct_state.transform.origin - point
		if actor.death_tick < 0 and actor.height_layer == 0 and offset.length() <= 48 and game.arena.has_clear_path(point, point + offset):
			mind.phase = "warning"
			mind.direction = offset.normalized()
			mind.until = tick + 48
			emit_sound("monster", tick, -100 - monster.index, point, 1.0, tick)
			return
	if mind.phase == "search":
		if tick < mind.until:
			return
		mind.phase = "patrol"
	if point.distance_to(mind.goal) < 20:
		if mind.phase == "investigate":
			mind.phase = "search"
			mind.until = tick + 180
			return
		mind.patrol = (mind.patrol + 1) % 4
		mind.goal = [Vector2(400, 480), Vector2(752, 480), Vector2(752, 672), Vector2(400, 672)][mind.patrol]
	var direction := point.direction_to(mind.goal)
	if not game.arena.has_clear_path(point, mind.goal, 16):
		var path: PackedVector2Array = game.arena.find_path(point, mind.goal)
		for waypoint in path:
			if point.distance_to(waypoint) > 18:
				direction = point.direction_to(waypoint)
				break
	mind.velocity = direction * (57.6 if mind.phase == "patrol" else 102.4)
	if tick >= mind.next_sound:
		mind.next_sound = tick + 60
		emit_sound("monster_step", tick, -100 - monster.index, point, 0.45, tick)

func collect_deaths(tick: int) -> Array:
	var deaths: Array = []
	if game.rules.environment_enabled:
		for index in frame.traps.size():
			var trap: Dictionary = frame.traps[index]
			var rectangle := Rect2(game.arena.traps[index] - Vector2.ONE * 19.2, Vector2.ONE * 38.4)
			if tick >= trap.until:
				if trap.phase == "warning":
					trap.phase = "active"
					trap.until = tick + 12
				elif trap.phase == "active":
					trap.phase = "reset"
					trap.until = tick + 300
				elif trap.phase == "reset":
					trap.phase = "idle"
			for actor in game.actors:
				if actor.death_tick >= 0 or actor.height_layer != 0 or not rectangle.grow(game.rules.body_radius).has_point(actor.direct_state.transform.origin):
					continue
				if trap.phase == "idle":
					trap.phase = "warning"
					trap.until = tick + 48
					emit_sound("trap", tick, -200 - index, game.arena.traps[index], 1.0, tick)
				elif trap.phase == "active":
					deaths.append({"victim": actor.actor_id, "cause": "陷阱", "killers": []})
		for monster in game.monsters:
			var mind: Dictionary = frame.monsters[monster.index]
			if mind.phase != "attack":
				continue
			for actor in game.actors:
				var point: Vector2 = actor.direct_state.transform.origin
				var origin: Vector2 = monster.direct_state.transform.origin
				var local := (point - origin).rotated(-mind.direction.angle())
				if actor.death_tick < 0 and actor.height_layer == 0 and Rect2(0, -12.8, 38.4, 25.6).grow(game.rules.body_radius).has_point(local) and game.arena.has_clear_path(origin, point):
					deaths.append({"victim": actor.actor_id, "cause": "怪物攻击", "killers": []})
	var radius: float = game.rules.safe_radius(tick - game.start_tick)
	for actor in game.actors:
		if actor.death_tick >= 0:
			continue
		var outside: bool = radius <= 0 or actor.direct_state.transform.origin.distance_to(ColGameArena.CENTER) > radius
		if not outside:
			actor.outside_since = -1
		elif actor.outside_since < 0:
			actor.outside_since = tick
		elif tick - actor.outside_since >= game.rules.outside_ticks:
			deaths.append({"victim": actor.actor_id, "cause": "圈外超时", "killers": []})
	return deaths

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if game == null or not game.rules.environment_enabled:
		return
	for index in frame.traps.size():
		var phase: String = frame.traps[index].phase
		var tint := Color("b4a174") if phase == "idle" else Color("f2bb57") if phase == "warning" else Color("ff6978") if phase == "active" else Color("586977")
		var point: Vector2 = game.arena.traps[index]
		draw_rect(Rect2(point - Vector2.ONE * 19.2, Vector2.ONE * 38.4), tint, phase == "active", 2)
		draw_line(point + Vector2(-10, -10), point + Vector2(10, 10), tint, 2)
		draw_line(point + Vector2(-10, 10), point + Vector2(10, -10), tint, 2)
