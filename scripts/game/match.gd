extends Node2D
class_name ColGameMatch

signal status_changed(data: Dictionary)
signal finished(data: Dictionary)
signal sound_event(event: Dictionary)

var rules: GameRules = preload("res://resources/default_rules.tres")
var actors: Array[PlayerActor] = []
var arena: ColGameArena
var driver: ColGamePhysicsDriver
var round_id: int
var start_tick := -1
var committed_tick := -1
var ended := false
var events: Dictionary = {}
var seen_events: Dictionary = {}
var scores: Dictionary = {}
var _last_status := -1


func build(ids: Array, number: int, bots: bool = false) -> void:
	round_id = number
	PhysicsServer2D.space_set_active(get_world_2d().space, false)
	arena = ColGameArena.new()
	add_child(arena)
	for index in ids.size():
		var actor := PlayerActor.new()
		actor.configure(ids[index], index, rules, arena.spawn_position(index), ids[index] < 0)
		if bots and ids[index] == multiplayer.get_unique_id():
			actor.command.bot_slot = index
		add_child(actor)
		actors.append(actor)
		scores[ids[index]] = 0
	if multiplayer.is_server():
		for actor in actors:
			if actor.command.is_ai:
				arena.prepare_navigation(rules.body_radius)
				actor.command.brain = SimpleAI.new(actor, actors, arena)
				sound_event.connect(actor.command.brain.hear)


func prepare_network() -> void:
	driver = ColGamePhysicsDriver.new()
	add_child(driver)
	var bodies: Array[Node] = []
	bodies.assign(actors)
	driver.initialize(self, bodies, 2147483647)
	driver.stepped.connect(_resolve_contacts)
	for actor in actors:
		actor.enable_synchronization()
	NetworkRollback.after_loop.connect(_after_simulation)


func begin(tick: int) -> void:
	start_tick = tick
	committed_tick = tick - 1
	driver.arm(tick)
	for actor in actors:
		actor.command.bot_start_tick = tick
		if actor.command.brain:
			actor.command.brain.start_tick = tick
		actor.synchronizer.visibility_filter.default_visibility = true
		actor.synchronizer.visibility_filter.update_visibility()


func local_actor() -> PlayerActor:
	for actor in actors:
		if actor.actor_id == multiplayer.get_unique_id():
			return actor
	return null


func _resolve_contacts(tick: int) -> void:
	# Collect the whole contact batch before changing any participant's state.
	var victims: Dictionary = {}
	var tick_events: Array = []
	for attacker in actors:
		if attacker.death_tick >= 0:
			continue
		if tick == attacker.dash_until - rules.dash_ticks:
			tick_events.append(_event("dash", tick, attacker, attacker.applied_dash_sequence))
		elif tick % rules.sound_interval_ticks == 0 and attacker.direct_state.linear_velocity.length() > 35.0:
			tick_events.append(_event("step", tick, attacker, tick))
		if tick >= attacker.dash_until:
			continue
		for contact in attacker.direct_state.get_contact_count():
			var victim = attacker.direct_state.get_contact_collider_object(contact)
			if victim is not PlayerActor or victim.death_tick >= 0:
				continue
			var offset: Vector2 = attacker.before_step_position - victim.before_step_position
			if rules.is_rear_hit(victim.facing, offset):
				# Multiple attackers in one tick get one shared kill, one victim event.
				if not victims.has(victim.actor_id):
					victims[victim.actor_id] = []
				if not attacker.actor_id in victims[victim.actor_id]:
					victims[victim.actor_id].append(attacker.actor_id)
	for victim in actors:
		if victims.has(victim.actor_id):
			victim.death_tick = tick
			NetworkRollback.mutate(victim, tick)
			var event := _event("death", tick, victim, 0)
			event["killers"] = victims[victim.actor_id]
			tick_events.append(event)
	events[tick] = tick_events


func _event(kind: String, tick: int, actor: PlayerActor, sequence: int) -> Dictionary:
	return {"id": "%d:%s:%d:%d" % [round_id, kind, actor.actor_id, sequence], "type": kind, "tick": tick, "actor": actor.actor_id, "position": actor.direct_state.transform.origin, "intensity": 1.0 if kind != "step" else 0.45}


func _after_simulation() -> void:
	if ended or start_tick < 0 or NetworkTime.tick < start_tick:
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
			if _alive_count() <= 1 or tick - start_tick >= rules.round_ticks:
				var survivors: Array = []
				for actor in actors:
					if not actor.confirmed_dead:
						survivors.append(actor.actor_id)
				_finish.rpc({"round": round_id, "survivors": survivors, "scores": scores, "tick": tick})
				break
	for tick in events.keys():
		if tick < NetworkRollback.history_start:
			events.erase(tick)
	if NetworkTime.tick != _last_status:
		_last_status = NetworkTime.tick
		var local := local_actor()
		status_changed.emit({"alive": _alive_count(), "total": actors.size(), "seconds": maxi(0, (rules.round_ticks - NetworkTime.tick + start_tick) / 60), "cooldown": local.snapshot().cooldown_progress if local else 0.0, "dead": local.confirmed_dead if local else false, "tick": NetworkTime.tick})


@rpc("authority", "call_local", "reliable")
func _confirm_event(event: Dictionary) -> void:
	if seen_events.has(event.id):
		return
	seen_events[event.id] = true
	for actor in actors:
		if actor.actor_id == event.actor:
			actor.view.play_event(event)
			if event.type == "death":
				actor.confirmed_dead = true
	if event.type == "death":
		for id in event.killers:
			scores[id] += 1
	sound_event.emit(event)


func _alive_count() -> int:
	var count := 0
	for actor in actors:
		if not actor.confirmed_dead:
			count += 1
	return count


@rpc("authority", "call_local", "reliable")
func _finish(result: Dictionary) -> void:
	if ended:
		return
	ended = true
	# Deferred: never disconnect rollback callbacks while the loop is emitting.
	_stop_simulation.call_deferred()
	finished.emit(result)


func _stop_simulation() -> void:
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
