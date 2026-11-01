extends Resource
class_name BotProfile
## Timing is in simulation ticks, never wall-clock timers or BT time decorators.
@export_range(1, 30) var think_interval := 6
@export var memory_ticks := 240
@export var search_ticks := 180
@export var attack_observe_ticks := 18
@export var target_switch_margin := 48.0
@export var attack_distance := 132.0
@export var retreat_distance := 180.0
@export var zone_margin := 56.0
@export var prediction_seconds := 0.25
