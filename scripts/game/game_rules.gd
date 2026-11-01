extends Resource
class_name GameRules
## Prototype defaults, deliberately editable without changing network code.

const UNITS_PER_METER := 32.0
@export var move_speed: float = 96.0
@export var drive_gain: float = 9.0
@export var max_drive_force: float = 1800.0
@export var body_mass: float = 1.0
@export var body_radius: float = 11.2
@export var friction: float = 0.25
@export var bounce: float = 0.15
@export var charge_ticks: int = 42
@export var dash_speed: float = 384.0
@export var dash_ticks: int = 24
@export var dash_cooldown_ticks: int = 240
@export var rear_hit_required := false
@export_range(1.0, 180.0) var rear_cone_degrees: float = 100.0
@export_range(1.0, 360.0) var view_cone_degrees: float = 120.0
@export var view_distance: float = 256.0
@export var elevated_view_distance: float = 320.0
@export var hearing_distance: float = 650.0
@export var sound_interval_ticks: int = 48
@export var round_ticks: int = 14580
@export var outside_ticks: int = 180
@export var environment_enabled := true
@export var high_points_enabled := true
@export var zone_enabled := true
@export var climb_ticks: int = 60
@export var platform_window_ticks: int = 360
@export var platform_cooldown_ticks: int = 1200
@export_group("AI")
@export var bot_profile: BotProfile = preload("res://resources/ai/default_bot_profile.tres")
@export_group("Presentation")
@export var actor_view_scene: PackedScene = preload("res://scenes/actor_view.tscn")
@export_group("Sound visualization")
@export_range(8, 160) var echo_ray_count: int = 24
@export var echo_speed: float = 576.0
@export var echo_distance: float = 384.0
@export var echo_trail_length: float = 18.0
@export_range(0, 6) var echo_bounces: int = 3
@export_range(0.0, 1.0) var echo_reflection_gain: float = 0.45
@export_range(1, 64) var echo_max_pulses: int = 8
@export_range(1, 16) var echo_max_step_pulses: int = 4
@export var echo_enemy_hold: float = 0.25
@export var echo_enemy_cooldown: float = 0.0

func safe_radius(elapsed_ticks: int) -> float:
	if not zone_enabled:
		return 100000.0
	var seconds := elapsed_ticks / 60.0
	var stages := [[0.0, 25.5], [60.0, 25.5], [120.0, 12.0], [135.0, 12.0], [180.0, 6.0], [195.0, 6.0], [225.0, 2.0], [240.0, 0.0]]
	for index in range(1, stages.size()):
		if seconds < stages[index][0]:
			var previous: Array = stages[index - 1]
			var current: Array = stages[index]
			return lerpf(previous[1], current[1], clampf((seconds - previous[0]) / (current[0] - previous[0]), 0.0, 1.0)) * UNITS_PER_METER
	return 0.0

func zone_phase(elapsed_ticks: int) -> String:
	var second := elapsed_ticks / 60
	for transition in [60, 135, 195, 225]:
		if second >= transition - 10 and second < transition:
			return "%d 秒后收缩" % (transition - second)
	return "安全区已消失" if second >= 240 else "安全区收缩中" if (second >= 60 and second < 120) or (second >= 135 and second < 180) or second >= 195 else "安全区稳定"


func is_rear_hit(victim_facing: Vector2, victim_to_attacker: Vector2) -> bool:
	if victim_to_attacker.length_squared() < 0.0001:
		return false
	return victim_facing.normalized().dot(victim_to_attacker.normalized()) <= -cos(deg_to_rad(rear_cone_degrees * 0.5))
