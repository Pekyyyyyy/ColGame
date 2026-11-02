extends "res://scripts/main.gd"
## Exercises the actual room, match, presentation and result flow in separate processes.
var probe_index := 0
var expected_players := 2
var rounds := 2
var reports: Array = []
var done_peers: Dictionary = {}
var _launching := false
var _age := 0.0
var _latency := 0
var _loss := 0.0
var _jitter := 0
var _screenshot := false
var _confirmed_for_probe: Array = []
var _ai_count := 0
var _map_fixture := false
var _map_generator_fixture: ArenaGenerator
var _platform_fixture := false
var _platform_seen: Dictionary = {}

func _ready() -> void:
	super._ready()
	bot_mode = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--index="): probe_index = int(arg.get_slice("=", 1))
		if arg.begins_with("--players="): expected_players = int(arg.get_slice("=", 1))
		if arg.begins_with("--latency="): _latency = int(arg.get_slice("=", 1))
		if arg.begins_with("--loss="): _loss = float(arg.get_slice("=", 1))
		if arg.begins_with("--jitter="): _jitter = int(arg.get_slice("=", 1))
		if arg.begins_with("--ai="): _ai_count = int(arg.get_slice("=", 1))
		if arg == "--screenshot": _screenshot = true
		if arg == "--map-fixture": _map_fixture = true
		if arg == "--platform-fixture": _platform_fixture = true
	if _map_fixture:
		_map_generator_fixture = load("res://tests/fixtures/arena_generator_fixture.gd").new()
		Session.map_generator = _map_generator_fixture
		Session.map_seed = 12345
	Session.changed.connect(_room_changed)
	await get_tree().process_frame
	if _screenshot:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/menu.png")
	if probe_index == 0:
		if _latency > 0 or _loss > 0:
			var proxy = load("res://tests/jitter_proxy.gd").new()
			add_child(proxy)
			proxy.hostname = "127.0.0.1"
			proxy.server_port = Session.PORT
			proxy._udp_proxy_port = Session.PORT + 1
			proxy.latency_ms = _latency
			proxy.packet_loss_percent = _loss
			proxy.jitter_ms = _jitter
			proxy._start_udp_proxy()
		Session.host("Probe 0")
		for index in _ai_count:
			Session.change_ai_count(1)
	else:
		Session.join("127.0.0.1", "Probe %d" % probe_index, Session.PORT + (1 if _latency > 0 or _loss > 0 else 0))

func _room_changed(snapshot: Dictionary) -> void:
	if snapshot.phase != "lobby":
		return
	if not snapshot.host:
		if not snapshot.players.get(snapshot.local_id, {}).get("ready", false):
			Session.set_ready.call_deferred(true)
	elif Session.human_count() == expected_players and snapshot.players.size() == expected_players + _ai_count and not _launching:
		for player in snapshot.players.values():
			if not player.ready:
				return
		_launching = true
		if not _map_fixture:
			Session.map_seed = 20261030 + reports.size() * 7919
		# Changing a rule must preserve readiness and reach every peer before loading.
		Session.update_settings({"zone": not Session.settings.zone})
		if _platform_fixture: Session.update_settings({"environment": false})
		for player in Session.roster.values():
			if not player.ready:
				_fail("changing room settings cleared readiness")
				return
		Session.start_round.call_deferred()

func _build_round(ids: Array, number: int, layout: ArenaLayout) -> void:
	if Session.settings.zone != (number % 2 == 0):
		_fail("updated room settings did not reach peer before loading")
		return
	super._build_round(ids, number, layout)
	if not _map_fixture:
		assert(not game.arena.layout.obstacle_polygons.is_empty(), "Default entry did not build the native PCG map")
		assert(Session.map_generator.last_report.is_empty() != multiplayer.is_server(), "PCG must run only on the host")
	if _map_fixture:
		assert(_map_generator_fixture.calls == (number if multiplayer.is_server() else 0), "Generator must run once on host, never on clients")
		assert(game.arena.obstacle_rects.back() == Rect2(544 + number * 8, 352, 16, 48), "Host layout did not reach runtime")
		assert(game.monsters.size() == (2 if number % 2 else 3), "Monster count did not follow layout")
		assert(Session.round_seed == 12345)
		if multiplayer.is_server():
			assert(_map_generator_fixture.last_context.player_count == ids.size())
			assert(_map_generator_fixture.last_context.settings == Session.settings)
	game.rules.round_ticks = 600 if _platform_fixture else 420
	_platform_seen.clear()
	game.finished.connect(_result)
	_confirmed_for_probe.clear()
	game.sound_event.connect(func(event): _confirmed_for_probe.append(event))
	for actor in game.actors:
		if actor.command.is_ai:
			assert(actor.command.get_multiplayer_authority() == 1)
			assert((actor.command.brain != null) == multiplayer.is_server())
	# One real charged impact, while remaining bodies exercise ordinary movement.
	for index in mini(2, game.actors.size()):
		var actor := game.actors[index]
		actor.position = game.arena.center + Vector2(-50 + index * 100, 0)
		actor.facing = Vector2.RIGHT
		actor.command.aim = Vector2.RIGHT
	if _platform_fixture:
		for index in [2, 3]:
			game.actors[index].position = game.arena.ladder_position(0, index - 2)

func _begin_round(tick: int) -> void:
	super._begin_round(tick)
	if NetworkTime.before_tick.is_connected(_scripted_pair_input):
		NetworkTime.before_tick.disconnect(_scripted_pair_input)
	NetworkTime.before_tick.connect(_scripted_pair_input)
	if _screenshot:
		_capture_game()

func _scripted_pair_input(_delta: float, tick: int) -> void:
	if not is_instance_valid(game) or game.start_tick < 0:
		return
	var actor := game.local_actor()
	var age := tick - game.start_tick
	# Let actual AI move, then settle before comparing final physical states.
	if multiplayer.is_server() and age >= 300:
		for participant in game.actors:
			if participant.command.is_ai:
				participant.command.enabled = false
	if actor.slot > 1:
		if _platform_fixture:
			actor.command.movement = Vector2.ZERO
			actor.command.dash_sequence = 0
			actor.command.interact_sequence = 1 if age >= (10 if actor.slot == 2 else 90) else 0
		return
	actor.command.movement = Vector2.RIGHT if actor.slot == 0 and age >= 0 and age < 80 else Vector2.ZERO
	actor.command.aim = Vector2.RIGHT
	actor.command.dash_sequence = 1 if actor.slot == 0 and age >= 10 else 0

func _capture_game() -> void:
	await get_tree().create_timer(2.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/game.png")

func _result(result: Dictionary) -> void:
	if _platform_fixture:
		for index in [2, 3]:
			var actor := game.actors[index]
			if not _platform_seen.get(index, false) or actor.platform_index != -1 or actor.height_layer != 0 or actor.transit_until >= 0 or actor.confirmed_dead:
				_fail("climber %d failed the replicated climb/forced-exit cycle" % index)
				return
		if game.world.frame.pads[0].cooldown <= game.start_tick + 1200:
			_fail("shared platform window never expired")
			return
	var deaths := 0
	for key in game.seen_events:
		if ":death:" in key: deaths += 1
	var states: Array = []
	for actor in game.actors:
		var position_value: Vector2 = actor.direct_state.transform.origin
		states.append({"id": actor.actor_id, "dead": actor.confirmed_dead, "dashes": actor.dash_count, "position": [position_value.x, position_value.y], "height": actor.height_layer, "platform": actor.platform_index, "transit_until": actor.transit_until})
	# Duplicate delivery must not increment scores or effects.
	var before := game.scores.duplicate()
	var event_count := _confirmed_for_probe.size()
	for event in _confirmed_for_probe.duplicate():
		game._confirm_event(event)
	if before != game.scores or event_count != _confirmed_for_probe.size():
		_fail("duplicate event changed score")
		return
	reports.append({"result": result, "deaths": deaths, "states": states, "pads": game.world.frame.pads.duplicate(true), "steps": game.driver.step_count, "replays": game.driver.replay_count, "layout_hash": game.arena.layout.fingerprint(), "map_seed": Session.round_seed, "map_count": Session.map_generator.last_report.get("map_count", 0)})
	print("APP ROUND ", probe_index, ": ", result)
	if reports.size() < rounds:
		if multiplayer.is_server():
			await get_tree().create_timer(0.8).timeout
			_launching = false
			Session.return_to_lobby()
	else:
		var file := FileAccess.open("res://build/app-%d.json" % probe_index, FileAccess.WRITE)
		file.store_string(JSON.stringify({"passed": true, "reports": reports}))
		file.close()
		_done.rpc_id(1)

@rpc("any_peer", "call_local", "reliable")
func _done() -> void:
	if not multiplayer.is_server(): return
	var id := multiplayer.get_remote_sender_id()
	done_peers[1 if id == 0 else id] = true
	if done_peers.size() == expected_players:
		_quit.rpc()

@rpc("authority", "call_local", "reliable")
func _quit() -> void:
	# Keep the proxy alive for reliable retransmission, then close the host
	# before clients so ENet does not relay seven simultaneous client teardowns.
	await get_tree().create_timer(4.0 if multiplayer.is_server() else 5.0).timeout
	Session.leave()
	get_tree().quit()

func _process(delta: float) -> void:
	_age += delta
	if _platform_fixture and is_instance_valid(game) and not game.ended:
		for index in [2, 3]:
			if game.actors[index].height_layer == 1 and game.actors[index].transit_until < 0:
				_platform_seen[index] = true
	if _age > 55.0:
		_fail("timeout phase=" + Session.phase)

func _fail(message: String) -> void:
	push_error("APP PROBE: " + message)
	Session.leave()
	get_tree().quit(1)
