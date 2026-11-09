extends Node2D
## Deterministic item fixtures exercise the same command, physics and contact order as a match.
const K := FieldItemRules.Kind
var game := ColGameMatch.new()
var user: PlayerActor
var passed := true
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		passed = false
		push_error("ITEMS: " + message)

func _ready() -> void:
	game.rules = GameRules.new()
	game.rules.zone_enabled = false
	var map := ArenaLayout.new()
	map.player_spawns.assign([Vector2(160, 200), Vector2(400, 600)])
	map.obstacle_rects.assign([Rect2(800, 0, 24, 850), Rect2(680, 100, 2, 50)])
	map.platforms.assign([Rect2(330, 130, 100, 80)])
	map.monster_spawns.assign([Vector2(1000, 900)])
	add_child(game)
	game.build([1, 2], 7, false, map)
	game.start_tick = 0
	user = game.actors[0]
	await get_tree().physics_frame
	await get_tree().physics_frame
	inventory_and_use()
	pickup_and_ladder_context()
	can_motion_and_contacts()
	repeated_dash_inputs()
	stopped_can_dash()
	bell_contacts()
	echo_disguise_and_walls()
	monster_interactions()
	if passed:
		print("ITEMS PASS: ", checks, " checks")
	get_tree().quit(0 if passed else 1)

func step(tick: int) -> void:
	game.world._physics_rollback_tick(1.0 / 60, tick)
	for actor in game.actors:
		actor._physics_rollback_tick(1.0 / 60, tick)
	for monster in game.monsters:
		monster._physics_rollback_tick(1.0 / 60, tick)
	RapierPhysicsServer2D.space_step(get_world_2d().space, 1.0 / 60)
	RapierPhysicsServer2D.space_flush_queries(get_world_2d().space)
	game._resolve_contacts(tick)

func interact(tick: int) -> void:
	user.command.interact_sequence += 1
	step(tick)

func place(actor: PlayerActor, point: Vector2) -> void:
	actor.direct_state.transform = Transform2D(0, point)
	actor.direct_state.linear_velocity = Vector2.ZERO
	actor.before_step_position = point

func inventory_and_use() -> void:
	var w := game.world
	check(w.frame.pickups.size() == 4 and w.frame.pickups[0].kind != w.frame.pickups[1].kind, "random distribution supplies both items")
	for pickup in w.frame.pickups:
		check(game.arena.can_land(pickup.position, game.rules.body_radius), "pickup is on open ground")
	w.frame.pickups.assign([{"kind": K.CAN, "position": user.position}])
	step(1)
	check(user.held_item == K.CAN and w.frame.pickups.is_empty(), "empty slot automatically collects a can")
	user.command.drop_sequence += 1
	step(2)
	step(3)
	check(user.held_item == K.EMPTY and w.frame.pickups.size() == 1 and w.frame.devices.is_empty(), "drop without activation or immediate re-collection")
	var ground_pos: Vector2 = w.frame.pickups[0].position
	place(user, ground_pos + Vector2(40, 0))
	step(4)
	place(user, ground_pos)
	w.frame.pickups.append({"kind": K.BELL, "position": ground_pos + Vector2(0, 5)})
	step(5)
	check(user.held_item == K.CAN and w.frame.pickups.size() == 1, "full slot cannot steal another pickup")
	user.height_layer = 1
	interact(6)
	check(user.held_item == K.CAN and user.item_until < 0, "high ground rejects use")
	user.height_layer = 0
	user.next_sound_tick = 600
	interact(7)
	check(user.item_until == 25 and user.held_item == K.EMPTY and user.next_sound_tick == 600 and game.events[7][0].type == "item_use", "shared interaction consumes and emits independent footstep immediately")
	var origin: Vector2 = user.direct_state.transform.origin
	user.command.movement = Vector2.RIGHT
	user.command.dash_sequence += 1
	user.command.interact_sequence += 1
	user.command.aim = Vector2.DOWN
	for t in range(8, 25): step(t)
	check(w.frame.devices.is_empty() and user.direct_state.transform.origin.distance_to(origin) < 0.05 and user.charge_until < 0, "uncancellable stationary preparation")
	step(25)
	var can: Dictionary = w.frame.devices.front()
	check(can.kind == K.CAN and can.velocity == Vector2.DOWN * 256 and can.position.y > origin.y and game.events[25].any(func(e): return e.type == "can_step"), "throw along release aim with first fake step")
	user.command.movement = Vector2.ZERO
	step(26)
	interact(27)
	user.death_tick = 30
	step(30)
	check(user.held_item == K.EMPTY and user.item_until < 0 and w.frame.devices.size() == 1, "death cancels pending bell without refund; deployed can survives")
	user.death_tick = -1

func pickup_and_ladder_context() -> void:
	var w := game.world
	var other := game.actors[1]
	var foot := game.arena.ladder_position(0, 0)
	place(user, foot)
	place(other, foot + Vector2(24, 0))
	w.frame.pickups.assign([{"kind": K.BELL, "position": foot + Vector2(12, 0)}])
	step(40)
	check(user.held_item == K.BELL and other.held_item == K.EMPTY and w.frame.pickups.is_empty(), "contested pickup has a single deterministic owner")
	user.command.drop_sequence += 1
	step(41)
	check(other.held_item == K.BELL and user.held_item == K.EMPTY, "another player can collect a freshly dropped item")
	w.frame.pickups.append({"kind": K.CAN, "position": foot})
	step(42)
	interact(43)
	check(user.transit_height == 1 and user.transit_until > 43 and user.held_item == K.CAN, "shared key takes a usable ladder without consuming the item")
	for t in range(44, 105): step(t)
	interact(105)
	check(user.transit_height == 0 and user.transit_until > 105 and user.held_item == K.CAN, "shared key on the platform descends and preserves the slot")
	for t in range(106, 167): step(t)
	place(user, foot)
	w.frame.pads[0].cooldowns[user.actor_id] = 300
	interact(167)
	check(user.transit_until < 0 and user.preparing_item == K.CAN, "shared key uses the item when the ladder is on cooldown")
	for t in range(168, 186): step(t)
	other.held_item = K.EMPTY
	place(other, Vector2(798, 865))
	place(user, Vector2(668, 120))
	w.frame.pickups.assign([{"kind": K.BELL, "position": Vector2(690, 120)}])
	step(186)
	check(user.held_item == K.EMPTY, "cannot automatically collect through a wall")
	place(user, foot)
	w.frame.pickups[0].position = foot
	user.height_layer = 1
	step(187)
	check(user.held_item == K.EMPTY, "elevated player cannot collect a ground pickup")
	user.height_layer = 0
	game.rules.high_points_enabled = false
	w.frame.pads[0].cooldowns.clear()
	step(188)
	interact(189)
	check(user.preparing_item == K.BELL, "shared key uses items when platforms are disabled")
	for t in range(190, 208): step(t)
	game.rules.high_points_enabled = true

func can_motion_and_contacts() -> void:
	var w := game.world
	w.frame.devices.clear()
	place(user, Vector2(100, 360))
	user.facing = Vector2.RIGHT
	w.items.deploy(user, K.CAN, 100)
	w.items.resolve(100, [], {})
	var can: Dictionary = w.frame.devices[0]
	var origin: Vector2 = can.position
	for t in range(101, 221): w.items.advance(t, 1.0/60)
	check(can.position.distance_to(origin + Vector2(256, 0)) < 0.1 and can.velocity == Vector2.ZERO and can.expires == 340, "8 m roll and two-second tail from actual stop")
	place(user, can.position)
	user.dash_count = 1
	user.dash_direction = Vector2.DOWN
	user.dash_until = 330
	var dash := [{"actor": user, "limit": 1.0}]
	w.items.resolve(221, dash, {})
	check(can.velocity == Vector2.DOWN*384 and can.expires == -1 and user.dash_until == 330, "kick restarts motion without changing player's dash")
	var next: int = can.next_sound
	w.items.advance(222, 1.0/60)
	var speed: float = can.velocity.length()
	w.items.resolve(222, dash, {})
	check(is_equal_approx(can.velocity.length(), speed) and next == can.next_sound, "one kick per dash, no extra sound")
	user.dash_count += 1
	w.items.resolve(223, dash, {})
	check(can.velocity == Vector2.DOWN*384 and next == can.next_sound, "same player can kick again without resetting beat")
	origin = can.position
	for t in range(224, 404): w.items.advance(t, 1.0/60)
	check(can.position.distance_to(origin + Vector2(0,576)) < 0.15 and can.expires == 523, "18 m renewed roll with full tail")
	w.items.advance(523, 1.0/60)
	w.items.resolve(523, dash, {})
	check(w.frame.devices.is_empty(), "expiry wins over kick")
	place(user, Vector2(787, 400))
	user.facing = Vector2.RIGHT
	w.items.deploy(user, K.CAN, 600)
	can = w.frame.devices[0]
	check(can.position.x < 800 - game.rules.item_rules.can_radius + 0.1, "throw cannot cross thin wall")
	for t in range(601, 606): w.items.advance(t, 1.0/60)
	check(can.velocity.x < 0 and absf(can.velocity.x) < 205, "reflect from wall with speed loss")
	var saved := w.rollback_state
	for t in range(606, 616): w.items.advance(t, 1.0/60)
	var after := w.rollback_state
	w.rollback_state = saved
	for t in range(606, 616): w.items.advance(t, 1.0/60)
	check(w.rollback_state == after, "world snapshot replays identically")

func repeated_dash_inputs() -> void:
	var w := game.world
	w.frame.devices.clear()
	var preset: GameRules = preload("res://resources/default_rules.tres")
	game.rules.dash_ticks = preset.dash_ticks
	game.rules.dash_cooldown_ticks = preset.dash_cooldown_ticks
	place(user, Vector2(450, 350))
	user.dash_until = -1
	user.cooldown_until = -1
	user.command.aim = Vector2.RIGHT
	user.held_item = K.CAN
	interact(1000)
	for t in range(1001, 1019): step(t)
	var id: int = w.frame.devices[0].id
	var hits: Array[int] = []
	for t in range(1019, 1480):
		if w.frame.devices.is_empty(): break
		var can: Dictionary = w.frame.devices[0]
		var offset: Vector2 = can.position - user.direct_state.transform.origin
		user.command.aim = Vector2.RIGHT if offset.x >= 0 else Vector2.LEFT
		user.command.movement = user.command.aim if absf(offset.x) > 50 else Vector2.ZERO
		if t == 1110 or (hits.size() == 1 and t == user.cooldown_until):
			user.command.dash_sequence += 1
		step(t)
		for event in game.events[t]:
			if event.type == "item_kick" and event.actor == id:
				hits.append(t)
				check(w.frame.devices[0].velocity == user.dash_direction * game.rules.item_rules.kick_speed, "dash redirects the same deployed can at kick speed")
	check(hits.size() == 2, "throw, chase, kick and kick again after actual cooldown: " + str(hits))
	user.command.movement = Vector2.ZERO

func stopped_can_dash() -> void:
	var w := game.world
	w.frame.devices.clear()
	var thrower := game.actors[1]
	thrower.death_tick = -1
	place(thrower, Vector2(128, 350))
	thrower.held_item = K.CAN
	thrower.command.aim = Vector2.RIGHT
	thrower.command.interact_sequence += 1
	# Aim for tangential contact with the stationary can, at world coordinates
	# where fractional radii round differently in Rapier and Vector2.
	place(user, Vector2(330, 350 + game.rules.body_radius + game.rules.item_rules.can_radius))
	user.command.aim = Vector2.RIGHT
	for t in range(1600, 1740): step(t)
	if w.frame.devices.is_empty():
		check(false, "thrown can did not reach its stationary window: " + str([thrower.death_tick, thrower.held_item, game.events[1600]]))
		return
	var stopped: Dictionary = w.frame.devices[0]
	check(stopped.velocity == Vector2.ZERO and stopped.expires > 1740, "can has actually stopped before the dash button is pressed")
	user.command.dash_sequence += 1
	var hits := 0
	for t in range(1740, 1820):
		step(t)
		for event in game.events[t]:
			if event.type == "item_kick" and event.actor == stopped.id:
				hits += 1
				check(t >= 1740 + game.rules.charge_ticks and t < stopped.expires, "kick occurs after windup within the stationary lifetime")
	var device: Dictionary = w.frame.devices[0]
	check(hits == 1 and device.expires == -1 and device.position.x > stopped.position.x + 50, "grazing dash relaunches a fully stopped can exactly once")

func bell_contacts() -> void:
	var w := game.world
	w.frame.devices.clear()
	place(user, Vector2(200, 600))
	w.items.deploy(user, K.BELL, 700)
	w.items.deploy(user, K.BELL, 701)
	w.pending_events.clear()
	w.items.resolve(701, [], {})
	var bell: Dictionary = w.frame.devices[0]
	check(bell.position == user.direct_state.transform.origin and bell.expires == 1900 and w.frame.devices.size() == 2, "bells coexist with independent lifetimes")
	check(bell.next_sound == 701 + game.rules.sound_interval_ticks and w.pending_events.size() == 2 and not w.frame.waves.any(func(v): return v.event.type == "bell"), "bell pulses use player interval and never enter monster hearing")
	var event: Dictionary = w.pending_events[0]
	var cache := BotAcoustics.new()
	var target := game.actors[1]
	place(target, bell.position + Vector2(32,0))
	place(user, bell.position + Vector2(192,0))
	w.items.deploy(user, K.CAN, 701)
	for t in range(701, 712): cache.capture(game,t)
	var frames := cache.sample(game,event,711)
	check(not BotAcoustics.bell_reception(frames,user.actor_id,711,45).received, "target hit does not disclose to a distant listener")
	place(target, Vector2(500,600))
	for t in range(712, 730): cache.capture(game,t)
	frames = cache.sample(game,event,729)
	var reception := BotAcoustics.bell_reception(frames,user.actor_id,729,45)
	var early: Array = reception.hits.filter(func(h): return h.id == target.actor_id)
	check(reception.received and early.size() == 1 and early[0].position.distance_to(Vector2(232,600)) < 0.1 and early[0].tick < 712, "late recipient gets original contact and remaining lifetime")
	check(reception.hits.any(func(h): return h.kind == "can") and not reception.hits.any(func(h): return h.id == user.actor_id or h.kind == "trap"), "bell reveals real can and excludes self and traps")
	check(not BotAcoustics.bell_reception(frames,user.actor_id,760,45).hits.any(func(h): return h.id == target.actor_id), "expired contacts never reappear")
	var elevated := BotAcoustics.new()
	user.height_layer = 1
	for t in range(701, 730): elevated.capture(game,t)
	check(not BotAcoustics.bell_reception(elevated.sample(game,event,729),user.actor_id,729,45).received, "upper listener gets no bell information")
	user.height_layer = 0
	# Deliver two confirmed bells in reverse order while both outlines are
	# still legal. The second contact occurred after the target moved.
	var later: Dictionary = w.emit_sound("bell", 712, -3000, Vector2(200, 600), 0.45, 712)
	for t in range(730, 747):
		cache.capture(game, t)
	game.bot_acoustics = cache
	var view := LocalPerception.new()
	game.add_child(view)
	view.initialize(game)
	view.set_process(false)
	var pulse_script := preload("res://scripts/presentation/echo_pulse.gd")
	for source in [later, event]:
		var pulse = pulse_script.new()
		pulse.initialize(get_world_2d().direct_space_state, source, game.rules, [], w._wave_paths(source))
		view._show_bell(pulse, 746)
	check(view.bell_marks.has(target.actor_id) and view.bell_marks[target.actor_id].position.distance_to(Vector2(500,600)) < 0.1, "late older bell cannot overwrite newer contact in the actual view")
	view.queue_free()
	place(user, bell.position)
	user.dash_count += 1
	w.items.resolve(730,[{"actor":user,"limit":1.0}],{})
	check(w.frame.devices.all(func(v): return v.kind != K.BELL), "dash destroys bells")
	check(w.pending_events.any(func(event): return event.type == "item_break" and event.get("item_kind") == K.BELL), "confirmed bell destruction must identify the broken artwork")

func monster_interactions() -> void:
	var w := game.world
	w.frame.devices.clear()
	var monster := game.monsters[0]
	monster.direct_state.transform = Transform2D(0,Vector2(400,400))
	place(user,Vector2(419,400))
	user.facing = Vector2.RIGHT
	w.items.deploy(user,K.CAN,800)
	var can: Dictionary = w.frame.devices[0]
	var mind := MonsterStrategy.initial(Vector2(400,400))
	w.frame.monsters[0] = mind
	MonsterStrategy.hear(mind,{"actor":2,"type":"charge","tick":799,"position":Vector2(460,400)},1,800)
	MonsterStrategy.hear(mind,{"actor":can.id,"type":"can_step","tick":800,"position":can.position},32,804)
	check(mind.target_id == can.id, "arriving lure overrides charge and held target")
	mind.phase="attack"
	mind.direction=Vector2.LEFT
	w.items.resolve(805,[],{})
	check(w.frame.devices.size() == 1, "committed attack can miss")
	mind.direction=Vector2.RIGHT
	place(user,can.position)
	w.items.resolve(806,[{"actor":user,"limit":1.0}],{})
	check(w.frame.devices.is_empty(), "actual attack destroys can before simultaneous kick")
	w.items.deploy(user, K.BELL, 807)
	w.items.resolve(807, [], {})
	check(w.frame.devices.is_empty(), "a monster's actual attack also breaks a bell")
	place(user, Vector2(419, 400))
	w.items.deploy(user, K.CAN, 808)
	var lure: Dictionary = w.frame.devices[0]
	place(user, Vector2(160, 160))
	place(game.actors[1], Vector2(200, 160))
	mind = MonsterStrategy.initial(monster.direct_state.transform.origin)
	w.frame.monsters[0] = mind
	w._update_monster(monster, 809)
	check(mind.phase == "warning" and mind.until == 857, "nearby can requires full warning")
	var direction: Vector2 = mind.direction
	lure.position += Vector2(0, 300)
	MonsterStrategy.hear(mind, {"actor": lure.id, "type": "can_step", "tick": 810, "position": lure.position}, 5, 820)
	w._update_monster(monster, 857)
	w.items.resolve(857, [], {})
	check(mind.phase == "attack" and mind.direction == direction and w.frame.devices.size() == 1, "kick during windup does not redirect attack")
	w._update_monster(monster, 869)
	check(mind.phase == "recover" and mind.until == 917, "miss still pays recovery")
	mind = MonsterStrategy.initial(monster.direct_state.transform.origin)
	mind.pause_until = 1200
	w.frame.monsters[0] = mind
	MonsterStrategy.hear(mind, {"actor": lure.id, "type": "can_step", "tick": 990, "position": lure.position}, 5, 1000)
	w._update_monster(monster, 1000)
	check(mind.decision == "stop_pursuit" and mind.round_start == -1, "lure cannot end personal release")

func echo_disguise_and_walls() -> void:
	var w := game.world
	w.frame.devices.clear()
	place(user, Vector2(780, 400))
	user.facing = Vector2.LEFT
	w.items.deploy(user, K.CAN, 770)
	var id: int = w.frame.devices[0].id
	var cue := w.emit_sound("step", 770, user.actor_id, Vector2(700,400), 0.45, 770)
	var cache := BotAcoustics.new()
	for t in range(770, 800): cache.capture(game, t)
	var disguised := false
	for sample in cache.sample(game, cue, 799):
		for hit in sample.hits:
			if hit.id == id:
				disguised = hit.kind == "player" and is_equal_approx(hit.radius, game.rules.body_radius)
	check(disguised, "ordinary echo shows a player's silhouette for the can")
	var mind := MonsterStrategy.initial(Vector2(850, 400))
	w.frame.monsters[0] = mind
	game.monsters[0].direct_state.transform = Transform2D(0, Vector2(850, 400))
	var bell := w.emit_sound("bell", 800, -2000, Vector2(780,400), 0.45, 800)
	w.emit_sound("can_step", 800, id, Vector2(780,400), 0.45, 800)
	place(user, Vector2(850,400))
	cache = BotAcoustics.new()
	for t in range(800, 845):
		cache.capture(game, t)
		w._update_hearing(t)
	var reception := BotAcoustics.bell_reception(cache.sample(game,bell,844), user.actor_id,844,45)
	check(not reception.received and not mind.evidence.has(id), "solid wall blocks both local bell reception and monster lure")
	var observer := BotPerception.new()
	var clue := {"id": id, "kind": "player", "position": Vector2(760,400), "tick": 801, "source": "echo"}
	observer._anonymize(clue, cue)
	observer._apply({"evidence": clue}, user)
	check(observer.memories.has(clue.id) and not observer.memories.has(id), "unidentified can yields an anonymous clue")
	observer._apply({"evidence": {"id": id, "kind": "can", "position": clue.position, "tick": 802}}, user)
	check(observer.memories.is_empty(), "local true contour disambiguates that nearby clue")
