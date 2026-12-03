extends Node2D

var sim := preload("res://tools/item_lab/simulation.gd").new()
var camera := Camera2D.new()
var n := 0
var duel: ColGameMatch
var duel_start := 0

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#243834"))
	add_child(sim)
	sim.reset(preload("res://resources/default_rules.tres"), preload("res://tools/item_lab/lane.tres"), preload("res://tools/item_lab/can_trial.gd"))
	sim.show()
	sim.target.hide()
	add_child(camera)
	camera.zoom = Vector2.ONE * 4.1
	camera.position = Vector2(255, 173)
	camera.make_current()
	sim.item_sound.connect(func(kind): print("SOUND ", n, " ", kind))
	get_window().mode = Window.MODE_WINDOWED

func begin_duel() -> void:
	sim.free()
	duel_start = n
	duel = ColGameMatch.new()
	duel.rules = preload("res://resources/default_rules.tres").duplicate()
	duel.rules.environment_enabled = false
	duel.rules.zone_enabled = false
	duel.rules.rear_hit_required = false
	var layout := ArenaLayout.new()
	layout.player_spawns.assign([Vector2(220, 300), Vector2(308, 300)])
	add_child(duel)
	duel.build([1,2],1,false,layout,{1:{"character":2},2:{"character":0}})
	duel.start_tick = duel_start
	duel.world.frame.pickups.clear()
	duel.actors[0].command.aim = Vector2.RIGHT
	duel.actors[1].command.aim = Vector2.RIGHT
	camera.position = Vector2(311, 281)
	camera.zoom = Vector2.ONE * 4.8

func _physics_process(_delta: float) -> void:
	n += 1
	NetworkTime._tick = n
	if n <= 4:
		return
	if not duel and not sim.trial.done and n < 500:
		sim.step(true)
		for actor in sim.game.actors:
			actor._view_position = actor.direct_state.transform.origin
		var focus := clampf(sim.player._view_position.x + 51.0, 235.0, 415.0)
		if n >= 252: focus += minf(143.0, (n - 252) * 4.0)
		camera.position.x = focus
		if n % 20 == 0:
			print("POS ", n," ",sim.player._view_position," ",sim.device().get("position", Vector2.ZERO))
		return
	if not duel:
		begin_duel()
		print("DUEL ",n)
		return
	var tick := n - duel_start
	if tick == 16: duel.actors[0].command.dash_sequence = 1
	var bodies: Array[Node] = [duel.world]
	bodies.append_array(duel.actors)
	ColGamePhysicsDriver.advance_space(bodies,get_world_2d().space,1.0/60.0,n)
	duel._resolve_contacts(n)
	for actor in duel.actors: actor._view_position = actor.direct_state.transform.origin
	for event in duel.events.get(n,[]):
		if event.type == "impact" or event.type == "kill":
			print("HIT ",n," ",event.type)
	if tick == 146: get_tree().quit()
