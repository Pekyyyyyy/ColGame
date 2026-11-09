extends Node2D
class_name ColGameMatch

signal status_changed(data: Dictionary)
signal finished(data: Dictionary)
signal sound_event(event: Dictionary)
signal impact_event(event: Dictionary)

const MAX_KNOCKOUT_VIEW_TICKS := 40
const RESPAWN_DELAY_TICKS := 60
const RESPAWN_RETRY_TICKS := 15
const SOLO_POSITION_INTERVAL_SECONDS := 30
const SOLO_POSITION_FAST_INTERVAL_SECONDS := 15
const SOLO_POSITION_SPEEDUP_SECONDS := 60
const SOLO_POSITION_ORDER_DURATION_SECONDS := 30
var rules: GameRules = preload("res://resources/default_rules.tres")
var actors: Array[PlayerActor] = []
var arena: ColGameArena
var world: WorldSimulation
var monsters: Array[MonsterActor] = []
var death_records: Dictionary = {}
var spectator_index := 0
var driver: ColGamePhysicsDriver
var round_id: int
var start_tick := -1
var committed_tick := -1
var ended := false
var events: Dictionary = {}
var seen_events: Dictionary = {}
var scores: Dictionary = {}
var _last_status := -1
var _respawn_points := PackedVector2Array()
var bot_acoustics = preload("res://scripts/ai/bot_acoustics.gd").new()


func build(ids: Array, number: int, bots: bool = false, map_layout: ArenaLayout = null, roster: Dictionary = {}, spawn_seed: int = -1) -> void:
	round_id = number
	PhysicsServer2D.space_set_active(get_world_2d().space, false)
	arena = ColGameArena.new()
	# Direct gameplay fixtures can still use the authored map without a session.
	arena.configure(map_layout if map_layout else preload("res://resources/maps/prebuilt/default_arena.tres"), rules.high_points_enabled)
	add_child(arena)
	arena.prepare_navigation(maxf(rules.body_radius, 14.0) if rules.environment_enabled else rules.body_radius)
	if rules.player_lives > 1:
		_prepare_respawn_points()
	var spawn_slots := range(arena.layout.player_spawns.size())
	if spawn_seed >= 0:
		# Each peer shuffles the same slots without changing the shared map layout.
		var rng := RandomNumberGenerator.new()
		rng.seed = [spawn_seed, number].hash()
		for index in range(spawn_slots.size() - 1, 0, -1):
			var swap_index := rng.randi_range(0, index)
			var slot: int = spawn_slots[index]
			spawn_slots[index] = spawn_slots[swap_index]
			spawn_slots[swap_index] = slot
	for index in ids.size():
		var actor := PlayerActor.new()
		var spawn := arena.spawn_position(spawn_slots[index])
		actor.configure(ids[index], index, rules, spawn, ids[index] < 0, spawn.direction_to(arena.center))
		if actor.view is SpriteActorView:
			actor.view.character_index = roster.get(actor.actor_id, {}).get("character", -1)
		if bots and ids[index] == multiplayer.get_unique_id():
			actor.command.bot_slot = index
		add_child(actor)
		actors.append(actor)
		scores[ids[index]] = 0
	world = WorldSimulation.new()
	world.initialize(self)
	add_child(world)
	if rules.environment_enabled:
		for index in arena.layout.monster_spawns.size():
			var monster := MonsterActor.new()
			monster.configure(world, index, arena.layout.monster_spawns[index])
			add_child(monster)
			monsters.append(monster)
	if multiplayer.is_server():
		for actor in actors:
			if actor.command.is_ai:
				arena.prepare_navigation(rules.body_radius)
				actor.command.brain = SimpleAI.new(actor, actors, arena)
				sound_event.connect(actor.command.brain.hear)


func prepare_network() -> void:
	driver = ColGamePhysicsDriver.new()
	add_child(driver)
	var bodies: Array[Node] = [world]
	bodies.append_array(actors)
	bodies.append_array(monsters)
	driver.initialize(self, bodies, 2147483647)
	driver.stepped.connect(_resolve_contacts)
	for actor in actors:
		actor.enable_synchronization()
	world.enable_synchronization()
	for monster in monsters:
		monster.enable_synchronization()
	NetworkRollback.after_loop.connect(_after_simulation)
	NetworkTime.before_tick.connect(_capture_acoustics)

func _capture_acoustics(_delta: float, tick: int) -> void:
	if not ended and tick >= start_tick and start_tick >= 0:
		bot_acoustics.capture(self, tick)


func begin(tick: int) -> void:
	start_tick = tick
	committed_tick = tick - 1
	driver.arm(tick)
	for actor in actors:
		actor.command.bot_start_tick = tick
		actor.command.game_start_tick = tick
		if actor.command.brain:
			actor.command.brain.start_tick = tick
		actor.synchronizer.visibility_filter.default_visibility = true
		actor.synchronizer.visibility_filter.update_visibility()
	for participant in [world] + monsters:
		participant.synchronizer.visibility_filter.default_visibility = true
		participant.synchronizer.visibility_filter.update_visibility()

func spectating() -> bool:
	var local := local_actor()
	return local != null and local.confirmed_dead and not ended

func local_actor() -> PlayerActor:
	for actor in actors:
		if actor.actor_id == multiplayer.get_unique_id():
			return actor
	return null


func _resolve_contacts(tick: int) -> void:
	if ended and tick > driver.last_gameplay_tick:
		for actor in actors:
			if actor.death_tick >= 0 and tick <= actor.knockback_until:
				_resolve_knockback_wall(actor, tick)
		return
	var impacts: Array = []
	var item_dashes: Array = []
	for attacker in actors:
		if attacker.death_tick >= 0:
			continue
		if attacker.charge_until == tick + rules.charge_ticks:
			world.emit_sound("charge", tick, attacker.actor_id, attacker.direct_state.transform.origin, 1.0, attacker.applied_dash_sequence)
		if tick >= attacker.next_sound_tick and attacker.direct_state.linear_velocity.length() > 8.0 and attacker.transit_until < 0 and not attacker.in_flight(tick):
			attacker.next_sound_tick = tick + rules.sound_interval_ticks
			world.emit_sound("step", tick, attacker.actor_id, attacker.direct_state.transform.origin, 0.45, tick)
		if tick >= attacker.dash_until:
			continue
		var hit := _first_dash_contact(attacker)
		if attacker.height_layer == 0:
			item_dashes.append({"actor": attacker, "limit": hit.get("time", 1.0)})
		if not hit.is_empty():
			hit.attacker = attacker
			impacts.append(hit)
	impacts.sort_custom(func(a, b): return a.time < b.time if a.time != b.time else a.attacker.slot < b.attacker.slot)
	var victims: Dictionary = {}
	var death_times: Dictionary = {}
	var knockbacks: Array = []
	for impact in impacts:
		var attacker: PlayerActor = impact.attacker
		if death_times.get(attacker.actor_id, INF) < impact.time - 0.001:
			continue
		var target: PhysicsBody2D = impact.target
		var normal: Vector2 = impact.normal
		var strength := clampf(-attacker.dash_direction.dot(normal), 0, 1)
		var outward := normal * strength
		var exit_velocity := (attacker.dash_direction.slide(normal) * rules.dash_slide + outward * rules.dash_rebound) * rules.dash_speed
		attacker.finish_dash(tick, exit_velocity)
		attacker.mark_impact(tick, outward)
		var victim := target as PlayerActor
		if victim and death_times.get(victim.actor_id, INF) < impact.time - 0.001:
			continue
		if victim:
			victim.mark_impact(tick, -outward)
		# Record alongside rollback events, but keep cosmetic impacts out of AI acoustics.
		var cue := _event("impact", tick, attacker, attacker.applied_dash_sequence)
		cue.position = attacker.before_step_position.lerp(attacker.direct_state.transform.origin, impact.time) - normal * (rules.body_radius - 2.0)
		cue.normal = normal
		cue.slide = attacker.dash_direction.slide(normal)
		cue.intensity = strength
		cue.surface = "body" if target is NetworkRigidBody2D else "wall"
		cue.target = victim.actor_id if victim else 0
		cue.height = attacker.height_layer
		world.pending_events.append(cue)
		if target is TerrainKnockbackBody and (not victim or victim.transit_until < 0):
			knockbacks.append(impact)
		if not victim:
			continue
		if rules.rear_hit_required and not rules.is_rear_hit(victim.facing, attacker.before_step_position - victim.before_step_position):
			continue
		death_times[victim.actor_id] = impact.time
		if not victims.has(victim.actor_id):
			victims[victim.actor_id] = {"victim": victim.actor_id, "cause": "玩家冲撞", "killers": []}
		victims[victim.actor_id].killers.append(attacker.actor_id)
	# Finish every dash first, so a simultaneous recoil cannot overwrite a received push.
	for impact in knockbacks:
		var body: TerrainKnockbackBody = impact.target
		var attacker: PlayerActor = impact.attacker
		var direction: Vector2 = -impact.normal
		var speed := rules.dash_speed * rules.dash_knockback * attacker.dash_direction.dot(direction) * minf(1.0, attacker.mass / body.mass)
		body.begin_knockback(tick, direction, speed, rules)
	for actor in actors + monsters:
		if tick <= actor.knockback_until:
			_resolve_knockback_wall(actor, tick)
	for death in world.collect_deaths(tick):
		if not victims.has(death.victim):
			victims[death.victim] = death
	for victim in actors:
		if not victims.has(victim.actor_id):
			continue
		victim.death_tick = tick
		victim.death_cause = victims[victim.actor_id].cause
		victim.charge_until = -1
		victim.lives_left = maxi(0, victim.lives_left - 1)
		if victim.lives_left > 0:
			world.items.drop(victim)
		var event := _event("death", tick, victim, tick)
		event["killers"] = victims[victim.actor_id].killers
		event["cause"] = victim.death_cause
		event["lives_left"] = victim.lives_left
		world.pending_events.append(event)
	world.items.resolve(tick, item_dashes, death_times)
	if rules.player_lives > 1:
		_respawn_players(tick)
	events[tick] = world.pending_events.duplicate(true)

func _prepare_respawn_points() -> void:
	var grid := ArenaGrid.new(arena.layout, rules.body_radius, rules.high_points_enabled)
	grid.flood(arena.spawn_position(0))
	var points := PackedVector2Array()
	for index in grid.blocked.size():
		if not grid.blocked[index] and (grid.reached_count == 0 or grid.reached[index]):
			points.append(grid.position_at(index))
	# The center can still fit when the safe zone is narrower than a grid cell.
	if arena.can_land(arena.center, rules.body_radius) and not points.has(arena.center):
		points.append(arena.center)
	var trap_zones: Array[Rect2] = []
	if rules.environment_enabled:
		var margin := Vector2.ONE * (WorldSimulation.TRAP_HALF_EXTENT + rules.body_radius)
		for trap in arena.traps:
			trap_zones.append(Rect2(trap - margin, margin * 2.0))
	for point in points:
		if not trap_zones.any(func(zone: Rect2) -> bool: return zone.has_point(point)):
			_respawn_points.append(point)


func _respawn_players(tick: int) -> void:
	var radius := rules.safe_radius(tick - start_tick)
	if radius <= 0:
		return
	for actor in actors:
		if actor.death_tick < 0 or actor.lives_left <= 0:
			continue
		var wait := tick - actor.death_tick - RESPAWN_DELAY_TICKS
		if wait < 0 or wait % RESPAWN_RETRY_TICKS != 0:
			continue
		var point := _choose_respawn_point(actor, radius)
		if point.is_finite():
			actor.respawn_at(point, point.direction_to(arena.center), tick)


func _choose_respawn_point(actor: PlayerActor, safe_radius: float) -> Vector2:
	var opponents := PackedVector2Array()
	for other in actors:
		if other != actor and other.death_tick < 0:
			opponents.append(other.direct_state.transform.origin)
	var monster_positions: Array[Vector2] = []
	for monster in monsters:
		monster_positions.append(monster.direct_state.transform.origin)
	var echo_limit := pow(rules.echo_distance + rules.body_radius, 2)
	var body_limit := pow(rules.body_radius * 2.0 + 1.0, 2)
	var monster_limit := pow(rules.body_radius + 15.0, 2)
	var radius_squared := safe_radius * safe_radius
	var quiet := PackedVector2Array()
	var farthest := Vector2.INF
	var farthest_distance := -1.0
	for point in _respawn_points:
		if point.distance_squared_to(arena.center) > radius_squared:
			continue
		if monster_positions.any(func(position: Vector2) -> bool: return point.distance_squared_to(position) < monster_limit):
			continue
		var nearest := INF
		for opponent in opponents:
			nearest = minf(nearest, point.distance_squared_to(opponent))
		if nearest < body_limit:
			continue
		if nearest > echo_limit:
			quiet.append(point)
		if nearest > farthest_distance:
			farthest = point
			farthest_distance = nearest
	if quiet.is_empty():
		return farthest
	var rng := RandomNumberGenerator.new()
	# Replay the same choice when rollback restores a tick before this respawn.
	rng.seed = [Session.round_seed, round_id, actor.actor_id, actor.death_tick].hash()
	return quiet[rng.randi_range(0, quiet.size() - 1)]


func _resolve_knockback_wall(actor: TerrainKnockbackBody, tick: int) -> void:
	var state: PhysicsDirectBodyState2D = actor.direct_state
	for index in state.get_contact_count():
		var collider := state.get_contact_collider_object(index)
		if not collider is StaticBody2D or collider.get_meta(&"obstacle_kind", -1) == ArenaLayout.ObstacleKind.LOW:
			continue
		var normal := state.get_contact_local_normal(index).normalized()
		var strength := -normal.dot(actor.knockback_direction)
		if strength <= 0.01:
			continue
		actor.knockback_until = -1
		state.linear_velocity = state.linear_velocity.slide(normal)
		var id: int
		if actor is PlayerActor:
			actor.mark_impact(tick, normal * strength)
			id = actor.actor_id
		else:
			id = -100 - (actor as MonsterActor).index
		var cue := {"id": "%d:terrain_impact:%d:%d" % [round_id, id, tick], "actor": id, "tick": tick,
			"type": "impact", "surface": "wall", "position": state.get_contact_collider_position(index),
			"normal": normal, "slide": actor.knockback_direction.slide(normal), "intensity": strength,
			"target": 0, "height": 0}
		world.pending_events.append(cue)
		break

func _first_dash_contact(attacker: PlayerActor) -> Dictionary:
	var hit := {}
	var first := INF
	var origin := attacker.before_step_position
	var state: PhysicsDirectBodyState2D = attacker.direct_state
	var motion := state.transform.origin - origin
	for index in state.get_contact_count():
		var body := state.get_contact_collider_object(index)
		if body is PlayerActor and (body.death_tick >= 0 or body.height_layer != attacker.height_layer or not arena.has_clear_path(origin, body.before_step_position, 0, attacker.height_layer)):
			continue
		if not (body is StaticBody2D or body is MonsterActor or body is PlayerActor):
			continue
		var normal := state.get_contact_local_normal(index).normalized()
		if attacker.dash_direction.dot(normal) >= -0.001:
			continue
		# Compare contact times on the same swept segment. A wall wins a tie.
		var fraction := 1.0
		if body is StaticBody2D:
			var gap := (origin - state.get_contact_collider_position(index)).dot(normal) - rules.body_radius
			fraction = clampf(gap / maxf(0.001, -motion.dot(normal)), 0, 1)
			if hit.get("target") is StaticBody2D and absf(fraction - first) * motion.length() <= GameRules.DASH_CONTACT_MARGIN and normal.dot(hit.normal) < 0.98:
				# Two blocking faces meet here. Sliding along either would drive into the other.
				first = minf(first, fraction)
				hit.time = first
				hit.normal = -attacker.dash_direction
				continue
		if fraction < first or (fraction == first and body is StaticBody2D):
			first = fraction
			hit = {"target": body, "time": fraction, "normal": normal}
	# Use relative motion for both kinds of moving target, including before a manifold exists.
	for other in actors + monsters:
		var other_radius := rules.body_radius
		if other is MonsterActor:
			if attacker.height_layer != 0:
				continue
			other_radius = MonsterActor.BODY_RADIUS
		elif other == attacker or other.death_tick >= 0 or other.height_layer != attacker.height_layer:
			continue
		var from: Vector2 = origin - other.before_step_position
		var to: Vector2 = state.transform.origin - other.direct_state.transform.origin
		var radius := rules.body_radius + other_radius + GameRules.DASH_CONTACT_MARGIN
		var fraction := 0.0 if from.length_squared() <= radius * radius else Geometry2D.segment_intersects_circle(from, to, Vector2.ZERO, radius)
		if fraction < 0 or fraction >= first:
			continue
		var normal := from.lerp(to, fraction).normalized()
		if normal.is_zero_approx():
			normal = -attacker.dash_direction
		if attacker.dash_direction.dot(normal) >= -0.001 or not arena.has_clear_path(origin, other.before_step_position, 0, attacker.height_layer):
			continue
		first = fraction
		hit = {"target": other, "time": fraction, "normal": normal}
	return hit


func _event(kind: String, tick: int, actor: PlayerActor, sequence: int) -> Dictionary:
	return {"id": "%d:%s:%d:%d" % [round_id, kind, actor.actor_id, sequence], "type": kind, "tick": tick, "actor": actor.actor_id, "position": actor.direct_state.transform.origin, "intensity": 1.0 if kind != "step" else 0.45}


func _after_simulation() -> void:
	if ended or start_tick < 0:
		return
	# Only final input-backed ticks may create irreversible gameplay events.
	if multiplayer.is_server():
		var watermark := NetworkTime.tick - 2
		for actor in actors:
			watermark = mini(watermark, NetworkRollback.get_latest_input_tick(actor) - 1)
		for tick in range(committed_tick + 1, watermark + 1):
			for event in events.get(tick, []):
				_confirm_event.rpc(event)
			committed_tick = tick
			if _alive_count() <= 1:
				var winner_id := _winner_at(tick)
				if winner_id != 0:
					_finish_round(tick, winner_id)
					break
			if Session.offline_mode and tick > start_tick:
				var elapsed := tick - start_tick
				var interval := NetworkTime.seconds_to_ticks(SOLO_POSITION_INTERVAL_SECONDS)
				var speedup_tick := NetworkTime.seconds_to_ticks(SOLO_POSITION_SPEEDUP_SECONDS)
				if elapsed > speedup_tick:
					elapsed -= speedup_tick
					interval = NetworkTime.seconds_to_ticks(SOLO_POSITION_FAST_INTERVAL_SECONDS)
				if elapsed % interval == 0:
					_send_solo_player_position(tick)
	for tick in events.keys():
		if tick < NetworkRollback.history_start:
			events.erase(tick)
	if ended:
		return
	if NetworkTime.tick != _last_status:
		_last_status = NetworkTime.tick
		var local := local_actor()
		if spectating():
			status_changed.emit(spectator_status(local, NetworkTime.tick))
			return
		var observed := local
		var platform_info := world.platform_status(observed, NetworkTime.tick)
		var pad_time: float = platform_info.platform
		var environment_interaction: String = platform_info.interaction
		var item_name := "空手"
		var item_hint := ""
		var item_progress := 0.0
		if observed and not observed.confirmed_dead:
			item_progress = 1.0 if observed.held_item != FieldItemRules.Kind.EMPTY else 0.0
			item_name = FieldItemRules.label(observed.preparing_item) if observed.item_until >= 0 else FieldItemRules.label(observed.held_item)
			if observed.item_until >= 0:
				item_hint = "准备使用中"
				item_progress = 1.0 - float(observed.item_until - NetworkTime.tick) / maxi(1, rules.item_rules.prepare_ticks)
			elif observed.height_layer != 0 or observed.transit_until >= 0:
				item_hint = "仅地面可使用"
			elif observed.charge_until >= 0 or NetworkTime.tick < observed.dash_until:
				item_hint = "动作结束后可操作"
			elif observed.held_item == FieldItemRules.Kind.EMPTY:
				item_hint = "靠近道具自动拾取"
			elif platform_info.can_climb:
				item_hint = "G 丢弃"
			else:
				item_hint = "E 使用 · G 丢弃"
		status_changed.emit({"alive": _alive_count(), "total": actors.size(), "seconds": maxi(0, (NetworkTime.tick - start_tick) / 60), "cooldown": local.snapshot().cooldown_progress if local else 0.0, "dead": local.confirmed_dead if local else false, "death_cause": local.death_cause if local else "", "tick": NetworkTime.tick, "countdown": maxi(0, ceili((start_tick - NetworkTime.tick) / 60.0)), "charge": local.action == ActorState.Action.CHARGE if local else false, "outside": maxf(0, (rules.outside_ticks - NetworkTime.tick + observed.outside_since) / 60.0) if observed and observed.outside_since >= 0 else -1.0, "outside_direction": observed.direct_state.transform.origin.direction_to(arena.center) if observed and observed.outside_since >= 0 else Vector2.ZERO, "zone": rules.zone_phase(NetworkTime.tick - start_tick) if rules.zone_enabled else "自由练习 · 缩圈关闭", "platform": pad_time, "interaction": (environment_interaction + "\n" + item_name + "    " + item_hint).strip_edges(), "environment_interaction": environment_interaction, "item_kind": observed.preparing_item if observed and observed.item_until >= 0 else observed.held_item if observed else FieldItemRules.Kind.EMPTY, "item_name": item_name, "item_hint": item_hint, "item_progress": item_progress, "observer": observed.actor_id if observed else 0, "pressure": AIRhythm.label(NetworkTime.tick - start_tick, rules.safe_radius(NetworkTime.tick - start_tick)) if rules.environment_enabled else "",
			"lives_left": local.confirmed_lives_left if local else rules.player_lives, "respawning": local != null and local.death_tick >= 0 and local.lives_left > 0})


func _send_solo_player_position(tick: int) -> void:
	var player := local_actor()
	if not player:
		return
	# The state after this tick holds the position at the scheduled instant.
	var player_state: Dictionary = player.synchronizer.snapshot_at(tick + 1)
	if player_state.get(":death_tick", 0) >= 0:
		return
	var candidates: Array[SimpleAI] = []
	for actor in actors:
		if actor.command.brain and actor.synchronizer.snapshot_at(tick + 1).get(":death_tick", 0) < 0:
			candidates.append(actor.command.brain)
	if candidates.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = [Session.round_seed, round_id, tick].hash()
	var brain := candidates[rng.randi_range(0, candidates.size() - 1)]
	var platform: int = player_state[":platform_index"] if player_state[":height_layer"] == 1 else -1
	var expires := tick + NetworkTime.seconds_to_ticks(SOLO_POSITION_ORDER_DURATION_SECONDS)
	brain.visit_player_position(player_state[":physics_state"][NetworkRigidBody2D.ORIGIN], platform, expires)


func spectator_status(local: PlayerActor, tick: int) -> Dictionary:
	var record: Dictionary = world.frame.supply_users.get(local.actor_id, {})
	return {"alive": _alive_count(), "total": actors.size(), "seconds": maxi(0, (tick - start_tick) / 60),
		"dead": true, "death_cause": local.death_cause, "lives_left": 0, "station": spectator_index + 1, "station_count": arena.layout.camera_count(),
		"zone": rules.zone_phase(tick - start_tick) if rules.zone_enabled else "自由练习 · 缩圈关闭",
		"supply_wait": maxf(0, (record.get("ready", 0) - tick) / 60.0),
		"supply_period": rules.item_rules.supply_cooldown, "supply_note": record.get("note", "")}

@rpc("authority", "call_local", "reliable")
func _confirm_event(event: Dictionary) -> void:
	if seen_events.has(event.id):
		return
	seen_events[event.id] = true
	if event.type == "impact":
		impact_event.emit(event)
		return
	var final_death: bool = event.type == "death" and event.get("lives_left", 0) == 0
	for actor in actors:
		if actor.actor_id == event.actor:
			actor.view.play_event(event)
			if event.type == "death":
				actor.confirmed_lives_left = event.get("lives_left", 0)
			if final_death:
				actor.confirmed_dead = true
				actor.confirmed_death_tick = event.tick
				if actor == local_actor():
					var closest := INF
					for i in arena.layout.camera_count():
						var station := arena.layout.camera_at(i)
						var distance := Vector2(station.x, station.y).distance_squared_to(event.position)
						if distance < closest:
							spectator_index = i
							closest = distance
	if final_death:
		death_records[event.actor] = {"cause": event.get("cause", "玩家冲撞"), "time": (event.tick - start_tick) / 60.0, "killers": event.killers}
		for id in event.killers:
			scores[id] += 1
	sound_event.emit(event)


func _alive_count() -> int:
	var count := 0
	for actor in actors:
		if not actor.confirmed_dead:
			count += 1
	return count


func _winner_at(tick: int) -> int:
	var finalists: Array[int] = []
	var best_score := -1
	for actor in actors:
		if not actor.confirmed_dead:
			return actor.actor_id
		if actor.confirmed_death_tick != tick:
			continue
		var score: int = scores[actor.actor_id]
		if score < best_score:
			continue
		if score > best_score:
			finalists.clear()
			best_score = score
		finalists.append(actor.actor_id)
	if finalists.is_empty():
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = [Session.round_seed, round_id, tick].hash()
	return finalists[rng.randi_range(0, finalists.size() - 1)]


func _finish_round(tick: int, winner_id: int) -> void:
	var survivors: Array[int] = []
	for actor in actors:
		if not actor.confirmed_dead:
			survivors.append(actor.actor_id)
	var final_states: Dictionary = {}
	for participant in [world] + actors + monsters:
		final_states[participant.name] = participant.synchronizer.snapshot_at(tick + 1)
	_finish.rpc({"round": round_id, "winner_id": winner_id, "survivors": survivors, "scores": scores, "tick": tick, "elapsed": (tick - start_tick) / 60.0, "deaths": death_records.duplicate(true)}, final_states)


@rpc("authority", "call_local", "reliable")
func _finish(result: Dictionary, final_states: Dictionary) -> void:
	if ended:
		return
	ended = true
	driver.last_gameplay_tick = result.tick
	# Deferred: never disconnect rollback callbacks while the loop is emitting.
	_complete_round.call_deferred(result, final_states)

func _complete_round(result: Dictionary, final_states: Dictionary) -> void:
	# Let the last knockout read on screen while preserving the winning tick and scores.
	var landing_tick: int = result.tick
	for actor in actors:
		if actor.confirmed_death_tick == result.tick and death_records[actor.actor_id].cause == "玩家冲撞":
			var state: Dictionary = final_states[actor.name]
			landing_tick = maxi(landing_tick, maxi(state.get(":knockback_until", -1), state.get(":vault_end", -1)))
	var hold := mini(landing_tick, result.tick + MAX_KNOCKOUT_VIEW_TICKS) - NetworkTime.tick
	if hold > 0:
		await get_tree().create_timer(hold / 60.0).timeout
	_stop_simulation()
	# End on the committed tick. Clients may otherwise freeze different future
	# predictions while a moving monster is still pushing a participant.
	for participant in [world] + actors + monsters:
		participant.synchronizer.restore_snapshot(final_states[participant.name])
	for actor in actors:
		actor._capture_display()
	world.frame.devices.clear()
	world.frame.pickups.clear()
	world.frame.airdrops.clear()
	world.frame.waves.clear()
	finished.emit(result)


func _stop_simulation() -> void:
	if NetworkTime.before_tick.is_connected(_capture_acoustics):
		NetworkTime.before_tick.disconnect(_capture_acoustics)
	if driver:
		driver.shutdown()
	# Keep RPC receivers alive on the result screen for packets already in flight.
	NetworkTime.stop()
	for actor in actors:
		actor.command.enabled = false
	if NetworkRollback.after_loop.is_connected(_after_simulation):
		NetworkRollback.after_loop.disconnect(_after_simulation)


func _exit_tree() -> void:
	_stop_simulation()
	for actor in actors:
		NetworkRollback.free_input_submission_data_for(actor)
