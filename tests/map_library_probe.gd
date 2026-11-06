extends Node2D

const LIBRARY_PATH := "res://resources/maps/map_library_generator.tres"
const REPORT_PATH := "res://build/map-library-probe.json"


func _ready() -> void:
	assert(Session.map_generator.resource_path == LIBRARY_PATH, "Session does not default to the candidate library")
	var main_script := load("res://scripts/main.gd")
	var main: Node = main_script.new()
	assert(main.map_generator.resource_path == LIBRARY_PATH, "Main does not default to the candidate library")
	main.free()
	var library = load(LIBRARY_PATH)
	assert(library != null, "Map library resource failed to load")
	var map_count: int = library.map_paths.size()
	assert(map_count >= 2 and library.labels.size() == map_count, "Map library must include the updated pool")
	for index in map_count:
		var path: String = library.map_paths[index]
		var source: ArenaLayout = library.layout_at(index)
		assert(source != null, "Candidate failed to load: " + path)
		assert(source.validation_error(8).is_empty(), "Candidate is invalid for eight players: " + path)
		assert(source.camera_count() == 3 and ArenaLayout.from_data(source.to_data()).spectator_cameras == source.spectator_cameras)
		if path.ends_with("manual-01.json"):
			assert(source.camera_at(0).is_equal_approx(Vector3(361, 183, 300) * 1.152) and source.camera_at(2).is_equal_approx(Vector3(260, 731, 300) * 1.152) and not source.camera_shadows)
			var old := source.to_data()
			old.version = 3
			old.erase("spectator_cameras")
			old.erase("camera_shadows")
			var legacy := ArenaLayout.from_data(old)
			assert(legacy.camera_count() == 1 and Vector2(legacy.camera_at(0).x, legacy.camera_at(0).y) == legacy.center)
			assert(source.obstacle_polygons.size() == 22 and source.obstacle_flags.count(ArenaLayout.ObstacleKind.LOW) == 9 and source.obstacle_flags.count(ArenaLayout.ObstacleKind.HIGH) == 13, "Editor geometry or terrain classification changed")
			assert(source.platforms.size() == 2 and source.player_spawns.size() == 8, "Editor gameplay markers were not completed")
			assert(ArenaLayout.from_data(source.to_data()).fingerprint() == source.fingerprint(), "Editor map lost terrain in transit")
		var grid := ArenaGrid.new(source, 14.0)
		grid.flood(source.player_spawns[0])
		for point in _required_points(source):
			assert(grid.is_reached(point), "Candidate has an unreachable gameplay point: " + path)

	var selected: Dictionary = {}
	var previous := -1
	for index in 80:
		var context := ArenaGenerationContext.new(9000 + index, index + 2, 8, Session.DEFAULT_SETTINGS)
		var layout: ArenaLayout = library.generate(context)
		assert(layout != null and library.last_report.accepted, "Library selection failed")
		assert(layout.validation_error(8).is_empty())
		var map_index := int(library.last_report.map_index)
		selected[map_index] = true
		if previous >= 0 and map_count > 1:
			assert(map_index != previous, "Map library repeated on consecutive rounds")
		previous = map_index
	assert(selected.size() == map_count, "Random selection did not exercise every candidate")

	var disabled: ArenaLayout = library.generate(ArenaGenerationContext.new(77, 90, 4, {
		"environment": false,
		"high_points": false,
	}))
	assert(disabled != null and disabled.platforms.is_empty(), "High-point rule was not applied")
	assert(disabled.traps.is_empty() and disabled.monster_spawns.is_empty(), "Environment rule was not applied")

	var report := {
		"passed": true,
		"map_count": library.map_paths.size(),
		"selected_indices": selected.keys(),
		"library": LIBRARY_PATH,
	}
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "  ", true))
	print("MAP LIBRARY PASS: valid candidates, complete selection coverage, room settings applied")
	get_tree().quit()

func _required_points(layout: ArenaLayout) -> Array[Vector2]:
	var points: Array[Vector2] = []
	points.append_array(layout.player_spawns)
	points.append_array(layout.monster_spawns)
	points.append_array(layout.monster_patrol_points)
	points.append_array(layout.traps)
	points.append(layout.center)
	for index in layout.platforms.size():
		points.append_array(layout.landing_positions(index, 0))
		for side in 2:
			points.append(layout.ladder_position(index, side))
	return points
