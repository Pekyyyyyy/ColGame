extends NetworkRigidBody2D

var command: Node
var applied_sequence: int = 0
var impulse_count: int = 0


func _rollback_tick(_delta: float, _tick: int, _fresh: bool) -> void:
	# Register with netfox; the common physics driver steps all interacting bodies.
	pass


func _physics_rollback_tick(_delta: float, _tick: int) -> void:
	var direction: Vector2 = command.movement
	var force: Vector2 = (direction * 160.0 - direct_state.linear_velocity) * 8.0
	apply_central_force(force)
	if command.impulse_sequence > applied_sequence:
		applied_sequence = command.impulse_sequence
		impulse_count += 1
		apply_central_impulse(direction * 300.0)
