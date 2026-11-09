extends Node2D

const LIBRARY_PATH := "res://resources/maps/map_library_generator.tres"
const MATCH_MAP := "res://resources/maps/prebuilt/manual-01.json"
const REPORT_PATH := "res://build/map-library-probe.json"


func _ready() -> void:
	assert(Session.map_generator.resource_path == LIBRARY_PATH, "Session does not default to the candidate library")
	var main_script := load("res://scripts/main.gd")
	var main: Node = main_script.new()
	assert(main.map_generator.resource_path == LIBRARY_PATH, "Main does not default to the candidate library")
	main.free()
	var library = load(LIBRARY_PATH)
	assert(library != null, "Map library resource failed to load")
	assert(library.map_paths == PackedStringArray([MATCH_MAP]) and library.labels == PackedStringArray(["手工场地 01"]), "Production matches must use only the new manual map")
	var source: ArenaLayout = library.layout_at(0)
	assert(source != null and source.validation_error(8).is_empty(), "Manual map is invalid for eight players")
	var fingerprint := source.fingerprint()
	var cameras := PackedVector3Array([
		Vector3(244, 316, 206.25), Vector3(500, 284, 206.25), Vector3(716, 300, 275),
		Vector3(188, 700, 275), Vector3(420, 660, 206.25), Vector3(642, 552, 275),
	])
	assert(source.camera_count() == cameras.size() and ArenaLayout.from_data(source.to_data()).spectator_cameras == source.spectator_cameras)
	for index in cameras.size():
		assert(source.camera_at(index).is_equal_approx(cameras[index] * 1.152), "Camera C%d differs from the authored position or coverage" % (index + 1))
	assert(not source.camera_shadows)
	var old := source.to_data()
	old.version = 3
	old.erase("spectator_cameras")
	old.erase("camera_shadows")
	var legacy := ArenaLayout.from_data(old)
	assert(legacy.camera_count() == 1 and Vector2(legacy.camera_at(0).x, legacy.camera_at(0).y) == legacy.center)
	assert(source.obstacle_polygons.size() == 22 and source.obstacle_flags.count(ArenaLayout.ObstacleKind.LOW) == 9 and source.obstacle_flags.count(ArenaLayout.ObstacleKind.HIGH) == 13, "Editor geometry or terrain classification changed")
	assert(source.platforms.size() == 2 and source.player_spawns.size() == 8, "Editor gameplay markers were not completed")
	assert(ArenaLayout.from_data(source.to_data()).fingerprint() == fingerprint, "Editor map lost terrain in transit")
	var grid := ArenaGrid.new(source, 14.0)
	grid.flood(source.player_spawns[0])
	for point in _required_points(source):
		assert(grid.is_reached(point), "Manual map has an unreachable gameplay point")

	for index in 80:
		var context := ArenaGenerationContext.new(9000 + index, index + 2, 8, Session.DEFAULT_SETTINGS)
		var layout: ArenaLayout = library.generate(context)
		assert(layout != null and library.last_report.accepted, "Library selection failed")
		assert(layout.validation_error(8).is_empty())
		assert(library.last_report.map_count == 1 and layout.fingerprint() == fingerprint, "Round or seed changed the fixed map")

	var disabled: ArenaLayout = library.generate(ArenaGenerationContext.new(77, 90, 4, {
		"environment": false,
		"high_points": false,
	}))
	assert(disabled != null and disabled.platforms.is_empty(), "High-point rule was not applied")
	assert(disabled.traps.is_empty() and disabled.monster_spawns.is_empty(), "Environment rule was not applied")
	assert(source.fingerprint() == fingerprint, "Room settings modified the source map")

	var report := {
		"passed": true,
		"map_count": library.map_paths.size(),
		"fixed_map": MATCH_MAP,
		"library": LIBRARY_PATH,
	}
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "  ", true))
	print("MAP LIBRARY PASS: manual-01 fixed across 80 seeds and rounds; room settings applied")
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
