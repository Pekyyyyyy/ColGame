extends Node2D
## Builds ten diverse ArenaLayout resources from the current CaveArenaGenerator.
## Run this scene only when intentionally regenerating the candidate library.

const MAP_DIR := "res://resources/maps/candidates"
const LIBRARY_PATH := "res://resources/maps/map_library_generator.tres"
const REPORT_DIR := "res://build/map-library-candidates"
const MapLibraryGeneratorScript = preload("res://scripts/map/map_library_generator.gd")
const PANEL_SIZE := 430.0
const CONTACT_SIZE := Vector2i(2400, 1000)
const ACTIVE_STYLE_SLUGS := ["corner-gravel"]

const STYLES := [
	{
		"name": "碎岩庭院",
		"slug": "small-courtyard",
		"description": "小岩块明显增多，保留几个主要回旋区但擦碰频率更高",
		"blob_min": 42, "blob_max": 54, "radius_min": 20.0, "radius_max": 32.0,
		"stretch_min": 1.02, "stretch_max": 1.38, "vertices_min": 8, "vertices_max": 13,
		"vertex_jitter": 0.78, "edge_snap": 0.34, "merge_probability": 0.20,
		"overlap_min": 0.14, "overlap_max": 0.36, "open_min": 0.50, "open_max": 0.63,
		"minimum_routes": 7, "center_clearance": 92.0,
	},
	{
		"name": "乱石迷宫",
		"slug": "rubble-maze",
		"description": "大量微型障碍形成高频切角，适合冲撞后反复调整方向",
		"blob_min": 42, "blob_max": 54, "radius_min": 20.0, "radius_max": 32.0,
		"stretch_min": 1.15, "stretch_max": 1.55, "vertices_min": 8, "vertices_max": 12,
		"vertex_jitter": 1.05, "edge_snap": 0.42, "merge_probability": 0.30,
		"overlap_min": 0.18, "overlap_max": 0.44, "open_min": 0.48, "open_max": 0.68,
		"minimum_routes": 5, "center_clearance": 78.0,
	},
	{
		"name": "石笋地带",
		"slug": "stone-shoots",
		"description": "中小石笋密集分布，碰撞点更碎但保留可读的主通道",
		"blob_min": 40, "blob_max": 52, "radius_min": 22.0, "radius_max": 34.0,
		"stretch_min": 1.25, "stretch_max": 1.58, "vertices_min": 9, "vertices_max": 13,
		"vertex_jitter": 0.95, "edge_snap": 0.38, "merge_probability": 0.24,
		"overlap_min": 0.16, "overlap_max": 0.40, "open_min": 0.50, "open_max": 0.66,
		"minimum_routes": 6, "center_clearance": 76.0,
	},
	{
		"name": "连珠碎礁",
		"slug": "linked-reefs",
		"description": "小岩块高概率粘连成短链，提供更多斜向切入和反弹角度",
		"blob_min": 40, "blob_max": 52, "radius_min": 20.0, "radius_max": 32.0,
		"stretch_min": 1.10, "stretch_max": 1.50, "vertices_min": 8, "vertices_max": 13,
		"vertex_jitter": 1.10, "edge_snap": 0.46, "merge_probability": 0.55,
		"overlap_min": 0.24, "overlap_max": 0.52, "open_min": 0.50, "open_max": 0.68,
		"minimum_routes": 5, "center_clearance": 82.0,
	},
	{
		"name": "边角砾场",
		"slug": "corner-gravel",
		"description": "小型贴边障碍密集，边缘路线更曲折、切边碰撞更多",
		"blob_min": 48, "blob_max": 60, "radius_min": 18.0, "radius_max": 30.0,
		"stretch_min": 1.18, "stretch_max": 1.62, "vertices_min": 8, "vertices_max": 12,
		"vertex_jitter": 1.18, "edge_snap": 0.55, "merge_probability": 0.34,
		"overlap_min": 0.20, "overlap_max": 0.46, "open_min": 0.48, "open_max": 0.68,
		"minimum_routes": 5, "center_clearance": 94.0,
	},
	{
		"name": "中央碎岛",
		"slug": "central-islets",
		"description": "中央仍可争夺，但散布微型岛岩，减少直线冲刺空间",
		"blob_min": 44, "blob_max": 56, "radius_min": 18.0, "radius_max": 30.0,
		"stretch_min": 1.05, "stretch_max": 1.42, "vertices_min": 8, "vertices_max": 13,
		"vertex_jitter": 0.72, "edge_snap": 0.56, "merge_probability": 0.18,
		"overlap_min": 0.14, "overlap_max": 0.34, "open_min": 0.52, "open_max": 0.68,
		"minimum_routes": 6, "center_clearance": 128.0,
	},
	{
		"name": "长条碎脊",
		"slug": "shard-ridges",
		"description": "小型长条岩脊多方向摆放，适合侧撞、擦边和折线追击",
		"blob_min": 38, "blob_max": 50, "radius_min": 20.0, "radius_max": 32.0,
		"stretch_min": 1.62, "stretch_max": 2.02, "vertices_min": 8, "vertices_max": 13,
		"vertex_jitter": 1.02, "edge_snap": 0.42, "merge_probability": 0.40,
		"overlap_min": 0.22, "overlap_max": 0.48, "open_min": 0.48, "open_max": 0.68,
		"minimum_routes": 5, "center_clearance": 80.0,
	},
	{
		"name": "石屑庭院",
		"slug": "pebble-yard",
		"description": "大量最小尺寸岩块，空地更碎，碰撞反馈最细密",
		"blob_min": 40, "blob_max": 52, "radius_min": 18.0, "radius_max": 28.0,
		"stretch_min": 1.08, "stretch_max": 1.46, "vertices_min": 8, "vertices_max": 12,
		"vertex_jitter": 1.28, "edge_snap": 0.38, "merge_probability": 0.25,
		"overlap_min": 0.16, "overlap_max": 0.42, "open_min": 0.46, "open_max": 0.68,
		"minimum_routes": 5, "center_clearance": 78.0,
	},
	{
		"name": "碎石要塞",
		"slug": "debris-fortress",
		"description": "高密度小型障碍与短链粘连，形成更碎的绕行和回圈路线",
		"blob_min": 48, "blob_max": 60, "radius_min": 18.0, "radius_max": 30.0,
		"stretch_min": 1.22, "stretch_max": 1.74, "vertices_min": 8, "vertices_max": 13,
		"vertex_jitter": 1.30, "edge_snap": 0.65, "merge_probability": 0.55,
		"overlap_min": 0.24, "overlap_max": 0.54, "open_min": 0.44, "open_max": 0.68,
		"minimum_routes": 5, "center_clearance": 70.0,
	},
	{
		"name": "风暴砾海",
		"slug": "storm-gravel",
		"description": "最大数量的小型乱石和强粘连，路线与碰撞角度最密集",
		"blob_min": 52, "blob_max": 64, "radius_min": 16.0, "radius_max": 26.0,
		"stretch_min": 1.10, "stretch_max": 1.58, "vertices_min": 8, "vertices_max": 12,
		"vertex_jitter": 1.50, "edge_snap": 0.48, "merge_probability": 0.50,
		"overlap_min": 0.22, "overlap_max": 0.52, "open_min": 0.44, "open_max": 0.68,
		"minimum_routes": 5, "center_clearance": 72.0,
	},
]


class PreviewPanel:
	extends Node2D

	var layout: ArenaLayout
	var title := ""
	var subtitle := ""
	var panel_size := Vector2(430, 430)
	var accent := Color("78dce8")

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, panel_size), Color("17242e"))
		draw_rect(Rect2(Vector2.ZERO, panel_size), Color("38505c"), false, 2.0)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(18, 30), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("eef7f8"))
		draw_string(font, Vector2(18, 53), subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, accent)
		if layout == null:
			return
		var margin := 20.0
		var top := 66.0
		var area := Rect2(Vector2(margin, top), panel_size - Vector2(margin * 2.0, top + margin))
		var draw_scale := minf(area.size.x / layout.bounds.size.x, area.size.y / layout.bounds.size.y)
		var offset := area.get_center() - layout.bounds.size * draw_scale * 0.5
		draw_rect(Rect2(offset, layout.bounds.size * draw_scale), Color("20313a"))
		draw_rect(Rect2(offset, layout.bounds.size * draw_scale), Color("617785"), false, 1.0)
		for index in layout.obstacle_polygons.size():
			var points := PackedVector2Array()
			for point in layout.obstacle_polygons[index]:
				points.append(offset + (point - layout.bounds.position) * draw_scale)
			var shade := 0.44 + 0.10 * float(index % 4)
			draw_colored_polygon(points, Color(shade, shade + 0.12, shade + 0.15))
		for platform in layout.platforms:
			var rect := Rect2(offset + (platform.position - layout.bounds.position) * draw_scale, platform.size * draw_scale)
			draw_rect(rect, Color("365968"))
			draw_rect(rect, Color("a5d4dc"), false, 1.5)
		for point in layout.player_spawns:
			draw_circle(offset + (point - layout.bounds.position) * draw_scale, 4.2, Color("46d9ee"))
		for point in layout.monster_spawns:
			draw_circle(offset + (point - layout.bounds.position) * draw_scale, 4.2, Color("ff7d7d"))
		for point in layout.monster_patrol_points:
			draw_circle(offset + (point - layout.bounds.position) * draw_scale, 2.0, Color("8dda8d"))
		for point in layout.traps:
			var center := offset + (point - layout.bounds.position) * draw_scale
			draw_rect(Rect2(center - Vector2(3, 3), Vector2(6, 6)), Color("ffd166"), false, 1.5)


func _ready() -> void:
	var map_absolute := ProjectSettings.globalize_path(MAP_DIR)
	DirAccess.make_dir_recursive_absolute(map_absolute)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REPORT_DIR))
	_clear_generated_resources()
	var candidates: Array[Dictionary] = []
	var map_paths := PackedStringArray()
	var labels := PackedStringArray()
	var used_fingerprints: Dictionary = {}
	var template: ArenaLayout = preload("res://resources/maps/default_arena.tres")
	for style_index in STYLES.size():
		var style: Dictionary = STYLES[style_index]
		if not ACTIVE_STYLE_SLUGS.has(style.slug):
			continue
		var candidate := _find_candidate(style, style_index, template, used_fingerprints)
		if candidate.is_empty():
			push_error("Could not generate a qualified candidate for %s" % style.name)
			get_tree().quit(1)
			return
		var layout: ArenaLayout = candidate.layout
		layout.resource_name = style.name
		candidates.append(candidate)
		labels.append(style.name)
		map_paths.append(MAP_DIR + "/%02d-%s.tres" % [style_index + 1, style.slug])
		used_fingerprints[candidate.fingerprint] = true

	for style_index in candidates.size():
		var candidate: Dictionary = candidates[style_index]
		var layout: ArenaLayout = candidate.layout
		var original_index := int(candidate.style_index)
		var style: Dictionary = STYLES[original_index]
		var file_name := "%02d-%s.tres" % [original_index + 1, style.slug]
		var save_error := ResourceSaver.save(layout, MAP_DIR + "/" + file_name)
		if save_error != OK:
			push_error("Could not save %s: %s" % [file_name, error_string(save_error)])
			get_tree().quit(1)
			return
		candidate["resource_path"] = MAP_DIR + "/" + file_name

	var library = MapLibraryGeneratorScript.new()
	library.map_paths = map_paths
	library.labels = labels
	var library_error := ResourceSaver.save(library, LIBRARY_PATH)
	if library_error != OK:
		push_error("Could not save map library: %s" % error_string(library_error))
		get_tree().quit(1)
		return
	var contact := await _render_contact_sheet(candidates)
	var report := {
		"generator": "MapGenerate/linegen native GDScript adapter",
		"generated_at": Time.get_datetime_string_from_system(false, true),
		"validation": {"player_count": 8, "environment": true, "high_points": true, "zone": true},
		"library": LIBRARY_PATH,
		"candidate_count": candidates.size(),
		"contact_sheet": contact,
		"maps": candidates,
	}
	_write_json("report.json", report)
	print("MAP LIBRARY PASS")
	print(JSON.stringify(report, "", true))
	get_tree().quit()


func _find_candidate(style: Dictionary, style_index: int, template: ArenaLayout, used: Dictionary) -> Dictionary:
	var base_seed := 20261102 + style_index * 104729
	var attempts: Array[Dictionary] = []
	for candidate_index in 16:
		var seed_value := base_seed + candidate_index * 7919
		var generator := CaveArenaGenerator.new()
		generator.template = template
		generator.parameters = _settings_for(style)
		var context := ArenaGenerationContext.new(seed_value, 1, 8, Session.DEFAULT_SETTINGS)
		var layout := generator.generate(context)
		attempts.append({"seed": seed_value, "report": generator.last_report.duplicate(true)})
		print("CANDIDATE ", style.name, " seed=", seed_value, " ", JSON.stringify(generator.last_report))
		if layout == null or not layout.validation_error(8).is_empty():
			continue
		if bool(generator.last_report.get("repaired", false)):
			continue
		var fingerprint := layout.fingerprint()
		if used.has(fingerprint):
			continue
		return _candidate_data(style, style_index, layout, generator.last_report, attempts)
	return {}


func _settings_for(style: Dictionary) -> CaveGeneratorSettings:
	var settings := CaveGeneratorSettings.new()
	settings.blob_min = int(style.blob_min)
	settings.blob_max = int(style.blob_max)
	settings.radius_min = float(style.radius_min)
	settings.radius_max = float(style.radius_max)
	settings.stretch_min = float(style.stretch_min)
	settings.stretch_max = float(style.stretch_max)
	settings.vertices_min = int(style.vertices_min)
	settings.vertices_max = int(style.vertices_max)
	settings.vertex_jitter = float(style.vertex_jitter)
	settings.edge_snap = float(style.edge_snap)
	settings.merge_probability = float(style.merge_probability)
	settings.overlap_min = float(style.overlap_min)
	settings.overlap_max = float(style.overlap_max)
	settings.open_min = float(style.open_min)
	settings.open_max = float(style.open_max)
	settings.minimum_routes = int(style.minimum_routes)
	settings.center_clearance = float(style.center_clearance)
	settings.max_attempts = 100
	settings.placement_attempts = 4000
	return settings


func _clear_generated_resources() -> void:
	for file_name in DirAccess.get_files_at(MAP_DIR):
		if file_name.ends_with(".tres"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(MAP_DIR + "/" + file_name))
	for file_name in DirAccess.get_files_at(REPORT_DIR):
		if file_name.ends_with(".svg") or file_name == "overview.png" or file_name == "report.json":
			DirAccess.remove_absolute(ProjectSettings.globalize_path(REPORT_DIR + "/" + file_name))


func _candidate_data(style: Dictionary, style_index: int, layout: ArenaLayout, last_report: Dictionary, attempts: Array[Dictionary]) -> Dictionary:
	var vertices := 0
	for polygon in layout.obstacle_polygons:
		vertices += polygon.size()
	var grid := ArenaGrid.new(layout, 14.0)
	var solid_cells := 0
	for cell in grid.blocked:
		solid_cells += cell
	var average_vertices := float(vertices) / maxf(1.0, layout.obstacle_polygons.size())
	var id := "%02d-%s" % [style_index + 1, style.slug]
	var preview := "%s.svg" % id
	_write_svg(preview, layout, style, last_report)
	return {
		"id": id,
		"style_index": style_index,
		"name": style.name,
		"description": style.description,
		"seed": last_report.seed,
		"fingerprint": layout.fingerprint(),
		"obstacle_count": layout.obstacle_polygons.size(),
		"average_vertices": snappedf(average_vertices, 0.1),
		"solid_grid_ratio": snappedf(float(solid_cells) / grid.blocked.size(), 0.001),
		"open_ratio": snappedf(float(last_report.get("open", 0.0)), 0.001),
		"routes": int(last_report.get("routes", 0)),
		"generator_attempts": int(last_report.get("attempts", 0)),
		"generation_ms": int(last_report.get("milliseconds", 0)),
		"repaired": bool(last_report.get("repaired", false)),
		"candidate_tries": attempts.size(),
		"candidate_attempts": attempts,
		"preview": "%s/%s" % [REPORT_DIR, preview],
		"layout": layout,
		"style": style,
	}


func _render_contact_sheet(candidates: Array[Dictionary]) -> String:
	var viewport := SubViewport.new()
	viewport.size = CONTACT_SIZE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	viewport.disable_3d = true
	add_child(viewport)
	var background := ColorRect.new()
	background.color = Color("0f171d")
	background.size = CONTACT_SIZE
	viewport.add_child(background)
	for index in candidates.size():
		var candidate: Dictionary = candidates[index]
		var panel := PreviewPanel.new()
		panel.panel_size = Vector2(PANEL_SIZE, PANEL_SIZE)
		panel.position = Vector2(30 + (index % 5) * 470, 42 + (index / 5) * 474)
		panel.layout = candidate.layout
		panel.title = "%02d  %s" % [index + 1, candidate.name]
		panel.subtitle = "seed %d  ·  障碍 %d  ·  连通路 %d  ·  空地 %.0f%%" % [
			candidate.seed,
			candidate.obstacle_count,
			candidate.routes,
			candidate.open_ratio * 100.0,
		]
		panel.accent = _accent(index)
		viewport.add_child(panel)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := REPORT_DIR + "/overview.png"
	var error := viewport.get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
	viewport.queue_free()
	if error != OK:
		push_error("Could not save candidate overview: " + error_string(error))
		return ""
	return path


func _accent(index: int) -> Color:
	return [Color("79dcea"), Color("f2b880"), Color("94db91"), Color("e4d87b"), Color("dca1e5"), Color("8fb7ff"), Color("f28f9d"), Color("76d5b0"), Color("e6b580"), Color("c7d77b")][index % 10]


func _write_svg(file_name: String, layout: ArenaLayout, style: Dictionary, last_report: Dictionary) -> void:
	var size := 900.0
	var margin := 34.0
	var draw_scale := (size - margin * 2.0) / maxf(layout.bounds.size.x, layout.bounds.size.y)
	var offset := Vector2(margin, 84)
	var lines := PackedStringArray()
	lines.append('<svg xmlns="http://www.w3.org/2000/svg" width="900" height="936" viewBox="0 0 900 936">')
	lines.append('<rect width="900" height="936" fill="#0f171d"/>')
	lines.append('<text x="34" y="42" fill="#eef7f8" font-family="sans-serif" font-size="30">%s</text>' % _xml(style.name))
	lines.append('<text x="34" y="69" fill="#79dcea" font-family="sans-serif" font-size="17">seed %d · 障碍 %d · 连通路 %d · 空地 %.0f%%</text>' % [
		last_report.seed,
		layout.obstacle_polygons.size(),
		int(last_report.get("routes", 0)),
		float(last_report.get("open", 0.0)) * 100.0,
	])
	lines.append('<rect x="%f" y="%f" width="%f" height="%f" fill="#20313a" stroke="#617785" stroke-width="2"/>' % [
		offset.x, offset.y, layout.bounds.size.x * draw_scale, layout.bounds.size.y * draw_scale,
	])
	for platform in layout.platforms:
		lines.append('<rect x="%f" y="%f" width="%f" height="%f" fill="#365968" stroke="#a5d4dc" stroke-width="2"/>' % [
			offset.x + (platform.position.x - layout.bounds.position.x) * draw_scale,
			offset.y + (platform.position.y - layout.bounds.position.y) * draw_scale,
			platform.size.x * draw_scale, platform.size.y * draw_scale,
		])
	lines.append('<g fill="#708b94" stroke="#9eb3b8" stroke-width="1.3">')
	for polygon in layout.obstacle_polygons:
		var points := PackedStringArray()
		for point in polygon:
			points.append("%.2f,%.2f" % [
				offset.x + (point.x - layout.bounds.position.x) * draw_scale,
				offset.y + (point.y - layout.bounds.position.y) * draw_scale,
			])
		lines.append('<polygon points="%s"/>' % " ".join(points))
	lines.append("</g>")
	for point in layout.player_spawns:
		lines.append('<circle cx="%f" cy="%f" r="8" fill="#46d9ee" stroke="#e7fdff" stroke-width="2"/>' % [
			offset.x + (point.x - layout.bounds.position.x) * draw_scale,
			offset.y + (point.y - layout.bounds.position.y) * draw_scale,
		])
	for point in layout.monster_spawns:
		lines.append('<circle cx="%f" cy="%f" r="7" fill="#ff7d7d"/>' % [
			offset.x + (point.x - layout.bounds.position.x) * draw_scale,
			offset.y + (point.y - layout.bounds.position.y) * draw_scale,
		])
	for point in layout.traps:
		lines.append('<rect x="%f" y="%f" width="12" height="12" fill="none" stroke="#ffd166" stroke-width="2"/>' % [
			offset.x + (point.x - layout.bounds.position.x) * draw_scale - 6,
			offset.y + (point.y - layout.bounds.position.y) * draw_scale - 6,
		])
	lines.append("</svg>")
	var file := FileAccess.open(REPORT_DIR + "/" + file_name, FileAccess.WRITE)
	if file:
		file.store_string("\n".join(lines))


func _write_json(file_name: String, data: Variant) -> void:
	var file := FileAccess.open(REPORT_DIR + "/" + file_name, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "  ", true))


func _xml(value: String) -> String:
	return value.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
