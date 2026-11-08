extends Control
## 预览台只播放角色素材，不创建物理或网络角色。
const FRAME_CELL_SIZE := 2050.0
var animal := AnimatedSprite2D.new()

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	animal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	animal.material = CrayonStyle.make_material(0.13, 1.0, true)
	add_child(animal)
	resized.connect(_place_animal)
	_place_animal()

func _place_animal() -> void:
	animal.position = size * Vector2(0.52, 0.52)
	animal.scale = Vector2.ONE * minf(size.x / 350.0, size.y / 310.0) * 256.0 / FRAME_CELL_SIZE
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("271912"))
	for x in range(0, int(size.x), 24):
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color("47291e"))
	for y in range(0, int(size.y), 24):
		draw_line(Vector2(0, y), Vector2(size.x, y), Color("47291e"))
	# Topographic contours frame the specimen without crossing its face.
	for origin: Vector2 in [Vector2(size.x + 24, -15), Vector2(-65, size.y + 30)]:
		for ring in range(4, 14):
			var points := PackedVector2Array()
			for step in 81:
				var angle := TAU * step / 80.0
				var radius := ring * (13.0 + sin(angle * 3.0) * 1.5 + cos(angle * 5.0))
				points.append(origin + Vector2(cos(angle) * radius, sin(angle) * radius * 0.8))
			draw_polyline(points, Color("6a3b28"), 1.0, true)
	var pad := size * Vector2(0.52, 0.77)
	draw_set_transform(pad, 0.0, Vector2(1.0, 0.18))
	draw_circle(Vector2.ZERO, 88.0, Color("1b100c"))
	draw_arc(Vector2.ZERO, 94.0, 0, TAU, 96, Color("8a5639"), 2.0, true)
	draw_arc(Vector2.ZERO, 105.0, 0.12, PI * 0.77, 50, Color("f3b447"), 3.0, true)
	draw_set_transform(Vector2.ZERO)
	for x in range(16, int(size.x) - 12, 12):
		var tick := 6 if (x - 16) % 60 == 0 else 3
		draw_line(Vector2(x, size.y - tick), Vector2(x, size.y), Color("8b6047"))
