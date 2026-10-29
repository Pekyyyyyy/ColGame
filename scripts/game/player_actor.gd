extends NetworkRigidBody2D
class_name PlayerActor

const PALETTE := [Color("64e8cf"), Color("ffcc71"), Color("b5a2ff"), Color("ff8197"), Color("71b8ff"), Color("e5f58d"), Color("ef9fff"), Color("f49d6c")]
var actor_id: int
var slot: int
var rules: GameRules
var command: PlayerCommand
var synchronizer: RollbackSynchronizer
var view: ActorView
var facing: Vector2 = Vector2.DOWN
var dash_until: int = -1
var cooldown_until: int = -1
var applied_dash_sequence: int = 0
var death_tick: int = -1
var confirmed_dead: bool = false
var dash_count: int = 0
var action: ActorState.Action = ActorState.Action.IDLE
var action_start_tick: int = 0
var before_step_position: Vector2
var _view_position: Vector2
var _interpolator: TickInterpolator


func configure(id: int, index: int, config: GameRules, spawn_position: Vector2, is_ai: bool = false) -> void:
	actor_id = id
	slot = index
	rules = config
	name = "Player_%d" % id
	position = spawn_position
	_view_position = spawn_position
	facing = (Vector2(640, 360) - spawn_position).normalized()
	mass = rules.body_mass
	gravity_scale = 0.0
	lock_rotation = true
	can_sleep = false
	linear_damp = 1.5
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	max_contacts_reported = 16
	contact_monitor = true
	var material := PhysicsMaterial.new()
	material.friction = rules.friction
	material.bounce = rules.bounce
	physics_material_override = material
	var collider := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = rules.body_radius
	collider.shape = shape
	add_child(collider)
	command = PlayerCommand.new()
	command.name = "Input"
	command.is_ai = is_ai
	command.set_multiplayer_authority(1 if is_ai else id)
	add_child(command)
	view = rules.actor_view_scene.instantiate() as ActorView
	view.name = "View"
	view.top_level = true
	add_child(view)


func enable_synchronization() -> void:
	synchronizer = SpaceRollbackSynchronizer.new()
	synchronizer.name = "Rollback"
	synchronizer.root = self
	synchronizer.enable_prediction = true
	# Trusted LAN. Remote input helps predict contact partners coherently.
	synchronizer.enable_input_broadcast = true
	synchronizer.visibility_filter.default_visibility = false
	synchronizer.state_properties = [":physics_state", ":facing", ":dash_until", ":cooldown_until", ":applied_dash_sequence", ":death_tick", ":dash_count", ":action", ":action_start_tick"]
	synchronizer.input_properties = ["Input:movement", "Input:dash_sequence"]
	add_child(synchronizer)


func _ready() -> void:
	_interpolator = preload("res://scripts/presentation/actor_interpolator.gd").new()
	_interpolator.root = self
	_interpolator.properties = [":_view_position"]
	_interpolator.enable_recording = false
	_interpolator.enabled = actor_id != multiplayer.get_unique_id()
	_interpolator.process_priority = -10
	add_child(_interpolator)
	NetworkTime.after_tick_loop.connect(_capture_display)


func _capture_display() -> void:
	_view_position = direct_state.transform.origin
	_interpolator.push_state()


func _exit_tree() -> void:
	NetworkTime.after_tick_loop.disconnect(_capture_display)


func _rollback_tick(_delta: float, _tick: int, _fresh: bool) -> void:
	pass


func _physics_rollback_tick(_delta: float, tick: int) -> void:
	before_step_position = direct_state.transform.origin
	var alive := death_tick < 0
	collision_layer = 1 if alive else 0
	collision_mask = 1 if alive else 0
	if not alive:
		_transition(ActorState.Action.DEAD, tick)
		direct_state.linear_velocity = Vector2.ZERO
		return
	var direction := command.movement.limit_length(1.0)
	if not direction.is_finite():
		direction = Vector2.ZERO
	if direction.length_squared() > 0.01 and (tick >= dash_until or not rules.dash_locks_facing):
		facing = direction.normalized()
	if command.dash_sequence > applied_dash_sequence:
		applied_dash_sequence = command.dash_sequence
		if tick >= cooldown_until:
			dash_until = tick + rules.dash_ticks
			cooldown_until = tick + rules.dash_cooldown_ticks
			dash_count += 1
			apply_central_impulse(facing * rules.dash_impulse)
	if tick >= dash_until:
		var force: Vector2 = (direction * rules.move_speed - direct_state.linear_velocity) * rules.drive_gain * mass
		apply_central_force(force.limit_length(rules.max_drive_force))
	_transition(ActorState.Action.DASH if tick < dash_until else ActorState.Action.MOVE if direct_state.linear_velocity.length() > 8.0 else ActorState.Action.IDLE, tick)


func _transition(next_action: ActorState.Action, tick: int) -> void:
	if action != next_action:
		action = next_action
		action_start_tick = tick


func snapshot() -> ActorState:
	var result := ActorState.new()
	result.actor_id = actor_id
	result.position = direct_state.transform.origin
	result.velocity = direct_state.linear_velocity
	result.facing = facing
	result.alive = not confirmed_dead
	result.color = PALETTE[slot % PALETTE.size()]
	result.action = ActorState.Action.DEAD if confirmed_dead else ActorState.Action.IDLE if action == ActorState.Action.DEAD else action
	result.action_progress = clampf(1.0 - float(dash_until - NetworkTime.tick) / rules.dash_ticks, 0.0, 1.0)
	result.action_start_tick = action_start_tick
	result.action_age_ticks = maxi(0, NetworkTime.tick - action_start_tick)
	result.cooldown_progress = clampf(1.0 - float(cooldown_until - NetworkTime.tick) / rules.dash_cooldown_ticks, 0.0, 1.0)
	return result


func _process(_delta: float) -> void:
	if not is_instance_valid(direct_state):
		return
	var state := snapshot()
	# netfox interpolates only this display property, never the collider.
	if actor_id == multiplayer.get_unique_id():
		_view_position = state.position
	view.global_position = _view_position
	view.z_index = int(_view_position.y)
	view.present(state)
