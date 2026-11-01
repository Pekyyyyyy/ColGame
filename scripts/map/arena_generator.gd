extends Resource
class_name ArenaGenerator
## Override generate(context) to supply a different layout. Called once per round,
## by the host (including offline play), before any physics history is created.

@export var template: ArenaLayout = preload("res://resources/maps/default_arena.tres")

func generate(_context: ArenaGenerationContext) -> ArenaLayout:
	# The default provider preserves the current hand-authored map.
	return template.duplicate(true) as ArenaLayout if template else null
