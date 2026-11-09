extends Node
class_name ColGamePhysicsDriver
## Integration adapter for netfox 1.35.3 + Rapier 0.36.0.
## Only the rollback simulation advances physics. NetworkTime's ordinary tick
## gathers inputs; stepping there as well would apply impulses twice.

signal stepped(tick: int)

var physics_root: Node2D
var participants: Array[Node] = []
var start_tick: int = 0
var step_count: int = 0
var replay_count: int = 0
var last_gameplay_tick := -1
var _snapshot_ticks: Array[int] = []
var space: RID
var manager: StateManager2D
var _first_tick: bool = true
var _enabled: bool = false
var _last_tick: int = -1
var snapshot_save_usec := 0
var snapshot_load_usec := 0
var simulation_usec := 0


func initialize(root: Node2D, bodies: Array[Node], first_tick: int) -> void:
	physics_root = root
	participants = bodies
	start_tick = first_tick
	space = root.get_world_2d().space
	PhysicsServer2D.space_set_active(space, false)
	manager = StateManager2D.new()
	manager.root_node = root
	manager.max_cache_length = NetworkRollback.history_limit + 2
	add_child(manager)
	_save_snapshot(first_tick)
	NetworkRollback.before_loop.connect(_begin_loop)
	NetworkRollback.on_prepare_tick.connect(_prepare_tick)
	# This stage runs after every synchronizer's preparation and simulation,
	# but before on_record_tick stores the resulting state.
	NetworkRollback.after_process_tick.connect(_step_tick)
	NetworkRollback.after_loop.connect(_end_loop)
	_enabled = true


func _begin_loop() -> void:
	_first_tick = true
	snapshot_save_usec = 0
	snapshot_load_usec = 0
	simulation_usec = 0


func arm(tick: int) -> void:
	start_tick = tick
	manager.clear_cache()
	_snapshot_ticks.clear()
	_save_snapshot(tick)


func _prepare_tick(tick: int) -> void:
	if not _enabled:
		return
	if multiplayer.is_server():
		# Contacts couple the entire island, including past ticks being corrected.
		for body in participants:
			NetworkRollback.mutate(body, tick)
	if tick < start_tick:
		return
	if _first_tick:
		_first_tick = false
		var snapshot_index := _snapshot_ticks.find(tick)
		if snapshot_index >= 0:
			var restore_started := Time.get_ticks_usec()
			var restored := manager.load_cached_state(space, snapshot_index)
			assert(restored, "Physics rollback snapshot is unavailable")
			# The old future belongs to the prediction being replaced. Keep the
			# restored tick, then append the newly simulated branch in order.
			while _snapshot_ticks.size() > snapshot_index + 1:
				manager.remove_cached_by_index(-1)
				_snapshot_ticks.pop_back()
			snapshot_load_usec += Time.get_ticks_usec() - restore_started
		# Synchronizers restore authoritative body state after this callback.
	# Subsequent ticks already have the preceding _step_tick's snapshot.
	# Exporting the identical space again here doubles rollback snapshot work.


func _step_tick(tick: int) -> void:
	if not _enabled or tick < start_tick:
		return
	if tick <= _last_tick:
		replay_count += 1
	_last_tick = maxi(tick, _last_tick)
	var simulation_started := Time.get_ticks_usec()
	if last_gameplay_tick >= 0 and tick > last_gameplay_tick:
		# The result is committed. Only defeated bodies finish their existing motion.
		var coasting: Array[Node] = []
		for body in participants:
			if body is PlayerActor and body.death_tick >= 0:
				coasting.append(body)
			elif body is TerrainKnockbackBody:
				body.direct_state.linear_velocity = Vector2.ZERO
		advance_space(coasting, space, NetworkTime.ticktime, tick)
	else:
		advance_space(participants, space, NetworkTime.ticktime, tick)
	step_count += 1
	stepped.emit(tick)
	simulation_usec += Time.get_ticks_usec() - simulation_started
	_save_snapshot(tick + 1)


func _save_snapshot(tick: int) -> void:
	var save_started := Time.get_ticks_usec()
	# Native cached states avoid binary serialization on every replayed tick.
	# Trim before appending: a catch-up loop may span an entire history window.
	while not _snapshot_ticks.is_empty() and (_snapshot_ticks[0] < NetworkRollback.history_start or _snapshot_ticks.size() >= manager.max_cache_length):
		manager.remove_cached_by_index(0)
		_snapshot_ticks.pop_front()
	manager.cache_state(space, tick)
	_snapshot_ticks.append(tick)
	snapshot_save_usec += Time.get_ticks_usec() - save_started


## Advance one gameplay step. The editor lab uses the same order with a local clock.
static func advance_space(bodies: Array[Node], physics_space: RID, delta: float, tick: int) -> void:
	for body in bodies:
		body._physics_rollback_tick(delta, tick)
	RapierPhysicsServer2D.space_step(physics_space, delta)
	RapierPhysicsServer2D.space_flush_queries(physics_space)


func _end_loop() -> void:
	while not _snapshot_ticks.is_empty() and _snapshot_ticks[0] < NetworkRollback.history_start:
		manager.remove_cached_by_index(0)
		_snapshot_ticks.pop_front()


func shutdown() -> void:
	if not _enabled:
		return
	_enabled = false
	NetworkRollback.before_loop.disconnect(_begin_loop)
	NetworkRollback.on_prepare_tick.disconnect(_prepare_tick)
	NetworkRollback.after_process_tick.disconnect(_step_tick)
	NetworkRollback.after_loop.disconnect(_end_loop)
	manager.clear_cache()
	_snapshot_ticks.clear()
	participants.clear()


func _exit_tree() -> void:
	shutdown()
