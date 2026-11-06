extends ArenaGenerator
class_name MapLibraryGenerator
## Runtime provider that selects a pre-generated ArenaLayout from a fixed pool.
## The host still applies room settings and synchronizes the selected layout.

@export var maps: Array[ArenaLayout] = []
@export var map_paths: PackedStringArray = []
@export var labels: PackedStringArray = []
@export_range(1, 100) var maximum_selection_attempts := 10

var last_report: Dictionary = {}
var _last_index := -1
var _imported: Dictionary = {}


func generate(context: ArenaGenerationContext) -> ArenaLayout:
	last_report = {
		"seed": context.seed,
		"round_id": context.round_id,
		"accepted": false,
		"map_count": _map_count(),
	}
	if _map_count() == 0:
		return null
	var selected := _select_index(context)
	for offset in mini(maximum_selection_attempts, _map_count()):
		var index := (selected + offset) % _map_count()
		var source := layout_at(index)
		if source == null:
			continue
		var layout := source.duplicate(true) as ArenaLayout
		if not context.settings.get("high_points", true):
			layout.platforms.clear()
		if not context.settings.get("environment", true):
			layout.traps.clear()
			layout.monster_spawns.clear()
			layout.monster_patrol_points.clear()
		var error := layout.validation_error(context.player_count)
		if not error.is_empty():
			last_report["error"] = error
			continue
		last_report.merge({
			"accepted": true,
			"map_index": index,
			"map_name": labels[index] if index < labels.size() else source.resource_name,
			"polygons": layout.obstacle_polygons.size(),
			"fingerprint": layout.fingerprint(),
		}, true)
		_last_index = index
		return layout
	return null


func _select_index(context: ArenaGenerationContext) -> int:
	var count := _map_count()
	if count == 1:
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = context.seed ^ (context.round_id * 0x9e3779b1)
	var selected := rng.randi_range(0, count - 1)
	if selected == _last_index:
		selected = (selected + rng.randi_range(1, count - 1)) % count
	return selected


func _map_count() -> int:
	return maxi(maps.size(), map_paths.size())


func layout_at(index: int) -> ArenaLayout:
	if index < 0 or index >= _map_count():
		return null
	if index < maps.size() and maps[index] != null:
		return maps[index]
	if index < map_paths.size() and not map_paths[index].is_empty():
		var path := map_paths[index]
		if path.get_extension() == "json":
			if not _imported.has(path):
				var layout := preload("res://scripts/map/map_generate_reader.gd").read(path)
				if layout == null:
					push_warning("无法读取地图 " + path)
					return null
				_imported[path] = layout
			return _imported[path]
		return load(path) as ArenaLayout
	return null
