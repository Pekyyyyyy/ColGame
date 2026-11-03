extends SceneTree

const RESOURCE_PATHS := {
	"rabbit": "res://assets/Arts/Animations/rabbit_sprite_frames.tres",
	"dog": "res://assets/Arts/Animations/dog_sprite_frames.tres",
	"pig": "res://assets/Arts/Animations/pig_sprite_frames.tres",
	"monkey": "res://assets/Arts/Animations/monkey_sprite_frames.tres",
}
const SCENE_PATHS := {
	"rabbit": "res://scenes/art/rabbit_sprite.tscn",
	"dog": "res://scenes/art/dog_sprite.tscn",
	"pig": "res://scenes/art/pig_sprite.tscn",
	"monkey": "res://scenes/art/monkey_sprite.tscn",
}
const EXPECTED_FRAMES := {
	"rabbit": {"base": 1, "idle": 4, "move": 5},
	"dog": {"base": 1, "idle": 4, "move": 5},
	"monkey": {"base": 1, "idle": 4, "move": 5},
	"pig": {
		"base": 1,
		"idle": 4,
		"move": 5,
		"dash": 1,
		"charge": 4,
		"launched": 1,
		"stunned": 4,
		"dead": 4,
	},
}


func _initialize() -> void:
	var errors: Array[String] = []
	for slug in RESOURCE_PATHS:
		_validate_resource(slug, errors)
		_validate_scene(slug, errors)
	for error in errors:
		push_error(error)
	if errors.is_empty():
		print("美术动画校验通过：4 套 SpriteFrames，4 个可实例化场景。")
	quit(0 if errors.is_empty() else 1)


func _validate_resource(slug: String, errors: Array[String]) -> void:
	var path: String = RESOURCE_PATHS[slug]
	var frames := load(path) as SpriteFrames
	if frames == null:
		errors.append("无法载入 %s" % path)
		return
	for animation_name in EXPECTED_FRAMES[slug]:
		var expected: int = EXPECTED_FRAMES[slug][animation_name]
		if not frames.has_animation(animation_name):
			errors.append("%s 缺少动画 %s" % [path, animation_name])
			continue
		var actual := frames.get_frame_count(animation_name)
		if actual != expected:
			errors.append(
				"%s/%s 帧数错误：应为 %d，实际 %d"
				% [path, animation_name, expected, actual]
			)
		for index in range(actual):
			var texture := frames.get_frame_texture(animation_name, index)
			if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
				errors.append(
					"%s/%s 第 %d 帧无效" % [path, animation_name, index]
				)
			elif texture is AtlasTexture and not Rect2(Vector2.ZERO, texture.atlas.get_size()).encloses(texture.region):
				errors.append("%s/%s 第 %d 帧超出导入纹理边界" % [path, animation_name, index])


func _validate_scene(slug: String, errors: Array[String]) -> void:
	var path: String = SCENE_PATHS[slug]
	var packed := load(path) as PackedScene
	if packed == null:
		errors.append("无法载入场景 %s" % path)
		return
	var instance := packed.instantiate()
	if not instance is AnimatedSprite2D:
		errors.append("%s 根节点不是 AnimatedSprite2D" % path)
	elif instance.sprite_frames == null:
		errors.append("%s 没有绑定 SpriteFrames" % path)
	instance.free()
