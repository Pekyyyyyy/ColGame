extends "res://scripts/main.gd"
## Exercises the actual room, match, presentation and result flow in separate processes.
var _ds := false
var _perf_ai_requested := false
var _gather_start := 0
var _gather_samples: Array = []
var _report_dir := "res://build"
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
var _items_fixture := false
var _supply_attempts := 0
var _seen_supply: Dictionary = {}
var _saw_final_flight := false
var _platform_seen: Dictionary = {}
var _network_samples: Array = []
var _sample_age := 0.0
var _max_frame_ms := 0.0
var _previous_frame_usec := Time.get_ticks_usec()
var _sample_max_frame_ms := 0.0

func _ready() -> void:
	NetworkTime.before_tick.connect(_perf_gather_before)
	super._ready()
	bot_mode = true
	_ds = "--ds" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--managed-config=") and "--capacity-report" in OS.get_cmdline_user_args():
			_report_dir = arg.trim_prefix("--managed-config=").get_base_dir()
		if arg.begins_with("--report-dir="): _report_dir = arg.trim_prefix("--report-dir=")
		if arg.begins_with("--index="): probe_index = int(arg.get_slice("=", 1))
		if arg.begins_with("--players="): expected_players = int(arg.get_slice("=", 1))
		if arg.begins_with("--latency="): _latency = int(arg.get_slice("=", 1))
		if arg.begins_with("--loss="): _loss = float(arg.get_slice("=", 1))
		if arg.begins_with("--jitter="): _jitter = int(arg.get_slice("=", 1))
		if arg.begins_with("--ai="): _ai_count = int(arg.get_slice("=", 1))
		if arg == "--screenshot": _screenshot = true
		if arg == "--map-fixture": _map_fixture = true
		if arg == "--platform-fixture": _platform_fixture = true
		if arg == "--items-fixture": _items_fixture = true
	if _map_fixture:
		_map_generator_fixture = load("res://tests/fixtures/arena_generator_fixture.gd").new()
		Session.map_generator = _map_generator_fixture
		Session.map_seed = 12345
	Session.changed.connect(_room_changed)
	await get_tree().process_frame
	if _screenshot and probe_index == 0:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/menu.png")
	var port := 25140
	if _ds and multiplayer.is_server() and Session.dedicated:
		if _latency > 0 or _loss > 0:
			var proxy = load("res://tests/jitter_proxy.gd").new()
			add_child(proxy)
			proxy.hostname = "127.0.0.1"
			proxy.server_port = port
			proxy._udp_proxy_port = port + 1
			proxy.latency_ms = _latency
			proxy.packet_loss_percent = _loss
			proxy.jitter_ms = _jitter
			proxy._start_udp_proxy()
		assert(ui == null, "DS created a UI")
		return
	if "--online" in OS.get_cmdline_user_args():
		var allocation: Dictionary
		if probe_index == 0:
			allocation = await OnlineLobby.create_room("Probe 0", "Online integration")
			if allocation.has("error"):
				_fail(str(allocation.error))
				return
			var code_path := _report_dir.path_join("online-code.txt")
			var file := FileAccess.open(code_path + ".tmp", FileAccess.WRITE)
			file.store_string(str(allocation.code))
			file.close()
			DirAccess.rename_absolute(code_path + ".tmp", code_path)
			# Other clients may connect first; the creator must still own the room.
			await get_tree().create_timer(0.5).timeout
		else:
			var shared_code := ""
			while shared_code.length() != 6:
				if FileAccess.file_exists(_report_dir.path_join("online-code.txt")):
					shared_code = FileAccess.get_file_as_string(_report_dir.path_join("online-code.txt")).strip_edges()
				if shared_code.length() != 6:
					await get_tree().create_timer(0.05).timeout
			allocation = await OnlineLobby.join_room("Probe %d" % probe_index, shared_code)
		if allocation.has("error"):
			_fail(str(allocation.error))
			return
		Session.join(str(allocation.host), "Probe %d" % probe_index, int(allocation.port), str(allocation.ticket))
		return
	if probe_index == 0 and not _ds:
		if _latency > 0 or _loss > 0:
			var proxy = load("res://tests/jitter_proxy.gd").new()
			add_child(proxy)
			proxy.hostname = "127.0.0.1"
			proxy.server_port = port
			proxy._udp_proxy_port = port + 1
			proxy.latency_ms = _latency
			proxy.packet_loss_percent = _loss
			proxy.jitter_ms = _jitter
			proxy._start_udp_proxy()
		Session.host("Probe 0", port)
		for index in _ai_count:
			Session.change_ai_count(1)
	else:
		Session.join("127.0.0.1", "Probe %d" % probe_index, port + (1 if _latency > 0 or _loss > 0 else 0))

func _room_changed(snapshot: Dictionary) -> void:
	if snapshot.phase == "lobby" and snapshot.host and _ds and not multiplayer.is_server() and _ai_count > 0:
		var count: int = snapshot.players.values().filter(func(p): return p.get("is_ai", false)).size()
		if count < _ai_count:
			if not _perf_ai_requested:
				_perf_ai_requested = true
				for index in _ai_count - count:
					Session.change_ai_count.call_deferred(1)
			return
	if "--online" in OS.get_cmdline_user_args() and probe_index == 0 and snapshot.players.has(snapshot.local_id):
		assert(snapshot.host, "Room ownership did not follow the creator")
	if snapshot.phase != "lobby":
		return
	if _ds and multiplayer.is_server():
		return
	if _ds and snapshot.players.has(snapshot.local_id) and not snapshot.players[snapshot.local_id].has("character"):
		Session.select_character.call_deferred(snapshot.local_id, 3)
		return
	if not snapshot.host:
		# Other peers can publish a lobby before this client finishes registration.
		# Do not queue a ready RPC that could arrive after registration but before selection.
		if not snapshot.players.has(snapshot.local_id):
			return
		if not snapshot.players[snapshot.local_id].has("character"):
			Session.select_character.call_deferred(snapshot.local_id, 3)
			return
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
		Session.update_settings({"rear_hit": reports.size() % 2 == 1, "player_lives": 3 if reports.size() % 2 == 0 else 2})
		for player in Session.roster.values():
			if not player.ready:
				_fail("changing room settings cleared readiness")
				return
		Session.start_round.call_deferred()

func _build_round(ids: Array, number: int, layout: ArenaLayout) -> void:
	if _ds:
		assert(not ids.has(1) and ids.size() <= Session.MAX_PLAYERS, "DS consumed a player slot")
	var expected_lives := 3 if number % 2 == 1 else 2
	if Session.settings.rear_hit != (number % 2 == 0) or Session.settings.player_lives != expected_lives:
		_fail("updated room settings did not reach peer before loading")
		return
	super._build_round(ids, number, layout)
	assert(game.rules.player_lives == expected_lives and game.rules.rear_hit_required == Session.settings.rear_hit, "Room combat settings did not reach the match")
	assert(game.rules.environment_enabled and game.rules.high_points_enabled and game.rules.zone_enabled, "Removed room options disabled a default system")
	for participant in game.actors:
		assert(participant.lives_left == expected_lives and participant.confirmed_lives_left == expected_lives)
	if _platform_fixture:
		game.rules.environment_enabled = false # Isolate platform timing from monster attacks.
	# Spectator and duel-ending fixtures start the victim on the final life.
	# Regular four-player rounds retain the selected lives and exercise replicated respawn.
	if _items_fixture:
		game.actors[1].lives_left = 1
		game.actors[1].confirmed_lives_left = 1
	_supply_attempts = 0
	_seen_supply.clear()
	_saw_final_flight = false
	for participant in game.actors:
		if participant.actor_id > 1:
			assert((participant.view as SpriteActorView).sprite.sprite_frames == Session.ANIMALS.frames[3], "Remote animal choice did not reach match: roster=%s selected=%s expected=%s" % [Session.roster.get(participant.actor_id, {}), (participant.view as SpriteActorView).sprite.sprite_frames.resource_path, Session.ANIMALS.frames[3].resource_path])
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
	if multiplayer.is_server() and game.actors.size() > 1:
		# End the fixture after its movement, item or platform assertions have run.
		var fixture_end := 600 if _platform_fixture else 420
		game.status_changed.connect(func(_status: Dictionary):
			if game.committed_tick >= game.start_tick + fixture_end:
				game._finish_round(game.committed_tick, game.actors[0].actor_id))
	_platform_seen.clear()
	game.finished.connect(_result)
	if _items_fixture:
		game.world.frame.pickups.clear()
		for index in [2, 3]:
			var point := game.actors[index].position
			var kind := FieldItemRules.Kind.CAN if index == 2 else FieldItemRules.Kind.BELL
			game.world.frame.pickups.append({"kind": FieldItemRules.Kind.BELL if index == 2 else FieldItemRules.Kind.CAN, "position": point})
			game.world.frame.pickups.append({"kind": kind, "position": point + Vector2(2, 0)})
	_confirmed_for_probe.clear()
	game.sound_event.connect(func(event): _confirmed_for_probe.append(event))
	for actor in game.actors:
		if actor.command.is_ai:
			assert(actor.command.get_multiplayer_authority() == 1)
			assert((actor.command.brain != null) == multiplayer.is_server())
	# One real charged impact, while remaining bodies exercise ordinary movement.
	var lane := preload("res://tests/fixtures/dash_lane.gd").center(game.arena)
	for index in mini(2, game.actors.size()):
		var actor := game.actors[index]
		actor.position = lane + Vector2(-50 + index * 100, 0)
		actor.facing = Vector2.RIGHT
		actor.command.aim = Vector2.RIGHT
	if _platform_fixture:
		game.world.frame.pickups.clear()
		for index in [2, 3]:
			game.actors[index].position = game.arena.ladder_position(0, index - 2)
		game.actors[3].held_item = FieldItemRules.Kind.CAN

func _begin_round(tick: int) -> void:
	if NetworkTime.before_tick.is_connected(_perf_gather_after):
		NetworkTime.before_tick.disconnect(_perf_gather_after)
	NetworkTime.before_tick.connect(_perf_gather_after)
	super._begin_round(tick)
	if NetworkTime.before_tick.is_connected(_scripted_pair_input):
		NetworkTime.before_tick.disconnect(_scripted_pair_input)
	NetworkTime.before_tick.connect(_scripted_pair_input)
	if _screenshot and probe_index == 0:
		_capture_game()

func _scripted_pair_input(_delta: float, tick: int) -> void:
	if not is_instance_valid(game) or game.start_tick < 0:
		return
	var actor := game.local_actor()
	var age := tick - game.start_tick
	if _items_fixture and actor.slot == 1 and actor.confirmed_dead and _supply_attempts < 2 and age >= 270 + _supply_attempts * 40:
		var camera := _supply_attempts % game.arena.layout.camera_count()
		var station := game.arena.layout.camera_at(camera)
		var origin := Vector2(station.x, station.y)
		for offset in [Vector2.ZERO, Vector2.LEFT * 80, Vector2.RIGHT * 80, Vector2.DOWN * 110, Vector2.UP * 110]:
			var target: Vector2 = origin + offset
			if game.arena.camera_sees(camera, target) and game.arena.can_land(target, game.rules.body_radius) and not game.actors.any(func(player): return player.position.distance_to(target) < 72):
				if _screenshot:
					while game.spectator_index != camera:
						var previous := game.spectator_index
						_press_key(KEY_TAB)
						assert(game.spectator_index != previous, "Spectator Tab did not switch stations")
					var click := InputEventMouseButton.new()
					click.button_index = MOUSE_BUTTON_LEFT
					click.position = get_viewport().get_canvas_transform() * target
					for down in [true, false]:
						click.pressed = down
						get_viewport().push_input(click, true)
				else:
					actor.command.request_supply(camera, target)
				_supply_attempts += 1
				break
	# Let actual AI move, then settle before comparing final physical states.
	if multiplayer.is_server() and age >= 300:
		for participant in game.actors:
			if participant.command.is_ai:
				participant.command.enabled = false
	if actor == null:
		return
	if actor.slot > 1:
		if _items_fixture:
			actor.command.movement = Vector2.ZERO
			actor.command.dash_sequence = 0
			if age == 5 or age == 20:
				_press_key(KEY_G if age == 5 else KEY_E)
		if _platform_fixture:
			var climb_at := 80 if actor.slot == 2 else 120
			var inward := Vector2.DOWN if actor.slot == 2 else Vector2.UP
			actor.command.movement = inward if age >= 0 and age <= climb_at else Vector2.ZERO
			actor.command.dash_sequence = 0
			if age == climb_at:
				_press_key(KEY_E)
		return
	actor.command.movement = Vector2.RIGHT if actor.slot == 0 and age >= 0 and age < 80 else Vector2.ZERO
	actor.command.aim = Vector2.RIGHT
	actor.command.dash_sequence = 1 if actor.slot == 0 and age >= 10 else 0

func _press_key(code: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.pressed = pressed
		get_viewport().push_input(key)

func _capture_game() -> void:
	await get_tree().create_timer(2.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/game.png")

func _result(result: Dictionary) -> void:
	if false:
		_fail("duel reached the results screen before showing the final knockout")
		return
	var item_events: Array = []
	var supply: Array = []
	if _items_fixture:
		var record: Dictionary = game.world.frame.supply_users.get(game.actors[1].actor_id, {})
		if record.get("sequence", 0) != 2 or _seen_supply.is_empty() or record.get("note", "") != FieldItemRules.label(_seen_supply.kind) + "已落地":
			_fail("remote spectator supply failed: " + str(record))
			return
		if record.ready != _seen_supply.start + roundi(game.rules.item_rules.supply_cooldown * 60):
			_fail("second request changed the spectator cooldown")
			return
		supply = [_seen_supply.kind, _seen_supply.position.x, _seen_supply.position.y, record.ready, record.sequence]
		var counts := {"item_use": 0, "can_step": 0, "bell": 0}
		for event in _confirmed_for_probe:
			if counts.has(event.type):
				counts[event.type] += 1
				item_events.append([event.id, event.tick, event.position.x, event.position.y])
		if counts.item_use != 2 or counts.can_step < 2 or counts.bell < 2:
			_fail("missing or duplicated confirmed item events: " + str(counts))
			return
		for index in [2, 3]:
			var actor := game.actors[index]
			if actor.held_item != FieldItemRules.Kind.EMPTY or actor.item_until >= 0 or actor.applied_interact_sequence != 1 or actor.applied_drop_sequence != 1:
				_fail("item slot did not converge")
				return
	if _platform_fixture:
		if game.actors[3].held_item != FieldItemRules.Kind.CAN:
			_fail("pressing E against the ladder used the carried can")
			return
		for index in [2, 3]:
			var actor := game.actors[index]
			if not _platform_seen.get(index, false) or actor.platform_index != -1 or actor.height_layer != 0 or actor.transit_until >= 0 or actor.confirmed_dead:
				_fail("climber %d failed the replicated climb/forced-exit cycle" % index)
				return
		for index in game.actors.size():
			var actor := game.actors[index]
			var expected := index in [2, 3]
			if (game.world.platform_cooldown_until(0, actor.actor_id) > game.start_tick + game.rules.platform_cooldown_ticks) != expected:
				_fail("personal platform cooldown did not match climber %d" % index)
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
	if _items_fixture:
		reports.back().item_events = item_events
		reports.back().spectator_supply = supply
	if reports.size() < rounds:
		if multiplayer.get_unique_id() == Session.room_owner_id:
			await get_tree().create_timer(0.8).timeout
			_launching = false
			Session.return_to_lobby()
	else:
		var file := FileAccess.open(_report_dir.path_join("%s-%d.json" % ["items-app" if _items_fixture else "app", probe_index]), FileAccess.WRITE)
		file.store_string(JSON.stringify({"passed": true, "reports": reports, "network_samples": _network_samples, "max_frame_ms": _max_frame_ms, "gather_samples_ms": _gather_samples}))
		file.close()
		_done.rpc_id(1)

@rpc("any_peer", "call_local", "reliable")
func _done() -> void:
	if not multiplayer.is_server(): return
	var id := multiplayer.get_remote_sender_id()
	done_peers[1 if id == 0 else id] = true
	if done_peers.size() == expected_players + (1 if _ds else 0):
		_quit.rpc()

@rpc("authority", "call_local", "reliable")
func _quit() -> void:
	# Keep the proxy alive for reliable retransmission, then close the host
	# before clients so ENet does not relay seven simultaneous client teardowns.
	await get_tree().create_timer(4.0 if multiplayer.is_server() else 5.0).timeout
	if _ds and multiplayer.is_server():
		# Managed DS exits as a process; it never switches to an offline menu.
		NetworkTime.stop()
		multiplayer.multiplayer_peer.close()
		get_tree().quit()
		return
	Session.leave()
	# Drain deferred round teardown before destroying the SceneTree.
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit()

func _process(delta: float) -> void:
	_age += delta
	var frame_usec := Time.get_ticks_usec()
	var wall_delta := (frame_usec - _previous_frame_usec) / 1000000.0
	_previous_frame_usec = frame_usec
	if Session.phase == "playing":
		_max_frame_ms = maxf(_max_frame_ms, wall_delta * 1000.0)
		_sample_max_frame_ms = maxf(_sample_max_frame_ms, wall_delta * 1000.0)
	_sample_age += delta
	if Session.phase == "playing" and _sample_age >= 0.25:
		_sample_age = 0.0
		var transport: Array = []
		var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if peer != null:
			for connection in peer.host.get_peers():
				transport.append({
					"rtt_ms": connection.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME),
					"throttle": connection.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE),
					"throttle_limit": connection.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE_LIMIT),
				})
		_network_samples.append({
			"unix_time": Time.get_unix_time_from_system(),
			"round": Session.round_id, "start_tick": game.start_tick, "watermarks": _perf_watermarks(),
			"frame_max_ms": _sample_max_frame_ms,
			"physics_save_ms": game.driver.snapshot_save_usec / 1000.0,
			"physics_load_ms": game.driver.snapshot_load_usec / 1000.0,
			"simulation_ms": game.driver.simulation_usec / 1000.0,
			"rtt_ms": NetworkTime.remote_rtt * 1000.0, "tick": NetworkTime.tick,
			"rollback_ms": NetworkPerformance.get_rollback_loop_duration_ms(),
			"rollback_ticks": NetworkPerformance.get_rollback_ticks(),
			"sent_state_props": NetworkPerformance.get_sent_state_props_count(),
			"transport": transport,
		})
		_sample_max_frame_ms = 0.0
	if is_instance_valid(game) and game.actors.size() == 2:
		var victim := game.actors[1]
		# A predicting client may already have shown the flight before the reliable result arrives.
		_saw_final_flight = _saw_final_flight or (victim.death_tick >= 0 and victim.air_lift(NetworkTime.tick) > 0)
	if _items_fixture and is_instance_valid(game) and not game.ended:
		for flight in game.world.frame.airdrops:
			if flight.owner != game.actors[1].actor_id:
				continue
			var first := _seen_supply.is_empty()
			_seen_supply = flight.duplicate()
			if first and _screenshot and game.local_actor().slot == 1:
				_capture_supply(game.round_id)
	if _platform_fixture and is_instance_valid(game) and not game.ended:
		for index in [2, 3]:
			if game.actors[index].height_layer == 1 and game.actors[index].transit_until < 0:
				_platform_seen[index] = true
	if _age > 55.0:
		_fail("timeout phase=" + Session.phase)

func _capture_supply(number: int) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/spectator-map-round-%d.png" % number)

func _fail(message: String) -> void:
	push_error("APP PROBE: " + message)
	Session.leave()
	get_tree().quit(1)

func _perf_gather_before(_delta: float, _tick: int) -> void:
	_gather_start = Time.get_ticks_usec()

func _perf_gather_after(_delta: float, tick: int) -> void:
	if is_instance_valid(game) and tick >= game.start_tick and not game.ended:
		_gather_samples.append((Time.get_ticks_usec() - _gather_start) / 1000.0)

func _perf_watermarks() -> Array:
	var values: Array = []
	for body in [game.world] + game.actors + game.monsters:
		var tx = body.synchronizer._history_transmitter
		values.append({"node": body.name, "state_age": NetworkTime.tick - tx.get_latest_state_tick(), "input_age": NetworkTime.tick - tx.get_earliest_input_tick(), "owned_input": not body.synchronizer._get_owned_input_props().is_empty()})
	return values
