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
var snapshots: Dictionary[int, Variant] = {}
var space: RID
var manager: StateManager2D
var _first_tick: bool = true
var _enabled: bool = false
var _last_tick: int = -1


func initialize(root: Node2D, bodies: Array[Node], first_tick: int) -> void:
	physics_root = root
	participants = bodies
	start_tick = first_tick
	space = root.get_world_2d().space
	PhysicsServer2D.space_set_active(space, false)
	manager = StateManager2D.new()
	manager.root_node = root
	add_child(manager)
	snapshots[first_tick] = manager.export_state(space, "RustBincode")
	NetworkRollback.before_loop.connect(_begin_loop)
	NetworkRollback.on_prepare_tick.connect(_prepare_tick)
	# This stage runs after every synchronizer's preparation and simulation,
	# but before on_record_tick stores the resulting state.
	NetworkRollback.after_process_tick.connect(_step_tick)
	NetworkRollback.after_loop.connect(_end_loop)
	_enabled = true


func _begin_loop() -> void:
	_first_tick = true


func arm(tick: int) -> void:
	start_tick = tick
	snapshots.clear()
	snapshots[tick] = manager.export_state(space, "RustBincode")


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
		if snapshots.has(tick):
			manager.import_state(space, snapshots[tick])
		# Synchronizers restore authoritative body state after this callback.
	# Subsequent ticks already have the preceding _step_tick's snapshot.
	# Exporting the identical space again here doubles rollback snapshot work.


func _step_tick(tick: int) -> void:
	if not _enabled or tick < start_tick:
		return
	if tick <= _last_tick:
		replay_count += 1
	_last_tick = maxi(tick, _last_tick)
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
	snapshots[tick + 1] = manager.export_state(space, "RustBincode")


## Advance one gameplay step. The editor lab uses the same order with a local clock.
static func advance_space(bodies: Array[Node], physics_space: RID, delta: float, tick: int) -> void:
	for body in bodies:
		body._physics_rollback_tick(delta, tick)
	RapierPhysicsServer2D.space_step(physics_space, delta)
	RapierPhysicsServer2D.space_flush_queries(physics_space)


func _end_loop() -> void:
	for tick in snapshots.keys():
		if tick < NetworkRollback.history_start:
			snapshots.erase(tick)


func shutdown() -> void:
	if not _enabled:
		return
	_enabled = false
	NetworkRollback.before_loop.disconnect(_begin_loop)
	NetworkRollback.on_prepare_tick.disconnect(_prepare_tick)
	NetworkRollback.after_process_tick.disconnect(_step_tick)
	NetworkRollback.after_loop.disconnect(_end_loop)
	snapshots.clear()
	participants.clear()


func _exit_tree() -> void:
	shutdown()
