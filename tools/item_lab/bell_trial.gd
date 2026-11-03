extends "res://tools/item_lab/trial.gd"
var contact_at := -1
var bell_position := Vector2.ZERO

func _init() -> void:
	kind = FieldItemRules.Kind.BELL
	brief = "在靶标附近放铃，观察声波命中、轮廓消退和铃的寿命。"
	checklist.append_array(["铃声节拍", "声波标出地面靶标", "首轮轮廓按时消退", "原地放置并按时到期"])

func observe(sim, events: Array) -> void:
	super.observe(sim, events)
	if deployed < 0:
		return
	var bell: Dictionary = sim.device()
	if sim.tick == deployed:
		bell_position = sim.player.direct_state.transform.origin
	if not bell.is_empty() and not bell.position.is_equal_approx(bell_position):
		failures[6] = "铃离开放置点"
	if not bell.is_empty():
		check_beat(events, sim.tick, "bell", maxi(1, sim.game.rules.sound_interval_ticks), 3)
	# Inspect this pulse alone: a second pulse must not mask a stale first outline.
	var marked := false
	for hit in sim.first_bell_hits:
		if hit.id == sim.target.actor_id and hit.kind == "player" and hit.position.distance_to(sim.target.direct_state.transform.origin) < 0.1:
			marked = true
			contact_at = ceili(hit.contact)
			record(4, sim.tick)
	var r: FieldItemRules = sim.game.rules.item_rules
	if contact_at >= 0:
		var expires := contact_at + r.bell_hold
		if marked != (sim.tick < expires):
			failures[5] = "首轮轮廓应在第 %d 步消退" % expires
		if sim.tick == expires and not marked:
			record(5, sim.tick)
	if bell.is_empty() or sim.tick >= deployed + r.bell_lifetime:
		if bell.is_empty() and sim.tick == deployed + r.bell_lifetime:
			record(6, sim.tick)
		done = true

func limit(sim) -> int:
	return sim.game.rules.item_rules.prepare_ticks + sim.game.rules.item_rules.bell_lifetime + 60
