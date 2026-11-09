extends Node
## Room commands and immutable UI snapshots. No gameplay physics here.
signal changed(snapshot: Dictionary)
signal round_requested(ids: Array, round_id: int, layout: ArenaLayout)
signal simulation_requested(tick: int)
signal simulation_stopped
signal round_closed
signal notice(message: String)

const MAX_PLAYERS := 4
const PORT := 24870
const BUILD := "colgame-21/lobby-3/ds-1/maps-manual-01/sight-light-2/platforms-4/ai-1.7-calm-range/zone-2/winner-1/items-3/room-animals-1/netfox-1.35.3/rapier-0.36.0/net-sync-2"
const ANIMALS := preload("res://resources/animal_lineup.tres")
const MIN_PLAYER_LIVES := 1
const MAX_PLAYER_LIVES := 5
const DEFAULT_SETTINGS := {"rear_hit": true, "player_lives": 2}
var settings: Dictionary = DEFAULT_SETTINGS.duplicate()
var roster: Dictionary = {}
var phase := "menu"
var round_id := 0
var player_name := "Player"
var offline_mode := false
var dedicated := false
var room_owner_id := 1
var room_code := ""
var admission_check: Callable
var awaiting_creator := false
var _join_ticket := ""
var _transition_finishing := false
var _phase_started := 0
var map_generator: ArenaGenerator = preload("res://resources/maps/map_library_generator.tres")
var map_seed := -1
var round_seed := 0
var _map_rng := RandomNumberGenerator.new()
var _layout_hash := ""
var _loaded: Dictionary = {}
var _peer: ENetMultiplayerPeer
var _connecting_since := 0
var _stopped: Dictionary = {}
var _closing_round := false
var _awaiting_registration := false


func _ready() -> void:
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.peer_connected.connect(_configure_transport)
	multiplayer.connection_failed.connect(func():
		if _peer: leave("连接失败，请检查 IP、端口和防火墙。"))
	multiplayer.server_disconnected.connect(func():
		if _peer: leave("房主已退出，房间已关闭。"))
	multiplayer.peer_disconnected.connect(_disconnected)


func host(display_name: String, port: int = PORT) -> void:
	dedicated = false
	room_owner_id = 1
	_open_server(display_name, port)


func host_dedicated(port: int = PORT) -> void:
	dedicated = true
	room_owner_id = 0
	_open_server("", port)


func _open_server(display_name: String, port: int) -> void:
	offline_mode = false
	player_name = display_name.strip_edges().left(24)
	_peer = ENetMultiplayerPeer.new()
	var error := _peer.create_server(port, MAX_PLAYERS if dedicated else MAX_PLAYERS - 1)
	if error != OK:
		_peer = null
		notice.emit("无法创建房间：" + error_string(error))
		return
	multiplayer.multiplayer_peer = _peer
	phase = "lobby"
	roster = {} if dedicated else {1: {"name": player_name, "ready": true}}
	NetworkTime.start()
	_publish()


func start_solo(display_name: String) -> void:
	dedicated = false
	room_owner_id = 1
	player_name = display_name.strip_edges().left(24)
	offline_mode = true
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	phase = "lobby"
	roster = {1: {"name": player_name, "ready": true}}
	for index in 3:
		_insert_ai()
	NetworkTime.start()
	_publish()
	# Offline and LAN share the settings/lobby step; starting is explicit.

func update_settings(changes: Dictionary) -> void:
	if not multiplayer.is_server():
		_update_settings_request.rpc_id(1, changes)
		return
	if not multiplayer.is_server() or phase != "lobby":
		return
	for key in DEFAULT_SETTINGS:
		if not changes.has(key):
			continue
		if key == "player_lives":
			if _valid_player_lives(changes[key]):
				settings[key] = changes[key]
		else:
			settings[key] = bool(changes[key])
	_publish()


static func _valid_player_lives(value: Variant) -> bool:
	return value is int and value >= MIN_PLAYER_LIVES and value <= MAX_PLAYER_LIVES


func human_count() -> int:
	var count := 0
	for player in roster.values():
		if not player.get("is_ai", false):
			count += 1
	return count


func change_ai_count(amount: int) -> void:
	if not multiplayer.is_server():
		_change_ai_count_request.rpc_id(1, amount)
		return
	if not multiplayer.is_server() or phase != "lobby":
		return
	if amount > 0 and roster.size() < MAX_PLAYERS:
		_insert_ai()
	elif amount < 0 and (not offline_mode or roster.size() > 2):
		for id in range(-(MAX_PLAYERS - 1), 0):
			if roster.has(id):
				roster.erase(id)
				break
	_publish()


func _insert_ai() -> void:
	for index in range(1, MAX_PLAYERS):
		if not roster.has(-index):
			roster[-index] = {"name": "AI %d" % index, "ready": true, "is_ai": true}
			return


func join(address: String, display_name: String, port: int = PORT, ticket: String = "") -> void:
	address = address.strip_edges()
	if address.count(":") == 1:
		var port_text := address.get_slice(":", 1)
		if not port_text.is_valid_int() or int(port_text) < 1 or int(port_text) > 65535:
			notice.emit("端口必须是 1 到 65535 之间的整数。")
			return
		port = int(port_text)
		address = address.get_slice(":", 0)
	if address.is_empty():
		notice.emit("请输入房主或服务器地址。")
		return
	offline_mode = false
	_join_ticket = ticket
	player_name = display_name.strip_edges().left(24)
	_peer = ENetMultiplayerPeer.new()
	var error := _peer.create_client(address.strip_edges(), port)
	if error != OK:
		_peer = null
		notice.emit("无法连接：" + error_string(error))
		return
	multiplayer.multiplayer_peer = _peer
	phase = "connecting"
	_awaiting_registration = true
	_connecting_since = Time.get_ticks_msec()
	_publish()


func _configure_transport(id: int) -> void:
	if _peer == null or (not multiplayer.is_server() and id != 1):
		return
	# RTT-based dropping can starve the input stream during scheduling stalls,
	# causing ever longer rollback loops. This bounded four-player protocol
	# coalesces state sends instead of dropping input based on measured RTT.
	# Actual network loss, bandwidth limits and the relay's QUIC flow control
	# still apply; this does not make unreliable input packets reliable.
	_peer.get_peer(id).throttle_configure(1000, 32, 0)


func _connected() -> void:
	if _peer == null:
		return
	await NetworkTime.start()
	# Other clients may publish the lobby while this peer is still syncing.
	# A received room snapshot must not suppress this peer's registration.
	if _peer and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_register.rpc_id(1, player_name, BUILD, _join_ticket)


@rpc("any_peer", "call_remote", "reliable")
func _register(display_name: String, build: String, ticket: String = "") -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if phase != "lobby" or build != BUILD or roster.size() >= MAX_PLAYERS:
		_rejected.rpc_id(id, "房间已开局、已满，或版本不一致。")
		return
	if roster.has(id):
		return
	if admission_check.is_valid() and not admission_check.call(ticket, display_name):
		_rejected.rpc_id(id, "入场凭证无效或已过期，请通过大厅重新加入。")
		return
	if dedicated and room_owner_id == 0 and not awaiting_creator:
		room_owner_id = id
	roster[id] = {"name": display_name.left(24), "ready": id == room_owner_id}
	_publish()


@rpc("authority", "call_remote", "reliable")
func _rejected(message: String) -> void:
	leave(message)


func set_ready(value: bool) -> void:
	_ready_request.rpc_id(1, value)


func select_character(member: int, character: int) -> void:
	_character_request.rpc_id(1, member, character)


@rpc("any_peer", "call_local", "reliable")
func _character_request(member: int, character: int) -> void:
	if not multiplayer.is_server() or phase != "lobby" or not roster.has(member):
		return
	if character < 0 or character >= ANIMALS.frames.size():
		return
	var sender := multiplayer.get_remote_sender_id()
	sender = 1 if sender == 0 else sender
	if sender != member and not (sender == room_owner_id and roster[member].get("is_ai", false)):
		return
	if roster[member].get("character", -1) == character:
		return
	roster[member]["character"] = character
	if member > 0 and member != room_owner_id:
		roster[member].ready = false
	_publish()


static func ordered_ids(players: Dictionary) -> Array:
	var ids := players.keys()
	ids.sort_custom(func(a: int, b: int): return a < b if a > 0 and b > 0 else a > b)
	return ids


@rpc("any_peer", "call_local", "reliable")
func _ready_request(value: bool) -> void:
	if not multiplayer.is_server() or phase != "lobby":
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = 1
	if roster.has(id):
		roster[id].ready = value
		_publish()


func start_round() -> void:
	if not multiplayer.is_server():
		_start_round_request.rpc_id(1)
		return
	if not multiplayer.is_server() or phase != "lobby":
		return
	if human_count() == 0 or multiplayer.get_peers().size() + (0 if dedicated else 1) != human_count():
		notice.emit("等待新连接完成注册。")
		return
	for player in roster.values():
		if not player.ready:
			notice.emit("等待所有玩家准备。")
			return
	# A host can always start alone; provide opponents without requiring peers.
	if roster.size() == 1:
		for index in 3:
			_insert_ai()
	if map_generator == null:
		_publish()
		notice.emit("未配置地图生成器。")
		return
	var seed_value: int = map_seed if map_seed >= 0 else _map_rng.randi()
	var context := ArenaGenerationContext.new(seed_value, round_id + 1, roster.size(), settings)
	var layout := map_generator.generate(context)
	var error := layout.validation_error(roster.size()) if layout else "地图生成器未返回布局"
	if not error.is_empty():
		_publish()
		notice.emit("无法开始：" + error + "。")
		return
	round_id += 1
	_loaded.clear()
	_stopped.clear()
	phase = "loading"
	_phase_started = Time.get_ticks_msec()
	if _peer:
		_peer.refuse_new_connections = true
	_publish()
	var ids := ordered_ids(roster)
	_prepare_round.rpc(ids, round_id, seed_value, layout.to_data(), layout.fingerprint())


@rpc("authority", "call_local", "reliable")
func _prepare_round(ids: Array, number: int, seed_value: int, map_data: Dictionary, expected_hash: String) -> void:
	var layout := ArenaLayout.from_data(map_data)
	if layout == null or not layout.validation_error(ids.size()).is_empty() or layout.fingerprint() != expected_hash:
		leave("地图加载失败，请重新加入房间。")
		return
	round_id = number
	round_seed = seed_value
	_layout_hash = expected_hash
	round_requested.emit(ids, number, layout)


func round_loaded(number: int, layout_hash: String) -> void:
	_loaded_request.rpc_id(1, number, layout_hash)


@rpc("any_peer", "call_local", "reliable")
func _loaded_request(number: int, layout_hash: String) -> void:
	if not multiplayer.is_server() or phase != "loading" or number != round_id:
		return
	var id := multiplayer.get_remote_sender_id()
	id = 1 if id == 0 else id
	if id != 1 and not roster.has(id):
		return
	if layout_hash != _layout_hash:
		return_to_lobby()
		notice.emit("地图加载不一致，已取消开局。")
		return
	_loaded[id] = true
	if _barrier_complete(_loaded):
		phase = "playing"
		_publish()
		_start_simulation.rpc(NetworkTime.tick + 300)


@rpc("authority", "call_local", "reliable")
func _start_simulation(tick: int) -> void:
	simulation_requested.emit(tick)


func return_to_lobby() -> void:
	if not multiplayer.is_server():
		_return_to_lobby_request.rpc_id(1)
		return
	if not multiplayer.is_server() or phase == "lobby" or _closing_round:
		return
	_closing_round = true
	_stopped.clear()
	phase = "settling"
	_phase_started = Time.get_ticks_msec()
	_publish()
	_pause_round.rpc()


@rpc("authority", "call_local", "reliable")
func _pause_round() -> void:
	simulation_stopped.emit()
	_stopped_request.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _stopped_request() -> void:
	if not multiplayer.is_server() or phase != "settling":
		return
	var id := multiplayer.get_remote_sender_id()
	id = 1 if id == 0 else id
	if id != 1 and not roster.has(id):
		return
	_stopped[id] = true
	if _barrier_complete(_stopped):
		_finish_transition()


func _finish_transition() -> void:
	if _transition_finishing:
		return
	_transition_finishing = true
	# Every sender has stopped. Retain old RPC endpoints for one history window
	# while delayed unreliable traffic drains; the clock stays stopped throughout.
	var number := round_id
	if not multiplayer.get_peers().is_empty():
		await get_tree().create_timer(NetworkRollback.history_limit / 60.0).timeout
	else:
		await get_tree().process_frame
	if phase != "settling" or round_id != number:
		return
	_close_round.rpc()
	phase = "lobby"
	_transition_finishing = false
	_closing_round = false
	_reset_empty_room()
	_awaiting_registration = false
	if _peer:
		_peer.refuse_new_connections = false
	for id in roster:
		roster[id].ready = id == room_owner_id or roster[id].get("is_ai", false)
	_publish()


@rpc("authority", "call_local", "reliable")
func _close_round() -> void:
	round_closed.emit()
	_layout_hash = ""
	round_seed = 0
	_loaded.clear()
	# A new clock epoch begins only after the old match has left the tree.
	NetworkTime.start()


func _disconnected(id: int) -> void:
	# ENet can report several disconnects in one poll. Broadcast only after
	# that poll has removed every disconnected packet peer from its channel map.
	_handle_disconnected.call_deferred(id)

func _handle_disconnected(id: int) -> void:
	if _peer == null or not roster.has(id) or not multiplayer.is_server():
		return
	roster.erase(id)
	if id == room_owner_id:
		room_owner_id = 0
		for candidate in ordered_ids(roster):
			if candidate > 1:
				room_owner_id = candidate
				roster[candidate].ready = true
				break
	_reset_empty_room()
	if phase == "settling":
		_stopped.erase(id)
		if _barrier_complete(_stopped):
			_finish_transition()
		_publish()
		return
	if phase != "lobby":
		return_to_lobby()
		notice.emit("玩家掉线，本局已取消。")
	_publish()


func leave(message: String = "") -> void:
	NetworkTime.stop()
	if _peer:
		_peer.close()
	_peer = null
	offline_mode = false
	dedicated = false
	room_owner_id = 1
	room_code = ""
	_join_ticket = ""
	_transition_finishing = false
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	round_closed.emit()
	_closing_round = false
	_awaiting_registration = false
	roster.clear()
	_layout_hash = ""
	round_seed = 0
	_loaded.clear()
	settings = DEFAULT_SETTINGS.duplicate()
	phase = "menu"
	_publish()
	if not message.is_empty():
		notice.emit(message)


func _publish() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and phase != "menu":
		_room_state.rpc(roster, phase, settings, room_owner_id, dedicated, room_code)
	else:
		_room_state(roster, phase, settings, room_owner_id, dedicated, room_code)


@rpc("authority", "call_local", "reliable")
func _room_state(players: Dictionary, room_phase: String, room_settings: Dictionary = DEFAULT_SETTINGS, owner: int = 1, server_mode: bool = false, code: String = "") -> void:
	room_code = code
	room_owner_id = owner
	dedicated = server_mode
	settings = DEFAULT_SETTINGS.duplicate()
	settings.rear_hit = bool(room_settings.get("rear_hit", DEFAULT_SETTINGS.rear_hit))
	if _valid_player_lives(room_settings.get("player_lives")):
		settings.player_lives = room_settings.player_lives
	roster = players.duplicate(true)
	if roster.has(multiplayer.get_unique_id()):
		_awaiting_registration = false
	phase = room_phase
	changed.emit({"players": roster.duplicate(true), "phase": phase, "settings": settings.duplicate(), "host": multiplayer.get_unique_id() == room_owner_id, "owner_id": room_owner_id, "dedicated": dedicated, "code": room_code, "local_id": multiplayer.get_unique_id(), "offline": offline_mode})


func _process(_delta: float) -> void:
	if multiplayer.is_server() and phase in ["loading", "settling"] and Time.get_ticks_msec() - _phase_started > 30000:
		_phase_started = Time.get_ticks_msec()
		var pending: Dictionary = _loaded if phase == "loading" else _stopped
		for id in roster.keys():
			if id > 1 and not pending.has(id):
				_peer.disconnect_peer(id)
		if phase == "loading":
			return_to_lobby()
	if _awaiting_registration and Time.get_ticks_msec() - _connecting_since > 12000:
		leave("连接或网络时钟同步超时。")


@rpc("any_peer", "call_remote", "reliable")
func _update_settings_request(changes: Dictionary) -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == room_owner_id and roster.has(room_owner_id):
		update_settings(changes)


@rpc("any_peer", "call_remote", "reliable")
func _change_ai_count_request(amount: int) -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == room_owner_id and roster.has(room_owner_id):
		change_ai_count(amount)


@rpc("any_peer", "call_remote", "reliable")
func _start_round_request() -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == room_owner_id and roster.has(room_owner_id):
		start_round()


@rpc("any_peer", "call_remote", "reliable")
func _return_to_lobby_request() -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id() == room_owner_id and roster.has(room_owner_id):
		if phase != "results":
			return
		return_to_lobby()


func _barrier_complete(acknowledged: Dictionary) -> bool:
	if not acknowledged.has(1):
		return false
	for id in roster:
		if id > 0 and not acknowledged.has(id):
			return false
	return true


func mark_results(_result: Dictionary) -> void:
	if multiplayer.is_server() and phase == "playing":
		phase = "results"
		_publish()


func _reset_empty_room() -> void:
	if dedicated and human_count() == 0 and phase == "lobby":
		roster.clear()
		room_owner_id = 0
		settings = DEFAULT_SETTINGS.duplicate()
