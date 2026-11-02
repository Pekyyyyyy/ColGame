extends ArenaGenerator
class_name CaveArenaGenerator
## Native migration of ColGameMapGenerate/linegen.mjs: irregular radial blobs,
## boundary snapping, growth from existing blobs, adaptive density and routes.
## Solid geometry and gameplay reservations intentionally change old seed output.

@export_category("岩块生成器")
## 岩块生成参数。展开可配置岩块形状、通道净空和验收条件。房主生成一次后同步整张地图，各客户端不单独随机生成。
@export var parameters: CaveGeneratorSettings = CaveGeneratorSettings.new()
var last_report: Dictionary = {}

func generate(context: ArenaGenerationContext) -> ArenaLayout:
	last_report = {"seed": context.seed, "attempts": 0, "accepted": false}
	if template == null or parameters == null or not parameters.is_valid():
		return null
	var base := template.duplicate(true) as ArenaLayout
	base.obstacle_rects.clear()
	base.obstacle_polygons.clear()
	if not context.settings.get("high_points", true):
		base.platforms.clear()
	if not context.settings.get("environment", true):
		base.traps.clear()
		base.monster_spawns.clear()
		base.monster_patrol_points.clear()
	if not base.validation_error(context.player_count).is_empty():
		return null
	var radius := context.navigation_radius
	last_report["passage"] = maxf(parameters.minimum_passage, ArenaGrid.minimum_passage(radius))
	var required := _required_points(base)
	var probes := [base.bounds.position + base.bounds.size * 0.25, base.bounds.position + base.bounds.size * 0.75]
	var reservations: Array[Vector3] = []
	for point in base.player_spawns:
		reservations.append(Vector3(point.x, point.y, maxf(parameters.spawn_clearance, radius + ArenaGrid.CELL_SIZE)))
	for point in required + probes:
		reservations.append(Vector3(point.x, point.y, radius + ArenaGrid.CELL_SIZE * 1.5))
	reservations.append(Vector3(base.bounds.get_center().x, base.bounds.get_center().y, parameters.center_clearance))
	var target := parameters.blob_min
	var started := Time.get_ticks_msec()
	for attempt in parameters.max_attempts:
		var rng := Mulberry32.new(context.seed + attempt * 0x9e3779b1)
		var layout := base.duplicate(true) as ArenaLayout
		var built := _build(rng, target, layout, reservations, radius)
		last_report.attempts = attempt + 1
		if not built:
			continue
		var grid := ArenaGrid.new(layout, radius)
		grid.flood(layout.player_spawns[0])
		var connected := grid.reached_count == grid.open_count
		for point in required:
			if not grid.is_reached(point):
				connected = false
				break
		if not connected:
			continue
		var openness := float(grid.reached_count) / grid.blocked.size()
		last_report["open"] = openness
		if openness < parameters.open_min:
			target = maxi(8, target - 1)
			continue
		if openness > parameters.open_max:
			target = mini(parameters.blob_max, target + 1)
			continue
		var routes := grid.route_count(probes[0], probes[1], parameters.minimum_routes)
		last_report["routes"] = routes
		if routes < parameters.minimum_routes:
			target = maxi(8, target - 1)
			continue
		last_report.merge({"accepted": true, "milliseconds": Time.get_ticks_msec() - started, "polygons": layout.obstacle_polygons.size()}, true)
		return layout
	last_report["milliseconds"] = Time.get_ticks_msec() - started
	# Never ship the original generator's unqualified 'best' or last candidate.
	return null

func _required_points(layout: ArenaLayout) -> Array[Vector2]:
	var points: Array[Vector2] = []
	points.append_array(layout.player_spawns)
	points.append_array(layout.monster_spawns)
	points.append_array(layout.monster_patrol_points)
	points.append_array(layout.traps)
	points.append(layout.bounds.get_center())
	for index in layout.platforms.size():
		points.append_array(layout.landing_positions(index, 0))
		for side in 2:
			points.append(layout.ladder_position(index, side))
	return points

func _build(rng: Mulberry32, target: int, layout: ArenaLayout, reservations: Array[Vector3], navigation_radius: float) -> bool:
	var placed: Array[Dictionary] = []
	var edge_hits: Array[int] = [0, 0, 0, 0]
	var scale := minf(layout.bounds.size.x, layout.bounds.size.y) / 1000.0
	for attempt in parameters.placement_attempts:
		if placed.size() >= target and not edge_hits.has(0):
			break
		var radius := rng.between(parameters.radius_min, parameters.radius_max) * scale
		var stretch := rng.between(parameters.stretch_min, parameters.stretch_max)
		var rotation := rng.next() * PI
		var center := Vector2.ZERO
		var merged := not placed.is_empty() and rng.next() < parameters.merge_probability
		if merged:
			var parent: Dictionary = placed[rng.index(placed.size())]
			var outline: PackedVector2Array = parent.polygon
			var edge := rng.index(outline.size())
			var point := outline[edge].lerp(outline[(edge + 1) % outline.size()], rng.next())
			center = point + (point - Vector2(parent.center)).normalized() * radius * (1.0 - rng.between(parameters.overlap_min, parameters.overlap_max))
		else:
			var available := layout.bounds.grow(-radius * stretch)
			if available.size.x <= 0 or available.size.y <= 0:
				continue
			center = Vector2(rng.between(available.position.x, available.end.x), rng.between(available.position.y, available.end.y))
		var polygon := _make_blob(rng, center, radius, rotation, stretch)
		var box := ArenaGeometry.polygon_bounds(polygon)
		if not merged:
			var missing: Array[int] = []
			for side in 4:
				if edge_hits[side] == 0:
					missing.append(side)
			var snap := -1
			if not missing.is_empty() and target - placed.size() <= missing.size():
				snap = missing[rng.index(missing.size())]
			elif rng.next() < parameters.edge_snap:
				snap = rng.index(4)
			if snap >= 0:
				var shift := Vector2.ZERO
				if snap == 0: shift.x = layout.bounds.position.x - box.position.x
				elif snap == 1: shift.x = layout.bounds.end.x - box.end.x
				elif snap == 2: shift.y = layout.bounds.position.y - box.position.y
				else: shift.y = layout.bounds.end.y - box.end.y
				for index in polygon.size():
					polygon[index] += shift
				center += shift
				box = ArenaGeometry.polygon_bounds(polygon)
		if not _can_place(polygon, box, layout, placed, reservations, navigation_radius):
			continue
		placed.append({"polygon": polygon, "box": box, "center": center})
		layout.obstacle_polygons.append(polygon)
		if box.position.x <= layout.bounds.position.x + 0.1: edge_hits[0] += 1
		if box.end.x >= layout.bounds.end.x - 0.1: edge_hits[1] += 1
		if box.position.y <= layout.bounds.position.y + 0.1: edge_hits[2] += 1
		if box.end.y >= layout.bounds.end.y - 0.1: edge_hits[3] += 1
	return placed.size() >= target and not edge_hits.has(0)

func _make_blob(rng: Mulberry32, center: Vector2, radius: float, rotation: float, stretch: float) -> PackedVector2Array:
	var count := parameters.vertices_min + rng.index(parameters.vertices_max - parameters.vertices_min + 1)
	var phase := rng.next() * TAU
	var points := PackedVector2Array()
	for index in count:
		var angle := float(index) / count * TAU + (rng.next() - 0.5) * (PI / count) * parameters.vertex_jitter
		var length := radius * (0.76 + 0.2 * sin(angle * 3.0 + phase) + (rng.next() - 0.5) * 0.14)
		points.append(center + Vector2(cos(angle) * length * stretch, sin(angle) * length).rotated(rotation))
	return points

func _can_place(polygon: PackedVector2Array, box: Rect2, layout: ArenaLayout, placed: Array[Dictionary], reservations: Array[Vector3], navigation_radius: float) -> bool:
	if not layout.bounds.grow(0.01).encloses(box):
		return false
	for reservation in reservations:
		var point := Vector2(reservation.x, reservation.y)
		if box.grow(reservation.z).has_point(point) and ArenaGeometry.point_distance(point, polygon) <= reservation.z:
			return false
	for platform in layout.platforms:
		# Includes ground ladder approaches, all landing offsets and trap-safe exits.
		var reserved := platform.grow(56.0)
		if box.intersects(reserved) and ArenaGeometry.polygon_distance(polygon, ArenaGeometry.rectangle_polygon(reserved)) <= 0.001:
			return false
	var passage := maxf(parameters.minimum_passage, ArenaGrid.minimum_passage(navigation_radius))
	for other in placed:
		# Broad-phase expansion is essential: disjoint AABBs can still be too close.
		if not box.grow(passage).intersects(other.box):
			continue
		var distance := ArenaGeometry.polygon_distance(polygon, other.polygon)
		# Joined rock masses are solid. Every positive opening must fit a body
		# and the shared navigation grid; tiny decorative gaps are not passages.
		if distance > 0.001 and distance < passage:
			return false
	for gap in [box.position.x - layout.bounds.position.x, layout.bounds.end.x - box.end.x, box.position.y - layout.bounds.position.y, layout.bounds.end.y - box.end.y]:
		if gap > 0.01 and gap < passage:
			return false
	return true
