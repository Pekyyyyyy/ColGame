class_name AnimalLineup extends Resource
## 房间预览与正式对局共用的有序角色动画。
@export var frames: Array[SpriteFrames]
## 与角色帧同序的专用头像。
@export var portraits: Array[Texture2D]

const PORTRAIT_CONTENT_REGION := Rect2(256, 128, 1600, 1600)
var _portrait_crops: Dictionary[int, AtlasTexture] = {}

func animal_name(index: int) -> String:
	return frames[index].resource_name.trim_suffix(" SpriteFrames")

func callsign(index: int) -> String:
	return frames[index].resource_path.get_file().trim_suffix("_sprite_frames.tres").to_upper()

func portrait(index: int) -> Texture2D:
	if index < 0 or index >= portraits.size() or portraits[index] == null:
		return null
	if not _portrait_crops.has(index):
		var crop := AtlasTexture.new()
		crop.atlas = portraits[index]
		crop.region = PORTRAIT_CONTENT_REGION
		_portrait_crops[index] = crop
	return _portrait_crops[index]
