extends RefCounted
## One instance per run. Feed commands before physics; inspect evidence after contacts.
var kind := FieldItemRules.Kind.EMPTY
var brief := ""
var checklist: Array[String] = ["自动拾取", "使用后开始准备", "按配置时间部署"]
var evidence := {}
var failures := {}
var done := false
var use_tick := -1
var deployed := -1
var device_id := 0
var pulse_count := 0

func drive(sim) -> void:
	if sim.tick == 2:
		sim.player.command.interact_sequence += 1

func observe(sim, events: Array) -> void:
	var player: PlayerActor = sim.player
	if sim.tick == 1 and player.held_item == kind:
		record(0, sim.tick)
	for event in events:
		if event.type == "item_use" and event.actor == player.actor_id:
			use_tick = sim.tick
			if player.held_item == FieldItemRules.Kind.EMPTY and player.preparing_item == kind:
				record(1, sim.tick)
	var item: Dictionary = sim.device()
	if deployed < 0 and not item.is_empty() and item.kind == kind:
		deployed = sim.tick
		device_id = item.id
		if use_tick == 2 and deployed == use_tick + sim.game.rules.item_rules.prepare_ticks:
			record(2, deployed)

func check_beat(events: Array, tick: int, expected_type: String, period: int, index: int) -> void:
	if deployed < 0:
		return
	var count := 0
	for event in events:
		if event.type == expected_type and event.actor == device_id:
			count += 1
	var expected := 1 if (tick - deployed) % period == 0 else 0
	if count != expected and not failures.has(index):
		failures[index] = "第 %d 步应发声 %d 次，实测 %d 次" % [tick, expected, count]
	pulse_count += count
	if pulse_count >= 2:
		record(index, tick)

func record(index: int, tick: int) -> void:
	if not evidence.has(index):
		evidence[index] = tick

func passed(index: int) -> bool:
	return evidence.has(index) and not failures.has(index)

func success() -> bool:
	for i in checklist.size():
		if not passed(i):
			return false
	return done

func limit(_sim) -> int:
	return 1800
