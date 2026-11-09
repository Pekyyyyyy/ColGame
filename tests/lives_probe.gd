extends Node2D
## Exercises life loss and deterministic respawn on the production map.

var game: ColGameMatch

func _ready() -> void:
	game = ColGameMatch.new()
	game.rules = GameRules.new()
	game.rules.player_lives = 2
	game.rules.environment_enabled = false
	add_child(game)
	var generator := preload("res://resources/maps/map_library_generator.tres")
	game.build([1, 2, -1], 1, false, generator.layout_at(0))
	game.start_tick = 0
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check_player_lives()
	print("LIVES PASS: lives, safe-zone respawn, echo clearance, fallback and final elimination")
	get_tree().quit()

func verify(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		get_tree().quit(1)
		assert(condition, message)

func _check_player_lives() -> void:
	var player := game.actors[0]
	var other := game.actors[1]
	var bot := game.actors[2]
	verify(player.lives_left == 2 and bot.lives_left == 2, "Room lives must initialize humans and AI alike")
	var loss_tick := 120 * 60
	place(player, game.arena.spawn_position(0))
	place(other, game._respawn_points[0])
	place(bot, game._respawn_points[5])
	player.outside_since = loss_tick - game.rules.outside_ticks
	game._resolve_contacts(loss_tick)
	for event in game.events[loss_tick]:
		game._confirm_event(event)
		game._confirm_event(event)
	verify(player.lives_left == 1 and player.confirmed_lives_left == 1 and not player.confirmed_dead and game._alive_count() == 3, "First knockout must use one life without eliminating the player")
	var respawn_tick := loss_tick + ColGameMatch.RESPAWN_DELAY_TICKS
	var radius := game.rules.safe_radius(respawn_tick)
	game._respawn_players(respawn_tick - 1)
	verify(player.death_tick == loss_tick, "Respawn must wait through the knockout delay")
	var expected := game._choose_respawn_point(player, radius)
	verify(expected == game._choose_respawn_point(player, radius), "Respawn choice must be repeatable during rollback")
	game._respawn_players(respawn_tick)
	var point: Vector2 = player.direct_state.transform.origin
	verify(player.death_tick == -1 and point == expected and game.arena.can_land(point, game.rules.body_radius), "Respawn must restore the actor on clear ground")
	verify(point.distance_to(game.arena.center) <= radius, "Respawn landed outside the safe zone")
	verify(point.distance_to(other.direct_state.transform.origin) > game.rules.echo_distance and point.distance_to(bot.direct_state.transform.origin) > game.rules.echo_distance, "A quiet safe-zone respawn must avoid both humans and AI")
	game.rules.echo_distance = game.arena.bounds.size.length()
	var fallback := game._choose_respawn_point(player, radius)
	var nearest := minf(fallback.distance_to(other.direct_state.transform.origin), fallback.distance_to(bot.direct_state.transform.origin))
	var best := 0.0
	for candidate in game._respawn_points:
		if candidate.distance_to(game.arena.center) <= radius:
			best = maxf(best, minf(candidate.distance_to(other.direct_state.transform.origin), candidate.distance_to(bot.direct_state.transform.origin)))
	verify(fallback.is_finite() and fallback.distance_to(game.arena.center) <= radius and is_equal_approx(nearest, best), "Fallback must maximize distance to the nearest participant inside the safe zone")
	place(other, game.arena.center)
	verify(not game._choose_respawn_point(player, 1.0).is_finite(), "An occupied safe zone must never fall back to a point outside it")
	player.death_tick = 240 * 60 - ColGameMatch.RESPAWN_DELAY_TICKS
	game._respawn_players(240 * 60)
	verify(player.death_tick >= 0, "A closed zone must prevent respawn")
	player.death_tick = -1
	place(player, game.arena.spawn_position(0))
	player.outside_since = respawn_tick - game.rules.outside_ticks
	game.world.pending_events.clear()
	game._resolve_contacts(respawn_tick + 1)
	for event in game.events[respawn_tick + 1]:
		game._confirm_event(event)
	verify(player.lives_left == 0 and player.confirmed_dead and game._alive_count() == 2, "Last life must eliminate the player exactly once")

func place(actor: PlayerActor, point: Vector2) -> void:
	actor.direct_state.transform = Transform2D(0, point)
	actor.direct_state.linear_velocity = Vector2.ZERO
	actor.before_step_position = point
