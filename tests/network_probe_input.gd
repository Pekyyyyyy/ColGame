extends Node

var movement: Vector2 = Vector2.ZERO
var impulse_sequence: int = 0
var slot: int = 0
var start_tick: int = 0


func _ready() -> void:
	NetworkTime.before_tick.connect(_gather)


func _gather(_delta: float, tick: int) -> void:
	if not is_multiplayer_authority():
		return
	var age := tick - start_tick
	movement = Vector2.ZERO
	if age >= 0 and age < 180:
		movement = Vector2.RIGHT if slot == 0 else Vector2.LEFT
	impulse_sequence = 1 if age >= 45 else 0


func _exit_tree() -> void:
	NetworkTime.before_tick.disconnect(_gather)
