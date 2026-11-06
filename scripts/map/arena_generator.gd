extends Resource
class_name ArenaGenerator
## Override generate(context) to supply a different layout. Called once per round,
## by the host (including offline play), before any physics history is created.

@export_category("地图生成器")
## 地图布局模板。配置边界、出生点、平台、陷阱和巡逻点。岩块生成器会保留这些玩法点位，但替换模板中的矩形与多边形障碍。
@export var template: ArenaLayout = preload("res://resources/maps/prebuilt/default_arena.tres")

func generate(_context: ArenaGenerationContext) -> ArenaLayout:
	# The default provider preserves the current hand-authored map.
	return template.duplicate(true) as ArenaLayout if template else null
