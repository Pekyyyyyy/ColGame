extends Control
const CANVAS := Color("#12272e")
const GRID := Color("#1d3b43")
const INK := Color("#afc5bf")
const MINT := Color("#77e5c1")
const AMBER := Color("#ffd18b")
const BLUE := Color("#93c4f3")
var sim

func _scale_factor() -> float:
	return minf((size.x - 32) / sim.game.arena.bounds.size.x, (size.y - 32) / sim.game.arena.bounds.size.y)

func _map_origin() -> Vector2:
	var bounds: Rect2 = sim.game.arena.bounds
	return (size - bounds.size * _scale_factor()) * 0.5 - bounds.position * _scale_factor()

func mouse_world() -> Vector2:
	return (get_local_mouse_position() - _map_origin()) / _scale_factor()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0c1d23"))
	if not sim or not sim.game:
		return
	var s := _scale_factor()
	draw_set_transform(_map_origin(), 0.0, Vector2.ONE * s)
	var bounds: Rect2 = sim.game.arena.bounds
	draw_rect(bounds, CANVAS)
	for x in range(ceili(bounds.position.x / 32), ceili(bounds.end.x / 32)):
		draw_line(Vector2(x * 32, bounds.position.y), Vector2(x * 32, bounds.end.y), GRID, 0.8)
	for y in range(ceili(bounds.position.y / 32), ceili(bounds.end.y / 32)):
		draw_line(Vector2(bounds.position.x, y * 32), Vector2(bounds.end.x, y * 32), GRID, 0.8)
	draw_rect(bounds, Color("#486666"), false, 1.6)
	for rect in sim.game.arena.layout.obstacle_rects:
		draw_rect(rect, Color("#395358"))
		draw_rect(rect, INK, false, 1)
	for poly in sim.game.arena.layout.obstacle_polygons:
		draw_colored_polygon(poly, Color("#395358"))
	if sim.tracked_path.size() > 1:
		draw_polyline(sim.tracked_path, Color(AMBER, 0.4), 1.8, true)
	for pulse in sim.waves:
		if not pulse.finished():
			for lines in pulse.visible_lines():
				if not lines.is_empty():
					draw_multiline(lines, Color(BLUE if pulse.kind == "bell" else AMBER, 0.8), 2, true)
	for actor: PlayerActor in sim.game.actors:
		var point: Vector2 = actor.direct_state.transform.origin
		var tester: bool = actor == sim.player
		var color := MINT if tester else BLUE
		var radius := actor.rules.body_radius
		draw_circle(point, radius + 4, Color(color, 0.12))
		draw_circle(point, radius, color if tester else Color("#294555"), true, -1, true)
		draw_arc(point, radius, 0, TAU, 36, color, 1.6, true)
		if tester:
			draw_line(point, point + actor.facing * (radius + 9), Color.WHITE, 2.8, true)
		draw_string(get_theme_default_font(), point + Vector2(radius + 7, -6), "P1" if tester else "T2", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)
	for hit in sim.hits:
		draw_arc(hit.position, hit.radius + 7, 0, TAU, 32, AMBER, 2.0, true)
	for item in sim.game.world.frame.pickups:
		WorldPropArt.draw_item(self, item.kind, item.position)
	for item in sim.game.world.frame.devices:
		var interval: int = sim.game.rules.sound_interval_ticks
		WorldPropArt.draw_item(self, item.kind, item.position, WorldPropArt.device_clip(item, sim.tick, interval), WorldPropArt.bell_age(item, sim.tick, interval), 26)
