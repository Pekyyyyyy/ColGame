extends SceneTree

func _initialize() -> void:
	var rules := GameRules.new()
	var checks := {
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
	print("RULES PASS: rear/front/side/angle boundary")
	quit()
