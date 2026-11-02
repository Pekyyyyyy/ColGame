extends RefCounted
class_name ArenaGrid
## The generator and runtime share a conservative navigation raster.
## Inflating by half a cell diagonal keeps entire path edges clear of walls.

const CELL_SIZE := 16.0
var bounds: Rect2
var size: Vector2i
var blocked := PackedByteArray()
var reached := PackedByteArray()
var reached_count := 0
var open_count := 0

func _init(layout: ArenaLayout, radius: float, include_platforms: bool = true) -> void:
	bounds = layout.bounds
	size = Vector2i((bounds.size / CELL_SIZE).ceil())
	blocked.resize(size.x * size.y)
	var clearance := radius + 2.0 + CELL_SIZE * sqrt(0.5)
	var inner := bounds.grow(-clearance)
	for index in blocked.size():
		blocked[index] = int(not inner.has_point(position_at(index)))
	var obstacles := ArenaGeometry.obstacles(layout)
	if include_platforms:
		for platform in layout.platforms:
			obstacles.append(ArenaGeometry.rectangle_polygon(platform))
	for polygon in obstacles:
		for expanded in Geometry2D.offset_polygon(polygon, clearance, Geometry2D.JOIN_ROUND):
			var box := ArenaGeometry.polygon_bounds(expanded)
			var start := Vector2i(((box.position - bounds.position) / CELL_SIZE).floor()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
			var end := Vector2i(((box.end - bounds.position) / CELL_SIZE).ceil()).clamp(Vector2i.ZERO, size - Vector2i.ONE)
			for y in range(start.y, end.y + 1):
				for x in range(start.x, end.x + 1):
					var index := y * size.x + x
					if not blocked[index] and Geometry2D.is_point_in_polygon(position_at(index), expanded):
						blocked[index] = 1
	open_count = blocked.count(0)

static func minimum_passage(radius: float) -> float:
	# Two conservative obstacle margins plus one full cell: a route must remain
	# rasterizable even when the corridor lies between navigation cell centers.
	return 2.0 * (radius + 2.0 + CELL_SIZE * sqrt(0.5)) + CELL_SIZE

func position_at(index: int) -> Vector2:
	return bounds.position + (Vector2(index % size.x, index / size.x) + Vector2.ONE * 0.5) * CELL_SIZE

func index_at(point: Vector2) -> int:
	var cell := Vector2i(((point - bounds.position) / CELL_SIZE).floor())
	return cell.y * size.x + cell.x if Rect2i(Vector2i.ZERO, size).has_point(cell) else -1

func flood(point: Vector2) -> void:
	reached.resize(blocked.size())
	reached.fill(0)
	reached_count = 0
	var start := index_at(point)
	if start < 0 or blocked[start]:
		return
	var queue := PackedInt32Array()
	queue.resize(blocked.size())
	queue[0] = start
	reached[start] = 1
	var head := 0
	var tail := 1
	while head < tail:
		var current := queue[head]
		head += 1
		for next in [current - 1 if current % size.x > 0 else -1, current + 1 if current % size.x < size.x - 1 else -1, current - size.x, current + size.x]:
			if next >= 0 and next < blocked.size() and not blocked[next] and not reached[next]:
				reached[next] = 1
				queue[tail] = next
				tail += 1
	reached_count = tail

func is_reached(point: Vector2) -> bool:
	var index := index_at(point)
	return index >= 0 and not reached.is_empty() and reached[index] != 0

func make_astar() -> AStarGrid2D:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, size)
	grid.cell_size = Vector2.ONE * CELL_SIZE
	grid.offset = bounds.position + Vector2.ONE * CELL_SIZE * 0.5
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for index in blocked.size():
		if blocked[index]:
			grid.set_point_solid(Vector2i(index % size.x, index / size.x))
	return grid

func route_count(from: Vector2, to: Vector2, limit: int) -> int:
	# Greedy corridor masking, as in linegen.mjs. A quality heuristic, not a
	# proof of disjoint routes or fair access from every spawn.
	if not is_reached(from) or not is_reached(to):
		return 0
	var grid := make_astar()
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	var source := Vector2i((from - bounds.position) / CELL_SIZE)
	var target := Vector2i((to - bounds.position) / CELL_SIZE)
	var found := 0
	for attempt in limit:
		var path := grid.get_id_path(source, target)
		if path.is_empty():
			break
		found += 1
		var mask_radius := 4
		for cell in path:
			if Vector2(cell - source).length() < mask_radius * 1.6 or Vector2(cell - target).length() < mask_radius * 1.6:
				continue
			for y in range(-mask_radius, mask_radius + 1):
				for x in range(-mask_radius, mask_radius + 1):
					var candidate := cell + Vector2i(x, y)
					if x * x + y * y <= mask_radius * mask_radius and grid.region.has_point(candidate):
						grid.set_point_solid(candidate)
	return found
