extends Node2D
## M0 gate: replay actual contacts after restoring the entire Rapier space.

var bodies: Array[RigidBody2D] = []
var failures: Array[String] = []
var fast_body: RigidBody2D


func _ready() -> void:
	print("M0 engine=", Engine.get_version_info().string)
	print("M0 state_manager=", ClassDB.class_exists("StateManager2D"))
	if not ClassDB.class_exists("StateManager2D"):
		push_error("StateManager2D is unavailable")
		get_tree().quit(1)
		return
	for index in range(3):
		var body := RigidBody2D.new()
		body.position = Vector2(100.0 + index * 42.0, 100.0)
		body.mass = 1.0 + index * 0.25
		body.gravity_scale = 0.0
		body.linear_damp = 1.0
		body.lock_rotation = true
		body.can_sleep = false
		var collider := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 16.0
		collider.shape = circle
		body.add_child(collider)
		add_child(body)
		bodies.append(body)
	var wall := StaticBody2D.new()
	wall.position = Vector2(240.0, 100.0)
	var wall_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(20.0, 160.0)
	wall_shape.shape = rectangle
	wall.add_child(wall_shape)
	add_child(wall)
	fast_body = RigidBody2D.new()
	fast_body.position = Vector2(100, 320)
	fast_body.gravity_scale = 0.0
	fast_body.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	var fast_shape := CollisionShape2D.new()
	var fast_circle := CircleShape2D.new()
	fast_circle.radius = 16.0
	fast_shape.shape = fast_circle
	fast_body.add_child(fast_shape)
	add_child(fast_body)
	var fast_wall := wall.duplicate() as StaticBody2D
	fast_wall.position = Vector2(240, 320)
	add_child(fast_wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_run_probe.call_deferred()


func _run_probe() -> void:
	var space := get_world_2d().space
	PhysicsServer2D.space_set_active(space, false)
	var manager := ClassDB.instantiate("StateManager2D") as Node
	manager.set("root_node", self)
	add_child(manager)
	var snapshot: Variant = manager.call("export_state", space, "RustBincode")
	manager.call("cache_state", space, 0)
	var first := _simulate(space)
	manager.call("import_state", space, snapshot)
	var second := _simulate(space)
	var restored: bool = manager.call("load_cached_state", space, 0)
	if not restored:
		failures.append("Native physics cache restore failed")
	var cached_replay := _simulate(space)
	var maximum_error := 0.0
	for tick in range(first.size()):
		var a: PackedVector2Array = first[tick]
		var b: PackedVector2Array = second[tick]
		for value in range(a.size()):
			maximum_error = maxf(maximum_error, a[value].distance_to(b[value]))
			maximum_error = maxf(maximum_error, a[value].distance_to(cached_replay[tick][value]))
	if maximum_error > 0.001:
		failures.append("Replay drift: %f" % maximum_error)
	var fast_position := PhysicsServer2D.body_get_direct_state(fast_body.get_rid()).transform.origin
	if fast_position.x > 215.0:
		failures.append("CCD body passed through wall: %s" % fast_position)
	# The middle body must have moved through an actual rigid-body contact.
	if (first.back() as PackedVector2Array)[2].distance_to(Vector2(142.0, 100.0)) < 1.0:
		failures.append("Contact impulse did not move the middle body")
	print("M0_RESULT ", JSON.stringify({"passed": failures.is_empty(), "max_replay_error": maximum_error, "ticks": first.size(), "failures": failures}))
	get_tree().quit(0 if failures.is_empty() else 1)


func _simulate(space: RID) -> Array[PackedVector2Array]:
	var history: Array[PackedVector2Array] = []
	for tick in range(180):
		if tick == 0:
			fast_body.apply_central_impulse(Vector2(12000, 0))
		if tick == 0 or tick == 60:
			PhysicsServer2D.body_apply_central_impulse(bodies[0].get_rid(), Vector2(450.0, 0.0))
		if tick == 90:
			PhysicsServer2D.body_apply_central_impulse(bodies[2].get_rid(), Vector2(-300.0, 100.0))
		RapierPhysicsServer2D.space_step(space, 1.0 / 60.0)
		RapierPhysicsServer2D.space_flush_queries(space)
		var values := PackedVector2Array()
		for body in bodies:
			var state := PhysicsServer2D.body_get_direct_state(body.get_rid())
			values.append(state.transform.origin)
			values.append(state.linear_velocity)
		history.append(values)
	return history
