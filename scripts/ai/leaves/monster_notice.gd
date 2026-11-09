@tool
extends ActionLeaf

@export var calm_only := false

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var world = blackboard.get_value("world")
	var monster = blackboard.get_value("monster")
	var mind: Dictionary = blackboard.get_value("mind")
	var now: int = blackboard.get_value("tick")
	var calm: bool = mind.rhythm.phase == "calm"
	if calm != calm_only or not MonsterStrategy.can_attack(world, monster, now):
		return FAILURE
	var evidence: Dictionary = mind.contact
	if not calm:
		MonsterStrategy.start_round(mind, evidence, now)
	mind.short_attacked = true
	mind.target_id = evidence.id
	mind.last_target = evidence.id
	mind.phase = "warning"
	mind.direction = monster.direct_state.transform.origin.direction_to(evidence.position)
	mind.until = now + MonsterStrategy.WARNING_TICKS
	mind.request_tick = -1
	mind.decision = "warning"
	world.frame.last_monster_attacker = monster.index
	world.emit_sound("monster", now, -100 - monster.index, monster.direct_state.transform.origin, 1.0, now)
	return SUCCESS
