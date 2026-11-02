extends Node2D
## Native generator acceptance and the physical consumers of polygon layouts.

const EchoPulse = preload("res://scripts/presentation/echo_pulse.gd")

func _ready() -> void:
	_check_geometry()
	var generator: CaveArenaGenerator = load("res://resources/maps/default_generator.tres").duplicate(true)
	var hashes: Dictionary = {}
	for seed_value in [20261030, 107919, 11111, 1, 2, 3, 4, 5]:
		var context := ArenaGenerationContext.new(seed_value, 1, 8, Session.DEFAULT_SETTINGS)
		var layout := generator.generate(context)
		print("PCG sample ", JSON.stringify(generator.last_report))
		assert(layout != null, "Native generator exhausted retries")
		assert(layout.validation_error(8).is_empty())
		assert(not layout.obstacle_polygons.is_empty() and layout.obstacle_rects.is_empty())
		var grid := ArenaGrid.new(layout, context.navigation_radius)
		grid.flood(layout.player_spawns[0])
		assert(grid.reached_count == grid.open_count, "Navigable pocket disconnected from the arena")
		_check_passage_widths(layout, generator.last_report.passage)
		for point in generator._required_points(layout):
			assert(ArenaGeometry.is_open(layout, point, context.navigation_radius), "Gameplay marker inside solid geometry")
			assert(grid.is_reached(point), "Gameplay marker unreachable")
		var decoded := ArenaLayout.from_data(bytes_to_var(var_to_bytes(layout.to_data())))
		assert(decoded.fingerprint() == layout.fingerprint(), "Polygon payload changed in transit")
		hashes[seed_value] = layout.fingerprint()
	var repeated := generator.generate(ArenaGenerationContext.new(20261030, 2, 8, Session.DEFAULT_SETTINGS))
	assert(repeated.fingerprint() == hashes[20261030], "Fixed seed was not reproducible")
	assert(hashes[1] != hashes[2], "Different seeds generated the same map")
	await _preview(repeated)
	await _check_generated_traversal(repeated, generator._required_points(repeated))
	var sample_count := 32
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--samples="):
			sample_count = int(argument.get_slice("=", 1))
	var maximum_ms := 0
	var maximum_attempts := 0
	for index in sample_count:
		var settings := {"environment": index % 2 == 0, "high_points": index % 4 < 2}
		var context := ArenaGenerationContext.new(100000 + index * 7919, 1, 8, settings)
		var layout := generator.generate(context)
		assert(layout != null, "Seed sweep failed: " + str(generator.last_report))
		var grid := ArenaGrid.new(layout, context.navigation_radius)
		grid.flood(layout.player_spawns[0])
		assert(grid.reached_count == grid.open_count, "Seed sweep produced an isolated navigable pocket")
		_check_passage_widths(layout, generator.last_report.passage)
		for point in generator._required_points(layout):
			assert(grid.is_reached(point) and ArenaGeometry.is_open(layout, point, context.navigation_radius))
		maximum_ms = maxi(maximum_ms, generator.last_report.milliseconds)
		maximum_attempts = maxi(maximum_attempts, generator.last_report.attempts)
	print("PCG SWEEP: %d seeds, 4 environment/platform combinations, max %d ms / %d attempts" % [sample_count, maximum_ms, maximum_attempts])
	var disabled := generator.generate(ArenaGenerationContext.new(20261030, 1, 4, {"environment": false, "high_points": false}))
	assert(disabled != null and disabled.platforms.is_empty() and disabled.monster_spawns.is_empty() and disabled.traps.is_empty())
	generator.parameters.open_min = 0.0
	generator.parameters.open_max = 0.0
	generator.parameters.max_attempts = 1
	var repaired := generator.generate(ArenaGenerationContext.new(1, 1, 8, Session.DEFAULT_SETTINGS))
	assert(repaired != null and generator.last_report.repaired, "Deterministic corridor repair was not exercised")
	await _check_polygon_runtime()
	print("PCG PASS: deterministic seeds, eight reachable spawns, gameplay reservations, corridor repair, wire data, solid collision, occlusion, navigation, echoes, CCD and space replay")
	get_tree().quit()

func _check_geometry() -> void:
	var reference := {0: [1144304738, 1416247, 958946056, 627933444], 1: [2693262067, 11749833, 2265367787, 4213581821], 20261030: [3777720373, 3111453207, 1554062332, 2197460488], 4294967295: [3850105811, 813802916, 3073704848, 4054706436]}
	for seed_value in reference:
		var rng := Mulberry32.new(seed_value)
		for expected in reference[seed_value]:
			assert(int(rng.next() * 4294967296.0) == expected, "Mulberry32 diverged from the JS uint32 reference")
	assert(ArenaGeometry.segment_distance(Vector2.ZERO, Vector2(100, 100), Vector2(0, 100), Vector2(100, 0)) == 0)
	var a := ArenaGeometry.rectangle_polygon(Rect2(200, 200, 10, 100))
	var b := ArenaGeometry.rectangle_polygon(Rect2(240, 200, 10, 100))
	assert(is_equal_approx(ArenaGeometry.polygon_distance(a, b), 30.0), "Disjoint AABBs hid a narrow gap")
	var generator := CaveArenaGenerator.new()
	var placed: Array[Dictionary] = [{"polygon": a, "box": ArenaGeometry.polygon_bounds(a)}]
	assert(not generator._can_place(b, ArenaGeometry.polygon_bounds(b), ArenaLayout.new(), placed, [], 11.2))
	# A five-unit visual gap used to be allowed because it was narrower than a
	# player's diameter. Boundary gaps must obey the same positive-width rule.
	var tiny := ArenaGeometry.rectangle_polygon(Rect2(215, 200, 10, 100))
	assert(not generator._can_place(tiny, ArenaGeometry.polygon_bounds(tiny), ArenaLayout.new(), placed, [], 11.2), "Impassable decorative gap was accepted")
	var edge_gap := ArenaGeometry.rectangle_polygon(Rect2(5, 200, 20, 100))
	assert(not generator._can_place(edge_gap, ArenaGeometry.polygon_bounds(edge_gap), ArenaLayout.new(), [], [], 11.2), "Impassable boundary gap was accepted")
	var joined := ArenaGeometry.rectangle_polygon(Rect2(205, 200, 10, 100))
	assert(generator._can_place(joined, ArenaGeometry.polygon_bounds(joined), ArenaLayout.new(), placed, [], 11.2), "Solid merged rocks were incorrectly rejected")
	var wide := ArenaGeometry.rectangle_polygon(Rect2(282, 200, 10, 100))
	assert(generator._can_place(wide, ArenaGeometry.polygon_bounds(wide), ArenaLayout.new(), placed, [], 11.2), "A full-width passage was rejected")
	var enclosed: Array[Vector3] = [Vector3(245, 250, 2)]
	assert(not generator._can_place(b, ArenaGeometry.polygon_bounds(b), ArenaLayout.new(), [], enclosed, 11.2), "Solid obstacle enclosed a reserved point")

func _check_passage_widths(layout: ArenaLayout, width: float) -> void:
	for index in layout.obstacle_polygons.size():
		var polygon := layout.obstacle_polygons[index]
		var box := ArenaGeometry.polygon_bounds(polygon)
		for gap in [box.position.x - layout.bounds.position.x, layout.bounds.end.x - box.end.x, box.position.y - layout.bounds.position.y, layout.bounds.end.y - box.end.y]:
			assert(gap <= 0.01 or gap >= width - 0.01, "Rock-to-boundary passage is too narrow")
		for other in range(index):
			var distance := ArenaGeometry.polygon_distance(polygon, layout.obstacle_polygons[other])
			assert(distance <= 0.001 or distance >= width - 0.01, "Rock-to-rock passage is too narrow")

func _check_polygon_runtime() -> void:
	var layout := ArenaLayout.new()
	layout.player_spawns = [Vector2(300, 500), Vector2(700, 500)]
	# Sloped left face, concave right notch: test real geometry, not its AABB.
	layout.obstacle_polygons = [PackedVector2Array([Vector2(440, 400), Vector2(560, 400), Vector2(520, 500), Vector2(560, 600), Vector2(400, 600)])]
	var game := ColGameMatch.new()
	game.rules = GameRules.new()
	game.rules.environment_enabled = false
	add_child(game)
	game.build([1, -1], 1, false, layout)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := game.get_world_2d().space
	RapierPhysicsServer2D.space_step(space, 1.0 / 60.0)
	RapierPhysicsServer2D.space_flush_queries(space)
	var state := game.get_world_2d().direct_space_state
	var hit := state.intersect_ray(PhysicsRayQueryParameters2D.create(Vector2(300, 500), Vector2(600, 500), 1))
	assert(not hit.is_empty() and hit.position.distance_to(Vector2(420, 500)) < 0.1, "Polygon collision became a bounding rectangle")
	assert(absf(hit.normal.y) > 0.1, "Slope lost its collision normal")
	var rock := hit.collider as StaticBody2D
	assert(rock.get_child(0) is CollisionPolygon2D and rock.get_child(1) is LightOccluder2D)
	assert(not game.arena.has_clear_path(Vector2(300, 500), Vector2(700, 500)))
	assert(game.arena.has_clear_path(Vector2(550, 480), Vector2(550, 520)), "Concave notch filled by bounding-box LOS")
	assert(not game.arena.has_clear_path(Vector2(550, 480), Vector2(550, 520), 30), "LOS margin ignored polygon edges")
	var path := game.arena.find_path(Vector2(300, 500), Vector2(700, 500))
	assert(path.size() > 2)
	# Compare the bounded nearest-cell search to the former exhaustive oracle.
	for destination in [Vector2(470, 480), Vector2(500, 400), Vector2(0, 0), Vector2(-40, 600), Vector2(1200, 1200)]:
		var expected := Vector2i.ZERO
		var distance := INF
		for x in game.arena._navigation.region.size.x:
			for y in game.arena._navigation.region.size.y:
				var cell := Vector2i(x, y)
				if not game.arena._navigation.is_point_solid(cell):
					var candidate: float = destination.distance_squared_to(game.arena._navigation.get_point_position(cell))
					if candidate < distance:
						distance = candidate
						expected = cell
		assert(game.arena._nearest_open_cell(destination) == expected, "Bounded cell search changed the nearest destination")
	for index in range(1, path.size()):
		assert(game.arena.has_clear_path(path[index - 1], path[index], game.rules.body_radius), "Navigation crossed solid geometry")
	var echo: Array = EchoPulse.trace_path(state, Vector2(300, 500), Vector2.RIGHT, 350, 2, [])
	assert(echo.size() >= 2 and echo[0].to.distance_to(Vector2(420, 500)) < 0.1)
	assert(absf((echo[1].to - echo[1].from).normalized().y) > 0.1, "Echo ignored the angled wall")
	var actor := game.actors[0]
	var manager := StateManager2D.new()
	manager.root_node = game
	game.add_child(manager)
	var snapshot: Variant = manager.export_state(space, "RustBincode")
	var first := _replay_polygon_contact(actor, space)
	assert(first[0].x < 430, "Fast body tunneled through solid polygon")
	manager.import_state(space, snapshot)
	var replayed := _replay_polygon_contact(actor, space)
	for index in first.size():
		assert(first[index].distance_to(replayed[index]) < 0.001, "Polygon contact diverged after full-space restore")
	layout.obstacle_polygons[0][0] = Vector2.ZERO
	assert(game.arena.layout.obstacle_polygons[0][0] == Vector2(440, 400), "Caller mutated live polygon")
	remove_child(game)
	game.queue_free()
	await get_tree().process_frame

func _replay_polygon_contact(actor: PlayerActor, space: RID) -> PackedVector2Array:
	var result := PackedVector2Array()
	actor.direct_state.linear_velocity = Vector2(12000, 0)
	for tick in 60:
		if tick == 20:
			actor.apply_central_impulse(Vector2(100, 150))
		RapierPhysicsServer2D.space_step(space, 1.0 / 60.0)
		RapierPhysicsServer2D.space_flush_queries(space)
		result.append(actor.direct_state.transform.origin)
		result.append(actor.direct_state.linear_velocity)
	return result

func _check_generated_traversal(layout: ArenaLayout, destinations: Array[Vector2]) -> void:
	var arena := ColGameArena.new()
	arena.configure(layout, true)
	add_child(arena)
	arena.prepare_navigation(14.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_2d().direct_space_state
	var shape := CircleShape2D.new()
	shape.radius = GameRules.new().body_radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = 1 | ColGameArena.PLATFORM_BODY_LAYER
	var segments := 0
	for destination in destinations:
		var path := arena.find_path(layout.player_spawns[0], destination)
		assert(not path.is_empty())
		path.push_back(destination)
		var previous := layout.player_spawns[0]
		for point in path:
			query.transform = Transform2D(0, previous)
			query.motion = Vector2.ZERO
			assert(space.intersect_shape(query).is_empty(), "Generated route starts inside physical geometry")
			query.motion = point - previous
			var fractions := space.cast_motion(query)
			assert(fractions[0] >= 0.999, "Player circle cannot traverse the generated navigation route")
			previous = point
			segments += 1
	print("PCG PHYSICAL ROUTES: ", destinations.size(), " destinations, ", segments, " swept-circle segments")
	arena.free()
	await get_tree().process_frame

func _preview(layout: ArenaLayout) -> void:
	if not "--screenshot" in OS.get_cmdline_user_args():
		return
	var arena := ColGameArena.new()
	arena.configure(layout, true)
	add_child(arena)
	var camera := Camera2D.new()
	camera.position = layout.bounds.get_center()
	camera.zoom = Vector2.ONE * 0.56
	arena.add_child(camera)
	var markers := Node2D.new()
	markers.draw.connect(func():
		for point in layout.player_spawns:
			markers.draw_circle(point, 14, Color.CYAN)
		for point in layout.monster_spawns:
			markers.draw_circle(point, 14, Color.SALMON)
		for point in layout.traps:
			markers.draw_rect(Rect2(point - Vector2.ONE * 19.2, Vector2.ONE * 38.4), Color.GOLD, false, 3))
	arena.add_child(markers)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/pcg-overview.png")
	remove_child(arena)
	arena.queue_free()
	await get_tree().process_frame
