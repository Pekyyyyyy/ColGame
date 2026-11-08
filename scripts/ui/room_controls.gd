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
const INK := Color("1c1411")
const TILE := Color("34231c")
const EDGE := Color("76513f")
const MUTED := Color("c9b49e")
const WHITE := Color("fff2df")
const LIME := Color("f3b447")
const ACTIVE := Color("513022")
const HOVER := Color("62402c")
const PRESSED := Color("7b5132")
const RULES := {"environment": "怪物与陷阱", "high_points": "高点争夺", "zone": "安全区收缩", "rear_hit": "仅背部命中可淘汰"}

var room: Dictionary
var accent := LIME

@abstract func update_room(snapshot: Dictionary) -> void

func dismiss_overlay() -> bool:
	return false

func _brand(parent: Control) -> Label:
	for i in 4:
		var height: int = [12, 23, 30, 18][i]
		var bar := ColorRect.new()
		bar.name = "BrandBar_%d" % i
		bar.color = LIME
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(bar)
		bar.position = Vector2(38 + 6 * i, 32 - height / 2.0)
		bar.size = Vector2(3, height)
	var logo := _label(parent, "HEY，BUMP", Rect2(70, 10, 205, 45), 25, WHITE)
	logo.name = "BrandLogo"
	return logo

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
	button.add_theme_stylebox_override("normal", box(accent if primary else ACTIVE if active else TILE, accent if active or primary else EDGE))
	button.add_theme_stylebox_override("hover", box(Color("ffd27a") if primary else HOVER, accent))
	button.add_theme_stylebox_override("pressed", box(Color("d99c34") if primary else PRESSED, accent))
	button.add_theme_stylebox_override("disabled", box(TILE, EDGE))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, INK if primary else WHITE)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.pressed.connect(callback)
	parent.add_child(button)
	button.position = rect.position
	button.size = rect.size
	return button

func _portrait(parent: Control, index: int, rect: Rect2) -> void:
	var image := TextureRect.new()
	image.texture = ANIMALS.portrait(index)
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(image)
	image.position = rect.position
	image.size = rect.size
