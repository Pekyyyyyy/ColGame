extends RefCounted
class_name ArenaGenerationContext
## Inputs captured when the host starts a round. No scene or network dependency.

var seed: int
var round_id: int
var player_count: int
var settings: Dictionary
var body_radius: float
var navigation_radius: float

func _init(map_seed: int, number: int, count: int, room_settings: Dictionary) -> void:
	seed = map_seed
	round_id = number
	player_count = count
	settings = room_settings.duplicate(true)
	body_radius = preload("res://resources/default_rules.tres").body_radius
	navigation_radius = maxf(body_radius, 14.0) if settings.get("environment", true) else body_radius
