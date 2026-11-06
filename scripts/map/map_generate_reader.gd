extends RefCounted
## Converts a shipped MapGenerate v1 drawing to the same layout the host already sends.
const WORLD_SIZE := 1152.0

static func read(path: String) -> ArenaLayout:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return null
	var source = JSON.parse_string(file.get_as_text())
	if not source is Dictionary or source.get("app") != "paopaotang-map-editor" or source.get("version") != 1:
		return null
	for field in ["spawns", "obstacles", "platforms"]:
		if not source.get(field) is Array:
			return null
	var size := float(source.get("size", 0))
	if size <= 0 or not is_finite(size):
		return null
	var layout := ArenaLayout.new()
	layout.resource_name = str(source.get("name", path.get_file().get_basename()))
	var scale := WORLD_SIZE / size
	layout.camera_shadows = source.get("obstaclesBlockCamera", false)
	if not source.get("cameras", []) is Array:
		return null
	for camera in source.get("cameras", []):
		if not camera is Dictionary or not camera.has_all(["x", "y"]):
			return null
		var point := _point([camera.x, camera.y])
		var radius := float(camera.get("r", source.get("cameraRadius", 300)))
		layout.spectator_cameras.append(Vector3(point.x, point.y, radius) * scale)
	var boundary := ArenaGeometry.rectangle_polygon(layout.bounds)
	for obstacle in source.get("obstacles", []):
		if not obstacle is Dictionary or obstacle.get("kind") not in ["low", "high"] or not obstacle.get("points") is Array:
			return null
		var polygon := PackedVector2Array()
		for pair in obstacle.get("points", []):
			var point := _point(pair) * scale
			if not point.is_finite():
				return null
			polygon.append(point)
		if polygon.size() < 3 or Geometry2D.triangulate_polygon(polygon).is_empty():
			return null
		var flags := ArenaLayout.ObstacleKind.LOW if obstacle.kind == "low" else ArenaLayout.ObstacleKind.HIGH
		if obstacle.get("blocksSight", false):
			flags |= ArenaLayout.BLOCKS_SIGHT
		for clipped in Geometry2D.intersect_polygons(polygon, boundary):
			layout.obstacle_polygons.append(clipped)
			layout.obstacle_flags.append(flags)
	for pad in source.get("platforms", []):
		if not pad is Dictionary or not pad.has_all(["x", "y", "size"]) or float(pad["size"]) <= 0:
			return null
		var extent := Vector2.ONE * float(pad["size"]) * scale
		var center := Vector2(pad.x, pad.y) * scale
		layout.platforms.append(Rect2(center - extent * 0.5, extent))
	for pair in source.get("spawns", []):
		var point := _point(pair) * scale
		if not point.is_finite():
			return null
		layout.player_spawns.append(point)
	if layout.player_spawns.is_empty() or not layout.validation_error(layout.player_spawns.size()).is_empty():
		return null
	# The editor supplies four starting positions and no environment markers.
	# Complete those slots once from the connected floor, before room options are applied.
	if not _fit_platforms(layout):
		return null
	var grid := ArenaGrid.new(layout, 14.0)
	grid.flood(layout.player_spawns[0])
	for spawn in layout.player_spawns:
		if not grid.is_reached(spawn):
			return null
	var reserved: Array[Vector2] = layout.player_spawns.duplicate()
	if not grid.is_reached(layout.center):
		var open_center: Array[Vector2] = []
		if not _append_marker(open_center, grid, reserved, Vector2(0.5, 0.5)):
			return null
		layout.center_offset = open_center[0] - layout.bounds.get_center()
	for index in layout.platforms.size():
		for side in 2:
			reserved.append(layout.ladder_position(index, side))
	for uv in [Vector2(.5,.08), Vector2(.92,.5), Vector2(.5,.92), Vector2(.08,.5),
			Vector2(.25,.25), Vector2(.75,.25), Vector2(.75,.75)]:
		if layout.player_spawns.size() >= 8:
			break
		if not _append_marker(layout.player_spawns, grid, reserved, uv):
			return null
	for uv in [Vector2(.28,.4), Vector2(.72,.6)]:
		if not _append_marker(layout.monster_spawns, grid, reserved, uv):
			return null
	for uv in [Vector2(.35,.35), Vector2(.65,.35), Vector2(.65,.65), Vector2(.35,.65)]:
		if not _append_marker(layout.monster_patrol_points, grid, reserved, uv):
			return null
	for uv in [Vector2(.32,.5), Vector2(.68,.5), Vector2(.5,.28), Vector2(.5,.72)]:
		if not _append_marker(layout.traps, grid, reserved, uv):
			return null
	return layout

static func _fit_platforms(layout: ArenaLayout) -> bool:
	var floor_grid := ArenaGrid.new(layout, 14.0, false)
	floor_grid.flood(layout.player_spawns[0])
	for index in layout.platforms.size():
		var authored := layout.platforms[index]
		var best := Rect2()
		var distance := INF
		for x in range(-12, 13):
			for y in range(-12, 13):
				var offset := Vector2(x, y) * 8.0
				if offset.length_squared() >= distance:
					continue
				var candidate := Rect2(authored.position + offset, authored.size)
				layout.platforms[index] = candidate
				if not layout.bounds.encloses(candidate) or not floor_grid.is_reached(candidate.get_center()):
					continue
				var overlaps := false
				for other in layout.platforms.size():
					if other != index and candidate.intersects(layout.platforms[other]):
						overlaps = true
						break
				if overlaps:
					continue
				var points := layout.landing_positions(index, 0)
				points.append(layout.ladder_position(index, 0))
				points.append(layout.ladder_position(index, 1))
				if not points.all(floor_grid.is_reached):
					continue
				var footprint := ArenaGeometry.rectangle_polygon(candidate)
				if layout.obstacle_polygons.any(func(poly): return ArenaGeometry.polygon_distance(footprint, poly) < 1):
					continue
				best = candidate
				distance = offset.length_squared()
		if best.size.is_zero_approx():
			return false
		layout.platforms[index] = best
	return true

static func _point(pair: Variant) -> Vector2:
	if not pair is Array or pair.size() != 2 or typeof(pair[0]) not in [TYPE_FLOAT, TYPE_INT] or typeof(pair[1]) not in [TYPE_FLOAT, TYPE_INT]:
		return Vector2.INF
	return Vector2(pair[0], pair[1])

static func _append_marker(points: Array[Vector2], grid: ArenaGrid, reserved: Array[Vector2], uv: Vector2) -> bool:
	var target := grid.bounds.position + grid.bounds.size * uv
	var best := Vector2.INF
	var distance := INF
	for i in grid.reached.size():
		if not grid.reached[i]:
			continue
		var p := grid.position_at(i)
		var d := p.distance_squared_to(target)
		if d < distance and not reserved.any(func(other): return p.distance_squared_to(other) < 48.0 * 48.0):
			best = p
			distance = d
	if not best.is_finite():
		return false
	points.append(best)
	reserved.append(best)
	return true
