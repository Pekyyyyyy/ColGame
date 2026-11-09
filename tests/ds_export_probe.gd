extends "res://scripts/main.gd"
## Connects to the shipped DS and enters real simulation, then leaves cleanly.
var age := 0.0
var launching := false
var simulation_seconds := 1.0
var simulated_seconds := 0.0

func _ready() -> void:
	super._ready()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--simulate-seconds="):
			simulation_seconds = float(argument.get_slice("=", 1))
	Session.changed.connect(func(snapshot):
		if snapshot.phase == "results" and snapshot.host:
			launching = false
			Session.return_to_lobby.call_deferred()
		if snapshot.phase == "lobby" and snapshot.host and not launching:
			launching = true
			Session.start_round.call_deferred())
	Session.join("127.0.0.1:24891", "Export probe")

func _process(delta: float) -> void:
	age += delta
	if is_instance_valid(game) and game.start_tick >= 0 and NetworkTime.tick >= game.start_tick and not game.ended:
		simulated_seconds += delta
	if simulated_seconds >= simulation_seconds:
		assert(Session.dedicated and not Session.roster.has(1))
		assert(game.actors.size() == 4 and game.local_actor() != null)
		assert(game.driver.step_count > 0)
		print("DS EXPORT PASS: connected, loaded, countdown, simulation, 1 human + 3 AI")
		Session.leave()
		get_tree().quit()
	elif age > simulation_seconds * 3 + 20:
		push_error("DS export probe timeout: " + Session.phase)
		get_tree().quit(1)
