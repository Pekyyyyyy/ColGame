extends Resource
class_name CaveGeneratorSettings
## Shape parameters use the source generator's 1000-unit reference map.
## Gameplay clearances use actual world units (32 units = 1 metre).

@export_category("岩块生成参数")
@export_group("岩块数量与形状")
@export_range(4, 64) var blob_min := 14
@export_range(4, 64) var blob_max := 22
@export var radius_min := 42.0
@export var radius_max := 74.0
@export var stretch_min := 1.08
@export var stretch_max := 1.5
@export_range(3, 32) var vertices_min := 10
@export_range(3, 32) var vertices_max := 15
@export_range(0.0, 1.0) var vertex_jitter := 0.95
@export_range(0.0, 1.0) var edge_snap := 0.45
@export_range(0.0, 1.0) var merge_probability := 0.25
@export var overlap_min := 0.15
@export var overlap_max := 0.45
@export_group("玩法净空")
@export var minimum_passage := 72.0
@export var spawn_clearance := 48.0
@export var center_clearance := 72.0
@export_group("生成验收与尝试次数")
@export_range(0.0, 1.0) var open_min := 0.50
@export_range(0.0, 1.0) var open_max := 0.72
@export_range(0.0, 0.20) var open_tolerance := 0.06
@export_range(1, 12) var minimum_routes := 7
@export_range(1, 100) var max_attempts := 100
@export_range(1, 4000) var placement_attempts := 4000

func is_valid() -> bool:
	return (
		blob_min >= 4 and blob_max >= blob_min
		and radius_min > 0 and radius_max >= radius_min
		and stretch_min >= 1 and stretch_max >= stretch_min
		and vertices_min >= 3 and vertices_max >= vertices_min
		and minimum_passage > 0 and spawn_clearance > 0 and center_clearance > 0
		and open_min >= 0 and open_max <= 1 and open_min <= open_max
		and open_tolerance >= 0 and open_max + open_tolerance <= 1
		and minimum_routes > 0 and max_attempts > 0 and placement_attempts > 0
	)
