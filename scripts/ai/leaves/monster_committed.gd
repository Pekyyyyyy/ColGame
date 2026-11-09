@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var mind: Dictionary = blackboard.get_value("mind")
	var now: int = blackboard.get_value("tick")
	if mind.phase == "warning" and now >= mind.until:
		mind.phase = "attack"
		mind.until = now + MonsterStrategy.ATTACK_TICKS
	elif mind.phase == "attack" and now >= mind.until:
		mind.phase = "recover"
		mind.until = now + MonsterStrategy.RECOVER_TICKS
	elif mind.phase == "recover" and now >= mind.until:
		mind.gap_until = now + 60
		mind.gap_origin = blackboard.get_value("monster").direct_state.transform.origin
		mind.phase = "alert"
		if mind.round_start >= 0:
			var evidence := MonsterStrategy.selected(mind, now, mind.gap_origin)
			if evidence.is_empty():
				MonsterStrategy.pause(mind, now)
			else:
				MonsterStrategy.begin_search(mind, evidence.position)
	mind.decision = mind.phase
	return SUCCESS if MonsterStrategy.committed(mind) else FAILURE
