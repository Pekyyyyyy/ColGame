extends TerrainKnockbackBody
class_name MonsterActor

const BODY_RADIUS := 14.0

var index: int
var world: Node
var synchronizer: RollbackSynchronizer
var before_step_position: Vector2
var behavior: BeehaveTree
var sprite := preload("res://scripts/presentation/monster_sprite.gd").new()

func configure(owner_world: Node, number: int, point: Vector2) -> void:
	world = owner_world
	index = number
	name = "Monster_%d" % number
	position = point
	mass = 2.0
	gravity_scale = 0
	lock_rotation = true
	can_sleep = false
	collision_layer = 2
	collision_mask = 3 | ColGameArena.PLATFORM_BODY_LAYER
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	max_contacts_reported = 8
	var shape := CircleShape2D.new()
	shape.radius = BODY_RADIUS
	var collider := CollisionShape2D.new()
	collider.shape = shape
	add_child(collider)
	add_child(sprite)
	behavior = preload("res://scenes/ai/monster_tree.tscn").instantiate()
	behavior.actor = self
	add_child(behavior)

func enable_synchronization() -> void:
	synchronizer = SpaceRollbackSynchronizer.new()
	synchronizer.name = "Rollback"
	synchronizer.root = self
	synchronizer.state_properties = [":physics_state"]
	synchronizer.state_properties.append_array(TERRAIN_STATE)
	synchronizer.enable_prediction = true
	synchronizer.visibility_filter.default_visibility = false
	add_child(synchronizer)

func _rollback_tick(_delta: float, _tick: int, _fresh: bool) -> void:
	pass

func _physics_rollback_tick(delta: float, tick: int) -> void:
	before_step_position = direct_state.transform.origin
	if step_terrain(world.game.arena, delta, tick, BODY_RADIUS, true):
		if vault_end < 0:
			collision_layer = 2
			collision_mask = 3 | ColGameArena.PLATFORM_BODY_LAYER
		return
	if step_knockback(tick, delta, world.game.rules, true):
		return
	var mind: Dictionary = world.frame.monsters[index]
	var velocity: Vector2 = mind.velocity
	apply_central_force((velocity - direct_state.linear_velocity) * mass * 12.0)

func _process(_delta: float) -> void:
	var mind: Dictionary = world.frame.monsters[index]
	var tick: int = mind.last_tick
	sprite.present(mind, tick, direct_state.linear_velocity, in_flight(tick), air_lift(tick), knockback_direction)
	sprite.z_index = roundi(global_position.y)
	queue_redraw()

func _draw() -> void:
	if sprite.position.y < 0:
		draw_set_transform(Vector2.ZERO, 0, Vector2(1, 0.42))
		draw_circle(Vector2.ZERO, BODY_RADIUS, Color(0.04, 0.07, 0.08, 0.55))
		draw_set_transform(Vector2.ZERO)
	var mind: Dictionary = world.frame.monsters[index]
	if mind.phase in ["warning", "attack"]:
		var direction: Vector2 = mind.direction
		var side := direction.orthogonal() * 12.8
		var area := PackedVector2Array([-side, side, direction * 38.4 + side, direction * 38.4 - side])
		var active: bool = mind.phase == "attack"
		draw_colored_polygon(area, Color(1, 0.24, 0.29, 0.62 if active else 0.24))
		area.append(area[0])
		draw_polyline(area, Color("ff9b82") if active else Color("e18171"), 1.0, true)
