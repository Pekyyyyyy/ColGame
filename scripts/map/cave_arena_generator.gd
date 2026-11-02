extends ArenaGenerator
class_name CaveArenaGenerator
## Native migration of ColGameMapGenerate/linegen.mjs: irregular radial blobs,
## convex hulls, boundary snapping, edge backfill, growth from existing blobs,
## adaptive density/routes and deterministic corridor repair.
## Gameplay reservations intentionally change the source generator's seed output.

const EDGE_FILL_ATTEMPTS := 200
const CORRIDOR_REPAIR_CELLS := 2.0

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
	if parameters.minimum_passage <= radius * 2.0:
		return null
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
	var last_layout: ArenaLayout = null
	var best_over: ArenaLayout = null
	var best_over_routes := 0
	var best_over_open := INF
	var connected_trials := 0
	var maximum_routes := 0
	var trial_open_min := INF
	var trial_open_max := 0.0
	for attempt in parameters.max_attempts:
		var rng := Mulberry32.new(context.seed + attempt * 0x9e3779b1)
		var layout := base.duplicate(true) as ArenaLayout
		var built := _build(rng, target, layout, reservations, radius)
		last_report.attempts = attempt + 1
		last_report["placed"] = layout.obstacle_polygons.size()
		if not layout.obstacle_polygons.is_empty():
			last_layout = layout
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
		connected_trials += 1
		var openness := float(grid.reached_count) / grid.blocked.size()
		trial_open_min = minf(trial_open_min, openness)
		trial_open_max = maxf(trial_open_max, openness)
		last_report["open"] = openness
		if openness < parameters.open_min:
			target = maxi(8, target - 1)
			continue
		var over_limit := parameters.open_max + parameters.open_tolerance
		if openness > over_limit:
			target = mini(parameters.blob_max, target + 1)
			continue
		var routes := grid.route_count(probes[0], probes[1], parameters.minimum_routes)
		maximum_routes = maxi(maximum_routes, routes)
		last_report["routes"] = routes
		if routes < parameters.minimum_routes:
			target = maxi(8, target - 1)
			continue
		if openness > parameters.open_max:
			# Like linegen.mjs, slightly over-limit openness is a fallback only.
			if routes > best_over_routes or (routes == best_over_routes and openness < best_over_open):
				best_over = layout
				best_over_routes = routes
				best_over_open = openness
			target = mini(parameters.blob_max, target + 1)
			continue
		return _accept(layout, started, false)
	last_report["milliseconds"] = Time.get_ticks_msec() - started
	last_report["connected_trials"] = connected_trials
	last_report["maximum_routes"] = maximum_routes
	last_report["trial_open_min"] = trial_open_min if connected_trials > 0 else 0.0
	last_report["trial_open_max"] = trial_open_max
	if best_over:
		last_report["open"] = best_over_open
		last_report["routes"] = best_over_routes
		return _accept(best_over, started, false)
	var repaired := _repair_corridors(last_layout if last_layout else base, radius)
	if repaired == null:
		return null
	return _accept(repaired, started, true)

func _accept(layout: ArenaLayout, started: int, repaired: bool) -> ArenaLayout:
	last_report.merge({
		"accepted": true,
		"repaired": repaired,
		"milliseconds": Time.get_ticks_msec() - started,
		"polygons": layout.obstacle_polygons.size(),
	}, true)
	return layout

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
		if placed.size() >= target:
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
	_fill_missing_edges(rng, layout, placed, reservations, navigation_radius, edge_hits)
	return placed.size() >= target and not edge_hits.has(0)

func _make_blob(rng: Mulberry32, center: Vector2, radius: float, rotation: float, stretch: float) -> PackedVector2Array:
	var count := parameters.vertices_min + rng.index(parameters.vertices_max - parameters.vertices_min + 1)
	var phase := rng.next() * TAU
	var points := PackedVector2Array()
	for index in count:
		var angle := float(index) / count * TAU + (rng.next() - 0.5) * (PI / count) * parameters.vertex_jitter
		var length := radius * (0.76 + 0.2 * sin(angle * 3.0 + phase) + (rng.next() - 0.5) * 0.14)
		points.append(center + Vector2(cos(angle) * length * stretch, sin(angle) * length).rotated(rotation))
	return _convex_hull(points)

func _convex_hull(points: PackedVector2Array) -> PackedVector2Array:
	var sorted: Array[Vector2] = []
	for point in points:
		sorted.append(point)
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.x < b.x or (is_equal_approx(a.x, b.x) and a.y < b.y))
	if sorted.size() <= 3:
		return PackedVector2Array(sorted)
	var lower: Array[Vector2] = []
	for point in sorted:
		while lower.size() >= 2 and _cross(lower[-2], lower[-1], point) <= 0.0:
			lower.pop_back()
		lower.append(point)
	var upper: Array[Vector2] = []
	for index in range(sorted.size() - 1, -1, -1):
		var point := sorted[index]
		while upper.size() >= 2 and _cross(upper[-2], upper[-1], point) <= 0.0:
			upper.pop_back()
		upper.append(point)
	lower.pop_back()
	upper.pop_back()
	var hull: Array[Vector2] = []
	hull.append_array(lower)
	hull.append_array(upper)
	return PackedVector2Array(hull if hull.size() >= 3 else sorted)

static func _cross(origin: Vector2, a: Vector2, b: Vector2) -> float:
	return (a.x - origin.x) * (b.y - origin.y) - (a.y - origin.y) * (b.x - origin.x)

func _fill_missing_edges(rng: Mulberry32, layout: ArenaLayout, placed: Array[Dictionary], reservations: Array[Vector3], navigation_radius: float, edge_hits: Array[int]) -> void:
	var scale := minf(layout.bounds.size.x, layout.bounds.size.y) / 1000.0
	for side in 4:
		if edge_hits[side] > 0:
			continue
		for attempt in EDGE_FILL_ATTEMPTS:
			var radius := rng.between(parameters.radius_min, parameters.radius_max) * scale
			var stretch := rng.between(parameters.stretch_min, parameters.stretch_max)
			var rotation := rng.next() * PI
			var available := layout.bounds.grow(-radius * stretch)
			if available.size.x <= 0 or available.size.y <= 0:
				continue
			var center := Vector2(
				rng.between(available.position.x, available.end.x),
				rng.between(available.position.y, available.end.y)
			)
			var polygon := _make_blob(rng, center, radius, rotation, stretch)
			var box := ArenaGeometry.polygon_bounds(polygon)
			var shift := Vector2.ZERO
			if side == 0: shift.x = layout.bounds.position.x - box.position.x
			elif side == 1: shift.x = layout.bounds.end.x - box.end.x
			elif side == 2: shift.y = layout.bounds.position.y - box.position.y
			else: shift.y = layout.bounds.end.y - box.end.y
			for index in polygon.size():
				polygon[index] += shift
			center += shift
			box = ArenaGeometry.polygon_bounds(polygon)
			if not _can_place(polygon, box, layout, placed, reservations, navigation_radius):
				continue
			placed.append({"polygon": polygon, "box": box, "center": center})
			layout.obstacle_polygons.append(polygon)
			edge_hits[side] += 1
			break

func _repair_corridors(source: ArenaLayout, radius: float) -> ArenaLayout:
	var layout := source.duplicate(true) as ArenaLayout
	var center := layout.bounds.get_center()
	var clearance := radius + ArenaGrid.CELL_SIZE * CORRIDOR_REPAIR_CELLS
	var kept: Array[PackedVector2Array] = []
	for polygon in layout.obstacle_polygons:
		var remove := ArenaGeometry.polygon_bounds(polygon).has_point(center)
		if not remove:
			for spawn in layout.player_spawns:
				for index in polygon.size():
					if ArenaGeometry.segment_distance(spawn, center, polygon[index], polygon[(index + 1) % polygon.size()]) < clearance:
						remove = true
						break
				if remove:
					break
		if not remove:
			kept.append(polygon)
	layout.obstacle_polygons.assign(kept)
	var required := _required_points(layout)
	var grid := ArenaGrid.new(layout, radius)
	grid.flood(layout.player_spawns[0])
	for point in required:
		if not grid.is_reached(point):
			# Last-resort parity with the source generator: never return a split map.
			layout.obstacle_polygons.clear()
			grid = ArenaGrid.new(layout, radius)
			grid.flood(layout.player_spawns[0])
			break
	last_report["open"] = float(grid.reached_count) / grid.blocked.size()
	last_report["routes"] = grid.route_count(
		layout.bounds.position + layout.bounds.size * 0.25,
		layout.bounds.position + layout.bounds.size * 0.75,
		parameters.minimum_routes
	)
	for point in required:
		if not grid.is_reached(point):
			return null
	return layout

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
		if distance > navigation_radius * 2.0 and distance < passage:
			return false
	for gap in [box.position.x - layout.bounds.position.x, layout.bounds.end.x - box.end.x, box.position.y - layout.bounds.position.y, layout.bounds.end.y - box.end.y]:
		if gap > navigation_radius * 2.0 and gap < passage:
			return false
	return true
