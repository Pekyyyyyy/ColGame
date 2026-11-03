extends SceneTree

const Builder := preload("builder.gd")


func _initialize() -> void:
	var result := Builder.build_all()
	for generated in result["generated"]:
		print("%s -> %s (%d 个动画)" % [
			generated["animal"],
			generated["path"],
			generated["animations"].size(),
		])
	for warning in result["warnings"]:
		push_warning(warning)
	for error in result["errors"]:
		push_error(error)
	quit(0 if result["errors"].is_empty() else 1)
