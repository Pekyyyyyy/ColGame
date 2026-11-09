extends "res://scripts/main.gd"
## Real offline UI flow and AI inputs, with a controlled charge opportunity.
var _port_blocker: ENetMultiplayerPeer
var _rounds := 0
var _age := 0.0
var _distances: Dictionary = {}
var _previous: Dictionary = {}
var _reports: Array = []
var _screenshot := false
const LobbyMember := preload("res://scripts/ui/lobby_member.gd")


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
	# Exercise the real mode selector and submit button, including the default online mode.
	_click(ui.connection_setup.find_child("Mode_0", true, false) as Button)
	assert(ui.connection_setup.mode == 0)
	_click(ui.connection_setup.find_child("Connect", true, false) as Button)
	assert(Session.phase == "lobby" and ui.page == "room")
	assert(ui.board.find_children("Member_*", "BaseButton", true, false).size() == 4)
	for index in 4:
		var id: int = [1, -1, -2, -3][index]
		assert(_slot(id).animal.sprite_frames == Session.ANIMALS.frames[index])
		assert(_slot(id).animal.flip_h == (index <= 1))
	# A preview belongs to one slot and does not publish anything until applied.
	_click(_slot(-1), Vector2(0.5, 0.7))
	_press("Animal_2")
	_press("Preview_move")
	if _screenshot:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://build/solo-character-select.png")
	assert(_slot(-1).animal.sprite_frames == Session.ANIMALS.frames[2] and _slot(-1).animal.animation == &"move")
	assert(_slot(-2).animal.animation == &"idle" and not Session.roster[-1].has("character"))
	assert(ui.board.find_child("Deploy", true, false) == null)
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	get_viewport().push_input(escape)
	assert(ui.page == "room" and _slot(-1).animal.sprite_frames == Session.ANIMALS.frames[1], "Escape did not close the character drawer: page=%s frames=%s" % [ui.page, _slot(-1).animal.sprite_frames.resource_path])
	_click(_slot(1), Vector2(0.5, 0.06))
	_press("Animal_2")
	_press("Apply")
	_slot(-1).pressed.emit()
	_press("Animal_0")
	_press("Apply")
	assert(Session.roster[1].character == 2 and Session.roster[-1].character == 0)
	_press("Deploy")


func _slot(id: int) -> LobbyMember:
	return ui.board.find_child("Member_%d" % id, true, false)


func _press(button_name: String) -> void:
	print("SOLO UI: ", button_name, " phase=", Session.phase)
	_click(ui.board.find_child(button_name, true, false) as Button)


func _click(control: Control, at := Vector2(0.5, 0.5)) -> void:
	var point := control.get_global_transform_with_canvas() * (control.size * at)
	var move := InputEventMouseMotion.new()
	move.position = point
	get_viewport().push_input(move, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		get_viewport().push_input(click, true)


func _build_round(ids: Array, number: int, layout: ArenaLayout) -> void:
	print("SOLO BUILD: ", number)
	super._build_round(ids, number, layout)
	assert(game.rules.player_lives == 2 and game.rules.rear_hit_required)
	for actor in game.actors:
		assert(actor.lives_left == 2 and actor.confirmed_lives_left == 2)
		if actor.command.brain:
			# This fixture validates combat integration; the AI probe owns match-time pacing.
			actor.command.brain.profile.early_conflict_chance = 1.0
			actor.command.brain.profile.late_conflict_chance = 1.0
	assert(game.arena.layout.fingerprint() == Session.map_generator.layout_at(0).fingerprint(), "Solo entry did not use the fixed manual map")
	if _rounds >= 2:
		return
	assert(multiplayer.multiplayer_peer is OfflineMultiplayerPeer)
	assert(Session._peer == null and Session.human_count() == 1)
	assert(ids.size() == 4)
	game.status_changed.connect(func(_status: Dictionary):
		if game.committed_tick >= game.start_tick + 360:
			game._finish_round(game.committed_tick, -1))
	game.finished.connect(_result)
	_distances.clear()
	_previous.clear()
	var lane := preload("res://tests/fixtures/dash_lane.gd").center(game.arena)
	for actor in game.actors:
		var sprite := (actor.view as SpriteActorView).sprite
		var index := 2 if actor.actor_id == 1 else 0 if actor.actor_id == -1 else actor.slot % Session.ANIMALS.frames.size()
		assert(sprite.sprite_frames == Session.ANIMALS.frames[index], "Wrong animal in slot %d" % actor.slot)
		if actor.actor_id == 1:
			# Start on the final life to exercise confirmed AI elimination and scoring.
			actor.lives_left = 1
			actor.confirmed_lives_left = 1
			actor.position = lane + Vector2(30, 0)
			actor.facing = Vector2.RIGHT
			actor.command.aim = Vector2.RIGHT
		if actor.actor_id == -1:
			actor.position = lane - Vector2(30, 0)
			actor.facing = Vector2.RIGHT
			actor.command.aim = Vector2.RIGHT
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
	if NetworkTime.before_tick.is_connected(_hold_player_facing):
		NetworkTime.before_tick.disconnect(_hold_player_facing)
	NetworkTime.before_tick.connect(_hold_player_facing)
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


func _hold_player_facing(_delta: float, _tick: int) -> void:
	if is_instance_valid(game):
		game.local_actor().command.aim = Vector2.RIGHT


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
	print("SOLO RESULT: ", result)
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
		assert(Session.roster.size() == 4)
		Session.change_ai_count(-1)
		assert(Session.roster.size() == 3)
		Session.change_ai_count(1)
		assert(_slot(-3) != null and _slot(1) != null)
		_click(_slot(-3))
		_press("Animal_3")
		_press("Apply")
		assert(_slot(1).animal.sprite_frames == Session.ANIMALS.frames[2])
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
		print("SOLO PASS: offline port-independent play, real AI charged kill, 4 actors, restart and cleanup")
		get_tree().quit()
