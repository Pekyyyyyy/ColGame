extends Node2D
## Decoration only: collision and light occluders belong to ColGameArena.
const TILES = preload("res://resources/terrain_tiles.tres")
const CELL := 32
var arena: ColGameArena

func build(target: ColGameArena) -> void:
	arena = target
	name = "TerrainArt"
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_fill("Grass", ArenaGeometry.rectangle_polygon(arena.bounds), 0)
	for rectangle in arena.obstacle_rects:
		_obstacle(ArenaGeometry.rectangle_polygon(rectangle), ArenaLayout.ObstacleKind.ROCK)
	for i in arena.layout.obstacle_polygons.size():
		_obstacle(arena.layout.obstacle_polygons[i], arena.layout.obstacle_kind(i))
	# Platforms and their ladders are drawn once by ColGameArena using PLATFORM_ART.
	queue_redraw()

func _obstacle(points: PackedVector2Array, kind: int) -> void:
	var source := 1
	if kind == ArenaLayout.ObstacleKind.LOW: source = 0
	elif kind == ArenaLayout.ObstacleKind.HIGH: source = 2
	var mask := _fill("Obstacle", points, source)
	if kind == ArenaLayout.ObstacleKind.LOW:
		mask.modulate = Color("9ab482")

func _fill(label: String, points: PackedVector2Array, source: int) -> Polygon2D:
	# Clip tiles to the actual contour, including thin walls and fractional bounds.
	var mask := Polygon2D.new()
	mask.name = label
	mask.polygon = points
	mask.show_behind_parent = true
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	add_child(mask)
	var layer := TileMapLayer.new()
	layer.name = "Tiles"
	layer.tile_set = TILES
	layer.material = CrayonStyle.make_material(1.0, 0.5, false, true)
	layer.collision_enabled = false
	layer.navigation_enabled = false
	mask.add_child(layer)
	var rect := ArenaGeometry.polygon_bounds(points)
	var start := Vector2i((rect.position / CELL).floor())
	var end := Vector2i((rect.end / CELL).ceil())
	for y in range(start.y, end.y):
		for x in range(start.x, end.x):
			layer.set_cell(Vector2i(x, y), source, Vector2i(posmod(x, 8), posmod(y, 8)))
	return mask

func _draw() -> void:
	if not arena: return
	# Outlines render above all tile masks and communicate the exact solid edges.
	for rectangle in arena.obstacle_rects:
		draw_rect(rectangle, Color("3d4b45"), false, 2.0)
	for i in arena.layout.obstacle_polygons.size():
		var outline := arena.layout.obstacle_polygons[i].duplicate()
		outline.append(outline[0])
		var kind := arena.layout.obstacle_kind(i)
		var color := Color("3d4b45")
		if kind == ArenaLayout.ObstacleKind.LOW: color = Color("486846")
		elif kind == ArenaLayout.ObstacleKind.HIGH: color = Color("694b34")
		draw_polyline(outline, color, 2.0, true)
	draw_rect(arena.bounds, Color("354b3c"), false, 3.0)
