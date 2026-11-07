extends Node
class_name PlayerCommand
## Input ownership belongs to one peer; actor state remains host-owned.

var movement: Vector2 = Vector2.ZERO
var aim: Vector2 = Vector2.RIGHT
var interact_sequence: int = 0
var dash_sequence: int = 0
var drop_sequence := 0
var _drop_requested := 0
var supply_sequence := 0
var supply_camera := 0
var supply_point := Vector2.ZERO
var _supply_requested := 0
var _requested_camera := 0
var _requested_point := Vector2.ZERO
var enabled: bool = true
var is_ai := false
var brain: SimpleAI
var bot_slot: int = -1
var bot_start_tick: int = 0
var _requested_sequence: int = 0
var _interact_requested: int = 0
var game_start_tick := 2147483647


func _ready() -> void:
	NetworkTime.before_tick.connect(_gather)


func _unhandled_input(event: InputEvent) -> void:
	if NetworkTime.tick < game_start_tick or not enabled or is_ai or not is_multiplayer_authority() or event.is_echo():
		return
	if (get_parent() as PlayerActor).confirmed_dead:
		return
	if event.is_action_pressed("interact"):
		_interact_requested += 1
	elif event.is_action_pressed("dash"):
		_requested_sequence += 1
	elif InputMap.has_action("drop_item") and event.is_action_pressed("drop_item"):
		_drop_requested += 1


func request_supply(camera: int, point: Vector2) -> void:
	if not enabled or is_ai or not is_multiplayer_authority() or not (get_parent() as PlayerActor).confirmed_dead:
		return
	_supply_requested += 1
	_requested_camera = camera
	_requested_point = point

func _gather(_delta: float, tick: int) -> void:
	if not is_multiplayer_authority():
		return
	if not enabled or tick < game_start_tick:
		movement = Vector2.ZERO
	elif is_ai:
		# Decisions run once during input gathering. Rollback replays these commands.
		movement = brain.gather(tick) if brain else Vector2.ZERO
		if brain and brain.request_dash:
			_requested_sequence += 1
		if brain:
			aim = brain.aim
			if brain.request_interact:
				_interact_requested += 1
	elif bot_slot >= 0:
		var age := tick - bot_start_tick
		movement = Vector2.from_angle(float(bot_slot) * TAU / 8.0 + PI) if age >= 0 and age < 240 else Vector2.ZERO
		_requested_sequence = 1 if age >= 80 else 0
		aim = movement.normalized() if not movement.is_zero_approx() else aim
	else:
		movement = Input.get_vector("move_left", "move_right", "move_up", "move_down") if enabled else Vector2.ZERO
		var body := get_parent() as PlayerActor
		var pivot := body.view.state.aim_offset if body.view.state else body.view.aim_offset
		var offset := body.get_global_mouse_position() - (body.view.global_position + pivot)
		var camera := body.get_viewport().get_camera_2d()
		if camera:
			# A stationary mouse must keep the same aim during the cosmetic camera kick.
			offset -= camera.offset
		if offset.length_squared() > 1.0:
			aim = offset.normalized()
	dash_sequence = _requested_sequence
	interact_sequence = _interact_requested
	drop_sequence = _drop_requested
	supply_sequence = _supply_requested
	supply_camera = _requested_camera
	supply_point = _requested_point


func _exit_tree() -> void:
	NetworkTime.before_tick.disconnect(_gather)
