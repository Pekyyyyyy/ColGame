extends Node2D
## Local fixture. Only initial placements and player commands are supplied by the lab.
signal item_sound(kind: String)
const STEP := 1.0 / 60.0
const Pulse = preload("res://scripts/presentation/echo_pulse.gd")
var game: ColGameMatch
var player: PlayerActor
var target: PlayerActor
var bodies: Array[Node] = []
var tick := 0
var trial
var first_bell_id := ""
var first_bell_hits: Array = []
var hits: Array = []
var waves: Array = []
var log_lines: Array[String] = []
var tracked_path := PackedVector2Array()
const EVENT_LABELS := {"item_use": "开始使用", "can_step": "假脚步", "bell": "铃声", "charge": "蓄力冲撞", "item_kick": "再次击飞", "item_break": "道具破坏"}

func reset(rules: GameRules, layout: ArenaLayout, scenario: Script) -> void:
	if game:
		game.free()
	tick = 0
	first_bell_id = ""
	first_bell_hits.clear()
	hits.clear()
	waves.clear()
	log_lines.clear()
	tracked_path.clear()
	trial = scenario.new()
	game = ColGameMatch.new()
	game.rules = rules.duplicate(true)
	game.rules.zone_enabled = false
	game.rules.environment_enabled = false
	game.rules.high_points_enabled = false
	add_child(game)
	game.build([1, 2], 1, false, layout)
	game.start_tick = 0
	player = game.actors[0]
	target = game.actors[1]
	player.command.aim = Vector2.RIGHT
	bodies.assign([game.world, player, target])
	game.world.frame.pickups.assign([{"kind": trial.kind, "position": layout.player_spawns[0]}])
	hide()

func device() -> Dictionary:
	return {} if game.world.frame.devices.is_empty() else game.world.frame.devices.front()

func step(automatic: bool) -> void:
	tick += 1
	if automatic:
		trial.drive(self)
	game.bot_acoustics.capture(game, tick)
	ColGamePhysicsDriver.advance_space(bodies, get_world_2d().space, STEP, tick)
	game._resolve_contacts(tick)
	var events: Array = game.events[tick]
	for event in events:
		if EVENT_LABELS.has(event.type):
			log_lines.push_front("%6.2f s    %s" % [tick * STEP, EVENT_LABELS[event.type]])
			log_lines.resize(mini(5, log_lines.size()))
			item_sound.emit(event.type)
		if event.type in ["can_step", "bell"]:
			var pulse = Pulse.new()
			pulse.initialize(get_world_2d().direct_space_state, event, game.rules, [], game.world._wave_paths(event))
			waves.append(pulse)
			if event.type == "bell" and first_bell_id.is_empty():
				first_bell_id = event.id
	_sample_waves()
	var item := device()
	if not item.is_empty() and (tracked_path.is_empty() or tracked_path[-1].distance_squared_to(item.position) > 4):
		tracked_path.append(item.position)
	if automatic:
		trial.observe(self, events)
		if tick >= trial.limit(self):
			trial.done = true
	game.events.erase(tick)

func _sample_waves() -> void:
	hits = []
	first_bell_hits = []
	for index in range(waves.size() - 1, -1, -1):
		var pulse = waves[index]
		pulse.age = (tick - int(pulse.event.tick)) * STEP
		var hold: int = game.rules.item_rules.bell_hold if pulse.kind == "bell" else 0
		if tick - pulse.event.tick > ceili(pulse.distance / pulse.speed * 60) + hold + 2:
			waves.remove_at(index)
			continue
		if pulse.kind == "bell":
			var frames: Array = game.bot_acoustics.sample(game, pulse.event, tick)
			var reception := BotAcoustics.bell_reception(frames, player.actor_id, tick, hold)
			hits.append_array(reception.hits)
			if pulse.event.id == first_bell_id:
				first_bell_hits = reception.hits
