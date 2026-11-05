extends RefCounted
class_name WorldPropArt
## Shared atlas views of the existing artwork. Source PNGs and authored clips stay intact.
const CAN := FieldItemRules.Kind.CAN
const BELL := FieldItemRules.Kind.BELL
const TRAP := 3
const FRAMES := {
	CAN: preload("res://assets/Arts/Animations/bait can.tres"),
	BELL: preload("res://assets/Arts/Animations/pathfinder bell.tres"),
	TRAP: preload("res://assets/Arts/Animations/trap.tres"),
}
# Pixel bounds inside each authored frame. Shared bounds keep the bell swing registered.
const CROPS := {
	CAN: {&"base": Rect2(502, 671, 1013, 1133), &"fall": Rect2(502, 1115, 1013, 689)},
	BELL: {&"base": Rect2(531, 681, 831, 1052), &"shake": Rect2(531, 681, 831, 1052), &"broken": Rect2(492, 949, 955, 902)},
	TRAP: {&"base": Rect2(584, 669, 936, 1071), &"attack": Rect2(584, 669, 936, 1071)},
}
static var _textures: Dictionary = {}

static func texture(kind: int, clip: StringName = &"base", age_ticks: float = 0.0) -> Texture2D:
	if not FRAMES.has(kind):
		return null
	var frames: SpriteFrames = FRAMES[kind]
	var count := frames.get_frame_count(clip)
	var index := clampi(int(maxf(0, age_ticks) * frames.get_animation_speed(clip) / 60.0), 0, count - 1)
	var key := "%d:%s:%d" % [kind, clip, index]
	if not _textures.has(key):
		var source := frames.get_frame_texture(clip, index) as AtlasTexture
		var atlas := AtlasTexture.new()
		atlas.atlas = source.atlas
		var crop: Rect2 = CROPS[kind][clip]
		atlas.region = Rect2(source.region.position + crop.position, crop.size)
		_textures[key] = atlas
	return _textures[key]

static func item_rect(kind: int, point: Vector2, clip: StringName, diameter: float) -> Rect2:
	var image := texture(kind, clip)
	var size := image.get_size() * diameter / maxf(image.get_width(), image.get_height())
	return Rect2(point + Vector2(-size.x * 0.5, -size.y + diameter * 0.23), size)

static func draw_item(canvas: CanvasItem, kind: int, point: Vector2, clip: StringName = &"base", age_ticks: float = 0.0, diameter: float = 24.0, tint: Color = Color.WHITE) -> void:
	canvas.draw_texture_rect(texture(kind, clip, age_ticks), item_rect(kind, point, clip, diameter), false, tint)

static func device_clip(item: Dictionary, tick: float, bell_interval: int) -> StringName:
	if item.kind == CAN:
		return &"fall"
	return &"shake" if bell_age(item, tick, bell_interval) < 37.5 else &"base"

static func bell_age(item: Dictionary, tick: float, interval: int) -> float:
	return maxf(0, tick - (int(item.next_sound) - maxi(1, interval)))
