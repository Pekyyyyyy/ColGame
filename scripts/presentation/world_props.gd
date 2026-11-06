extends Node2D
class_name WorldProps
## Draws rollback snapshots; transient broken art is created only by confirmed events.
const Art = preload("res://scripts/presentation/world_prop_art.gd")
const REMNANT_SECONDS := 0.45
var world: WorldSimulation
var remnants: Array[Dictionary] = []
var _seen_breaks: Dictionary = {}

func initialize(owner_world: WorldSimulation) -> void:
	world = owner_world
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	world.game.sound_event.connect(play_event)

func play_event(event: Dictionary) -> void:
	if event.type != "item_break" or _seen_breaks.has(event.id) or world.game.ended:
		return
	_seen_breaks[event.id] = true
	if event.get("item_kind", FieldItemRules.Kind.EMPTY) == FieldItemRules.Kind.EMPTY:
		return
	if remnants.size() >= 16:
		remnants.pop_front()
	remnants.append({"kind": event.item_kind, "position": event.position, "age": 0.0})

func _process(delta: float) -> void:
	for remnant in remnants:
		remnant.age += delta
	remnants = remnants.filter(func(remnant): return remnant.age < REMNANT_SECONDS)
	if world.game.ended:
		remnants.clear()
	queue_redraw()

func _draw() -> void:
	if world == null:
		return
	var tick := float(NetworkTime.tick)
	if world.game.rules.environment_enabled:
		for index in world.frame.traps.size():
			_draw_trap(world.game.arena.traps[index], world.frame.traps[index], tick)
	for pickup in world.frame.pickups:
		draw_arc(pickup.position, 12, 0, TAU, 24, Color("7dada180"), 1, true)
		Art.draw_item(self, pickup.kind, pickup.position)
	for flight in world.frame.airdrops:
		var remaining := clampf((flight.lands - tick) / float(flight.lands - flight.start), 0, 1)
		var point: Vector2 = flight.position
		draw_arc(point, 9 + remaining * 7, 0, TAU, 24, Color("b4ddd3"), 1.4, true)
		var lift := Vector2.UP * 46.0 * remaining
		draw_line(point + lift, point, Color("b4ddd377"), 1, true)
		var canopy := point + lift + Vector2.UP * 26
		draw_arc(canopy, 9.0, PI, TAU, 16, Color("c5eee3"), 2.0, true)
		for side in [-1, 1]:
			draw_line(canopy + Vector2.RIGHT * side * 9, point + lift + Vector2.UP * 13, Color("c5eee3"), 1.0, true)
		Art.draw_item(self, flight.kind, point + lift)
	for item in world.frame.devices:
		var velocity: Vector2 = item.velocity
		var tint := Color.WHITE
		if item.expires >= 0:
			tint.a = clampf((item.expires - tick) / 15.0, 0.15, 1.0)
			if item.kind == Art.CAN:
				var remaining := clampf(float(item.expires - tick) / world.items.rules.tail_ticks, 0, 1)
				draw_arc(item.position, 15, -PI / 2, -PI / 2 + TAU * remaining, 24, Color("e2ce95", tint.a), 1.2, true)
		var clip := Art.device_clip(item, tick, world.game.rules.sound_interval_ticks)
		var age := Art.bell_age(item, tick, world.game.rules.sound_interval_ticks)
		var tilt := sin(tick * 0.65) * 0.18 * minf(1.0, velocity.length() / 64.0) if item.kind == Art.CAN else 0.0
		draw_set_transform(item.position, tilt)
		Art.draw_item(self, item.kind, Vector2.ZERO, clip, age, 26, tint)
		draw_set_transform(Vector2.ZERO)
	for remnant in remnants:
		var fade := 1.0 - float(remnant.age) / REMNANT_SECONDS
		Art.draw_item(self, remnant.kind, remnant.position, &"broken" if remnant.kind == Art.BELL else &"fall", 0, 26, Color(0.8, 0.8, 0.8, fade))

func _draw_trap(point: Vector2, trap: Dictionary, tick: float) -> void:
	var phase: String = trap.phase
	var area := Rect2(point - Vector2.ONE * 19.2, Vector2.ONE * 38.4)
	var tint := Color.WHITE
	if phase == "warning":
		var progress := clampf(1.0 - (trap.until - tick) / 48.0, 0, 1)
		var pulse := 0.5 + 0.5 * sin(progress * TAU * 3)
		draw_rect(area, Color(1.0, 0.48, 0.16, 0.10 + pulse * 0.12))
		draw_rect(area, Color("ffbc66"), false, 1.5)
		draw_arc(point, 23, -PI / 2, -PI / 2 + TAU * progress, 32, Color("ffbb64"), 2, true)
		tint = Color.WHITE.lerp(Color("ffc68b"), pulse * 0.4)
	elif phase == "active":
		draw_rect(area, Color("ff696844"))
		draw_rect(area, Color("ff8b79"), false, 2)
	elif phase == "reset":
		tint = Color("626d76")
	var clip: StringName = &"attack" if phase == "active" else &"base"
	# Ground footprint follows the 38.4-unit danger square; jaws rise above it.
	var rectangle := Rect2(point + Vector2(-21.2, -35), Vector2(42.4, 48.52))
	draw_texture_rect(Art.texture(Art.TRAP, clip), rectangle, false, tint)
	if phase == "warning":
		draw_circle(point, 2, Color("ffd181"))
