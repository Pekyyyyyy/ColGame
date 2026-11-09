extends Node

@export_category("对局配置")
## 地图生成器。每局由房主调用一次，默认固定使用「手工场地 01」；离线模式使用同一入口。
@export var map_generator: ArenaGenerator = preload("res://resources/maps/map_library_generator.tres")
## 地图随机种子。-1：每局随机；非负整数：固定种子。生成参数和版本相同时，可用相同种子复现地图。
@export var map_seed: int = -1

var ui: ColGameUI
var game: ColGameMatch
var bot_mode := false

func _ready() -> void:
	CrayonStyle.set_mode(CrayonStyle.DEFAULT_MODE)
	Session.map_generator = map_generator
	Session.map_seed = map_seed
	Session.round_requested.connect(_build_round)
	Session.simulation_requested.connect(_begin_round)
	Session.simulation_stopped.connect(func():
		if is_instance_valid(game): game._stop_simulation())
	Session.round_closed.connect(_close_round)

	if OS.has_feature("dedicated_server") or "--server" in OS.get_cmdline_user_args():
		var port := Session.PORT
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--managed-config="):
				var bridge := preload("res://scripts/network/managed_room.gd").new()
				add_child(bridge)
				if not bridge.configure(arg.trim_prefix("--managed-config=")):
					push_error("Invalid managed room configuration")
					get_tree().quit(1)
					return
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--port="):
				var value := arg.trim_prefix("--port=")
				if not value.is_valid_int() or int(value) < 1 or int(value) > 65535:
					push_error("Invalid UDP port: " + value)
					get_tree().quit(1)
					return
				port = int(value)
		Session.notice.connect(func(message): print("SERVER: ", message))
		Session.changed.connect(func(snapshot):
			print("SERVER room=", snapshot.phase, " players=", Session.human_count(), " owner=", Session.room_owner_id))
		Session.host_dedicated(port)
		if Session.phase != "lobby":
			get_tree().quit(1)
		else:
			print("DS listening UDP ", port, " | max players ", Session.MAX_PLAYERS)
		return
	_install_inputs()
	RenderingServer.set_default_clear_color(Color.BLACK)
	ui = ColGameUI.new()
	add_child(ui)
	ui.solo_requested.connect(Session.start_solo)
	ui.host_requested.connect(Session.host)
	ui.join_requested.connect(Session.join)
	ui.ready_requested.connect(Session.set_ready)
	ui.start_requested.connect(Session.start_round)
	ui.ai_count_requested.connect(Session.change_ai_count)
	ui.leave_requested.connect(Session.leave)
	ui.lobby_requested.connect(Session.return_to_lobby)
	ui.settings_requested.connect(Session.update_settings)
	ui.character_requested.connect(Session.select_character)
	ui.setup_requested.connect(_setup_room)
	Session.changed.connect(ui.show_room)
	Session.notice.connect(ui.show_notice)
	OnlineLobby.queue_updated.connect(func(position):
		if is_instance_valid(ui.connection_setup) and ui.connection_setup.busy:
			ui.connection_setup.show_queue(position))

func _setup_room(mode: int, address: String, display_name: String, ai_count: int, options: Dictionary) -> void:
	if mode in [3, 4]:
		if display_name.strip_edges().is_empty():
			ui.show_notice("请输入玩家名字。")
			return
		var form := ui.connection_setup
		if not is_instance_valid(form) or form.busy:
			return
		form.set_busy(true, mode == 3)
		if mode == 3 and not form.queue_cancel_requested.is_connected(_cancel_room_queue):
			form.queue_cancel_requested.connect(_cancel_room_queue)
		ui.show_notice("正在创建房间…" if mode == 3 else "正在加入房间…")
		var response: Dictionary = await OnlineLobby.create_room(display_name, address) if mode == 3 else await OnlineLobby.join_room(display_name, address)
		if response.get("cancelled", false):
			return
		if not is_instance_valid(form) or ui.connection_setup != form or ui.page != "setup":
			return
		form.set_busy(false)
		if response.has("error"):
			ui.show_notice(str(response.error))
			return
		Session.join(str(response.host), display_name, int(response.port), str(response.ticket))
		return
	ai_count = clampi(ai_count, 1 if mode == 0 else 0, Session.MAX_PLAYERS - 1)
	if mode == 2:
		Session.join(address, display_name)
		return
	if mode == 0:
		Session.start_solo(display_name)
	else:
		Session.host(display_name)
	if Session.phase != "lobby":
		return
	Session.update_settings(options)
	while Session.roster.size() - Session.human_count() != ai_count:
		Session.change_ai_count(1 if Session.roster.size() - Session.human_count() < ai_count else -1)

func _cancel_room_queue() -> void:
	OnlineLobby.cancel_create()
	if is_instance_valid(ui.connection_setup):
		ui.connection_setup.set_busy(false)
	ui.show_notice("已取消排队。")

func _build_round(ids: Array, round_id: int, layout: ArenaLayout) -> void:
	_close_round()
	game = ColGameMatch.new()
	var building_game := game
	game.name = "Match"
	add_child(game)
	game.rules = game.rules.duplicate()
	game.rules.player_lives = Session.settings.get("player_lives", 1)
	game.rules.rear_hit_required = Session.settings.rear_hit
	game.rules.environment_enabled = Session.settings.environment
	game.rules.high_points_enabled = Session.settings.high_points
	game.rules.zone_enabled = Session.settings.zone
	game.build(ids, round_id, bot_mode, layout, Session.roster, Session.round_seed)
	game.finished.connect(Session.mark_results)
	if is_instance_valid(ui):
		game.status_changed.connect(ui.show_status)
	if is_instance_valid(ui) and DisplayServer.get_name() != "headless":
		var perception := LocalPerception.new()
		game.add_child(perception)
		perception.initialize(game)
		game.finished.connect(_show_impact_result.bind(building_game, perception.collision_feedback))
	elif is_instance_valid(ui):
		game.finished.connect(ui.show_result)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if is_instance_valid(building_game) and building_game == game:
		if not NetworkTime.is_initial_sync_done():
			await NetworkTime.after_sync
		if not is_instance_valid(building_game) or building_game != game:
			return
		game.prepare_network()
		# RPC endpoints must exist on every peer before any state transmission.
		await get_tree().process_frame
		await get_tree().process_frame
		if is_instance_valid(building_game) and building_game == game:
			Session.round_loaded(round_id, game.arena.layout.fingerprint())

func _show_impact_result(result: Dictionary, round_node: ColGameMatch, feedback: CollisionFeedback) -> void:
	var hold := feedback.focus_remaining()
	if hold > 0:
		await get_tree().create_timer(hold).timeout
	if is_instance_valid(round_node) and round_node == game:
		ui.show_result(result)

func _begin_round(tick: int) -> void:
	game.begin(tick)

func _close_round() -> void:
	if is_instance_valid(game):
		remove_child(game)
		game.queue_free()
		game = null

func _unhandled_input(event: InputEvent) -> void:
	if not is_instance_valid(ui):
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		var window := get_window()
		window.mode = Window.MODE_MAXIMIZED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_cancel") and Session.phase != "menu":
		if ui.board and ui.board.dismiss_overlay():
			get_viewport().set_input_as_handled()
			return
		Session.leave()
	elif event.is_action_pressed("ui_cancel") and ui.page == "setup":
		ui.show_menu()

func _install_inputs() -> void:
	var actions := {"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT], "move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN], "dash": [KEY_SPACE], "interact": [KEY_E], "drop_item": [KEY_G], "spectate": [KEY_TAB]}
	for action in actions:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in actions[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
