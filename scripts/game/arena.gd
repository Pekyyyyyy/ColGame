extends Node2D
class_name ColGameArena

var obstacle_rects: Array[Rect2] = [Rect2(340, 240, 90, 100), Rect2(850, 380, 90, 100), Rect2(590, 140, 100, 60), Rect2(590, 520, 100, 60)]
var _navigation: AStarGrid2D


func prepare_navigation(radius: float) -> void:
	if _navigation:
		return
	_navigation = AStarGrid2D.new()
	_navigation.region = Rect2i(0, 0, 40, 23)
	_navigation.cell_size = Vector2(32, 32)
	_navigation.offset = Vector2(16, 16)
	_navigation.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_navigation.update()
	var bounds := Rect2(44, 64, 1192, 592).grow(-radius - 4.0)
	for x in 40:
		for y in 23:
			var id := Vector2i(x, y)
			var point := _navigation.get_point_position(id)
			var blocked := not bounds.has_point(point)
			for rectangle in obstacle_rects:
				blocked = blocked or rectangle.grow(radius + 4.0).has_point(point)
			_navigation.set_point_solid(id, blocked)


func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	return _navigation.get_point_path(_nearest_open_cell(from), _nearest_open_cell(to), true)


func _nearest_open_cell(point: Vector2) -> Vector2i:
	var closest := Vector2i.ZERO
	var best_distance := INF
	# Small, static map: snap blocked/out-of-bounds goals to a usable cell.
	for x in 40:
		for y in 23:
			var id := Vector2i(x, y)
			if _navigation.is_point_solid(id):
				continue
			var distance := point.distance_squared_to(_navigation.get_point_position(id))
			if distance < best_distance:
				best_distance = distance
				closest = id
	return closest


func has_clear_path(from: Vector2, to: Vector2, margin: float = 0.0) -> bool:
	# The prototype map uses axis-aligned static rectangles, shared with physics.
	for obstacle in obstacle_rects:
		var rectangle := obstacle.grow(margin)
		if rectangle.has_point(from) or rectangle.has_point(to):
			return false
		var a := rectangle.position
		var b := Vector2(rectangle.end.x, rectangle.position.y)
		var c := rectangle.end
		var d := Vector2(rectangle.position.x, rectangle.end.y)
		if Geometry2D.segment_intersects_segment(from, to, a, b) != null or Geometry2D.segment_intersects_segment(from, to, b, c) != null or Geometry2D.segment_intersects_segment(from, to, c, d) != null or Geometry2D.segment_intersects_segment(from, to, d, a) != null:
			return false
	return true


func _ready() -> void:
	var walls: Array[Rect2] = [Rect2(20, 40, 1240, 24), Rect2(20, 656, 1240, 24), Rect2(20, 40, 24, 640), Rect2(1236, 40, 24, 640)]
	for rectangle in walls + obstacle_rects:
		_add_wall(rectangle)


func _add_wall(rectangle: Rect2) -> void:
	var wall := StaticBody2D.new()
	wall.position = rectangle.get_center()
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rectangle.size
	collider.shape = shape
	wall.add_child(collider)
	var occluder := LightOccluder2D.new()
	var polygon := OccluderPolygon2D.new()
	var half := rectangle.size * 0.5
	polygon.polygon = PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)])
	occluder.occluder = polygon
	wall.add_child(occluder)
	add_child(wall)


func spawn_position(slot: int) -> Vector2:
	return Vector2(640, 360) + Vector2.from_angle(TAU * slot / 8.0) * Vector2(420, 240)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color("162937"))
	for x in range(20, 1280, 40):
		draw_line(Vector2(x, 40), Vector2(x, 680), Color("1d3544"), 1.0)
	for y in range(40, 681, 40):
		draw_line(Vector2(20, y), Vector2(1260, y), Color("1d3544"), 1.0)
	draw_rect(Rect2(20, 40, 1240, 640), Color("466274"), false, 24.0)
	for rectangle in obstacle_rects:
		draw_rect(rectangle.grow(4), Color("101d2b"))
		draw_rect(rectangle, Color("37546a"))
		draw_line(rectangle.position, rectangle.position + Vector2(rectangle.size.x, 0), Color("708d9e"), 4.0)
