extends "res://tests/ai_probe.gd"

func _ready() -> void:
	game = ColGameMatch.new()
	game.rules = GameRules.new()
	add_child(game)
	game.build([1, 2, 3, 4, 5, 6, 7, 8], 1)
	game.start_tick = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	for fixture in [
		[Vector2(260, 360), Vector2(400, 360), 300.0],
		[Vector2(260, 220), Vector2(360, 220), 100000.0],
		[Vector2(820, 940), Vector2(940, 940), 100000.0],
	]:
		fresh()
		game.actors[1].death_tick = 0
		var actor := game.actors[0]
		place(actor, fixture[0])
		var brain := brain_for(actor)
		brain.safe_radius = fixture[2]
		for now in range(720):
			brain.tick = now
			brain.point = actor.direct_state.transform.origin
			brain.choose_goal(fixture[1], "return_to_zone")
			actor.command.movement = brain.navigation.direction(brain)
			step(now)
			if actor.direct_state.transform.origin.distance_to(fixture[1]) < 12:
				break
		print("NAV fixture=", fixture, " end=", actor.direct_state.transform.origin)
		verify(actor.direct_state.transform.origin.distance_to(fixture[1]) < 12, "Bot failed to follow a reachable route around an L-shaped wall")
	_check_zone_detour()
	game.free()
	print("NAVIGATION PASS: ", checks, " assertions")
	get_tree().quit()

func _check_zone_detour() -> void:
	fresh()
	game.actors[1].death_tick = 0
	game.rules.zone_enabled = true
	var actor := game.actors[0]
	place(actor, Vector2(260, 360))
	var brain := brain_for(actor)
	var returned := false
	# Start before the fourth shrink: this pocket needs a detour longer than
	# the three-second outside allowance, so the real tree must leave early.
	for now in range(7600, 8200):
		actor.command.movement = brain.gather(now)
		actor.command.aim = brain.aim
		step(now)
		if actor.direct_state.transform.origin.distance_to(game.arena.center) < game.rules.safe_radius(8200) - 16:
			returned = true
			break
	verify(returned and actor.death_tick < 0, "Bot failed to return around a wall before the outside-zone deadline")
