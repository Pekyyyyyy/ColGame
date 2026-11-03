extends Node


class TraceEffect extends GameplayActionEffect:
	var label: String

	func apply(user: PlayerActor, tick: int) -> void:
		user.get_meta(&"trace").append([label, tick])


func _ready() -> void:
	var action: GameplayAction = preload("res://scenes/actions/instant_action.tscn").instantiate()
	var user := PlayerActor.new()
	user.set_meta(&"trace", [])
	var first := TraceEffect.new()
	first.label = "first"
	var second := TraceEffect.new()
	second.label = "second"
	action.effects.assign([first, second])
	add_child(action)
	var accepted_before_init := action.try_use(user, 7)
	await get_tree().process_frame

	var use: Transition = action.get_node("StateChart/Phases/Available/Use")
	var guard := ExpressionGuard.new()
	guard.expression = "false"
	use.guard = guard
	var accepted_when_blocked := action.try_use(user, 8)
	use.guard = null
	action.effects.append(null)
	var accepted_incomplete := action.try_use(user, 9)
	action.effects.pop_back()
	var accepted := action.try_use(user, 10) and action.try_use(user, 11)
	var trace: Array = user.get_meta(&"trace")
	var expected := [["first", 10], ["second", 10], ["first", 11], ["second", 11]]
	var idle: AtomicState = action.get_node("StateChart/Phases/Available")
	var passed := not accepted_before_init and not accepted_when_blocked and not accepted_incomplete
	passed = passed and accepted and trace == expected and idle.active
	passed = passed and not idle.is_processing() and not idle.is_physics_processing()
	user.free()
	if not passed:
		push_error("ACTION FAIL: readiness, guard, configuration, effect order or idle processing. Trace: %s" % [trace])
		get_tree().quit(1)
		return
	print("ACTION PASS: guarded use, ordered effects, simulation tick and idle processing")
	get_tree().quit()
