class_name FieldItems extends RefCounted
## One simulation service per match. All mutable item state lives in the world's rollback frame.
const K := FieldItemRules.Kind
var world: WorldSimulation
var rules: FieldItemRules
var actions: Dictionary = {}
var cast: ShapeCast2D

func initialize(owner_world: WorldSimulation) -> void:
	world = owner_world
	rules = world.game.rules.item_rules
	cast = ShapeCast2D.new()
	cast.enabled = false
	cast.collision_mask = 1 | ColGameArena.PLATFORM_BODY_LAYER
	cast.shape = CircleShape2D.new()
	cast.shape.radius = rules.can_radius
	world.add_child(cast)
	for entry in [[K.CAN, "rattle_can"], [K.BELL, "scout_bell"]]:
		var action: GameplayAction = load("res://scenes/actions/%s.tscn" % entry[1]).instantiate()
		actions[entry[0]] = action
		world.add_child(action)
	var rng := RandomNumberGenerator.new()
	rng.seed = Session.round_seed ^ (world.game.round_id * 104729)
	var arena: ColGameArena = world.game.arena
	var bounds := arena.bounds.grow(-24)
	var total := maxi(2, world.game.actors.size() * rules.drops_per_player)
	for attempt in total * 40:
		var count: int = world.frame.pickups.size()
		if count >= total:
			break
		var point := bounds.position + Vector2(rng.randf(), rng.randf()) * bounds.size
		if not arena.can_land(point, world.game.rules.body_radius):
			continue
		if world.frame.pickups.any(func(other): return point.distance_squared_to(other.position) < 32.0 * 32.0):
			continue
		var route := arena.find_path(arena.spawn_position(0), point)
		if not route.is_empty() and route[-1].distance_to(point) <= rules.pickup_reach:
			world.frame.pickups.append({"kind": K.CAN if count % 2 == 0 else K.BELL, "position": point})

func _collect_pickups() -> void:
	var reach_sq := rules.pickup_reach * rules.pickup_reach
	# Slot order breaks ties between players reaching the same pickup in one tick.
	for user: PlayerActor in world.game.actors:
		if world.frame.pickups.is_empty():
			break
		if user.death_tick >= 0:
			continue
		var point: Vector2 = user.direct_state.transform.origin
		var can_collect := user.held_item == K.EMPTY and user.height_layer == 0 and user.transit_until < 0 and user.item_until < 0 and user.vault_end < 0
		var nearest := -1
		var nearest_sq := INF
		for index in world.frame.pickups.size():
			var pickup: Dictionary = world.frame.pickups[index]
			var distance_sq := point.distance_squared_to(pickup.position)
			if pickup.get("dropped_by", 0) == user.actor_id:
				if distance_sq > reach_sq:
					pickup.erase("dropped_by")
				continue
			if can_collect and distance_sq <= reach_sq and distance_sq < nearest_sq and world.game.arena.has_clear_path(point, pickup.position):
				nearest = index
				nearest_sq = distance_sq
		if nearest >= 0:
			user.held_item = world.frame.pickups.pop_at(nearest).kind

func drop(user: PlayerActor) -> void:
	if user.held_item != K.EMPTY:
		world.frame.pickups.append({"kind": user.held_item, "position": user.direct_state.transform.origin, "dropped_by": user.actor_id})
		user.held_item = K.EMPTY

func start_use(user: PlayerActor, tick: int) -> void:
	if user.held_item == K.EMPTY:
		return
	user.preparing_item = user.held_item
	user.held_item = K.EMPTY
	user.item_until = tick + rules.prepare_ticks
	world.emit_sound("item_use", tick, user.actor_id, user.direct_state.transform.origin, 0.45, user.applied_interact_sequence)

func deploy(user: PlayerActor, kind: int, tick: int) -> void:
	var point: Vector2 = user.direct_state.transform.origin
	var velocity := Vector2.ZERO
	if kind == K.CAN:
		var offset := user.facing * (user.rules.body_radius + rules.can_radius)
		point += offset * _cast_fraction(point, offset)
		velocity = user.facing * rules.throw_speed
	var item := {"id": world.frame.next_item_id, "kind": kind, "position": point, "previous": point,
		"velocity": velocity, "expires": tick + rules.bell_lifetime if kind == K.BELL else -1,
		"next_sound": tick, "kicks": {}}
	world.frame.next_item_id -= 1
	world.frame.devices.append(item)

func _cast_fraction(point: Vector2, motion: Vector2) -> float:
	cast.position = point
	cast.target_position = motion
	cast.force_shapecast_update()
	return cast.get_closest_collision_safe_fraction() if cast.is_colliding() else 1.0

func advance(tick: int, delta: float) -> void:
	for item in world.frame.devices.duplicate():
		if item.expires >= 0 and tick >= item.expires:
			world.frame.devices.erase(item)
			continue
		item.previous = item.position
		var velocity: Vector2 = item.velocity
		var speed := velocity.length()
		if speed <= 0:
			continue
		var direction := velocity / speed
		var remaining := delta
		# A bounded sweep handles corners without creating physics bodies or pushing a player.
		for bounce in 3:
			var duration := minf(remaining, speed / rules.deceleration)
			if duration <= 0:
				break
			var end_speed := maxf(0, speed - rules.deceleration * duration)
			var length := (speed + end_speed) * 0.5 * duration
			var motion := direction * length
			var fraction := _cast_fraction(item.position, motion)
			item.position += motion * fraction
			if fraction >= 1.0:
				speed = end_speed
				break
			var normal := cast.get_collision_normal(0)
			if normal.is_zero_approx():
				speed = 0.0
				break
			direction = direction.bounce(normal).normalized()
			item.position += normal * 0.02
			var impact_speed := sqrt(maxf(0, speed * speed - 2.0 * rules.deceleration * length * fraction))
			remaining -= (speed - impact_speed) / rules.deceleration
			speed = impact_speed * rules.bounce_retention
		item.velocity = direction * speed
		if speed <= 0.001:
			item.velocity = Vector2.ZERO
			item.expires = tick + rules.tail_ticks

func resolve(tick: int, dashes: Array, deaths: Dictionary) -> void:
	preload("res://scripts/items/spectator_supplies.gd").resolve(world, tick)
	_collect_pickups()
	for item in world.frame.devices.duplicate():
		if _monster_hit(item):
			_emit_break(item, tick)
			world.frame.devices.erase(item)
			continue
		var first := INF
		var kicker: PlayerActor
		for dash in dashes:
			var user: PlayerActor = dash.actor
			var from: Vector2 = user.before_step_position - item.previous
			var to: Vector2 = user.direct_state.transform.origin - item.position
			var radius := user.rules.body_radius + radius_of(item) + GameRules.DASH_CONTACT_MARGIN
			var fraction := 0.0 if from.length_squared() <= radius * radius else Geometry2D.segment_intersects_circle(from, to, Vector2.ZERO, radius)
			if fraction < 0 or fraction > minf(dash.limit, deaths.get(user.actor_id, 1.0)):
				continue
			var player_contact := user.before_step_position.lerp(user.direct_state.transform.origin, fraction)
			var item_contact := Vector2(item.previous).lerp(item.position, fraction)
			if not world.game.arena.has_clear_path(player_contact, item_contact):
				continue
			if item.kind == K.BELL:
				_emit_break(item, tick)
				world.frame.devices.erase(item)
				break
			if item.kicks.get(user.actor_id, -1) == user.dash_count:
				continue
			if fraction < first:
				kicker = user
				first = fraction
		if kicker:
			item.kicks[kicker.actor_id] = kicker.dash_count
			item.position = Vector2(item.previous).lerp(item.position, first)
			item.velocity = kicker.dash_direction * rules.kick_speed
			item.expires = -1
			world.emit_sound("item_kick", tick, item.id, item.position, 0.25, tick)
	for user in world.game.actors:
		if user.item_until < 0:
			continue
		if user.death_tick >= 0 or tick >= user.item_until:
			if user.death_tick < 0:
				actions[user.preparing_item].try_use(user, tick)
			user.preparing_item = K.EMPTY
			user.item_until = -1
	for item in world.frame.devices:
		if tick >= item.next_sound:
			var bell: bool = item.kind == K.BELL
			world.emit_sound("bell" if bell else "can_step", tick, item.id, item.position, 0.45, tick)
			item.next_sound = tick + (maxi(1, world.game.rules.sound_interval_ticks) if bell else rules.can_interval)

func _emit_break(item: Dictionary, tick: int) -> void:
	var event := world.emit_sound("item_break", tick, item.id, item.position, 0.25, tick)
	event.item_kind = item.kind

func _monster_hit(item: Dictionary) -> bool:
	for monster in world.game.monsters:
		var mind: Dictionary = world.frame.monsters[monster.index]
		if mind.phase == "attack" and world.monster_hits(monster, mind, item.position, radius_of(item)):
			return true
	return false

func radius_of(item: Dictionary) -> float:
	return rules.can_radius if item.kind == K.CAN else rules.bell_radius

static func draw_device(canvas: CanvasItem, kind: int, point: Vector2, radius: float, tint: Color, direction := Vector2.RIGHT) -> void:
	if kind == K.CAN:
		var axis := direction.normalized() * radius
		var side := axis.orthogonal() * 0.68
		canvas.draw_polyline(PackedVector2Array([point-axis-side, point+axis-side, point+axis+side, point-axis+side, point-axis-side]), tint, 2.0, true)
		canvas.draw_line(point+axis*0.45-side, point+axis*0.45+side, tint, 2)
	else:
		canvas.draw_arc(point, radius, PI, TAU, 16, tint, 2, true)
		canvas.draw_line(point-Vector2.RIGHT*radius, point+Vector2.RIGHT*radius, tint, 2)
		canvas.draw_circle(point+Vector2.DOWN*2, 2, tint)
