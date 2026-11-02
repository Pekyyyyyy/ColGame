extends "res://scripts/main.gd"
## Real offline UI flow and AI inputs, with a controlled charge opportunity.
var _port_blocker: ENetMultiplayerPeer
var _rounds := 0
var _age := 0.0
var _distances: Dictionary = {}
var _previous: Dictionary = {}
var _reports: Array = []
var _screenshot := false


func _ready() -> void:
	super._ready()
	Session.map_seed = 20261030
	_screenshot = "--screenshot" in OS.get_cmdline_user_args()
	_port_blocker = ENetMultiplayerPeer.new()
	assert(_port_blocker.create_server(Session.PORT) == OK)
	# Solo must work even when the LAN port is unavailable.
	await get_tree().process_frame
	if _screenshot:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/solo-menu.png")
	ui.show_setup()
	assert(ui.page == "setup" and Session.phase == "menu")
	ui.setup_requested.emit(0, "127.0.0.1", "Solo probe", 3, Session.DEFAULT_SETTINGS.duplicate())


func _build_round(ids: Array, number: int, layout: ArenaLayout) -> void:
	super._build_round(ids, number, layout)
	assert(not game.arena.layout.obstacle_polygons.is_empty(), "Solo entry did not use PCG")
	if _rounds >= 2:
		return
	assert(multiplayer.multiplayer_peer is OfflineMultiplayerPeer)
	assert(Session._peer == null and Session.human_count() == 1)
	assert(ids.size() == (4 if _rounds == 0 else 8))
	game.rules.round_ticks = 360
	game.finished.connect(_result)
	_distances.clear()
	_previous.clear()
	for actor in game.actors:
		if actor.actor_id == 1:
			actor.position = game.arena.center + Vector2(50, 0)
			actor.facing = Vector2.RIGHT
		if actor.actor_id == -1:
			actor.position = game.arena.center - Vector2(50, 0)
			actor.facing = Vector2.RIGHT
		if actor.command.is_ai:
			assert(actor.command.get_multiplayer_authority() == 1 and actor.command.brain != null)
			var dash_event := InputEventAction.new()
			dash_event.action = "dash"
			dash_event.pressed = true
			actor.command._unhandled_input(dash_event)
			assert(actor.command._requested_sequence == 0, "Human dash leaked into AI")
		_distances[actor.actor_id] = 0.0
		_previous[actor.actor_id] = actor.position


func _begin_round(tick: int) -> void:
	super._begin_round(tick)
	await get_tree().create_timer(0.4).timeout
	assert(NetworkTime.tick < tick and game.driver.step_count == 0, "Countdown simulated early")
	var early := InputEventAction.new()
	early.action = "dash"
	early.pressed = true
	game.local_actor().command._unhandled_input(early)
	assert(game.local_actor().command._requested_sequence == 0, "Countdown accepted a charge request")
	if _screenshot and _rounds == 0:
		await get_tree().create_timer(5.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/solo-game.png")


func _process(delta: float) -> void:
	_age += delta
	if _age > 40.0:
		push_error("SOLO TIMEOUT " + Session.phase)
		get_tree().quit(1)
	if is_instance_valid(game) and game.start_tick >= 0 and not game.ended:
		for actor in game.actors:
			var position: Vector2 = actor.direct_state.transform.origin
			_distances[actor.actor_id] += position.distance_to(_previous[actor.actor_id])
			_previous[actor.actor_id] = position


func _result(result: Dictionary) -> void:
	assert(game.local_actor().confirmed_dead, "AI did not take the charge opportunity")
	assert(game.scores[-1] >= 1, "AI kill was not confirmed")
	var dashes := 0
	var movers := 0
	for actor in game.actors:
		if actor.command.is_ai:
			dashes += actor.dash_count
			movers += int(_distances[actor.actor_id] > 80.0)
	# Only the engaged bot is guaranteed a clue; others can explore independently.
	assert(dashes > 0 and movers >= 1, "Engaged AI did not move and dash")
	_reports.append({"actors": game.actors.size(), "ai_dashes": dashes, "ai_movers": movers, "result": result})
	_rounds += 1
	await get_tree().process_frame
	Session.return_to_lobby()
	while Session.phase != "lobby":
		await get_tree().process_frame
	assert(game == null and not has_node("Match"))
	if _rounds == 1:
		# Capacity and editing the roster must not create fake connection barriers.
		for index in 5:
			Session.change_ai_count(1)
		assert(Session.roster.size() == 8)
		Session.change_ai_count(-1)
		assert(Session.roster.size() == 7)
		Session.change_ai_count(1)
		if _screenshot:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://build/solo-lobby.png")
		Session.start_round.call_deferred()
	else:
		Session.leave()
		assert(Session.phase == "menu" and game == null)
		_port_blocker.close()
		# Creating an ordinary LAN room also permits starting with no other humans.
		Session.host("Lone host")
		Session.start_round()
		assert(Session.roster.size() == 4 and Session.human_count() == 1)
		Session.leave()
		var file := FileAccess.open("res://build/solo.json", FileAccess.WRITE)
		file.store_string(JSON.stringify({"passed": true, "reports": _reports}))
		file.close()
		print("SOLO PASS: offline port-independent play, real AI charged kill, 4/8 actors, restart and cleanup")
		get_tree().quit()
