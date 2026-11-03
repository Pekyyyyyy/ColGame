extends CanvasLayer
class_name ColGameUI

signal host_requested(display_name: String)
signal solo_requested(display_name: String)
signal setup_requested(mode: int, address: String, display_name: String, ai_count: int, options: Dictionary)
signal settings_requested(options: Dictionary)
signal character_requested(member: int, character: int)
signal ai_count_requested(amount: int)
signal join_requested(address: String, display_name: String)
signal ready_requested(value: bool)
signal start_requested
signal leave_requested
signal lobby_requested

const RoomControls := preload("res://scripts/ui/room_controls.gd")
const RoomBoard := preload("res://scripts/ui/room_board.gd")
const OfflineLobby := preload("res://scripts/ui/offline_lobby.gd")
var board: RoomControls
var root: Control
var panel: PanelContainer
var content: VBoxContainer
var notice_label: Label
var hud: Label
var cooldown: ProgressBar
var page := "menu"
var _room: Dictionary = {}
var _name := "Player"
var _address := "127.0.0.1"
var _mode := 0
var _ai_count := 3
var _options := {"rear_hit": false, "environment": true, "high_points": true, "zone": true}

func _ready() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = preload("res://resources/ui_theme.tres")
	add_child(root)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(740, 500)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	margin.add_child(content)
	notice_label = Label.new()
	notice_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	notice_label.offset_left = 24
	notice_label.offset_right = -24
	notice_label.offset_top = -52
	notice_label.offset_bottom = -12
	notice_label.add_theme_color_override("font_color", Color("eac47b"))
	notice_label.add_theme_font_size_override("font_size", 16)
	notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(notice_label)
	hud = Label.new()
	hud.position = Vector2(24, 18)
	hud.add_theme_font_size_override("font_size", 18)
	root.add_child(hud)
	cooldown = ProgressBar.new()
	cooldown.position = Vector2(24, 108)
	cooldown.size = Vector2(220, 10)
	cooldown.max_value = 1.0
	cooldown.show_percentage = false
	root.add_child(cooldown)
	show_menu()

func _clear() -> void:
	if board and board.get_parent() == root:
		root.remove_child(board)
		board.queue_free()
	board = null
	panel.remove_theme_stylebox_override("panel")
	panel.custom_minimum_size = Vector2(740, 500)
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	panel.show()
	hud.hide()
	cooldown.hide()
	notice_label.text = ""

func _label(text: String, size: int = 20, parent: BoxContainer = null) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	(parent if parent else content).add_child(label)
	return label

func _button(text: String, callback: Callable, parent: BoxContainer = null) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	button.pressed.connect(callback)
	(parent if parent else content).add_child(button)
	return button

func show_menu() -> void:
	page = "menu"
	_clear()
	_label("COLGAME", 52)
	_label("循声探索，蓄力交锋。", 26)
	var space := Control.new()
	space.custom_minimum_size.y = 35
	content.add_child(space)
	_button("开始游戏", show_setup)
	_button("退出", func(): get_tree().quit())
	_label("WASD 移动  /  鼠标瞄准  /  空格蓄力  /  E 攀梯或使用道具  /  G 丢弃", 16)

func show_setup() -> void:
	page = "setup"
	_clear()
	panel.add_theme_stylebox_override("panel", RoomBoard.box(RoomBoard.INK, RoomBoard.EDGE))
	_label("COLGAME     /     CONNECTION", 14).add_theme_color_override("font_color", RoomBoard.LIME)
	_label("连接设置", 34)
	_label("进入备战室后可以选择角色、配置陪练和调整规则。", 17)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 32)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 320
	columns.add_child(left)
	_label("连接方式", 16, left)
	var mode := OptionButton.new()
	for option in ["离线 · 与 AI 游玩", "局域网 · 创建房间", "局域网 · 加入房间"]:
		mode.add_item(option)
	mode.select(_mode)
	mode.item_selected.connect(func(index): _mode = index; show_setup())
	left.add_child(mode)
	_label("玩家名字", 16, left)
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "玩家名字"
	name_edit.text = _name
	name_edit.max_length = 24
	name_edit.text_changed.connect(func(value): _name = value)
	left.add_child(name_edit)
	if _mode == 2:
		_label("房主地址", 16, left)
		var address := LineEdit.new()
		address.placeholder_text = "房主的局域网 IPv4"
		address.text = _address
		address.text_changed.connect(func(value): _address = value)
		left.add_child(address)
	var right := VBoxContainer.new()
	columns.add_child(right)
	_label("可用角色  /  04", 16, right)
	var portraits := HBoxContainer.new()
	right.add_child(portraits)
	for frames: SpriteFrames in Session.ANIMALS.frames:
		var portrait := TextureRect.new()
		portrait.texture = frames.get_frame_texture(&"idle", 0)
		portrait.custom_minimum_size = Vector2(72, 88)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portraits.add_child(portrait)
	var enter := _button("连接房间" if _mode == 2 else "进入备战室   →", func(): setup_requested.emit(_mode, _address, _name, _ai_count, _options.duplicate()))
	enter.add_theme_stylebox_override("normal", RoomBoard.box(RoomBoard.LIME, RoomBoard.LIME))
	enter.add_theme_color_override("font_color", RoomBoard.INK)
	_button("返回主界面", show_menu)

func show_room(snapshot: Dictionary) -> void:
	_room = snapshot
	match snapshot.phase:
		"menu":
			show_menu()
		"connecting", "loading", "settling":
			page = "loading"
			_clear()
			_label("正在连接…" if snapshot.phase == "connecting" else "正在返回房间设置…" if snapshot.phase == "settling" else "正在载入地图…", 28)
			_button("返回主界面", func(): leave_requested.emit())
		"lobby":
			if page != "room" or board == null:
				_clear()
				if snapshot.get("offline", false):
					panel.hide()
					board = OfflineLobby.new()
					root.add_child(board)
					root.move_child(board, notice_label.get_index())
					board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				else:
					panel.add_theme_stylebox_override("panel", RoomBoard.box(RoomBoard.INK, RoomBoard.EDGE))
					board = RoomBoard.new()
					content.add_child(board)
				board.character_requested.connect(character_requested.emit)
				board.ai_requested.connect(ai_count_requested.emit)
				board.settings_requested.connect(settings_requested.emit)
				board.ready_requested.connect(ready_requested.emit)
				board.start_requested.connect(start_requested.emit)
				board.leave_requested.connect(leave_requested.emit)
			page = "room"
			board.update_room(snapshot)
		"playing":
			page = "playing"
			panel.hide()
			hud.show()
			cooldown.show()
			hud.text = "准备开始…"
			notice_label.text = "WASD 移动 · 鼠标瞄准 · 空格蓄力 · E 攀梯或使用道具 · G 丢弃 · Tab 切换观战 · Esc 退出"

func show_status(data: Dictionary) -> void:
	var countdown: int = data.get("countdown", 0)
	if countdown > 0:
		hud.text = "%d 秒后开始\n最后一名存活者获胜" % countdown
		return
	var action := "蓄力中" if data.get("charge", false) else "冲撞就绪" if data.cooldown >= 1.0 else "冲撞冷却"
	var observed_name: String = _room.get("players", {}).get(data.get("observer", 0), {}).get("name", "玩家")
	hud.text = "%d / %d 存活    %02d:%02d    %s\n%s" % [data.alive, data.total, data.seconds / 60, data.seconds % 60, "观战 " + observed_name if data.dead else action, data.get("zone", "")]
	if not data.get("pressure", "").is_empty():
		hud.text += "    " + data.pressure
	if data.get("outside", -1.0) >= 0:
		hud.text += "    圈外 %.1f 秒后淘汰" % data.outside
	if data.get("platform", 0.0) > 0:
		hud.text += "\n高点剩余 %.1f 秒    %s" % [data.platform, data.get("interaction", "")]
	elif not data.get("interaction", "").is_empty():
		hud.text += "\n" + data.interaction
	cooldown.value = data.cooldown

func show_result(result: Dictionary) -> void:
	page = "result"
	_clear()
	var names: PackedStringArray = []
	for id in result.survivors:
		names.append(_room.players.get(id, {}).get("name", str(id)))
	_label("胜者：" + ", ".join(names) if names.size() == 1 else "本局平局", 34)
	for id in result.scores:
		var record: Dictionary = result.get("deaths", {}).get(id, {})
		_label("%s  ·  淘汰 %d  ·  存活 %.1f 秒  ·  %s" % [_room.players.get(id, {}).get("name", str(id)), result.scores[id], record.get("time", result.get("elapsed", 0.0)), record.get("cause", "存活")], 16)
	if _room.get("host", false):
		_button("返回房间设置", func(): lobby_requested.emit())
	else:
		_label("等待房主返回房间设置", 16)
	_button("返回主界面", func(): leave_requested.emit())

func show_notice(message: String) -> void:
	notice_label.text = message
