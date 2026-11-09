extends Node
var ui: ColGameUI
var requests: Array = []

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	ui = ColGameUI.new()
	add_child(ui)
	ui.setup_requested.connect(func(mode, address, player_name, bots, _options): requests.append([mode, address, player_name, bots]))
	ui.character_requested.connect(func(member, character): requests.append([member, character]))
	ui.ready_requested.connect(func(value): requests.append(value))
	ui.start_requested.connect(func(): requests.append("start"))
	ui.settings_requested.connect(func(value): requests.append(value))
	ui.show_setup()
	for mode in 3:
		(ui.connection_setup.find_child("Mode_%d" % mode, true, false) as Button).pressed.emit()
		await capture("setup-%d" % mode)
		(ui.connection_setup.find_child("Connect", true, false) as Button).pressed.emit()
		assert(requests.back()[0] == mode)
		assert(requests.back()[3] == (3 if mode == 0 else 0), "Network hosts must leave seats for peers")
	var snapshot := {"phase": "lobby", "offline": false, "dedicated": false, "host": true, "owner_id": 7, "local_id": 7,
		"settings": Session.DEFAULT_SETTINGS.duplicate(), "players": {7: {"name": "房主", "ready": true, "character": 0}, 9: {"name": "朋友", "ready": false, "character": 1}, -1: {"name": "陪练", "ready": true, "is_ai": true, "character": 2}}}
	ui.show_room(snapshot)
	assert(button("Deploy").disabled)
	await capture("host")
	snapshot.host = false
	snapshot.local_id = 9
	ui.show_room(snapshot)
	assert(ui.board.find_child("Deploy", true, false) == null)
	button("Ready").pressed.emit()
	assert(requests.back() == true)
	snapshot.players[9].ready = true
	ui.show_room(snapshot)
	button("Ready").pressed.emit()
	assert(requests.back() == false)
	ui.board._edit(7)
	assert(button("Apply").disabled and button("Animal_2").disabled)
	var count := requests.size()
	ui.board._apply()
	assert(requests.size() == count)
	ui.board.dismiss_overlay()
	ui.board._edit(9)
	button("Animal_3").pressed.emit()
	button("Apply").pressed.emit()
	assert(requests.back() == [9, 3])
	snapshot.players[9].character = 3
	snapshot.players[9].ready = false
	ui.show_room(snapshot)
	assert(not ui.board._committing and not button("Ready").disabled)
	snapshot.dedicated = true
	ui.show_room(snapshot)
	await capture("ds-guest")
	ui.board._show_drawer(ui.board.Drawer.RULES)
	assert(ui.board.find_children("*", "CheckButton", true, false).size() == 3, "Room must expose only environment, high points and zone")
	assert(ui.board.find_children("PlayerLives_*", "", true, false).is_empty(), "Removed life selector is still visible")
	for check in ui.board.find_children("*", "CheckButton", true, false): assert(check.disabled)
	await capture("rules-guest")
	# An open drawer must react to a DS ownership transfer without recreating the UI.
	snapshot.host = true
	snapshot.owner_id = 9
	snapshot.players[9].ready = true
	ui.show_room(snapshot)
	for check in ui.board.find_children("*", "CheckButton", true, false):
		assert(not check.disabled)
		check.toggled.emit(false)
	assert(requests.back() is Dictionary)
	ui.board.dismiss_overlay()
	ui.board._edit(-1)
	assert(not button("Apply").disabled)
	button("Animal_1").pressed.emit()
	await capture("ds-character")
	button("Apply").pressed.emit()
	assert(requests.back() == [-1, 1])
	snapshot.players[-1].character = 1
	ui.show_room(snapshot)
	assert(not button("Deploy").disabled)
	button("Deploy").pressed.emit()
	assert(requests.back() == "start")
	await capture("ds-owner")
	for size in [Vector2i(960, 540), Vector2i(1024, 768), Vector2i(1728, 720)]:
		get_window().size = size
		await settle()
		var bounds := Rect2(ui.board._canvas.global_position, ui.board._canvas.size * ui.board._canvas.scale)
		assert(ui.root.get_global_rect().grow(1).encloses(bounds))
		ui.show_setup()
		await settle()
		bounds = Rect2(ui.connection_setup.canvas.global_position, ui.connection_setup.canvas.size * ui.connection_setup.canvas.scale)
		assert(ui.root.get_global_rect().grow(1).encloses(bounds))
		ui.show_room(snapshot)
	ui.show_room({"phase": "playing"})
	assert(ui.board == null and ui.connection_setup == null)
	ui.show_room({"phase": "connecting"})
	assert(ui.page_art.visible and ui.page_art.texture == ui.OfflineLobby.BACKDROP)
	_check_room_rules()
	print("UNIFIED LOBBY PASS: setup routes, room permissions, ready/cancel, selection, DS transfer, start, resize and cleanup")
	get_tree().quit()

func _check_room_rules() -> void:
	Session.start_solo("Fixed rules probe")
	Session.update_settings({"rear_hit": false, "player_lives": 5, "zone": false})
	assert(Session.settings == {"environment": true, "high_points": true, "zone": false}, "Removed room options were still editable")
	Session._room_state(Session.roster, "lobby", {"rear_hit": false, "player_lives": 1, "high_points": false})
	assert(Session.settings == {"environment": true, "high_points": false, "zone": true}, "Legacy snapshot restored removed room options")
	Session.leave()
	assert(Session.settings == Session.DEFAULT_SETTINGS)

func button(label: String) -> Button:
	return ui.board.find_child(label, true, false) as Button

func settle() -> void:
	for i in 4: await get_tree().process_frame
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw

func capture(label: String) -> void:
	await settle()
	if DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("res://build/unified-%s.png" % label)
