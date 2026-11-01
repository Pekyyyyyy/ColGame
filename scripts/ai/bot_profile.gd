extends Resource
class_name BotProfile
## Distances use world units (32 = 1 metre); durations ending in ticks use 60 Hz.
enum Difficulty { EASY, STANDARD, HARD }
enum Style { AUTO, PURSUIT, INTERCEPT, FLANK, KITE }
@export var difficulty: Difficulty = Difficulty.STANDARD
@export var style: Style = Style.AUTO
@export_range(1, 30) var think_interval := 6
@export var memory_ticks := 480
@export var search_ticks := 180
@export var investigation_ticks := 600
@export var regroup_ticks := 120
@export var target_hold_ticks := 72
@export var pressure_target_hold_ticks := 90
@export var target_switch_margin := 0.2
@export var attack_distance := 112.0
@export var retreat_distance := 160.0
@export var zone_margin := 32.0
@export var prediction_seconds := 0.6
@export var attack_retry_ticks := 24

func reaction_ticks(slot: int) -> int:
	var limits: Vector2i = [Vector2i(24, 36), Vector2i(12, 24), Vector2i(9, 15)][difficulty]
	# Align delivery to a decision tick so the configured delay includes thinking.
	var first := ceili(limits.x / float(think_interval))
	var last := floori(limits.y / float(think_interval))
	if first <= last:
		return (first + posmod(slot * 7 + 1, last - first + 1)) * think_interval
	return limits.x

func turn_speed() -> float:
	return deg_to_rad([240.0, 360.0, 540.0][difficulty])

func attack_probability(pressure: bool, blind: bool = false) -> float:
	if blind:
		return [0.05, 0.15, 0.25][difficulty]
	return [0.6, 0.85, 0.95][difficulty] if pressure else [0.35, 0.55, 0.75][difficulty]

func prediction_time() -> float:
	return 0.0 if difficulty == Difficulty.EASY else minf(prediction_seconds, 0.8 if difficulty == Difficulty.HARD else 0.6)
