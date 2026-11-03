extends "res://tools/item_lab/trial.gd"
var dash_requested := false
var kicked := -1
var kick_count := 0
var kick_pos := Vector2.ZERO

func _init() -> void:
	kind = FieldItemRules.Kind.CAN
	brief = "沿直道投出响饵罐，等罐子完全停住，再蓄力冲撞。"
	checklist.append_array(["假脚步节拍", "滚动后完全停止", "冲撞重新击飞同一只罐", "击飞后继续移动"])

func drive(sim) -> void:
	super.drive(sim)
	var can: Dictionary = sim.device()
	if can.is_empty() or dash_requested:
		return
	var offset: Vector2 = can.position - sim.player.direct_state.transform.origin
	sim.player.command.movement = offset.normalized() if offset.length() > 44 else Vector2.ZERO
	if not offset.is_zero_approx():
		sim.player.command.aim = offset.normalized()
	if evidence.has(4) and offset.length() < 70:
		sim.player.command.movement = Vector2.ZERO
		sim.player.command.dash_sequence += 1
		dash_requested = true

func observe(sim, events: Array) -> void:
	super.observe(sim, events)
	var can: Dictionary = sim.device()
	if can.is_empty():
		done = deployed >= 0
		return
	if kicked < 0 and sim.tick > deployed and can.velocity == Vector2.ZERO and can.expires > sim.tick:
		record(4, sim.tick)
	check_beat(events, sim.tick, "can_step", sim.game.rules.item_rules.can_interval, 3)
	for event in events:
		if event.type == "item_kick" and event.actor == device_id:
			kick_count += 1
			kicked = sim.tick
			kick_pos = can.position
			if evidence.has(4) and dash_requested and can.expires == -1 and is_equal_approx(can.velocity.length(), sim.game.rules.item_rules.kick_speed):
				record(5, sim.tick)
			if kick_count > 1:
				failures[5] = "一次冲撞产生多次击飞"
	if kicked >= 0 and can.id == device_id and can.position.distance_to(kick_pos) > sim.game.rules.item_rules.can_radius:
		record(6, sim.tick)
	# Observe through the end of this dash and at least one more scheduled beat.
	if kicked >= 0 and sim.tick >= kicked + maxi(sim.game.rules.dash_ticks, sim.game.rules.item_rules.can_interval):
		done = true

func limit(sim) -> int:
	var r: FieldItemRules = sim.game.rules.item_rules
	return r.prepare_ticks + ceili(60 * r.throw_speed / r.deceleration) + r.tail_ticks + sim.game.rules.charge_ticks + sim.game.rules.dash_ticks + r.can_interval + 120
