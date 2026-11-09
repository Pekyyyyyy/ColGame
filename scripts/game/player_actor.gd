extends TerrainKnockbackBody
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
var lives_left: int = 1
var confirmed_lives_left: int = 1
var respawn_tick := -1
var dash_count: int = 0
var action: ActorState.Action = ActorState.Action.IDLE
var action_start_tick: int = 0
var charge_until := -1
var charge_count := 0
var next_sound_tick := 0
var outside_since := -1
var height_layer := 0
var platform_index := -1
var ladder_side := 0
var transit_until := -1
var transit_from := Vector2.ZERO
var transit_to := Vector2.ZERO
var transit_height := 0
var transit_source_height := 0
var applied_interact_sequence := 0
var held_item := FieldItemRules.Kind.EMPTY
var preparing_item := FieldItemRules.Kind.EMPTY
var item_until := -1
var applied_drop_sequence := 0
var death_cause := ""
var confirmed_death_tick := -1
var dash_direction := Vector2.RIGHT
var impact_tick := -1
## Outward contact normal weighted by the fraction of dash speed into the surface.
var impact_vector := Vector2.ZERO
const IMPACT_POSE_TICKS := 10
var before_step_position: Vector2
var _view_position: Vector2
var _interpolator: TickInterpolator
var _display_respawn_tick := -1


func configure(id: int, index: int, config: GameRules, spawn_position: Vector2, is_ai: bool = false, spawn_facing: Vector2 = Vector2.DOWN) -> void:
	actor_id = id
	slot = index
	rules = config
	lives_left = clampi(rules.player_lives, 1, 5)
	confirmed_lives_left = lives_left
	name = "Player_%d" % id
	position = spawn_position
	_view_position = spawn_position
	facing = spawn_facing
	mass = rules.body_mass
	gravity_scale = 0.0
	lock_rotation = true
	can_sleep = false
	linear_damp = 1.5
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	max_contacts_reported = 16
	contact_monitor = true
	_set_collision(true)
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
	command.aim = facing
	command.set_multiplayer_authority(1 if is_ai else id)
	add_child(command)
	view = rules.actor_view_scene.instantiate() as ActorView
	view.slot = slot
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
	synchronizer.state_properties = [":physics_state", ":facing", ":dash_direction", ":dash_until", ":cooldown_until", ":applied_dash_sequence", ":death_tick", ":dash_count", ":action", ":action_start_tick", ":charge_until", ":charge_count", ":next_sound_tick", ":outside_since", ":height_layer", ":platform_index", ":ladder_side", ":transit_until", ":transit_from", ":transit_to", ":transit_height", ":transit_source_height", ":applied_interact_sequence", ":death_cause"]
	synchronizer.state_properties.append_array([":held_item", ":preparing_item", ":item_until", ":applied_drop_sequence"])
	synchronizer.input_properties = ["Input:movement", "Input:aim", "Input:dash_sequence", "Input:interact_sequence", "Input:drop_sequence"]
	synchronizer.input_properties.append_array(["Input:supply_sequence", "Input:supply_camera", "Input:supply_point"])
	synchronizer.state_properties.append_array([":impact_tick", ":impact_vector"])
	synchronizer.state_properties.append_array([":lives_left", ":respawn_tick"])
	synchronizer.state_properties.append_array(TERRAIN_STATE)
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
	if respawn_tick != _display_respawn_tick:
		_display_respawn_tick = respawn_tick
		_interpolator.teleport()
		return
	_interpolator.push_state()


func _exit_tree() -> void:
	NetworkTime.after_tick_loop.disconnect(_capture_display)


func _rollback_tick(_delta: float, _tick: int, _fresh: bool) -> void:
	pass


func _physics_rollback_tick(delta: float, tick: int) -> void:
	before_step_position = direct_state.transform.origin
	var alive := death_tick < 0
	var grounded := transit_until < 0 and height_layer == 0
	if step_terrain(get_parent().arena, delta, tick, rules.body_radius, grounded):
		_discard_action_requests()
		charge_until = -1
		if tick < dash_until:
			finish_dash(tick)
		_transition(ActorState.Action.MOVE if alive else ActorState.Action.DEAD, tick)
		if vault_end < 0:
			_set_collision(alive)
		return
	# A knocked-out body can slide against scenery, but immediately stops interacting with actors.
	var sliding := step_knockback(tick, delta, rules, transit_until < 0)
	_set_collision(alive, sliding and not alive)
	if not alive:
		transit_until = -1
		platform_index = -1
		_transition(ActorState.Action.DEAD, tick)
		if not sliding:
			direct_state.linear_velocity = Vector2.ZERO
		return
	if transit_until >= 0:
		_discard_action_requests()
		var progress := clampf(1.0 - float(transit_until - tick) / rules.climb_ticks, 0.0, 1.0)
		height_layer = transit_height if progress >= 0.5 else transit_source_height
		_set_collision(true)
		direct_state.transform = Transform2D(0, transit_from.lerp(transit_to, progress))
		direct_state.linear_velocity = Vector2.ZERO
		_transition(ActorState.Action.CLIMB, tick)
		if tick >= transit_until:
			transit_until = -1
			if height_layer == 0:
				platform_index = -1
			else:
				get_parent().world.arrived_on_platform(self, tick)
			_set_collision(true)
			_transition(ActorState.Action.IDLE, tick)
		return
	var direction := command.movement.limit_length(1.0)
	if not direction.is_finite():
		direction = Vector2.ZERO
	if command.aim.is_finite() and command.aim.length_squared() > 0.01 and tick >= dash_until:
		facing = command.aim.normalized()
	if sliding:
		_discard_action_requests()
		charge_until = -1
		if tick < dash_until:
			finish_dash(tick, direct_state.linear_velocity)
		_transition(ActorState.Action.MOVE, tick)
		return
	var control := 1.0 - impact_feedback(tick, rules.impact_recovery_ticks).length()
	if command.drop_sequence > applied_drop_sequence:
		applied_drop_sequence = command.drop_sequence
		if item_until < 0 and height_layer == 0 and charge_until < 0 and tick >= dash_until:
			get_parent().world.items.drop(self)
	if command.interact_sequence > applied_interact_sequence:
		applied_interact_sequence = command.interact_sequence
		if item_until < 0 and charge_until < 0 and tick >= dash_until:
			get_parent().world.interact(self, tick)
			if transit_until >= 0:
				return
	if item_until >= 0:
		_discard_action_requests()
		if control >= 1.0:
			direct_state.linear_velocity = Vector2.ZERO
		_transition(ActorState.Action.IDLE, tick)
		return
	if command.dash_sequence > applied_dash_sequence:
		applied_dash_sequence = command.dash_sequence
		if tick >= cooldown_until and charge_until < 0 and tick >= dash_until:
			charge_until = tick + rules.charge_ticks
			charge_count += 1
			_transition(ActorState.Action.CHARGE, tick)
	if charge_until >= 0:
		if tick < charge_until:
			if control >= 1.0:
				direct_state.linear_velocity = Vector2.ZERO
			return
		direct_state.linear_velocity = Vector2.ZERO
		charge_until = -1
		dash_direction = facing
		dash_until = tick + rules.dash_ticks
		dash_count += 1
		apply_central_impulse(dash_direction * rules.dash_speed * mass)
		_transition(ActorState.Action.DASH, tick)
	if action == ActorState.Action.DASH and tick >= dash_until:
		finish_dash(tick)
	if tick < dash_until:
		# Correct velocity with force; physics still owns integration and contacts.
		apply_central_force((dash_direction * rules.dash_speed - direct_state.linear_velocity) * mass / delta)
		_transition(ActorState.Action.DASH, tick)
	else:
		var force: Vector2 = (direction * rules.move_speed - direct_state.linear_velocity) * rules.drive_gain * mass
		apply_central_force(force.limit_length(rules.max_drive_force) * control)
		_transition(ActorState.Action.MOVE if direct_state.linear_velocity.length() > 8.0 else ActorState.Action.IDLE, tick)

func _set_collision(alive: bool, coasting := false) -> void:
	collision_layer = (2 if height_layer == 0 else 4) if alive else 0
	var mask := 3 | ColGameArena.PLATFORM_BODY_LAYER if height_layer == 0 else 28
	if transit_until >= 0:
		mask &= ~(ColGameArena.PLATFORM_BODY_LAYER | ColGameArena.PLATFORM_RIM_LAYER)
	if coasting:
		mask &= ~(2 | 4)
	collision_mask = mask if alive or coasting else 0

func has_elevated_vision(tick: int) -> bool:
	return height_layer == 1 and transit_until < 0 and platform_index >= 0 and get_parent().world.frame.pads[platform_index].end > tick

func aim_center(feet: Vector2, tick: int) -> Vector2:
	var arena: ColGameArena = get_parent().arena
	var offset := view.aim_offset + view.pose_translation(impact_feedback(tick), air_lift(tick))
	return arena.clamp_sight_offset(feet, offset)

func finish_dash(tick: int, exit_velocity := Vector2.ZERO) -> void:
	dash_until = tick
	cooldown_until = tick + rules.dash_cooldown_ticks
	direct_state.linear_velocity = exit_velocity
	_transition(ActorState.Action.IDLE, tick)

func mark_impact(tick: int, outward: Vector2) -> void:
	if tick != impact_tick or outward.length_squared() > impact_vector.length_squared():
		impact_tick = tick
		impact_vector = outward

func impact_feedback(tick: int, duration: int = IMPACT_POSE_TICKS) -> Vector2:
	var age := tick - impact_tick
	if impact_tick < 0 or age < 0 or age >= duration:
		return Vector2.ZERO
	return impact_vector * (1.0 - float(age) / duration)

func begin_transit(target: Vector2, target_height: int, tick: int) -> void:
	knockback_until = -1
	transit_from = direct_state.transform.origin
	transit_to = target
	transit_source_height = height_layer
	transit_height = target_height
	transit_until = tick + rules.climb_ticks
	charge_until = -1
	if tick < dash_until:
		finish_dash(tick)
	direct_state.linear_velocity = Vector2.ZERO
	_discard_action_requests()
	_set_collision(true)
	_transition(ActorState.Action.CLIMB, tick)
	action_start_tick = tick

func _discard_action_requests() -> void:
	applied_drop_sequence = maxi(applied_drop_sequence, command.drop_sequence)
	applied_dash_sequence = maxi(applied_dash_sequence, command.dash_sequence)
	applied_interact_sequence = maxi(applied_interact_sequence, command.interact_sequence)


func respawn_at(point: Vector2, spawn_facing: Vector2, tick: int) -> void:
	death_tick = -1
	death_cause = ""
	respawn_tick = tick
	if not spawn_facing.is_zero_approx():
		facing = spawn_facing
	height_layer = 0
	platform_index = -1
	transit_until = -1
	knockback_start = -1
	knockback_until = -1
	vault_start = -1
	vault_end = -1
	impact_tick = -1
	impact_vector = Vector2.ZERO
	outside_since = -1
	next_sound_tick = tick
	charge_until = -1
	dash_until = -1
	cooldown_until = -1
	_discard_action_requests()
	direct_state.transform = Transform2D(0, point)
	direct_state.linear_velocity = Vector2.ZERO
	before_step_position = point
	_set_collision(true)
	_transition(ActorState.Action.IDLE, tick)


func _transition(next_action: ActorState.Action, tick: int) -> void:
	if action != next_action:
		action = next_action
		action_start_tick = tick


func snapshot() -> ActorState:
	var result := ActorState.new()
	result.actor_id = actor_id
	result.position = direct_state.transform.origin
	var display_feet := result.position if actor_id == multiplayer.get_unique_id() else _view_position
	result.aim_offset = aim_center(display_feet, NetworkTime.tick) - display_feet
	result.velocity = direct_state.linear_velocity
	result.impact = impact_feedback(NetworkTime.tick)
	result.air_lift = air_lift(NetworkTime.tick)
	result.vault_lift = result.air_lift if vault_end >= 0 else 0.0
	result.facing = facing
	result.alive = not confirmed_dead and not (death_tick >= 0 and lives_left > 0)
	result.color = PALETTE[slot % PALETTE.size()]
	result.radius = rules.body_radius
	result.height_layer = height_layer
	result.action = ActorState.Action.DEAD if not result.alive else ActorState.Action.IDLE if action == ActorState.Action.DEAD else action
	result.action_progress = clampf(1.0 - float(dash_until - NetworkTime.tick) / rules.dash_ticks, 0.0, 1.0)
	if action == ActorState.Action.CHARGE:
		result.action_progress = clampf(1.0 - float(charge_until - NetworkTime.tick) / rules.charge_ticks, 0.0, 1.0)
	elif action == ActorState.Action.CLIMB:
		result.action_progress = clampf(1.0 - float(transit_until - NetworkTime.tick) / rules.climb_ticks, 0.0, 1.0)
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
