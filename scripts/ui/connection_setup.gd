extends "res://scripts/ui/room_controls.gd"
## Connection form uses the lobby's design canvas, artwork and controls.
signal submitted(mode: int, address: String, player_name: String)
signal draft_changed(mode: int, address: String, player_name: String)
signal back_requested
const BACKDROP := preload("res://assets/ui/备战室背景.jpg")
var mode := 0
var address := "127.0.0.1"
var player_name := "Player"
var canvas := Control.new()

func _ready() -> void:
	var backdrop := TextureRect.new()
	backdrop.texture = BACKDROP
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(canvas)
	canvas.size = Vector2(1280, 720)
	resized.connect(_fit)
	_fit()
	_build()

func update_room(_snapshot: Dictionary) -> void:
	pass

func _fit() -> void:
	var factor := minf(size.x / 1280.0, size.y / 720.0)
	canvas.scale = Vector2.ONE * factor
	canvas.position = (size - canvas.size * factor) * 0.5

func _select(value: int) -> void:
	mode = value
	draft_changed.emit(mode, address, player_name)
	_build()
	(canvas.find_child("Mode_%d" % mode, true, false) as Button).grab_focus()

func _build() -> void:
	for child in canvas.get_children():
		canvas.remove_child(child)
		child.queue_free()
	_brand(canvas)
	_label(canvas, "选择游戏方式", Rect2(46, 140, 670, 64), 37)
	var captions := ["单机游玩", "创建房间", "加入房间"]
	for i in 3:
		var button := _button(canvas, captions[i], Rect2(48 + i * 226, 233, 212, 54), _select.bind(i), mode == i, mode == i)
		button.name = "Mode_%d" % i
	var hints := ["与 AI 对战", "创建房间，等待其他玩家加入", "输入房间地址"]
	_label(canvas, hints[mode], Rect2(48, 308, 670, 38), 20)
	for i in ANIMALS.frames.size():
		var animal := AnimatedSprite2D.new()
		animal.sprite_frames = ANIMALS.frames[i]
		animal.play(&"idle")
		animal.scale = Vector2.ONE * 0.095
		animal.position = Vector2(130 + i * 170, 500)
		animal.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		animal.material = CrayonStyle.make_material(0.095, 1.0, true)
		canvas.add_child(animal)
		_label(canvas, ANIMALS.animal_name(i), Rect2(83 + i * 170, 588, 115, 32), 18)
	var sheet := Panel.new()
	sheet.position = Vector2(760, 104)
	sheet.size = Vector2(470, 570)
	sheet.add_theme_stylebox_override("panel", box(Color("1b100cef"), EDGE))
	canvas.add_child(sheet)
	_label(sheet, captions[mode], Rect2(26, 65, 410, 52), 32)
	_label(sheet, "玩家名字", Rect2(28, 140, 410, 30), 18)
	var name_field := LineEdit.new()
	name_field.name = "PlayerName"
	name_field.text = player_name
	name_field.max_length = 24
	name_field.placeholder_text = "输入玩家名字"
	sheet.add_child(name_field)
	name_field.position = Vector2(28, 180)
	name_field.size = Vector2(414, 47)
	name_field.text_changed.connect(func(value): player_name = value; draft_changed.emit(mode, address, player_name))
	if mode == 2:
		_label(sheet, "房主或服务器地址", Rect2(28, 251, 414, 30), 18)
		var address_field := LineEdit.new()
		address_field.name = "ServerAddress"
		address_field.text = address
		address_field.placeholder_text = "IP 或主机名，可附加 :端口"
		sheet.add_child(address_field)
		address_field.position = Vector2(28, 292)
		address_field.size = Vector2(414, 47)
		address_field.text_changed.connect(func(value): address = value; draft_changed.emit(mode, address, player_name))
		address_field.text_submitted.connect(func(_value): _submit())
	name_field.text_submitted.connect(func(_value): _submit())
	var enter := _button(sheet, "连接房间   →" if mode == 2 else "进入备战大厅   →", Rect2(28, 445, 414, 55), _submit, false, true)
	enter.name = "Connect"
	_button(sheet, "返回主界面", Rect2(28, 515, 414, 36), func(): back_requested.emit())

func _submit() -> void:
	submitted.emit(mode, address.strip_edges(), player_name.strip_edges())
