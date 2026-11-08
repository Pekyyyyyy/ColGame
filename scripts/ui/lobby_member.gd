extends BaseButton
## 一个可聚焦的席位。动物与头顶名牌共享同一个点击区。
const MINT := Color("f3b447")
const FRAME_CELL_SIZE := 2050.0
var animal := AnimatedSprite2D.new()
var _title := Label.new()
var _detail := Label.new()
var _selected := false
var _plate := Rect2()
var _foot_width := 0.0

func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_ALL
	animal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	animal.material = CrayonStyle.make_material(0.15, 1.0, true)
	add_child(animal)
	for caption: Label in [_title, _detail]:
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(caption)
	_title.add_theme_font_size_override("font_size", 17)
	_detail.add_theme_font_size_override("font_size", 13)
	for event: Signal in [focus_entered, focus_exited, mouse_entered, mouse_exited]:
		event.connect(queue_redraw)

func arrange(feet: Vector2, extent: float, faces_right: bool) -> void:
	# Imported animation cells share a ground line near 86% of their height.
	size = Vector2(maxf(146, extent * 0.78), extent * 0.73 + 54)
	position = feet - Vector2(size.x / 2.0, size.y)
	animal.position = Vector2(size.x / 2.0, size.y - extent * 0.36)
	animal.scale = Vector2.ONE * extent / FRAME_CELL_SIZE
	animal.flip_h = faces_right
	_foot_width = extent * 0.33
	var width := minf(180, size.x)
	_plate = Rect2((size.x - width) * 0.5, 0, width, 45)
	_title.position = _plate.position + Vector2(10, 1)
	_detail.position = _plate.position + Vector2(10, 23)
	_title.size = Vector2(width - 20, 23)
	_detail.size = Vector2(width - 20, 19)
	queue_redraw()

func present(frames: SpriteFrames, action: StringName, title: String, detail: String, selected: bool) -> void:
	if animal.sprite_frames != frames:
		animal.sprite_frames = frames
	if animal.animation != action or not animal.is_playing():
		animal.play(action)
	_title.text = title
	_detail.text = detail
	tooltip_text = title + " · " + detail
	_selected = selected
	_detail.modulate = Color("ffdba0") if selected else Color("d8c5b3")
	queue_redraw()

func _draw() -> void:
	var lit := _selected or is_hovered() or has_focus()
	var edge := MINT if lit else Color("9b7158aa")
	draw_set_transform(Vector2(size.x * 0.5, size.y), 0, Vector2(1, 0.15))
	draw_circle(Vector2.ZERO, _foot_width, Color("160a0788"))
	draw_arc(Vector2.ZERO, _foot_width, 0, TAU, 80, edge, 2, true)
	draw_set_transform(Vector2.ZERO)
	draw_rect(_plate, Color("1b100ce5"))
	draw_rect(Rect2(_plate.position, Vector2(3, _plate.size.y)), edge)
	draw_line(Vector2(size.x * 0.5, 45), Vector2(size.x * 0.5, 55), edge)
