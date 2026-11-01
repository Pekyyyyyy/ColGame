@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var world = blackboard.get_value("world")
	var monster = blackboard.get_value("monster")
	var mind: Dictionary = blackboard.get_value("mind")
	var now: int = blackboard.get_value("tick")
	var point: Vector2 = monster.direct_state.transform.origin
	var nearest: PlayerActor
	var distance := 48.0
	for actor in world.game.actors:
		var location: Vector2 = actor.direct_state.transform.origin
		if actor.death_tick < 0 and actor.height_layer == 0 and point.distance_to(location) <= distance and world.game.arena.has_clear_path(point, location):
			nearest = actor
			distance = point.distance_to(location)
	if nearest == null:
		return FAILURE
	mind.phase = "warning"
	mind.direction = point.direction_to(nearest.direct_state.transform.origin)
	mind.until = now + 48
	world.emit_sound("monster", now, -100 - monster.index, point, 1.0, now)
	return SUCCESS
