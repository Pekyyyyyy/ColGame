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
var action_bar: HBoxContainer
var skill_label: Label
var skill_hint: Label
var cooldown: ProgressBar
var item_label: Label
var item_icon: TextureRect
var item_hint: Label
var item_heading: Label
var skill_heading: Label
var countdown_overlay: Control
var countdown_number: Label
var countdown_subtitle: Label
var elimination_overlay: Control
var elimination_reason: Label
var _elimination_shown := false
var _elimination_tween: Tween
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
	action_bar = HBoxContainer.new()
	action_bar.name = "ActionHUD"
	action_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	action_bar.offset_left = -474
	action_bar.offset_top = -142
	action_bar.offset_right = -24
	action_bar.offset_bottom = -64
	action_bar.alignment = BoxContainer.ALIGNMENT_END
	action_bar.add_theme_constant_override("separation", 8)
	action_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(action_bar)
	var item_content := _action_panel(action_bar, Vector2(246, 78))
	item_heading = _status_label(item_content, 11, RoomBoard.MUTED)
	item_heading.text = "道具 / ITEM"
	var item_row := HBoxContainer.new()
	item_row.add_theme_constant_override("separation", 8)
	item_content.add_child(item_row)
	item_icon = TextureRect.new()
	item_icon.custom_minimum_size = Vector2(26, 26)
	item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	item_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	item_row.add_child(item_icon)
	item_icon.hide()
	item_label = _status_label(item_row, 17)
	item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item_hint = _status_label(item_content, 12, RoomBoard.MUTED)
	var skill_content := _action_panel(action_bar, Vector2(186, 78))
	skill_heading = _status_label(skill_content, 11, RoomBoard.MUTED)
	skill_heading.text = "冲撞 / DASH"
	skill_label = _status_label(skill_content, 17)
	cooldown = ProgressBar.new()
	cooldown.custom_minimum_size = Vector2(0, 7)
	cooldown.max_value = 1.0
	cooldown.value = 1.0
	cooldown.show_percentage = false
	cooldown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cooldown.add_theme_stylebox_override("background", _hud_box(Color("0a1519cc"), RoomBoard.EDGE))
	cooldown.add_theme_stylebox_override("fill", _hud_box(RoomBoard.LIME, RoomBoard.LIME))
	skill_content.add_child(cooldown)
	skill_hint = _status_label(skill_content, 11, RoomBoard.MUTED)
	skill_hint.text = "空格 · 冲撞"
	countdown_overlay = Control.new()
	countdown_overlay.name = "MatchCountdown"
	countdown_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	countdown_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(countdown_overlay)
	var countdown_center := CenterContainer.new()
	countdown_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	countdown_center.offset_top = -56
	countdown_center.offset_bottom = -56
	countdown_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	countdown_overlay.add_child(countdown_center)
	var countdown_content := VBoxContainer.new()
	countdown_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	countdown_content.custom_minimum_size.x = 500
	countdown_content.add_theme_constant_override("separation", 0)
	countdown_center.add_child(countdown_content)
	var countdown_title := _status_label(countdown_content, 13, RoomBoard.LIME)
	countdown_title.text = "MATCH START  /  对局开始"
	countdown_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_number = _status_label(countdown_content, 112, RoomBoard.WHITE)
	countdown_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_number.add_theme_constant_override("outline_size", 5)
	countdown_number.add_theme_color_override("font_outline_color", Color("071115d9"))
	countdown_subtitle = _status_label(countdown_content, 22, RoomBoard.WHITE)
	countdown_subtitle.text = "最后一名存活者获胜"
	countdown_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_overlay.hide()
	elimination_overlay = Control.new()
	elimination_overlay.name = "EliminationNotice"
	elimination_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	elimination_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(elimination_overlay)
	var elimination_center := CenterContainer.new()
	elimination_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	elimination_center.offset_top = -58
	elimination_center.offset_bottom = -58
	elimination_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elimination_overlay.add_child(elimination_center)
	var elimination_content := VBoxContainer.new()
	elimination_content.custom_minimum_size.x = 560
	elimination_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elimination_content.add_theme_constant_override("separation", 10)
	elimination_center.add_child(elimination_content)
	var elimination_kicker := _status_label(elimination_content, 13, Color("eac47b"))
	elimination_kicker.text = "PLAYER ELIMINATED  /  淘汰"
	elimination_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var elimination_title := _status_label(elimination_content, 54, RoomBoard.WHITE)
	elimination_title.text = "你被淘汰了"
	elimination_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	elimination_title.add_theme_constant_override("outline_size", 5)
	elimination_title.add_theme_color_override("font_outline_color", Color("071115d9"))
	elimination_reason = _status_label(elimination_content, 22, RoomBoard.WHITE)
	elimination_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	elimination_overlay.hide()
	show_menu()

func _hud_box(fill: Color, border: Color) -> StyleBoxFlat:
	var style := RoomBoard.box(fill, border)
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style

func _action_panel(parent: Control, minimum: Vector2) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = minimum
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", RoomBoard.box(Color("101817e8"), RoomBoard.EDGE))
	parent.add_child(panel)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 1)
	margin.add_child(content)
	return content

func _status_label(parent: Control, font_size: int, tint := RoomBoard.WHITE) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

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
	action_bar.hide()
	countdown_overlay.hide()
	elimination_overlay.hide()
	_elimination_shown = false
	if _elimination_tween and _elimination_tween.is_valid():
		_elimination_tween.kill()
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
			if page != "playing":
				_elimination_shown = false
				elimination_overlay.hide()
			page = "playing"
			panel.hide()
			hud.hide()
			action_bar.show()
			countdown_overlay.show()
			countdown_number.text = ""
			skill_label.text = "待命"
			skill_hint.text = "准备开始"
			item_label.text = "空手"
			item_icon.hide()
			item_hint.text = "靠近道具自动拾取"
			item_heading.text = "道具 / ITEM"
			skill_heading.text = "冲撞 / DASH"
			notice_label.text = "WASD 移动 · 鼠标瞄准 · 空格蓄力 · E 攀梯或使用道具 · G 丢弃 · Tab 切换观战 · Esc 退出"

func show_status(data: Dictionary) -> void:
	var countdown: int = data.get("countdown", 0)
	if countdown > 0:
		hud.hide()
		countdown_overlay.show()
		elimination_overlay.hide()
		_elimination_shown = false
		countdown_number.text = str(countdown)
		skill_label.text = "待命"
		skill_hint.text = "准备开始"
		cooldown.value = 0.0
		item_label.text = "未持有"
		item_icon.hide()
		item_hint.text = "靠近道具自动拾取"
		return
	hud.show()
	countdown_overlay.hide()
	hud.text = "%d / %d 存活    %02d:%02d" % [data.alive, data.total, data.seconds / 60, data.seconds % 60]
	if data.dead:
		var wait: float = data.get("supply_wait", 0.0)
		hud.text += "    观战 · 摄像机 %d / %d" % [data.get("station", 1), data.get("station_count", 1)]
		item_heading.text = "随机补给"
		var note: String = data.get("supply_note", "")
		item_label.text = "左键选择落点" if wait <= 0 else note
		item_hint.text = note if wait <= 0 and not note.is_empty() else "存活玩家拾取后按 E 使用"
		item_icon.hide()
		skill_heading.text = "空投冷却"
		skill_label.text = "就绪" if wait <= 0 else "剩余 %.1f 秒" % wait
		skill_hint.text = "切换机位保留冷却"
		cooldown.value = 1.0 - wait / maxf(0.1, data.get("supply_period", 12.0))
		notice_label.text = "Tab 下一个机位 · Shift+Tab 上一个机位 · 左键投放随机补给 · Esc 退出"
		if not _elimination_shown:
			_show_elimination(data.get("death_cause", ""))
		return
	item_heading.text = "道具 / ITEM"
	skill_heading.text = "冲撞 / DASH"
	hud.text += "    " + data.get("zone", "")
	if not data.get("pressure", "").is_empty():
		hud.text += "    " + data.pressure
	if data.get("outside", -1.0) >= 0:
		hud.text += "    圈外 %.1f 秒后淘汰" % data.outside
	var interaction: String = data.get("environment_interaction", data.get("interaction", ""))
	if data.get("platform", 0.0) > 0:
		hud.text += "\n高点剩余 %.1f 秒    %s" % [data.platform, interaction]
	elif not interaction.is_empty():
		hud.text += "\n" + interaction
	skill_label.text = "蓄力中" if data.get("charge", false) else "就绪" if data.cooldown >= 1.0 else "冷却"
	skill_hint.text = "空格 · 蓄力中" if data.get("charge", false) else "空格 · 冲撞"
	cooldown.value = data.cooldown
	item_label.text = data.get("item_name", "空手")
	var item_kind: int = data.get("item_kind", FieldItemRules.Kind.EMPTY)
	item_icon.texture = WorldPropArt.texture(item_kind)
	item_icon.visible = item_icon.texture != null
	item_hint.text = data.get("item_hint", "靠近道具自动拾取")

func _show_elimination(cause: String) -> void:
	_elimination_shown = true
	elimination_reason.text = "淘汰原因：" + (cause if not cause.is_empty() else "未知")
	elimination_overlay.modulate = Color.WHITE
	elimination_overlay.show()
	if _elimination_tween and _elimination_tween.is_valid():
		_elimination_tween.kill()
	_elimination_tween = create_tween()
	_elimination_tween.tween_interval(2.4)
	_elimination_tween.tween_property(elimination_overlay, "modulate:a", 0.0, 0.45)
	_elimination_tween.tween_callback(elimination_overlay.hide)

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
