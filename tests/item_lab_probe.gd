extends Node
## Exercise the same scene, controls and verdicts available from the editor menu.
const Lab = preload("res://tools/item_lab/item_lab.tscn")
var ok := true

func check(condition: bool, detail: String) -> void:
	if not condition:
		ok = false
		push_error("ITEM LAB: " + detail)

func _ready() -> void:
	var lab = Lab.instantiate()
	add_child(lab)
	await lab.initialized
	lab.get_node("%Step").pressed.emit()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var tick: int = lab.sim.tick
	check(lab.paused and lab.sim.player.held_item == lab.sim.trial.kind, "single step must collect the selected ground item")
	await get_tree().physics_frame
	check(lab.sim.tick == tick, "pause must freeze the simulation")
	lab.get_node("%Drop").pressed.emit()
	lab.get_node("%Step").pressed.emit()
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(lab.sim.tick == tick + 1 and lab.sim.player.held_item == FieldItemRules.Kind.EMPTY and lab.sim.game.world.frame.pickups.size() == 1, "one step must apply the queued drop")
	lab.get_node("%Reset").pressed.emit()
	await lab.initialized
	while lab.sim.tick < 1:
		await get_tree().physics_frame
	lab.get_node("%Use").pressed.emit()
	while lab.sim.tick < 3:
		await get_tree().physics_frame
	check(lab.sim.player.preparing_item == lab.sim.trial.kind and lab.get_node("%SourceSound").stream != null, "manual use must start preparation and audition the emitted sound")
	lab.get_node("%Suite").pressed.emit()
	var passed: bool = await lab.suite_finished
	check(passed and lab.suite_results.size() == lab.scenarios.size(), "all designer cases must pass")
	# A missing real contact must also give a visible failure, not a canned PASS.
	lab.layout = lab.layout.duplicate(true)
	lab.layout.player_spawns[1] = Vector2(685, 284)
	lab.scenarios.assign([preload("res://tools/item_lab/bell_trial.gd")])
	lab.get_node("%Suite").pressed.emit()
	passed = await lab.suite_finished
	check(not passed and not lab.sim.trial.passed(4), "out-of-range target must fail the bell contact check")
	if ok:
		print("ITEM LAB PROBE PASS: pause, single step, drop, both items and missing-contact failure")
	get_tree().quit(0 if ok else 1)
