extends ArenaGenerator
## Deliberately different maps per round to detect accidental client generation
## or a consumer that still uses the old hard-coded geometry.

var calls := 0
var last_context: ArenaGenerationContext

func generate(context: ArenaGenerationContext) -> ArenaLayout:
	calls += 1
	last_context = context
	var layout := super.generate(context)
	layout.obstacle_rects.append(Rect2(544 + context.round_id * 8, 352, 16, 48))
	if context.round_id % 2 == 0:
		layout.monster_spawns.append(Vector2(576, 720))
	return layout
