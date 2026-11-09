extends "res://scripts/main.gd"
var age := 0.0

func _ready() -> void:
	super._ready()
	ui.show_setup()
	var form = ui.connection_setup
	assert(form.mode == 3)
	form.player_name = "UI Probe"
	form.room_title = "好友演示房间"
	form._build()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/online-create.png")
	form._submit()
	assert(form.busy)
	while Session.phase != "lobby":
		await get_tree().process_frame
	assert(Session.dedicated and Session.room_code.length() == 6)
	assert(Session.room_owner_id == multiplayer.get_unique_id())
	var code := Session.room_code
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/online-room.png")
	Session.leave()
	await get_tree().create_timer(0.5).timeout
	ui.show_setup()
	form = ui.connection_setup
	form.player_name = "UI Probe"
	form._select(4)
	await form._refresh_rooms()
	assert(not form.canvas.find_children("OnlineRoom*", "Button", true, false).is_empty())
	form.room_code = code
	form._submit()
	while Session.phase != "lobby":
		await get_tree().process_frame
	assert(Session.room_code == code)
	Session.leave()
	ui.show_setup()
	form = ui.connection_setup
	form._select(4)
	form.room_code = "ZZZZZZ"
	form._submit()
	while form.busy:
		await get_tree().process_frame
	assert(ui.page == "setup" and not ui.notice_label.text.is_empty())
	# Managed DS must reject raw-IP access, then accept a valid single-use ticket.
	var allocation: Dictionary = await OnlineLobby.join_room("Auth Probe", code)
	assert(not allocation.has("error"))
	Session.join(str(allocation.host), "Auth Probe", int(allocation.port))
	while Session.phase == "connecting":
		await get_tree().process_frame
	assert(Session.phase == "menu", "Managed DS accepted a missing ticket")
	Session.join(str(allocation.host), "Auth Probe", int(allocation.port), str(allocation.ticket))
	while Session.phase == "connecting":
		await get_tree().process_frame
	# Registration snapshots can arrive before this client's admission completes.
	while not Session.roster.has(multiplayer.get_unique_id()):
		await get_tree().process_frame
	assert(Session.phase == "lobby")
	Session.leave()
	await get_tree().create_timer(0.3).timeout
	Session.join(str(allocation.host), "Auth Probe", int(allocation.port), str(allocation.ticket))
	while Session.phase == "connecting":
		await get_tree().process_frame
	assert(Session.phase == "menu", "Managed DS accepted a replayed ticket")
	print("ONLINE UI PASS: create, room code, room list, rejoin, invalid code recovery")
	get_tree().quit()

func _process(delta: float) -> void:
	age += delta
	if age > 25:
		push_error("Online UI timeout: " + Session.phase)
		get_tree().quit(1)
