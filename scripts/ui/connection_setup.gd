extends "res://scripts/ui/room_controls.gd"
## Connection form uses the lobby's design canvas, artwork and controls.
signal submitted(mode: int, address: String, player_name: String)
signal draft_changed(mode: int, address: String, player_name: String)
signal back_requested
signal queue_cancel_requested
const BACKDROP := preload("res://assets/ui/备战室背景.jpg")
var mode := 3
var room_title := ""
var room_code := ""
var busy := false
var listing := false
var address := "127.0.0.1"
var player_name := "Player"
var canvas := Control.new()
var queue_label: Label
var queue_cancel: Button

func _exit_tree() -> void:
	if busy and mode == 3:
		OnlineLobby.cancel_create()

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
	var captions := ["单机游玩", "本地开房", "地址连接", "创建房间", "加入房间"]
	for i in 3:
		var value: int = [0, 3, 4][i]
		var button := _button(canvas, captions[value], Rect2(48 + i * 226, 233, 212, 54), _select.bind(value), mode == value, mode == value)
		button.name = "Mode_%d" % value
	var hints := ["与 AI 对战", "同一网络中的本地房间", "高级连接：输入房主或服务器地址", "创建在线房间，分享房间码邀请好友", "输入房间码，或从下方房间列表加入"]
	_label(canvas, hints[mode], Rect2(48, 308, 670, 38), 20)
	_button(canvas, "本地开房", Rect2(48, 650, 150, 36), _select.bind(1)).name = "Mode_1"
	_button(canvas, "地址连接", Rect2(210, 650, 150, 36), _select.bind(2)).name = "Mode_2"
	if mode == 4:
		_button(canvas, "刷新房间列表", Rect2(48, 357, 220, 38), _refresh_rooms)
	for i in (0 if mode == 4 else ANIMALS.frames.size()):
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
	if mode in [2, 3, 4]:
		_label(sheet, "房间名称（可选）" if mode == 3 else "房间码" if mode == 4 else "房主或服务器地址", Rect2(28, 251, 414, 30), 18)
		var address_field := LineEdit.new()
		address_field.name = "ServerAddress"
		address_field.text = room_title if mode == 3 else room_code if mode == 4 else address
		address_field.placeholder_text = "给房间取个名字" if mode == 3 else "6 位字母和数字" if mode == 4 else "IP 或主机名，可附加 :端口"
		address_field.max_length = 6 if mode == 4 else 128
		sheet.add_child(address_field)
		address_field.position = Vector2(28, 292)
		address_field.size = Vector2(414, 47)
		address_field.text_changed.connect(func(value):
			if mode == 3: room_title = value
			elif mode == 4: room_code = value
			else: address = value
			draft_changed.emit(mode, address, player_name))
		address_field.text_submitted.connect(func(_value): _submit())
	name_field.text_submitted.connect(func(_value): _submit())
	queue_label = _label(sheet, "", Rect2(28, 350, 414, 42), 18)
	queue_cancel = _button(sheet, "取消排队", Rect2(28, 398, 414, 36), func(): queue_cancel_requested.emit())
	queue_cancel.name = "CancelQueue"
	queue_cancel.visible = false
	var enter := _button(sheet, "加入房间   →" if mode in [2, 4] else "创建房间   →" if mode == 3 else "进入备战大厅   →", Rect2(28, 445, 414, 55), _submit, false, true)
	enter.name = "Connect"
	_button(sheet, "返回主界面", Rect2(28, 515, 414, 36), func(): back_requested.emit())

func _submit() -> void:
	if not busy:
		var value := room_title if mode == 3 else room_code if mode == 4 else address
		submitted.emit(mode, value.strip_edges(), player_name.strip_edges())

func set_busy(value: bool, allow_cancel: bool = false) -> void:
	busy = value
	for button in canvas.find_children("*", "Button", true, false):
		button.disabled = value
	queue_cancel.visible = value and allow_cancel
	queue_cancel.disabled = false
	if not value:
		queue_label.text = ""

func show_queue(position: int) -> void:
	queue_label.text = "等待空闲房间 · 排队第 %d 位" % position

func _refresh_rooms() -> void:
	if listing or busy:
		return
	listing = true
	var response: Dictionary = await OnlineLobby.fetch_rooms()
	listing = false
	if mode != 4 or not is_inside_tree():
		return
	for child in canvas.get_children():
		if str(child.name).begins_with("OnlineRoom"):
			canvas.remove_child(child)
			child.queue_free()
	if response.has("error"):
		_label(canvas, str(response.error), Rect2(48, 410, 670, 80), 18).name = "OnlineRoomNotice"
		return
	var rooms: Array = response.get("rooms", [])
	if rooms.is_empty():
		_label(canvas, "暂无房间，可以创建一个邀请好友。", Rect2(48, 410, 670, 55), 20).name = "OnlineRoomNotice"
	for i in mini(4, rooms.size()):
		var entry: Dictionary = rooms[i]
		var button := _button(canvas, "%s   %d / 4   [%s]" % [entry.title, entry.players, entry.code], Rect2(48, 410 + i * 51, 670, 43), func():
			room_code = str(entry.code)
			_submit())
		button.name = "OnlineRoom%d" % i
		button.disabled = int(entry.players) >= 4 or entry.build != Session.BUILD
