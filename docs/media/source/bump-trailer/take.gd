extends "res://scripts/main.gd"

func _ready() -> void:
	super._ready()
	get_window().mode = Window.MODE_WINDOWED
	Session.map_seed = 246
	await get_tree().create_timer(1.5).timeout
	Session.start_solo("小猪")
	await get_tree().create_timer(3.5).timeout
	Session.start_round()

func _build_round(ids: Array, number: int, layout: ArenaLayout) -> void:
	super._build_round(ids, number, layout)
	var lane := preload("res://tests/fixtures/dash_lane.gd").center(game.arena)
	for actor in game.actors:
		if actor.actor_id == 1:
			actor.position = lane - Vector2(64, 0)
			actor.facing = Vector2.RIGHT
		if actor.actor_id == -1:
			actor.position = lane + Vector2(40, 0)
			actor.facing = Vector2.RIGHT

func _begin_round(tick: int) -> void:
	super._begin_round(tick)
	NetworkTime.before_tick.connect(_direct.bind(tick))

func _direct(_delta: float, tick: int, start: int) -> void:
	if not is_instance_valid(game) or game.ended or tick < start:
		return
	var actor := game.local_actor()
	var target = game.actors[1]
	var direction: Vector2 = actor.global_position.direction_to(target.global_position)
	actor.command.aim = direction
	if (tick - start) % 130 == 3:
		var press := InputEventAction.new()
		press.action = "dash"
		press.pressed = true
		actor.command._unhandled_input(press)
