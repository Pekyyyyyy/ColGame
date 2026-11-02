extends Resource
class_name CaveGeneratorSettings
## Shape parameters use the source generator's 1000-unit reference map.
## Gameplay clearances use actual world units (32 units = 1 metre).

@export_category("岩块生成参数")
@export_group("岩块数量与形状")
## 初始岩块数量。默认 14；从此数量开始尝试生成。为满足开放率和通路验收，失败后可能继续减少到 8，并非最终数量的严格下限。
@export_range(4, 64) var blob_min := 14
## 岩块数量增长上限。默认 22；地图过于空旷时可增加目标岩块数量，最多增加到此值。应不小于初始岩块数量。
@export_range(4, 64) var blob_max := 22
## 岩块最小参考半径。默认 42。基于短边为 1000 的参考地图，再按实际地图短边比例缩放；不是直接的世界单位，应大于 0。
@export var radius_min := 42.0
## 岩块最大参考半径。默认 74。使用与最小参考半径相同的缩放规则，应不小于最小参考半径。
@export var radius_max := 74.0
## 岩块最小拉伸倍率。默认 1.08，必须不小于 1；控制岩块的长宽形状，数值越大越狭长。
@export var stretch_min := 1.08
## 岩块最大拉伸倍率。默认 1.5；应不小于最小拉伸倍率，增大可生成更狭长的岩块。
@export var stretch_max := 1.5
## 轮廓最少顶点数。默认 10；单个岩块多边形的顶点数下限。更多顶点可增加轮廓细节，也增加几何处理量。
@export_range(3, 32) var vertices_min := 10
## 轮廓最多顶点数。默认 15；应不小于最少顶点数。实际顶点数在上下限之间随机选择。
@export_range(3, 32) var vertices_max := 15
## 轮廓顶点扰动。范围 0～1，默认 0.95；控制顶点角度偏离均匀分布的程度，越大轮廓越不规则。
@export_range(0.0, 1.0) var vertex_jitter := 0.95
@export_group("贴边与连接")
## 贴边概率。范围 0～1，默认 0.45；控制符合条件的岩块尝试贴齐地图边界的概率。
@export_range(0.0, 1.0) var edge_snap := 0.45
## 连接已有岩块概率。范围 0～1，默认 0.25；控制新岩块沿已有岩块生长、形成相连岩体的概率。
@export_range(0.0, 1.0) var merge_probability := 0.25
## 连接最小重叠比例。默认 0.15；沿已有岩块生长时，控制中心偏移计算中的重叠程度。不是最终多边形交叠面积比例。
@export var overlap_min := 0.15
## 连接最大重叠比例。默认 0.45；与最小重叠比例共同决定连接偏移，通常应不小于最小值。
@export var overlap_max := 0.45
@export_group("玩法净空")
## 最小通道净宽。单位：世界单位。默认 72，即 2.25 米；有缝隙时至少保留此宽度，同时不得低于导航净空下限。相接或重叠的岩体仍作为实体。
@export var minimum_passage := 72.0
## 出生点净空半径。单位：世界单位。默认 48，即 1.5 米；生成岩块时为玩家出生点预留净空，同时受角色半径与导航网格下限约束。
@export var spawn_clearance := 48.0
## 地图中心净空半径。单位：世界单位。默认 72，即 2.25 米；地图中心预留的无岩块区域半径。
@export var center_clearance := 72.0
@export_group("生成验收与尝试次数")
## 最低开放率。范围 0～1，默认 0.50；按考虑角色净空后的可达网格占比验收。低于此值会减少岩块并重试。
@export_range(0.0, 1.0) var open_min := 0.50
## 最高开放率。范围 0～1，默认 0.78；高于此值会增加岩块并重试，应不小于最低开放率。
@export_range(0.0, 1.0) var open_max := 0.78
## 最低通路数量。默认 7；对地图内固定的两个探测点进行通路冗余验收。越高要求越严格，可能需要更多生成尝试。
@export_range(1, 12) var minimum_routes := 7
## 整图生成尝试上限。默认 40；达到上限仍未通过连通性、开放率和通路验收时，生成失败，不会返回不合格地图。
@export_range(1, 100) var max_attempts := 40
## 单次布局放置尝试上限。默认 600；每次构建布局时尝试放置岩块的次数上限。增大会提高放置机会，也可能增加生成耗时。
@export_range(1, 4000) var placement_attempts := 600

func is_valid() -> bool:
	return (
		blob_min >= 4 and blob_max >= blob_min
		and radius_min > 0 and radius_max >= radius_min
		and stretch_min >= 1 and stretch_max >= stretch_min
		and vertices_min >= 3 and vertices_max >= vertices_min
		and minimum_passage > 0 and spawn_clearance > 0 and center_clearance > 0
		and open_min >= 0 and open_max <= 1 and open_min <= open_max
		and minimum_routes > 0 and max_attempts > 0 and placement_attempts > 0
	)
