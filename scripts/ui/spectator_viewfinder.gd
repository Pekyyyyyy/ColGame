extends Control
## Local viewfinder chrome and a short signal pickup between cameras.

const SWITCH_SECONDS := 0.24
const INK := Color("291410")
const PAPER := Color("f7dcaf")
const AMBER := Color("e9a454")
const SIGNAL := Color("d64d2c")
const SWITCH_SHADER := preload("res://shaders/spectator_switch.gdshader")
const INSET := 16.0

var _station := -1
var _switch_layer: ColorRect
var _switch_tween: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_switch_layer = ColorRect.new()
	_switch_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_switch_layer.show_behind_parent = true
	_switch_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var signal_material := ShaderMaterial.new()
	signal_material.shader = SWITCH_SHADER
	_switch_layer.material = signal_material
	_switch_layer.hide()
	add_child(_switch_layer)
	_add_shortcut("Shift+Tab", false)
	_add_shortcut("Tab", true)
	resized.connect(queue_redraw)
	visibility_changed.connect(_reset_feed)

func show_station(station: int) -> void:
	if station == _station:
		return
	var switching := _station >= 0 and is_visible_in_tree()
	_station = station
	if not switching:
		return
	if _switch_tween:
		_switch_tween.kill()
	var signal_material := _switch_layer.material as ShaderMaterial
	signal_material.set_shader_parameter("progress", 0.0)
	_switch_layer.show()
	_switch_tween = create_tween()
	_switch_tween.tween_method(
		func(progress: float): signal_material.set_shader_parameter("progress", progress),
		0.0, 1.0, SWITCH_SECONDS
	)
	_switch_tween.tween_callback(_switch_layer.hide)

func _reset_feed() -> void:
	if is_visible_in_tree():
		return
	_station = -1
	if _switch_tween:
		_switch_tween.kill()
	_switch_layer.hide()

func _add_shortcut(text: String, right: bool) -> void:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", PAPER)
	label.add_theme_font_size_override("font_size", 19)
	add_child(label)
	label.set_anchors_preset(Control.PRESET_TOP_RIGHT if right else Control.PRESET_TOP_LEFT)
	label.offset_left = -158.0 if right else 42.0
	label.offset_right = label.offset_left + 116.0
	label.offset_top = 34.0
	label.offset_bottom = 70.0

func _draw() -> void:
	var top_left := Vector2(INSET, INSET)
	var top_right := Vector2(size.x - INSET, INSET)
	var bottom_left := Vector2(INSET, size.y - INSET)
	var bottom_right := size - Vector2.ONE * INSET
	_draw_corner(top_left, Vector2(1, 1))
	_draw_corner(top_right, Vector2(-1, 1))
	_draw_corner(bottom_left, Vector2(1, -1))
	_draw_corner(bottom_right, Vector2(-1, -1))

	_draw_key_plate(Vector2(36, 33), 1.0)
	_draw_key_plate(Vector2(size.x - 36, 33), -1.0)
	# The warm pilot light echoes the cover lettering without adding a title.
	var pilot := Vector2(size.x * 0.5, 31)
	draw_circle(pilot, 9.0, INK, true, -1.0, true)
	draw_circle(pilot, 4.0, SIGNAL, true, -1.0, true)

	var focus := size * 0.5
	var focus_ink := Color(PAPER, 0.32)
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(focus + direction * 13, focus + direction * 22, focus_ink, 1.5, true)

func _draw_corner(origin: Vector2, direction: Vector2) -> void:
	var stroke := PackedVector2Array([
		origin + Vector2(0, 45 * direction.y),
		origin + Vector2(1 * direction.x, 2 * direction.y),
		origin + Vector2(62 * direction.x, 0),
	])
	draw_polyline(stroke, INK, 8.0, true)
	draw_polyline(stroke, PAPER, 3.0, true)
	draw_line(origin + Vector2(9, 8) * direction, origin + Vector2(35, 8) * direction, AMBER, 2.0, true)

func _draw_key_plate(origin: Vector2, facing: float) -> void:
	var plate := PackedVector2Array([
		origin + Vector2(0, 3), origin + Vector2(123 * facing, 0),
		origin + Vector2(127 * facing, 34), origin + Vector2(4 * facing, 38),
	])
	draw_colored_polygon(plate, INK)
	plate.append(plate[0])
	draw_polyline(plate, AMBER, 2.0, true)
	var tip := origin + Vector2(13 * facing, 20)
	var caret := PackedVector2Array([tip + Vector2(5 * facing, -5), tip, tip + Vector2(5 * facing, 5)])
	draw_polyline(caret, SIGNAL, 3.0, true)
