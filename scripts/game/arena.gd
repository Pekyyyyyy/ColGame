extends Node2D
class_name ColGameArena

const NAV_CELL_SIZE := ArenaGrid.CELL_SIZE
const PLATFORM_BODY_LAYER := 32
const PLATFORM_RIM_LAYER := 16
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
const PATH_CACHE_LIMIT := 512
var _path_cache: Dictionary = {}
var path_queries := 0
var path_cache_hits := 0

func configure(map_layout: ArenaLayout, enable_high_points: bool) -> void:
	# Each match owns its arrays; a generator/template cannot alter a running round.
	layout = map_layout.duplicate(true) as ArenaLayout
	_navigation = null
	_path_cache.clear()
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
			# A solid base blocks ground movement. Upper occupants collide only
			# with the rim; climbers temporarily ignore these two static layers.
			_add_wall(platform, PLATFORM_BODY_LAYER, 0)
			for edge in [Rect2(platform.position - Vector2(4, 4), Vector2(platform.size.x + 8, 4)), Rect2(platform.position + Vector2(-4, platform.size.y), Vector2(platform.size.x + 8, 4)), Rect2(platform.position - Vector2(4, 0), Vector2(4, platform.size.y)), Rect2(platform.position + Vector2(platform.size.x, 0), Vector2(4, platform.size.y))]:
				_add_wall(edge, PLATFORM_RIM_LAYER, 0)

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
	return layout.ladder_position(index, side, upper)

func landing_positions(index: int, side: int) -> Array[Vector2]:
	return layout.landing_positions(index, side)

func prepare_navigation(radius: float) -> void:
	if _navigation:
		return
	_navigation = ArenaGrid.new(layout, radius, high_points_enabled).make_astar()

func find_path(from: Vector2, to: Vector2, hazards: PackedVector2Array = PackedVector2Array()) -> PackedVector2Array:
	var source := _nearest_open_cell(from)
	var destination := _nearest_open_cell(to)
	var key := Vector4i(source.x, source.y, destination.x, destination.y)
	var path: PackedVector2Array
	if _path_cache.has(key):
		path_cache_hits += 1
		path = _path_cache[key]
	else:
		path_queries += 1
		path = _navigation.get_point_path(source, destination, true)
		if _path_cache.size() >= PATH_CACHE_LIMIT:
			_path_cache.erase(_path_cache.keys()[0])
		_path_cache[key] = path
	# A clear ordinary path is still optimal when only off-route cells get costly.
	# Dynamic, private hazard weights are never stored in the shared static cache.
	var affected := false
	for waypoint in path:
		for hazard in hazards:
			if waypoint.distance_squared_to(hazard) < 58.0 * 58.0:
				affected = true
				break
		if affected:
			break
	if not affected:
		return path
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
	path_queries += 1
	path = _navigation.get_point_path(source, destination, true)
	for cell in weighted:
		_navigation.set_point_weight_scale(cell, 1.0)
	return path

func _nearest_open_cell(point: Vector2) -> Vector2i:
	var cell := Vector2i(((point - bounds.position) / NAV_CELL_SIZE).floor()).clamp(Vector2i.ZERO, _navigation.region.end - Vector2i.ONE)
	if not _navigation.is_point_solid(cell):
		return cell
	var best := cell
	var distance := INF
	# Search only successive rings around an obstructed destination. Stop once
	# every unvisited cell is farther away; preserve exact Euclidean selection.
	var extent := _navigation.region.end
	for ring in range(1, maxi(extent.x, extent.y)):
		var start := (cell - Vector2i.ONE * ring).max(Vector2i.ZERO)
		var end := (cell + Vector2i.ONE * ring).min(extent - Vector2i.ONE)
		for x in range(start.x, end.x + 1):
			for y in range(start.y, end.y + 1):
				if maxi(absi(x - cell.x), absi(y - cell.y)) != ring:
					continue
				var candidate := Vector2i(x, y)
				if _navigation.is_point_solid(candidate):
					continue
				var current := point.distance_squared_to(_navigation.get_point_position(candidate))
				if current < distance or current == distance and (x < best.x or x == best.x and y < best.y):
					distance = current
					best = candidate
		var outside := INF
		if start.x > 0: outside = minf(outside, point.x - _navigation.get_point_position(Vector2i(start.x - 1, cell.y)).x)
		if end.x < extent.x - 1: outside = minf(outside, _navigation.get_point_position(Vector2i(end.x + 1, cell.y)).x - point.x)
		if start.y > 0: outside = minf(outside, point.y - _navigation.get_point_position(Vector2i(cell.x, start.y - 1)).y)
		if end.y < extent.y - 1: outside = minf(outside, _navigation.get_point_position(Vector2i(cell.x, end.y + 1)).y - point.y)
		if distance < outside * outside:
			break
	return best

func has_clear_path(from: Vector2, to: Vector2, margin: float = 0.0, height: int = 0, contact_platform: int = -1) -> bool:
	if height > 0:
		return true
	if high_points_enabled:
		for index in platforms.size():
			# A ladder user may be touching its own base. Still reject a path
			# through that base and keep full body clearance from other solids.
			var platform := platforms[index]
			var bounds_to_check := platform if index == contact_platform else platform.grow(margin)
			if segment_rect_fraction(from, to, bounds_to_check) >= 0:
				return false
	return has_clear_sight(from, to, margin)

func has_clear_sight(from: Vector2, to: Vector2, margin: float = 0.0, elevated: bool = false) -> bool:
	# Platforms are raised floors, not acoustic/visual walls. Their ground-only
	# body must not hide occupants from someone looking toward the deck.
	if elevated:
		return true
	var segment_box := Rect2(from, Vector2.ZERO).expand(to).grow(margin + 0.01)
	for index in _polygons.size():
		if segment_box.intersects(_polygon_bounds[index]) and ArenaGeometry.segment_blocked(from, to, _polygons[index], margin):
			return false
	return true

func can_land(point: Vector2, radius: float) -> bool:
	return bounds.grow(-radius - 1).has_point(point) and has_clear_path(point, point, radius + 1)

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
			var platform := platforms[index]
			draw_rect(platform, Color("20303e"))
			draw_rect(Rect2(platform.position, platform.size - Vector2(0, 10)), Color("405d70"))
			draw_rect(platform, Color("91b2bc"), false, 2)
			draw_line(platform.position + Vector2(0, platform.size.y - 10), platform.end - Vector2(0, 10), Color("91b2bc"), 2)
			for side in 2:
				var foot := ladder_position(index, side)
				var top := ladder_position(index, side, true)
				for x in [-10, 10]:
					draw_line(foot + Vector2(x, 0), top + Vector2(x, 0), Color("d7c192"), 2)
				for rung in 9:
					var point := foot.lerp(top, float(rung) / 8.0)
					draw_line(point - Vector2(10, 0), point + Vector2(10, 0), Color("d7c192"), 2)
