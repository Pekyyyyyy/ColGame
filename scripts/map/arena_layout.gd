extends Resource
class_name ArenaLayout
## A round's static geometry and spawn markers. Treat it as read-only after build.
## Array order defines platform/trap/monster IDs across all peers.

const FORMAT_VERSION := 2
const LADDER_FOOT_OFFSET := 40.0
const LADDER_TOP_INSET := 20.0
const ARRAY_FIELDS := {
	"obstacle_rects": TYPE_RECT2, "platforms": TYPE_RECT2,
	"obstacle_polygons": TYPE_PACKED_VECTOR2_ARRAY,
	"traps": TYPE_VECTOR2, "player_spawns": TYPE_VECTOR2,
	"monster_spawns": TYPE_VECTOR2, "monster_patrol_points": TYPE_VECTOR2,
}

@export_category("地图布局")
@export_group("边界与障碍")
## 地图边界。单位：世界单位。包含左上角坐标和宽高；默认 1152 × 1152，即 36 米 × 36 米。玩法点位应处于边界内。
@export var bounds := Rect2(0, 0, 1152, 1152)
## 矩形障碍列表。每项为位置与尺寸，单位为世界单位。直接使用布局时创建薄板障碍；岩块生成器会清空此列表并重新生成障碍。
@export var obstacle_rects: Array[Rect2] = []
## 多边形障碍列表。每项为一组世界坐标顶点，构成实体岩块轮廓。岩块生成器会替换此列表；手工设置时需保证轮廓有效。
@export var obstacle_polygons: Array[PackedVector2Array] = []
@export_group("玩法点位")
## 高点平台列表。每项为平台位置与尺寸，单位为世界单位。每个平台自动生成上下两个梯口；数组顺序决定平台编号。
@export var platforms: Array[Rect2] = []
## 陷阱位置列表。每项为陷阱中心的世界坐标；数组长度决定陷阱数量，顺序决定编号。陷阱尺寸与触发时序目前在脚本中定义。
@export var traps: Array[Vector2] = []
## 玩家出生点列表。每项为世界坐标，按玩家槽位分配；开局验收要求点位数量不少于参与人数，默认提供 8 个。
@export var player_spawns: Array[Vector2] = []
## 怪物出生点列表。每项为世界坐标；开启环境危险时，数组长度决定怪物数量，顺序决定编号。
@export var monster_spawns: Array[Vector2] = []
## 历史巡逻参考点列表。每项为世界坐标；保留地图连通与导航净空校验，当前怪物随机游走不逐点访问这些位置。
@export var monster_patrol_points: Array[Vector2] = []

func ladder_position(index: int, side: int, upper: bool = false) -> Vector2:
	var rectangle := platforms[index]
	var offset := LADDER_TOP_INSET if upper else -LADDER_FOOT_OFFSET
	return Vector2(rectangle.get_center().x, rectangle.position.y + offset if side == 0 else rectangle.end.y - offset)

func landing_positions(index: int, side: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for current in [side, 1 - side]:
		for offset in [-45.0, -15.0, 15.0, 45.0]:
			result.append(ladder_position(index, current) + Vector2(offset, 0))
	return result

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
