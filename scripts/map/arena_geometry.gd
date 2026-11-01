extends RefCounted
class_name ArenaGeometry
## Shared solid geometry for generation, navigation and gameplay queries.

static func polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var result := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		result = result.expand(point)
	return result

static func rectangle_polygon(rectangle: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rectangle.position, Vector2(rectangle.end.x, rectangle.position.y), rectangle.end, Vector2(rectangle.position.x, rectangle.end.y)])

static func segment_distance(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
		return 0.0
	var a_to_cd := a.distance_to(Geometry2D.get_closest_point_to_segment(a, c, d))
	var b_to_cd := b.distance_to(Geometry2D.get_closest_point_to_segment(b, c, d))
	var c_to_ab := c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b))
	var d_to_ab := d.distance_to(Geometry2D.get_closest_point_to_segment(d, a, b))
	return minf(minf(a_to_cd, b_to_cd), minf(c_to_ab, d_to_ab))

static func point_distance(point: Vector2, polygon: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(point, polygon):
		return 0.0
	var result := INF
	for index in polygon.size():
		result = minf(result, point.distance_to(Geometry2D.get_closest_point_to_segment(point, polygon[index], polygon[(index + 1) % polygon.size()])))
	return result

static func polygon_distance(a: PackedVector2Array, b: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(a[0], b) or Geometry2D.is_point_in_polygon(b[0], a):
		return 0.0
	var result := INF
	for i in a.size():
		for j in b.size():
			result = minf(result, segment_distance(a[i], a[(i + 1) % a.size()], b[j], b[(j + 1) % b.size()]))
			if result <= 0.001:
				return 0.0
	return result

static func segment_blocked(from: Vector2, to: Vector2, polygon: PackedVector2Array, margin: float) -> bool:
	if Geometry2D.is_point_in_polygon(from, polygon) or Geometry2D.is_point_in_polygon(to, polygon):
		return true
	for index in polygon.size():
		if segment_distance(from, to, polygon[index], polygon[(index + 1) % polygon.size()]) <= margin + 0.001:
			return true
	return false

static func obstacles(layout: ArenaLayout) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = layout.obstacle_polygons.duplicate()
	for rectangle in layout.obstacle_rects:
		result.append(rectangle_polygon(rectangle))
	return result

static func is_open(layout: ArenaLayout, point: Vector2, clearance: float) -> bool:
	if not layout.bounds.grow(-clearance).has_point(point):
		return false
	for polygon in obstacles(layout):
		if polygon_bounds(polygon).grow(clearance).has_point(point) and point_distance(point, polygon) <= clearance:
			return false
	return true
