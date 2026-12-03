extends Node2D
const DURATION := 145
var frame := 0
var game: ColGameMatch
var caption := Label.new()
var aim: Vector2
var vaulted := false
var hit_wall := false
func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("17242e"))
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(caption)
	caption.hide()
	caption.position = Vector2(80, 34)
	caption.add_theme_font_size_override("font_size", 28)
func choose_lane(kind: int) -> PackedVector2Array:
	var arena := game.arena
	for i in arena.layout.obstacle_polygons.size():
		if arena.layout.obstacle_kind(i) != kind:
			continue
		var polygon := arena.layout.obstacle_polygons[i]
		for direction: Vector2 in [Vector2.DOWN, Vector2.RIGHT, Vector2.UP, Vector2.LEFT]:
			var victim := ArenaGeometry.polygon_bounds(polygon).get_center()
			while ArenaGeometry.point_distance(victim, polygon) < 23:
				victim -= direction * 2
			var attacker := victim - direction * 63
			if not arena.bounds.grow(-225).has_point(victim + direction * 23):
				continue
			if not arena.can_land(attacker, 12) or not arena.can_land(victim, 12) or not arena.has_clear_path(attacker, victim, 12):
				continue
			for j in 18:
				var start := victim + direction * j
				if kind == ArenaLayout.ObstacleKind.LOW and arena.vault_landing(start, direction * 6, 11.2).is_finite():
					return PackedVector2Array([attacker, victim])
				if kind == ArenaLayout.ObstacleKind.HIGH and ArenaGeometry.point_distance(start,polygon) <= 11.2:
					return PackedVector2Array([attacker, victim])
	return PackedVector2Array()
func prepare(kind: int) -> void:
	if game:
		game.free()
	game = ColGameMatch.new()
	game.rules = game.rules.duplicate()
	game.rules.environment_enabled = false
	game.rules.zone_enabled = false
	game.rules.rear_hit_required = true
	var source: ArenaLayout = preload("res://resources/maps/map_library_generator.tres").layout_at(1)
	add_child(game)
	game.build([1,2], frame + 1, false, source)
	game.start_tick = 0
	game.world.frame.pickups.clear()
	var lane := choose_lane(kind)
	assert(lane.size()==2)
	aim = lane[0].direction_to(lane[1])
	for i in 2:
		game.actors[i].position = lane[i]
		game.actors[i]._view_position = lane[i]
		game.actors[i].command.aim = aim if i==0 else -aim
	var camera := Camera2D.new()
	camera.position = lane[1] + aim * 23
	camera.zoom = Vector2.ONE * 2.8
	game.add_child(camera)
	camera.make_current()
	camera.force_update_scroll()
	caption.text = "手工场地 01    /    " + ("绿色低障碍 · 飞越" if kind==1 else "黄色高障碍 · 撞停")
func _physics_process(_delta: float) -> void:
	if frame == DURATION * 2:
		print("PREVIEW actual manual map: vault=",vaulted," high contact=",hit_wall)
		get_tree().quit(0 if vaulted and hit_wall else 1)
		set_physics_process(false)
		return
	var t := frame % DURATION
	if t==0:
		prepare(1 if frame==0 else 2)
	NetworkTime._tick = frame
	if t > 4:
		if t==12: game.actors[0].command.dash_sequence = 1
		var bodies: Array[Node] = [game.world]
		bodies.append_array(game.actors)
		ColGamePhysicsDriver.advance_space(bodies,get_world_2d().space,1.0/60,frame)
		game._resolve_contacts(frame)
		for a in game.actors: a._view_position = a.direct_state.transform.origin
		if game.actors[1].vault_end > frame:
			vaulted = true
		for event in game.events[frame]:
			if event.type=="impact" and event.surface=="wall" and event.actor==2:
				hit_wall=true
	frame+=1
