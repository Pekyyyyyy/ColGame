extends Resource
class_name ArenaLayout
## A round's static geometry and spawn markers. Treat it as read-only after build.
## Array order defines platform/trap/monster IDs across all peers.

const FORMAT_VERSION := 2
const ARRAY_FIELDS := {
	"obstacle_rects": TYPE_RECT2, "platforms": TYPE_RECT2,
	"obstacle_polygons": TYPE_PACKED_VECTOR2_ARRAY,
	"traps": TYPE_VECTOR2, "player_spawns": TYPE_VECTOR2,
	"monster_spawns": TYPE_VECTOR2, "monster_patrol_points": TYPE_VECTOR2,
}

@export var bounds := Rect2(0, 0, 1152, 1152)
@export var obstacle_rects: Array[Rect2] = []
@export var obstacle_polygons: Array[PackedVector2Array] = []
@export var platforms: Array[Rect2] = []
@export var traps: Array[Vector2] = []
@export var player_spawns: Array[Vector2] = []
@export var monster_spawns: Array[Vector2] = []
@export var monster_patrol_points: Array[Vector2] = []

func validation_error(player_count: int) -> String:
	if not bounds.position.is_finite() or not bounds.size.is_finite() or bounds.size.x <= 0 or bounds.size.y <= 0:
		return "地图边界无效"
	if player_spawns.size() < player_count:
		return "地图出生点不足"
	for polygon in obstacle_polygons:
		if polygon.size() < 3:
			return "地图障碍轮廓无效"
		for point in polygon:
			if not point.is_finite() or not bounds.grow(0.01).has_point(point):
				return "地图障碍轮廓超出边界"
		if Geometry2D.triangulate_polygon(polygon).is_empty():
			return "地图障碍轮廓无法构建"
	for rectangles in [obstacle_rects, platforms]:
		for rectangle: Rect2 in rectangles:
			if not rectangle.position.is_finite() or not rectangle.size.is_finite() or rectangle.size.x <= 0 or rectangle.size.y <= 0 or not bounds.encloses(rectangle):
				return "地图障碍或高台超出边界"
	for points in [player_spawns, traps, monster_spawns, monster_patrol_points]:
		for point: Vector2 in points:
			if not point.is_finite() or not bounds.has_point(point):
				return "地图点位超出边界"
	if not monster_spawns.is_empty() and monster_patrol_points.is_empty():
		return "地图缺少怪物巡逻点"
	return ""

func to_data() -> Dictionary:
	# Only built-in Variant types cross the network; never serialize Resource objects.
	var data := {"version": FORMAT_VERSION, "bounds": bounds}
	for field in ARRAY_FIELDS:
		data[field] = get(field).duplicate()
	return data

static func from_data(data: Dictionary) -> ArenaLayout:
	if data.get("version") != FORMAT_VERSION or not data.get("bounds") is Rect2:
		return null
	for field in ARRAY_FIELDS:
		if not data.get(field) is Array:
			return null
		for value in data[field]:
			if typeof(value) != ARRAY_FIELDS[field]:
				return null
	var layout := ArenaLayout.new()
	layout.bounds = data.bounds
	for field in ARRAY_FIELDS:
		layout.get(field).assign(data[field])
	return layout

func fingerprint() -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes(to_data()))
	return digest.finish().hex_encode()
