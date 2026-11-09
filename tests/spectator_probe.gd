extends "res://scripts/main.gd"

var view: LocalPerception
var local: PlayerActor
var world: WorldSimulation
const AIM := Vector2(708, 327)

func _ready() -> void:
	super._ready()
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	var layout := ArenaLayout.new()
	layout.player_spawns.assign([Vector2(245, 240), Vector2(380, 310), Vector2(680, 215), Vector2(1030, 800)])
	layout.spectator_cameras = PackedVector3Array([Vector3(260, 240, 160), Vector3(750, 280, 180), Vector3(600, 780, 160)])
	layout.obstacle_rects.assign([Rect2(780, 240, 12, 72)])
	layout.camera_shadows = true
	game = ColGameMatch.new()
	game.rules = GameRules.new()
	add_child(game)
	game.build([1, 2, 3, 4], 1, false, layout)
	game.start_tick = 0
	local = game.local_actor()
	local.command.game_start_tick = 0
	world = game.world
	world.frame.pickups.clear()
	view = LocalPerception.new()
	game.add_child(view)
	view.initialize(game)
	view.set_process(false)
	ui.show_room({"phase": "playing", "players": {}})
	await get_tree().physics_frame
	await get_tree().physics_frame
	view._process(0)
	_tab()
	_click_at(AIM)
	local.command._gather(0, 1)
	assert(not game.spectating() and game.spectator_index == 0 and local.command.supply_sequence == 0)

	local.death_tick = 10
	local.lives_left = 0
	local.death_cause = "陷阱"
	view.enemy_marks[99] = {}
	game._confirm_event({"id": "fixture:death", "type": "death", "actor": 1, "tick": 10,
		"position": Vector2(620, 780), "cause": "陷阱", "killers": [], "intensity": 1.0})
	view._process(0)
	assert(game.spectating() and game.spectator_index == 2, "Death should choose the nearest map camera")
	assert(view.observer == null and view.enemy_marks.is_empty() and local.view.material == null)
	assert(not view.near_light.visible, "Spectating left the player's body light on")
	assert(view.camera.global_position == Vector2(600, 780) and view.listener.global_position == view.camera.global_position)
	_tab()
	assert(game.spectator_index == 0, "Tab should wrap to the first station")
	_tab(true)
	assert(game.spectator_index == 2, "Shift+Tab should wrap backwards")
	_tab(true)
	assert(game.spectator_index == 1 and view.light.shadow_enabled)
	assert(not view.visible_from_view(Vector2(820, 280)) and view.visible_from_view(AIM))
	_click_at(AIM)
	local.command._gather(0, 20)
	assert(local.command.supply_sequence == 1 and local.command.supply_camera == 1 and local.command.supply_point.distance_to(AIM) < 0.01, "Screen click did not reach the selected station in world space")
	var original := world.rollback_state
	_resolve(20)
	assert(world.frame.airdrops.size() == 1 and world.frame.pickups.is_empty())
	var expected := world.rollback_state
	world.rollback_state = original
	_resolve(20)
	assert(world.rollback_state == expected, "Rollback changed the supply")
	var flight: Dictionary = world.frame.airdrops.front()
	var record: Dictionary = world.frame.supply_users[1]
	assert(AIM.distance_to(flight.position) <= world.items.rules.supply_scatter and AIM.distance_to(flight.position) > 0.01)
	assert(view.visible_from_view(flight.position) and game.arena.can_land(flight.position, game.rules.body_radius))
	assert(record.ready == 740 and flight.lands == 56)
	ui.show_status(game.spectator_status(local, 20))
	assert(not ui.hud.visible and not ui.action_bar.visible and not ui.battle_status_frame.visible and not ui.action_hud_art.visible, "Spectator retained the living HUD")
	assert("淘汰观战" in ui.notice_label.text and "空投" in ui.notice_label.text and "Tab 切换机位" not in ui.notice_label.text, "Spectator did not show its dedicated status line")
	ui.elimination_overlay.hide()
	ui._finish_elimination()
	ui.show_status(game.spectator_status(local, 20))
	assert(not ui.hud.visible and not ui.action_bar.visible and not ui.elimination_overlay.visible, "Elimination notice restored the living HUD")
	assert(ui.spectator_banner.visible, "Dedicated spectator banner was not shown")
	var shortcuts: Array[String] = []
	for caption in ui.spectator_banner.find_children("*", "Label", true, false):
		shortcuts.append(caption.text)
	assert(shortcuts == ["Shift+Tab", "Tab"], "Spectator banner should show only the two camera shortcuts")
	for frame in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	assert(get_viewport().get_texture().get_image().save_png("res://build/spectator-camera.png") == OK)
	_tab()
	ui.show_status(game.spectator_status(local, 21))
	var viewfinder := ui.spectator_banner
	assert(viewfinder._switch_layer.visible, "Camera switching did not start the signal effect")
	var transition := viewfinder._switch_tween
	ui.show_status(game.spectator_status(local, 21))
	assert(viewfinder._switch_tween == transition, "A status refresh restarted the signal effect")
	_click_at(Vector2(595, 740))
	local.command._gather(0, 21)
	_resolve(21)
	_resolve(55)
	assert(record.sequence == 2 and record.ready == 740 and world.frame.airdrops.size() == 1 and world.frame.pickups.is_empty(), "Switching cameras bypassed cooldown")
	_resolve(56)
	assert(world.frame.airdrops.is_empty() and world.frame.pickups.size() == 1 and world.frame.devices.is_empty())
	local.direct_state.transform = Transform2D(0, flight.position)
	_resolve(57)
	assert(world.frame.pickups.size() == 1 and local.held_item == FieldItemRules.Kind.EMPTY, "Dead player collected a supply")
	var recipient := game.actors[1]
	recipient.direct_state.transform = Transform2D(0, flight.position)
	_resolve(58)
	assert(world.frame.pickups.is_empty() and recipient.held_item == flight.kind and world.frame.devices.is_empty())
	world.items.start_use(recipient, 59)
	_resolve(59 + world.items.rules.prepare_ticks)
	assert(world.frame.devices.size() == 1 and world.frame.devices[0].kind == flight.kind)
	_check_permissions()
	await get_tree().create_timer(viewfinder.SWITCH_SECONDS + 0.05).timeout
	assert(not viewfinder._switch_layer.visible, "Camera switch effect did not clear")
	print("SPECTATOR PASS: authored stations, real keyboard and mouse, HUD, reachable randomized pickup, replay, individual cooldown and survivor use")
	_close_round()
	get_tree().quit()

func _check_permissions() -> void:
	# The remote player's replicated commands are read directly by rollback.
	var other := game.actors[2]
	var command := other.command
	command.supply_point = AIM
	command.supply_camera = 1
	command.supply_sequence = 1
	_resolve(82)
	assert(world.frame.airdrops.is_empty(), "Living actor launched a supply")
	other.death_tick = 82
	other.lives_left = 0
	command.supply_sequence += 1
	command.supply_camera = -1
	_resolve(83)
	command.supply_sequence += 1
	command.supply_camera = 1
	command.supply_point = Vector2(820, 280)
	_resolve(84)
	command.supply_sequence += 1
	command.supply_point = Vector2(400, 600)
	_resolve(85)
	assert(not world.frame.supply_users[other.actor_id].has("ready"), "Invalid or obscured target spent a cooldown")
	command.supply_sequence += 1
	command.supply_point = AIM
	_resolve(86)
	assert(world.frame.airdrops.size() == 1 and world.frame.supply_users[other.actor_id].ready == 806, "Other spectators must have independent cooldowns")
	local.command.request_supply(2, Vector2(618, 765))
	local.command._gather(0, 740)
	_resolve(740)
	assert(world.frame.airdrops.size() == 1 and world.frame.airdrops[0].owner == 1)
	game.ended = true
	var attempts := local.command.supply_sequence
	_click_at(Vector2(600, 780))
	local.command._gather(0, 1600)
	assert(not game.spectating() and local.command.supply_sequence == attempts, "Round-end click launched a supply")

func _resolve(tick: int) -> void:
	world.items.resolve(tick, [], {})

func _tab(shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_TAB
		event.shift_pressed = shift
		event.pressed = down
		get_viewport().push_input(event, true)

func _click_at(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = get_viewport().get_canvas_transform() * point
		get_viewport().push_input(event, true)
