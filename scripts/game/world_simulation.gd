extends Node2D
class_name WorldSimulation
## All mutable environment state is copied per tick, then recorded by netfox.
## Acoustic geometry is immutable and cached separately from rollback snapshots.

const EchoPulse = preload("res://scripts/presentation/echo_pulse.gd")
var game: Node2D
var frame: Dictionary = {"pads": [], "traps": [], "monsters": [], "waves": [], "pickups": [], "devices": [], "next_item_id": -1000}
var items := FieldItems.new()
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
		frame = bytes_to_var(value.decompress_dynamic(4 * 1024 * 1024, FileAccess.COMPRESSION_DEFLATE))

func initialize(owner_game: Node2D) -> void:
	game = owner_game
	name = "WorldRules"
	items.initialize(self)
	for index in game.arena.platforms.size():
		frame.pads.append({"end": -1, "cooldown": -1, "closing": false})
	for index in game.arena.traps.size():
		frame.traps.append({"phase": "idle", "until": -1})
	if game.rules.environment_enabled:
		for index in game.arena.layout.monster_spawns.size():
			frame.monsters.append(MonsterStrategy.initial(game.arena.layout.monster_spawns[index]))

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
	items.advance(tick, _delta)
	for actor in game.actors:
		if actor.death_tick < 0 and actor.transit_until >= tick and actor.transit_height == 0:
			_reserved_landings.append(actor.transit_to)
	if game.rules.high_points_enabled:
		for index in frame.pads.size():
			var pad: Dictionary = frame.pads[index]
			if pad.end >= 0 and tick >= pad.end:
				pad.end = -1
				pad.cooldown = tick + game.rules.platform_cooldown_ticks
				pad.closing = true
			var occupied := false
			for actor in game.actors:
				if actor.platform_index != index or actor.death_tick >= 0:
					continue
				occupied = true
				if pad.closing:
					# Retry blocked exits; never accidentally reopen an expired pad.
					_send_down(actor, tick)
				elif actor.height_layer == 1 and actor.transit_until < 0:
					arrived_on_platform(actor, tick)
			if not occupied:
				pad.closing = false
	_update_hearing(tick)
	for monster in game.monsters:
		_update_monster(monster, tick)

func interact(actor: PlayerActor, tick: int) -> void:
	if actor.death_tick >= 0 or actor.transit_until >= 0:
		return
	if actor.height_layer == 1:
		if game.rules.high_points_enabled and actor.platform_index >= 0:
			_send_down(actor, tick)
		return
	var ladder := usable_ladder(actor, tick)
	if ladder.x < 0:
		items.start_use(actor, tick)
		return
	actor.platform_index = ladder.x
	actor.ladder_side = ladder.y
	actor.begin_transit(game.arena.ladder_position(ladder.x, ladder.y, true), 1, tick)

func _ladder_open(ladder: Vector2i, tick: int) -> bool:
	return ladder.x >= 0 and not frame.pads[ladder.x].closing and tick >= frame.pads[ladder.x].cooldown

func usable_ladder(actor: PlayerActor, tick: int) -> Vector2i:
	var ladder := ladder_in_reach(actor) if game.rules.high_points_enabled else Vector2i(-1, -1)
	return ladder if _ladder_open(ladder, tick) else Vector2i(-1, -1)

func arrived_on_platform(actor: PlayerActor, tick: int) -> void:
	var pad: Dictionary = frame.pads[actor.platform_index]
	if pad.end < 0 and not pad.closing and tick >= pad.cooldown:
		pad.end = tick + game.rules.platform_window_ticks

func ladder_in_reach(actor: PlayerActor) -> Vector2i:
	var point: Vector2 = actor.direct_state.transform.origin
	var closest := 35.0
	var result := Vector2i(-1, -1)
	for index in frame.pads.size():
		for side in 2:
			var foot: Vector2 = game.arena.ladder_position(index, side)
			var distance := point.distance_to(foot)
			if distance < closest and game.arena.has_clear_path(point, foot, game.rules.body_radius, 0, index):
				closest = distance
				result = Vector2i(index, side)
	return result

func platform_status(actor: PlayerActor, tick: int) -> Dictionary:
	var result := {"platform": 0.0, "interaction": "", "can_climb": false}
	if not game.rules.high_points_enabled or actor == null or actor.death_tick >= 0:
		return result
	if actor.platform_index >= 0:
		var pad: Dictionary = frame.pads[actor.platform_index]
		result.platform = maxf(0, (pad.end - tick) / 60.0)
		if actor.transit_until >= 0:
			result.interaction = "攀登中…" if actor.transit_height == 1 else "下台中…"
		elif pad.closing:
			result.interaction = "等待落点腾空"
		else:
			result.interaction = "即将下台 · E 提前离开" if result.platform > 0 and result.platform <= 2 else "E 离开高台"
	else:
		var ladder := ladder_in_reach(actor)
		if ladder.x >= 0:
			var pad: Dictionary = frame.pads[ladder.x]
			result.can_climb = _ladder_open(ladder, tick)
			var remaining: float = (pad.cooldown - tick) / 60.0
			result.interaction = "高台冷却 %.1f 秒" % remaining if remaining > 0 else "等待落点腾空" if pad.closing else "E 攀登高台"
	return result

func _send_down(actor: PlayerActor, tick: int) -> void:
	if actor.transit_until >= tick and actor.transit_height == 0:
		return
	var options: Array[Vector2] = game.arena.landing_positions(actor.platform_index, actor.ladder_side)
	# If all eight slots are occupied, expand locally along the clear ladder apron.
	for row in range(1, 5):
		for point in game.arena.landing_positions(actor.platform_index, actor.ladder_side):
			options.append(point + Vector2(0, row * 28 * (-1 if point.y < game.arena.platforms[actor.platform_index].get_center().y else 1)))
	for point in options:
		if not game.arena.can_land(point, game.rules.body_radius):
			continue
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
	for actor in game.actors:
		if actor.actor_id == id:
			event.height = actor.height_layer
			break
	pending_events.append(event)
	if kind in ["item_use", "can_step", "bell"]:
		event.height = 0
		event.range = FieldItemRules.WAVE_RANGE
		event.speed = FieldItemRules.WAVE_SPEED
		event.bounces = FieldItemRules.WAVE_BOUNCES
	if kind in ["step", "charge", "item_use", "can_step"]:
		frame.waves.append({"event": event, "heard": []})
	return event

func _wave_paths(event: Dictionary) -> Array:
	var distance: float = event.get("range", game.rules.echo_distance)
	var bounces: int = event.get("bounces", game.rules.echo_bounces)
	var key := [event.position, distance, bounces]
	if not _paths.has(key):
		var paths: Array = []
		# Gameplay resolution is independent of the sparse drawing budget.
		for index in EchoPulse.PATH_COUNT:
			paths.append(EchoPulse.trace_path(get_world_2d().direct_space_state, event.position, Vector2.from_angle(TAU * index / float(EchoPulse.PATH_COUNT)), distance, bounces, []))
		_paths[key] = {"tick": event.tick, "paths": paths}
	_paths[key].tick = maxi(_paths[key].tick, event.tick)
	return _paths[key].paths

func _update_hearing(tick: int) -> void:
	var remaining: Array = []
	for wave in frame.waves:
		var event: Dictionary = wave.event
		var step: float = event.get("speed", game.rules.echo_speed) / 60.0
		var head: float = (tick - event.tick) * step
		if head > event.get("range", game.rules.echo_distance) + step:
			continue
		remaining.append(wave)
		for monster in game.monsters:
			if wave.heard.has(monster.index):
				continue
			if monster.direct_state.transform.origin.distance_squared_to(event.position) > pow(head + 14.0, 2):
				continue
			var distance := arrival_distance(_wave_paths(event), monster.direct_state.transform.origin, 14.0, maxf(0, head - step), head)
			if distance < 0:
				continue
			wave.heard.append(monster.index)
			var mind: Dictionary = frame.monsters[monster.index]
			MonsterStrategy.hear(mind, event, distance, tick)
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
			if not Rect2(from, Vector2.ZERO).expand(to).grow(radius + 0.001).has_point(point):
				continue
			var hit := 0.0 if from.distance_squared_to(point) <= radius * radius else Geometry2D.segment_intersects_circle(from, to, point, radius)
			if hit >= 0:
				nearest = minf(nearest, lerpf(start, end, hit))
	return nearest if nearest != INF else -1.0

func _update_monster(monster: MonsterActor, tick: int) -> void:
	# Prepare all independent requests before any tree wins an attack slot.
	for participant in game.monsters:
		MonsterStrategy.prepare(self, participant, tick)
	var mind: Dictionary = frame.monsters[monster.index]
	mind.velocity = Vector2.ZERO
	var board := monster.behavior.blackboard
	board.set_value("world", self)
	board.set_value("monster", monster)
	board.set_value("mind", mind)
	board.set_value("tick", tick)
	# Every leaf completes within this tick. Only frame is authoritative; no
	# Beehave running cursor, timer or blackboard memory is needed for rollback.
	monster.behavior.tick()
	if mind.decision not in ["wander", "wander_wait"]:
		mind.wander.until = -1
	board.set_value("decision", mind.decision)
	board.set_value("phase", mind.rhythm.phase)
	board.set_value("target_id", mind.target_id)
	board.set_value("round_age", tick - mind.round_start if mind.round_start >= 0 else 0)
	board.set_value("pause_remaining", maxi(0, mind.pause_until - tick))
	if mind.velocity.length_squared() > 1 and tick >= mind.next_sound:
		mind.next_sound = tick + 60
		emit_sound("monster_step", tick, -100 - monster.index, monster.direct_state.transform.origin, 0.45, tick)

func move_monster(monster: MonsterActor, mind: Dictionary, speed: float) -> void:
	var point: Vector2 = monster.direct_state.transform.origin
	if point.distance_to(mind.goal) < 12:
		return
	var now: int = mind.last_tick
	var old_goal: Vector2 = mind.get("progress_goal", mind.goal)
	var progressed := point.distance_to(old_goal) < Vector2(mind.progress_point).distance_to(old_goal) - 9.6
	if mind.decision == "wander":
		progressed = point.distance_to(mind.progress_point) >= 9.6
	if mind.progress_tick < 0 or progressed:
		mind.progress_tick = now
		mind.progress_point = point
		mind.progress_goal = mind.goal
		mind.blocked_attempts = 0
	elif now - int(mind.progress_tick) >= 60:
		mind.blocked_attempts += 1
		mind.progress_tick = now
		mind.progress_point = point
		mind.progress_goal = mind.goal
		if mind.blocked_attempts >= 2:
			MonsterStrategy.pause(mind, now)
			return
		for side in [1, -1]:
			var detour: Vector2 = point + point.direction_to(mind.goal).orthogonal() * side * 64
			if game.arena.bounds.grow(-16).has_point(detour) and game.arena.has_clear_path(point, detour, 16):
				mind.detour_goal = detour
				mind.detour_until = now + 42
				break
	var goal: Vector2 = mind.detour_goal if now < mind.get("detour_until", -1) else mind.goal
	var direction := point.direction_to(goal)
	if not game.arena.has_clear_path(point, goal, 16):
		var path: PackedVector2Array = game.arena.find_path(point, goal)
		direction = Vector2.ZERO
		for waypoint in path:
			if point.distance_to(waypoint) > 18:
				direction = point.direction_to(waypoint)
				break
	mind.velocity = direction * speed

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
		var outside: bool = radius <= 0 or actor.direct_state.transform.origin.distance_to(game.arena.center) > radius
		if not outside:
			actor.outside_since = -1
		elif actor.outside_since < 0:
			actor.outside_since = tick
		elif tick - actor.outside_since >= game.rules.outside_ticks:
			deaths.append({"victim": actor.actor_id, "cause": "圈外超时", "killers": []})
	return deaths

func monster_hits(monster: MonsterActor, mind: Dictionary, point: Vector2, radius: float) -> bool:
	var origin: Vector2 = monster.direct_state.transform.origin
	var local := (point - origin).rotated(-mind.direction.angle())
	return local.distance_to(local.clamp(Vector2(0, -12.8), Vector2(38.4, 12.8))) <= radius and game.arena.has_clear_path(origin, point)

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if game == null:
		return
	for pickup in frame.pickups:
		draw_arc(pickup.position, 12, 0, TAU, 18, Color("7dada1"), 1)
		FieldItems.draw_device(self, pickup.kind, pickup.position, 6, Color("e9dcac"))
	for item in frame.devices:
		var velocity: Vector2 = item.velocity
		var tint := Color("e2ce95")
		if item.expires >= 0:
			tint.a = clampf((item.expires - NetworkTime.tick) / 15.0, 0.15, 1.0)
			if item.kind == FieldItemRules.Kind.CAN:
				var remaining := clampf(float(item.expires - NetworkTime.tick) / items.rules.tail_ticks, 0.0, 1.0)
				draw_arc(item.position, items.radius_of(item) + 3.0, -PI / 2, -PI / 2 + TAU * remaining, 24, tint, 1.0, true)
		FieldItems.draw_device(self, item.kind, item.position, items.radius_of(item), tint, velocity if not velocity.is_zero_approx() else Vector2.RIGHT)
	if not game.rules.environment_enabled:
		return
	for index in frame.traps.size():
		var phase: String = frame.traps[index].phase
		var tint := Color("b4a174") if phase == "idle" else Color("f2bb57") if phase == "warning" else Color("ff6978") if phase == "active" else Color("586977")
		var point: Vector2 = game.arena.traps[index]
		draw_rect(Rect2(point - Vector2.ONE * 19.2, Vector2.ONE * 38.4), tint, phase == "active", 2)
		draw_line(point + Vector2(-10, -10), point + Vector2(10, 10), tint, 2)
		draw_line(point + Vector2(-10, 10), point + Vector2(10, -10), tint, 2)
