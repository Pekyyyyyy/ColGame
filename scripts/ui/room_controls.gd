@abstract
extends Control
## 离线与局域网备战界面共用的命令与基础控件。
signal character_requested(member: int, character: int)
signal ai_requested(delta: int)
signal settings_requested(options: Dictionary)
signal ready_requested(value: bool)
signal start_requested
signal leave_requested

const ANIMALS := preload("res://resources/animal_lineup.tres")
const INK := Color("101817")
const TILE := Color("1b2725")
const EDGE := Color("354440")
const MUTED := Color("a0b1a9")
const WHITE := Color("eff4ea")
const LIME := Color("cff389")
const RULES := {"environment": "怪物与陷阱", "high_points": "高点争夺", "zone": "安全区收缩", "rear_hit": "仅背部命中可淘汰"}

var room: Dictionary
var accent := LIME

@abstract func update_room(snapshot: Dictionary) -> void

func dismiss_overlay() -> bool:
	return false

static func box(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	return style

func _label(parent: Control, caption: String, rect: Rect2, font_size: int, tint: Color = WHITE) -> Label:
	var label := Label.new()
	label.text = caption
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	label.position = rect.position
	label.size = rect.size
	return label

func _button(parent: Control, caption: String, rect: Rect2, callback: Callable, active := false, primary := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", box(accent if primary else Color("29392f") if active else TILE, accent if active or primary else EDGE))
	button.add_theme_stylebox_override("hover", box(Color("deffa4") if primary else Color("314336"), accent))
	button.add_theme_stylebox_override("pressed", box(Color("a9cc75") if primary else Color("384b3a"), accent))
	button.add_theme_stylebox_override("disabled", box(TILE, EDGE))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, INK if primary else WHITE)
	button.pressed.connect(callback)
	parent.add_child(button)
	button.position = rect.position
	button.size = rect.size
	return button

func _portrait(parent: Control, index: int, rect: Rect2) -> void:
	var image := TextureRect.new()
	image.texture = ANIMALS.frames[index].get_frame_texture(&"idle", 0)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	image.position = rect.position
	image.size = rect.size
