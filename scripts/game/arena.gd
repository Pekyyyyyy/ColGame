extends Node2D
class_name ColGameArena

const NAV_CELL_SIZE := ArenaGrid.CELL_SIZE
var layout: ArenaLayout
var bounds: Rect2:
	get: return layout.bounds
var center: Vector2:
	get: return bounds.get_center()
var obstacle_rects: Array[Rect2]:
	get: return layout.obstacle_rects
var platforms: Array[Rect2]:
	get: return layout.platforms
var traps: Array[Vector2]:
	get: return layout.traps
var _navigation: AStarGrid2D
var _polygons: Array[PackedVector2Array] = []
var _polygon_bounds: Array[Rect2] = []
var high_points_enabled := true

func configure(map_layout: ArenaLayout, enable_high_points: bool) -> void:
	# Each match owns its arrays; a generator/template cannot alter a running round.
	layout = map_layout.duplicate(true) as ArenaLayout
	_polygons = ArenaGeometry.obstacles(layout)
	_polygon_bounds.clear()
	for polygon in _polygons:
		_polygon_bounds.append(ArenaGeometry.polygon_bounds(polygon))
	high_points_enabled = enable_high_points

func _ready() -> void:
	var origin := bounds.position
	var end := bounds.end
	for rectangle in [Rect2(origin - Vector2(16, 16), Vector2(bounds.size.x + 32, 16)), Rect2(Vector2(origin.x - 16, end.y), Vector2(bounds.size.x + 32, 16)), Rect2(origin - Vector2(16, 0), Vector2(16, bounds.size.y)), Rect2(Vector2(end.x, origin.y), Vector2(16, bounds.size.y))]:
		_add_wall(rectangle, 9, 3)
	for rectangle in obstacle_rects:
		_add_wall(rectangle, 1, 1)
	for polygon in layout.obstacle_polygons:
		_add_polygon_wall(polygon)
	if high_points_enabled:
		for platform in platforms:
			for edge in [Rect2(platform.position - Vector2(4, 4), Vector2(platform.size.x + 8, 4)), Rect2(platform.position + Vector2(-4, platform.size.y), Vector2(platform.size.x + 8, 4)), Rect2(platform.position - Vector2(4, 0), Vector2(4, platform.size.y)), Rect2(platform.position + Vector2(platform.size.x, 0), Vector2(4, platform.size.y))]:
				_add_wall(edge, 16, 0)

func _add_wall(rectangle: Rect2, layer: int, light_mask: int) -> void:
	var wall := StaticBody2D.new()
	wall.name = "Wall_%d" % get_child_count()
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

func _add_polygon_wall(points: PackedVector2Array) -> void:
	var wall := StaticBody2D.new()
	wall.name = "Rock_%d" % get_child_count()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var collider := CollisionPolygon2D.new()
	collider.polygon = points
	wall.add_child(collider)
	var occluder := LightOccluder2D.new()
	var polygon := OccluderPolygon2D.new()
	polygon.polygon = points
	occluder.occluder = polygon
	occluder.occluder_light_mask = 1
	wall.add_child(occluder)
	add_child(wall)

func spawn_position(slot: int) -> Vector2:
	return layout.player_spawns[slot]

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
	_navigation = ArenaGrid.new(layout, radius).make_astar()

func find_path(from: Vector2, to: Vector2, hazards: PackedVector2Array = PackedVector2Array()) -> PackedVector2Array:
	# Per-request costs: never leave one bot's observed hazards on the shared grid.
	var weighted: Dictionary = {}
	for hazard in hazards:
		var cell := Vector2i(((hazard - bounds.position) / NAV_CELL_SIZE).floor())
		var reach := ceili(58.0 / NAV_CELL_SIZE)
		for x in range(maxi(0, cell.x - reach), mini(_navigation.region.end.x, cell.x + reach + 1)):
			for y in range(maxi(0, cell.y - reach), mini(_navigation.region.end.y, cell.y + reach + 1)):
				var candidate := Vector2i(x, y)
				if _navigation.get_point_position(candidate).distance_to(hazard) < 58:
					weighted[candidate] = true
					_navigation.set_point_weight_scale(candidate, 12.0)
	var path := _navigation.get_point_path(_nearest_open_cell(from), _nearest_open_cell(to), true)
	for cell in weighted:
		_navigation.set_point_weight_scale(cell, 1.0)
	return path

func _nearest_open_cell(point: Vector2) -> Vector2i:
	var cell := Vector2i(((point - bounds.position) / NAV_CELL_SIZE).floor()).clamp(Vector2i.ZERO, _navigation.region.end - Vector2i.ONE)
	if not _navigation.is_point_solid(cell):
		return cell
	var best := cell
	var distance := INF
	for x in _navigation.region.size.x:
		for y in _navigation.region.size.y:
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
	var segment_box := Rect2(from, Vector2.ZERO).expand(to).grow(margin + 0.01)
	for index in _polygons.size():
		if segment_box.intersects(_polygon_bounds[index]) and ArenaGeometry.segment_blocked(from, to, _polygons[index], margin):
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
	draw_rect(bounds, Color("17242e"))
	for x in range(int(bounds.position.x), int(bounds.end.x) + 1, 32):
		draw_line(Vector2(x, bounds.position.y), Vector2(x, bounds.end.y), Color("20313a"))
	for y in range(int(bounds.position.y), int(bounds.end.y) + 1, 32):
		draw_line(Vector2(bounds.position.x, y), Vector2(bounds.end.x, y), Color("20313a"))
	for rectangle in obstacle_rects:
		draw_rect(rectangle, Color("67828b"))
	for polygon in layout.obstacle_polygons:
		draw_colored_polygon(polygon, Color("67828b"))
	if high_points_enabled:
		for index in platforms.size():
			draw_rect(platforms[index], Color("324958"))
			draw_rect(platforms[index], Color("91b2bc"), false, 2)
			for side in 2:
				var point := ladder_position(index, side)
				for y in range(-12, 13, 6):
					draw_line(point + Vector2(-10, y), point + Vector2(10, y), Color("d7c192"), 2)
