extends Resource
class_name GameRules
## Prototype defaults, deliberately editable without changing network code.

@export var move_speed: float = 170.0
@export var drive_gain: float = 9.0
@export var max_drive_force: float = 1800.0
@export var body_mass: float = 1.0
@export var body_radius: float = 18.0
@export var friction: float = 0.25
@export var bounce: float = 0.15
@export var dash_impulse: float = 480.0
@export var dash_ticks: int = 16
@export var dash_cooldown_ticks: int = 80
@export var dash_locks_facing: bool = true
@export_range(1.0, 180.0) var rear_cone_degrees: float = 100.0
@export_range(1.0, 360.0) var view_cone_degrees: float = 60.0
@export var view_distance: float = 160.0
@export var hearing_distance: float = 650.0
@export var sound_interval_ticks: int = 24
@export var round_ticks: int = 7200
@export_group("Presentation")
@export var actor_view_scene: PackedScene = preload("res://scenes/actor_view.tscn")
@export_group("Sound visualization")
@export_range(8, 160) var echo_ray_count: int = 24
@export var echo_speed: float = 380.0
@export var echo_distance: float = 500.0
@export var echo_trail_length: float = 18.0
@export_range(0, 6) var echo_bounces: int = 2
@export_range(0.0, 1.0) var echo_reflection_gain: float = 0.45
@export_range(1, 64) var echo_max_pulses: int = 8
@export_range(1, 16) var echo_max_step_pulses: int = 4
@export var echo_step_interval: float = 0.7
@export var echo_enemy_hold: float = 0.28
@export var echo_enemy_cooldown: float = 0.55


func is_rear_hit(victim_facing: Vector2, victim_to_attacker: Vector2) -> bool:
	if victim_to_attacker.length_squared() < 0.0001:
		return false
	return victim_facing.normalized().dot(victim_to_attacker.normalized()) <= -cos(deg_to_rad(rear_cone_degrees * 0.5))
