extends Node
## Real peers exercise owner authorization, transfer and an empty persistent DS.
var index := -1
var age := 0.0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--index="): index = int(arg.get_slice("=", 1))
	if index == -1:
		Session.host_dedicated(Session.PORT + 20)
		_run()
	else:
		Session.join("127.0.0.1:%d" % (Session.PORT + 20), "Lobby %d" % index)

func _run() -> void:
	while Session.human_count() != 4:
		await get_tree().process_frame
	assert(not Session.roster.has(1) and Session.roster.size() == 4)
	var old_owner := Session.room_owner_id
	_commands.rpc()
	await get_tree().create_timer(1.0).timeout
	assert(not Session.settings.rear_hit and Session.settings.player_lives == 4, "Owner authorization failed")
	assert(Session.phase == "lobby" and Session.roster.size() == 4)
	_depart.rpc_id(old_owner)
	while Session.human_count() != 3:
		await get_tree().process_frame
	assert(Session.room_owner_id != old_owner and Session.room_owner_id > 1)
	assert(Session.roster[Session.room_owner_id].ready)
	_add_bot.rpc_id(Session.room_owner_id)
	await get_tree().create_timer(1.0).timeout
	assert(Session.roster.size() == 4 and Session.roster.has(-1), "Capacity or owner transfer failed")
	assert(Session.roster[-1].character == 2 and Session.roster[-1].ready, "AI selection cleared readiness")
	# Close peers one at a time: Godot's ENet relay can log channel errors
	# when several peers close inside the same poll, before script callbacks.
	for id in Session.roster.keys():
		if id > 1:
			_depart.rpc_id(id)
			while Session.roster.has(id):
				await get_tree().process_frame
	while Session.human_count() != 0:
		await get_tree().process_frame
	assert(Session.phase == "lobby" and Session.roster.is_empty())
	assert(Session.room_owner_id == 0 and Session.settings == Session.DEFAULT_SETTINGS)
	assert(Session._peer != null and not Session._peer.refuse_new_connections)
	print("DS LOBBY PASS: authorization, transfer, capacity, empty reset")
	Session.leave()
	get_tree().quit()

@rpc("authority", "call_remote", "reliable")
func _commands() -> void:
	if multiplayer.get_unique_id() == Session.room_owner_id:
		Session.update_settings({"rear_hit": false, "player_lives": 4})
		Session.change_ai_count(1)
	else:
		Session.update_settings({"rear_hit": true, "player_lives": 5})
		Session.change_ai_count(1)
		Session.start_round()
	Session.return_to_lobby()

@rpc("authority", "call_remote", "reliable")
func _add_bot() -> void:
	Session.change_ai_count(1)
	Session.change_ai_count(1)
	Session.select_character(-1, 2)

@rpc("authority", "call_remote", "reliable")
func _depart() -> void:
	Session.leave()
	get_tree().quit()

func _process(delta: float) -> void:
	age += delta
	if age > 20:
		push_error("DS lobby timeout: " + Session.phase)
		get_tree().quit(1)
