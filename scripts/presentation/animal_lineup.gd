class_name AnimalLineup extends Resource
## 房间预览与正式对局共用的有序角色动画。
@export var frames: Array[SpriteFrames]

func animal_name(index: int) -> String:
	return frames[index].resource_name.trim_suffix(" SpriteFrames")

func callsign(index: int) -> String:
	return frames[index].resource_path.get_file().trim_suffix("_sprite_frames.tres").to_upper()
