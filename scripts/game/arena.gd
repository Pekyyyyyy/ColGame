extends Node2D
class_name ColGameArena

const SIZE := 1152.0
const CENTER := Vector2(576, 576)
var obstacle_rects: Array[Rect2] = [Rect2(288, 160, 12, 240), Rect2(160, 400, 140, 12), Rect2(852, 160, 12, 240), Rect2(852, 400, 140, 12), Rect2(288, 752, 12, 240), Rect2(160, 740, 140, 12), Rect2(852, 752, 12, 240), Rect2(852, 740, 140, 12)]
var platforms: Array[Rect2] = [Rect2(384, 160, 128, 128), Rect2(640, 864, 128, 128)]
var traps: Array[Vector2] = [Vector2(352, 480), Vector2(800, 672), Vector2(480, 800), Vector2(672, 352)]
var _navigation: AStarGrid2D
var high_points_enabled := true

func _ready() -> void:
	for rectangle in [Rect2(-16, -16, 1184, 16), Rect2(-16, 1152, 1184, 16), Rect2(-16, 0, 16, 1152), Rect2(1152, 0, 16, 1152)]:
		_add_wall(rectangle, 9, 3)
	for rectangle in obstacle_rects:
		_add_wall(rectangle, 1, 1)
	if high_points_enabled:
		for platform in platforms:
			for edge in [Rect2(platform.position - Vector2(4, 4), Vector2(platform.size.x + 8, 4)), Rect2(platform.position + Vector2(-4, platform.size.y), Vector2(platform.size.x + 8, 4)), Rect2(platform.position - Vector2(4, 0), Vector2(4, platform.size.y)), Rect2(platform.position + Vector2(platform.size.x, 0), Vector2(4, platform.size.y))]:
				_add_wall(edge, 16, 0)

func _add_wall(rectangle: Rect2, layer: int, light_mask: int) -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = layer
	wall.collision_mask = 0
	wall.position = rectangle.get_center()
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rectangle.size
	collider.shape = shape
	wall.add_child(collider)
	if light_mask > 0:
		var occluder := LightOccluder2D.new()
		var polygon := OccluderPolygon2D.new()
		var half := rectangle.size * 0.5
		polygon.polygon = PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
		occluder.occluder = polygon
		occluder.occluder_light_mask = light_mask
		wall.add_child(occluder)
	add_child(wall)

func spawn_position(slot: int) -> Vector2:
	return [Vector2(128, 128), Vector2(1024, 1024), Vector2(1024, 128), Vector2(128, 1024), Vector2(576, 96), Vector2(576, 1056), Vector2(96, 576), Vector2(1056, 576)][slot % 8]

func ladder_position(index: int, side: int, upper: bool = false) -> Vector2:
	var rectangle := platforms[index]
	return Vector2(rectangle.get_center().x, rectangle.position.y + 20 if upper and side == 0 else rectangle.end.y - 20 if upper else rectangle.position.y - 28 if side == 0 else rectangle.end.y + 28)

func landing_positions(index: int, side: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for current in [side, 1 - side]:
		var center := ladder_position(index, current)
		for offset in [-45.0, -15.0, 15.0, 45.0]:
			result.append(center + Vector2(offset, 0))
	return result

func prepare_navigation(radius: float) -> void:
	if _navigation:
		return
	_navigation = AStarGrid2D.new()
	_navigation.region = Rect2i(0, 0, 48, 48)
	_navigation.cell_size = Vector2(24, 24)
	_navigation.offset = Vector2(12, 12)
	_navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_navigation.update()
	for x in 48:
		for y in 48:
			var point := _navigation.get_point_position(Vector2i(x, y))
			var blocked := not Rect2(Vector2.ZERO, Vector2.ONE * SIZE).grow(-radius - 2).has_point(point)
			for rectangle in obstacle_rects:
				blocked = blocked or rectangle.grow(radius + 2).has_point(point)
			_navigation.set_point_solid(Vector2i(x, y), blocked)

func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	return _navigation.get_point_path(_nearest_open_cell(from), _nearest_open_cell(to), true)

func _nearest_open_cell(point: Vector2) -> Vector2i:
	var cell := Vector2i((point / 24.0).floor()).clamp(Vector2i.ZERO, Vector2i(47, 47))
	if not _navigation.is_point_solid(cell):
		return cell
	var best := cell
	var distance := INF
	for x in 48:
		for y in 48:
			var candidate := Vector2i(x, y)
			if not _navigation.is_point_solid(candidate):
				var current := point.distance_squared_to(_navigation.get_point_position(candidate))
				if current < distance:
					distance = current
					best = candidate
	return best

func has_clear_path(from: Vector2, to: Vector2, margin: float = 0.0, height: int = 0) -> bool:
	if height > 0:
		return true
	for rectangle in obstacle_rects:
		if segment_rect_fraction(from, to, rectangle.grow(margin)) >= 0.0:
			return false
	return true

static func segment_rect_fraction(from: Vector2, to: Vector2, rectangle: Rect2) -> float:
	if rectangle.has_point(from):
		return 0.0
	var corners := [rectangle.position, Vector2(rectangle.end.x, rectangle.position.y), rectangle.end, Vector2(rectangle.position.x, rectangle.end.y)]
	var earliest := INF
	for index in 4:
		var hit = Geometry2D.segment_intersects_segment(from, to, corners[index], corners[(index + 1) % 4])
		if hit != null:
			earliest = minf(earliest, from.distance_to(hit) / maxf(from.distance_to(to), 0.001))
	return earliest if earliest != INF else -1.0

func _draw() -> void:
	draw_rect(Rect2(0, 0, SIZE, SIZE), Color("17242e"))
	for axis in range(0, 1153, 32):
		draw_line(Vector2(axis, 0), Vector2(axis, SIZE), Color("20313a"))
		draw_line(Vector2(0, axis), Vector2(SIZE, axis), Color("20313a"))
	for rectangle in obstacle_rects:
		draw_rect(rectangle, Color("67828b"))
	if high_points_enabled:
		for index in platforms.size():
			draw_rect(platforms[index], Color("324958"))
			draw_rect(platforms[index], Color("91b2bc"), false, 2)
			for side in 2:
				var point := ladder_position(index, side)
				for y in range(-12, 13, 6):
					draw_line(point + Vector2(-10, y), point + Vector2(10, y), Color("d7c192"), 2)
