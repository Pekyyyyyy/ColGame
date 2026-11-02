@tool
extends ActionLeaf
## All persistent wandering data lives in mind, never in this rollback leaf.
func tick(_actor: Node, blackboard: Blackboard) -> int:
	var world = blackboard.get_value("world")
	var monster = blackboard.get_value("monster")
	var mind: Dictionary = blackboard.get_value("mind")
	var now: int = blackboard.get_value("tick")
	var point: Vector2 = monster.direct_state.transform.origin
	var serial: int = mind.wander.serial
	var seed: int = world.game.round_id * 1000003 + (monster.index + 1001) * 8191
	mind.goal = AIWander.update(mind.wander, world.game.arena, point, world.game.rules,
		now - world.game.start_tick, now, seed, 14)
	if mind.wander.serial != serial:
		mind.progress_tick = -1
		mind.blocked_attempts = 0
		mind.detour_until = -1
	mind.phase = "wander"
	mind.decision = "wander_wait" if mind.wander.waiting else "wander"
	world.move_monster(monster, mind, minf(64, MonsterStrategy.limits(world, mind, now).speed))
	return SUCCESS
