extends CanvasLayer
class_name ColGameUI

signal host_requested(display_name: String)
signal solo_requested(display_name: String)
signal ai_count_requested(amount: int)
signal join_requested(address: String, display_name: String)
signal ready_requested(value: bool)
signal start_requested
signal leave_requested
signal lobby_requested

var root: Control
var panel: PanelContainer
var content: VBoxContainer
var notice_label: Label
var hud: Label
var cooldown: ProgressBar
var _room: Dictionary = {}
var _name := "Player"
var _address := "127.0.0.1"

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
	panel.custom_minimum_size = Vector2(520, 480)
	center.add_child(panel)
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	notice_label = Label.new()
	notice_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	notice_label.offset_left = 32
	notice_label.offset_right = -32
	notice_label.offset_top = -44
	notice_label.offset_bottom = -16
	notice_label.add_theme_color_override("font_color", Color("ffcc71"))
	root.add_child(notice_label)
	hud = Label.new()
	hud.position = Vector2(32, 20)
	root.add_child(hud)
	cooldown = ProgressBar.new()
	cooldown.position = Vector2(32, 55)
	cooldown.size = Vector2(220, 12)
	cooldown.max_value = 1.0
	cooldown.show_percentage = false
	root.add_child(cooldown)
	show_menu()

func _clear() -> void:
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

func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 38
	button.pressed.connect(callback)
	content.add_child(button)
	return button

func show_menu() -> void:
	_clear()
	_label("COLGAME", 38)
	_label("听见动静，找到背后。", 22)
	_label("单人 / 局域网 · 最多 8 名角色 · 俯视派对竞技", 16)
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "玩家名字"
	name_edit.text = _name
	name_edit.max_length = 24
	name_edit.text_changed.connect(func(value): _name = value)
	content.add_child(name_edit)
	_button("单人开始 · 3 个 AI", func(): solo_requested.emit(_name))
	_button("创建房间", func(): host_requested.emit(_name))
	var address_edit := LineEdit.new()
	address_edit.placeholder_text = "房主的局域网 IPv4"
	address_edit.text = _address
	address_edit.text_changed.connect(func(value): _address = value)
	content.add_child(address_edit)
	_button("加入房间", func(): join_requested.emit(_address, _name))
	_label("WASD / 方向键移动 · 空格冲刺 · F11 全屏 · Esc 退出", 14)

func show_room(snapshot: Dictionary) -> void:
	_room = snapshot
	match snapshot.phase:
		"menu":
			show_menu()
		"connecting", "loading", "settling":
			_clear()
			_label("正在连接…" if snapshot.phase == "connecting" else "正在返回大厅…" if snapshot.phase == "settling" else "等待所有玩家加载…", 28)
			_button("退出房间", func(): leave_requested.emit())
		"lobby":
			_clear()
			_label("%s / %d 名角色" % ["单人大厅" if snapshot.get("offline", false) else "房间", snapshot.players.size()], 30)
			_label("可调整 AI 数量后再次开局" if snapshot.get("offline", false) else "UDP 24870 · 支持 AI · 只有房主也能开局", 15)
			var ai_count := 0
			var player_list := VBoxContainer.new()
			player_list.add_theme_constant_override("separation", 4)
			content.add_child(player_list)
			for id in snapshot.players:
				var player: Dictionary = snapshot.players[id]
				var is_ai: bool = player.get("is_ai", false)
				ai_count += int(is_ai)
				_label("%s%s    %s" % [player.name, "  [主机控制]" if is_ai else "  [房主]" if id == 1 else "", "已准备" if player.ready else "等待准备"], 16, player_list)
			var ready_value: bool = snapshot.players.get(snapshot.local_id, {}).get("ready", false)
			if snapshot.host:
				var ai_controls := HBoxContainer.new()
				content.add_child(ai_controls)
				for amount in [-1, 1]:
					var button := Button.new()
					button.text = "移除 AI" if amount < 0 else "添加 AI"
					button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					button.disabled = ai_count == 0 if amount < 0 else snapshot.players.size() >= 8
					button.pressed.connect(func(): ai_count_requested.emit(amount))
					ai_controls.add_child(button)
				_button("开始对局" if snapshot.players.size() > 1 else "开始对局 · 自动添加 3 个 AI", func(): start_requested.emit())
			else:
				_button("取消准备" if ready_value else "准备", func(): ready_requested.emit(not ready_value))
			_button("退出房间", func(): leave_requested.emit())
		"playing":
			panel.hide()
			hud.show()
			cooldown.show()
			hud.text = "准备开始…"
			notice_label.text = "WASD 移动 · 空格冲刺 · 从背后冲撞击杀 · F11 全屏 · Esc 退出"

func show_status(data: Dictionary) -> void:
	hud.text = "%d / %d 存活    %02d:%02d    %s" % [data.alive, data.total, data.seconds / 60, data.seconds % 60, "本局已淘汰" if data.dead else "冲刺就绪" if data.cooldown >= 1.0 else "冲刺恢复中"]
	cooldown.value = data.cooldown

func show_result(result: Dictionary) -> void:
	_clear()
	_label("回合结束", 34)
	var names: PackedStringArray = []
	for id in result.survivors:
		names.append(_room.players.get(id, {}).get("name", str(id)))
	_label("胜者：" + ", ".join(names) if names.size() == 1 else "平局", 25)
	for id in result.scores:
		_label("%s    击杀 %d" % [_room.players.get(id, {}).get("name", str(id)), result.scores[id]], 18)
	if _room.get("host", false):
		_button("返回大厅 / 再来一局", func(): lobby_requested.emit())
	else:
		_label("等待房主返回大厅", 16)
	_button("退出房间", func(): leave_requested.emit())

func show_notice(message: String) -> void:
	notice_label.text = message
