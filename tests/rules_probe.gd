extends SceneTree

func _initialize() -> void:
	var rules := GameRules.new()
	var checks := {
		"default lives": rules.player_lives == 2,
		"rear hits required by default": rules.rear_hit_required,
		"rear": rules.is_rear_hit(Vector2.RIGHT, Vector2.LEFT),
		"front rejected": not rules.is_rear_hit(Vector2.RIGHT, Vector2.RIGHT),
		"side rejected": not rules.is_rear_hit(Vector2.RIGHT, Vector2.UP),
		"coincident rejected": not rules.is_rear_hit(Vector2.RIGHT, Vector2.ZERO),
		"rotated rear": rules.is_rear_hit(Vector2.DOWN, Vector2.UP),
		"inside boundary": rules.is_rear_hit(Vector2.RIGHT, Vector2.LEFT.rotated(deg_to_rad(49.9))),
		"outside boundary": not rules.is_rear_hit(Vector2.RIGHT, Vector2.LEFT.rotated(deg_to_rad(50.1)))
	}
	for label in checks:
		if not checks[label]:
			push_error("RULES FAIL: " + label)
			quit(1)
			return
	var zone: GameRules = preload("res://resources/default_rules.tres").duplicate()
	assert(zone.player_lives == 2 and zone.rear_hit_required, "Production rules must use two lives and rear hits")
	var expected_radii := {
		0: 25.5, 8: 25.5, 32: 25.5, 34: 23.75, 36: 22.0, 40: 22.0,
		64: 22.0, 68: 18.5, 96: 18.5, 100: 15.0, 128: 15.0, 132: 11.5,
		160: 11.5, 162: 9.75, 164: 8.0, 180: 8.0, 192: 8.0, 240: 8.0,
	}
	for second in expected_radii:
		var radius := zone.safe_radius(int(second) * 60) / GameRules.UNITS_PER_METER
		if not is_equal_approx(radius, expected_radii[second]):
			push_error("RULES FAIL: wrong safe-zone radius at %d seconds" % second)
			quit(1)
			return
	var expected_phases := {
		21 * 60 + 59: "安全区稳定", 22 * 60: "10 秒后收缩", 32 * 60 - 1: "1 秒后收缩",
		32 * 60: "安全区收缩中", 36 * 60 - 1: "安全区收缩中", 36 * 60: "安全区稳定",
		160 * 60: "安全区收缩中", 164 * 60: "安全区稳定", 192 * 60: "安全区稳定",
	}
	for tick in expected_phases:
		if zone.zone_phase(tick) != expected_phases[tick]:
			push_error("RULES FAIL: wrong safe-zone phase at tick %d" % tick)
			quit(1)
			return
	zone.zone_enabled = false
	if zone.safe_radius(164 * 60) <= 25.5 * GameRules.UNITS_PER_METER:
		push_error("RULES FAIL: disabled safe zone still shrinks")
		quit(1)
		return
	print("RULES PASS: rear/front/side/angle boundary and safe-zone rhythm")
	quit()
