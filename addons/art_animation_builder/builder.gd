@tool
extends RefCounted
## Scans the animal art folders and rebuilds one reusable SpriteFrames resource per animal.
##
## A one-frame image remains a one-frame animation. Multi-frame horizontal sheets are
## divided using their actual pixel width, so exact panel sizes do not need to be fixed.

const ART_ROOT := "res://assets/Arts"
const OUTPUT_DIR := "res://assets/Arts/Animations"
const BASE_FRAME_WIDTH := 2048.0

const ANIMAL_SLUGS := {
	"兔子": "rabbit",
	"狗": "dog",
	"猪": "pig",
	"猴子": "monkey",
}

# Add new file-name keywords here when another action is illustrated.
const ANIMATION_RULES := [
	{"keyword": "待机", "animation": &"idle", "fps": 8.0, "loop": true},
	{"keyword": "走动", "animation": &"move", "fps": 10.0, "loop": true},
	{"keyword": "冲撞", "animation": &"dash", "fps": 12.0, "loop": false},
	{"keyword": "蓄力", "animation": &"charge", "fps": 8.0, "loop": false},
	{"keyword": "弹飞空中", "animation": &"launched", "fps": 8.0, "loop": false},
	{"keyword": "攀爬", "animation": &"climb", "fps": 8.0, "loop": true},
	{"keyword": "死亡", "animation": &"dead", "fps": 8.0, "loop": false},
	{
		"keyword": "晕倒",
		"animation": &"stunned",
		"fps": 8.0,
		"loop": false,
		"alias": &"dead",
	},
	{"keyword": "基础图", "animation": &"base", "fps": 1.0, "loop": false},
]


static func build_all() -> Dictionary:
	var report := {
		"generated": [],
		"warnings": [],
		"errors": [],
		"animation_count": 0,
	}
	var art_root_absolute := ProjectSettings.globalize_path(ART_ROOT)
	if not DirAccess.dir_exists_absolute(art_root_absolute):
		report["errors"].append("找不到美术目录：%s" % ART_ROOT)
		return report

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	var animal_directories := DirAccess.get_directories_at(art_root_absolute)
	animal_directories.sort()

	for animal in animal_directories:
		if animal == OUTPUT_DIR.get_file():
			continue
		var animal_files := DirAccess.get_files_at(art_root_absolute.path_join(animal))
		if not _has_supported_images(animal_files):
			continue
		var frames := _build_animal_frames(animal, animal_files, report)
		if frames == null:
			continue

		var slug: String = ANIMAL_SLUGS.get(animal, animal)
		var output_path := OUTPUT_DIR.path_join("%s_sprite_frames.tres" % slug)
		var save_error := ResourceSaver.save(frames, output_path)
		if save_error != OK:
			report["errors"].append(
				"保存 %s 失败：%s" % [output_path, error_string(save_error)]
			)
			continue

		var saved_frames := ResourceLoader.load(output_path, "", ResourceLoader.CACHE_MODE_IGNORE) as SpriteFrames
		if saved_frames == null:
			report["errors"].append("保存后的动画资源无法重新载入：%s" % output_path)
			continue

		var stats := {
			"animal": animal,
			"path": output_path,
			"animations": saved_frames.get_animation_names(),
			"frames": _count_frames(saved_frames),
		}
		report["generated"].append(stats)
		report["animation_count"] += stats["animations"].size()

	return report


static func _build_animal_frames(
	animal: String,
	animal_files: PackedStringArray,
	report: Dictionary
) -> SpriteFrames:
	var sources := {}
	var extra_names := []

	for file_name in animal_files:
		if not _is_supported_image(file_name):
			continue
		var source_path := ART_ROOT.path_join(animal).path_join(file_name)
		var texture := ResourceLoader.load(source_path) as Texture2D
		if texture == null:
			report["errors"].append("无法载入图片，请等待 Godot 完成导入：%s" % source_path)
			continue

		var rule := _find_rule(file_name)
		var animation_name: StringName
		if rule.is_empty():
			animation_name = _extra_animation_name(file_name, animal)
			extra_names.append(animation_name)
			report["warnings"].append(
				"未识别的动作图片 %s，已使用动画名 %s。" % [source_path, animation_name]
			)
		else:
			animation_name = rule["animation"]

		if sources.has(animation_name):
			report["warnings"].append(
				"动作 %s 有多张图片，忽略 %s。" % [animation_name, source_path]
			)
			continue

		# Import size limits shrink the atlas. Count panels in the source and slice the imported texture.
		var source_image := Image.load_from_file(ProjectSettings.globalize_path(source_path))
		if source_image == null or source_image.is_empty():
			report["errors"].append("无法读取原图尺寸：%s" % source_path)
			continue
		var frame_count := maxi(1, roundi(source_image.get_width() / BASE_FRAME_WIDTH))
		sources[animation_name] = {
			"source": source_path,
			"textures": _slice_texture(texture, frame_count),
		}

	var frames := SpriteFrames.new()
	frames.resource_name = "%s SpriteFrames" % animal
	frames.remove_animation(&"default")
	var added := {}

	for rule in ANIMATION_RULES:
		var animation_name: StringName = rule["animation"]
		if not sources.has(animation_name) or added.has(animation_name):
			continue
		var textures: Array[Texture2D] = sources[animation_name]["textures"]
		_add_animation(frames, animation_name, textures, rule["fps"], rule["loop"])
		added[animation_name] = true
		if rule.has("alias"):
			var alias: StringName = rule["alias"]
			_add_animation(frames, alias, textures, rule["fps"], rule["loop"])
			added[alias] = true

	for animation_name in extra_names:
		if added.has(animation_name):
			continue
		var textures: Array[Texture2D] = sources[animation_name]["textures"]
		_add_animation(frames, animation_name, textures, 8.0, false)
		added[animation_name] = true

	if frames.get_animation_names().is_empty():
		report["errors"].append("%s 没有生成任何动画。" % animal)
		return null

	var source_files := {}
	for animation_name in sources:
		source_files[animation_name] = sources[animation_name]["source"]
	frames.set_meta("source_files", source_files)
	return frames


static func _slice_texture(texture: Texture2D, frame_count: int) -> Array[Texture2D]:
	var textures: Array[Texture2D] = []
	var image_width := texture.get_width()
	var image_height := texture.get_height()
	for index in range(frame_count):
		var left := floori(float(index) * image_width / frame_count)
		var right := floori(float(index + 1) * image_width / frame_count)
		var atlas := AtlasTexture.new()
		atlas.atlas = texture
		atlas.region = Rect2(left, 0, right - left, image_height)
		atlas.filter_clip = true
		textures.append(atlas)
	return textures


static func _add_animation(
	frames: SpriteFrames,
	animation_name: StringName,
	textures: Array[Texture2D],
	fps: float,
	loop: bool
) -> void:
	frames.add_animation(animation_name)
	frames.set_animation_speed(animation_name, fps)
	frames.set_animation_loop(animation_name, loop)
	for texture in textures:
		frames.add_frame(animation_name, texture)


static func _find_rule(file_name: String) -> Dictionary:
	for rule in ANIMATION_RULES:
		if file_name.contains(rule["keyword"]):
			return rule
	return {}


static func _extra_animation_name(file_name: String, animal: String) -> StringName:
	var action := file_name.get_basename().replace(animal, "").strip_edges()
	action = action.replace(" ", "_")
	if action.is_empty():
		action = "unnamed"
	return StringName("extra_%s" % action)


static func _has_supported_images(files: PackedStringArray) -> bool:
	for file_name in files:
		if _is_supported_image(file_name):
			return true
	return false


static func _is_supported_image(file_name: String) -> bool:
	var extension := file_name.get_extension().to_lower()
	return extension == "png" or extension == "webp"


static func _count_frames(frames: SpriteFrames) -> int:
	var count := 0
	for animation_name in frames.get_animation_names():
		count += frames.get_frame_count(animation_name)
	return count
