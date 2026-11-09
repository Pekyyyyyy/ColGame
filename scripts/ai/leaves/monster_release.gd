@tool
extends ActionLeaf

func tick(_actor: Node, blackboard: Blackboard) -> int:
	var world = blackboard.get_value("world")
	var monster = blackboard.get_value("monster")
	var mind: Dictionary = blackboard.get_value("mind")
	var now: int = blackboard.get_value("tick")
	var settings := MonsterStrategy.limits(world, mind, now)
	if settings.stopped or not settings.open:
		MonsterStrategy.close_round(mind)
		mind.decision = "endgame_wait" if settings.stopped else "release"
		return SUCCESS
	if now < mind.pause_until:
		mind.phase = "pause"
		mind.decision = "stop_pursuit"
		return SUCCESS
	if mind.tail_until >= 0:
		if now >= mind.tail_until:
			MonsterStrategy.pause(mind, now)
		else:
			mind.decision = "listen_tail"
		return SUCCESS
	if mind.round_start >= 0:
		if now - int(mind.round_start) >= settings.total:
			MonsterStrategy.pause(mind, now)
			return SUCCESS
		if mind.search_started and mind.search_used >= settings.search - 60:
			mind.phase = "listen"
			mind.tail_until = now + 60
			mind.decision = "listen_tail"
			return SUCCESS
		if MonsterStrategy.selected(mind, now, monster.direct_state.transform.origin).is_empty() and not mind.search_started:
			MonsterStrategy.pause(mind, now)
			return SUCCESS
	if MonsterStrategy.blocked_by_chain(world, monster, now, false):
		mind.decision = "attack_spacing"
		return SUCCESS
	return FAILURE
