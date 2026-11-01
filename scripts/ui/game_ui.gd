extends CanvasLayer
class_name ColGameUI

signal host_requested(display_name: String)
signal solo_requested(display_name: String)
signal setup_requested(mode: int, address: String, display_name: String, ai_count: int, options: Dictionary)
signal settings_requested(options: Dictionary)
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

func _rule_controls(parent: BoxContainer, options: Dictionary, editable: bool, callback: Callable) -> void:
	for pair in [["environment", "怪物与陷阱"], ["high_points", "高点争夺"], ["zone", "安全区收缩"], ["rear_hit", "仅背部命中可淘汰"]]:
		var check := CheckButton.new()
		check.text = pair[1]
		check.button_pressed = options.get(pair[0], false)
		check.disabled = not editable
		var key: String = pair[0]
		check.toggled.connect(func(value): callback.call({key: value}))
		parent.add_child(check)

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
	_label("WASD 移动  /  鼠标瞄准  /  空格蓄力  /  E 攀梯", 16)

func show_setup() -> void:
	page = "setup"
	_clear()
	_label("房间设置", 32)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 30)
	content.add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 320
	columns.add_child(left)
	var right := VBoxContainer.new()
	columns.add_child(right)
	_label("连接方式", 18, left)
	var mode := OptionButton.new()
	for option in ["离线 · 与 AI 游玩", "局域网 · 创建房间", "局域网 · 加入房间"]:
		mode.add_item(option)
	mode.select(_mode)
	mode.item_selected.connect(func(index): _mode = index; show_setup())
	left.add_child(mode)
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "玩家名字"
	name_edit.text = _name
	name_edit.max_length = 24
	name_edit.text_changed.connect(func(value): _name = value)
	left.add_child(name_edit)
	if _mode == 2:
		var address := LineEdit.new()
		address.placeholder_text = "房主的局域网 IPv4"
		address.text = _address
		address.text_changed.connect(func(value): _address = value)
		left.add_child(address)
		_label("加入后由房主设置规则。", 16, right)
	else:
		_label("AI 数量", 16, left)
		_ai_count = clampi(_ai_count, 1 if _mode == 0 else 0, 7)
		var count := SpinBox.new()
		count.min_value = 1 if _mode == 0 else 0
		count.max_value = 7
		count.value = _ai_count
		count.value_changed.connect(func(value): _ai_count = int(value))
		left.add_child(count)
		_rule_controls(right, _options, true, func(changes): _options.merge(changes, true))
	_button("进入游戏" if _mode == 0 else "创建房间" if _mode == 1 else "连接房间", func(): setup_requested.emit(_mode, _address, _name, _ai_count, _options.duplicate()))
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
			page = "room"
			_clear()
			_label("房间设置  ·  %s" % ("离线" if snapshot.get("offline", false) else "局域网"), 30)
			var columns := HBoxContainer.new()
			columns.add_theme_constant_override("separation", 30)
			content.add_child(columns)
			var players := VBoxContainer.new()
			players.custom_minimum_size.x = 320
			players.add_theme_constant_override("separation", 3)
			columns.add_child(players)
			var options := VBoxContainer.new()
			columns.add_child(options)
			_label("%d / 8 名角色" % snapshot.players.size(), 18, players)
			var ai_count := 0
			for id in snapshot.players:
				var player: Dictionary = snapshot.players[id]
				var is_ai: bool = player.get("is_ai", false)
				ai_count += int(is_ai)
				_label("%s%s  ·  %s" % [player.name, " [AI]" if is_ai else " [房主]" if id == 1 else "", "已准备" if player.ready else "未准备"], 16, players)
			_rule_controls(options, snapshot.get("settings", _options), snapshot.host, func(changes): settings_requested.emit(changes))
			if snapshot.host:
				var controls := HBoxContainer.new()
				content.add_child(controls)
				_button("减少 AI", func(): ai_count_requested.emit(-1), controls).disabled = ai_count == 0
				_button("增加 AI", func(): ai_count_requested.emit(1), controls).disabled = snapshot.players.size() >= 8
				var all_ready := true
				for player in snapshot.players.values():
					all_ready = all_ready and player.ready
				_button("进入游戏" if all_ready else "等待玩家准备", func(): start_requested.emit()).disabled = not all_ready
			else:
				var ready_value: bool = snapshot.players.get(snapshot.local_id, {}).get("ready", false)
				_button("取消准备" if ready_value else "准备进入游戏", func(): ready_requested.emit(not ready_value))
			_button("返回主界面", func(): leave_requested.emit())
		"playing":
			page = "playing"
			panel.hide()
			hud.show()
			cooldown.show()
			hud.text = "准备开始…"
			notice_label.text = "WASD 移动 · 鼠标瞄准 · 空格蓄力 · E 攀梯 · Tab 切换观战 · Esc 退出"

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
