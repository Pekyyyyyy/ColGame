extends "res://scripts/ui/room_controls.gd"

const MemberSlot := preload("res://scripts/ui/lobby_member.gd")
const BACKDROP := preload("res://assets/ui/备战室背景.jpg")
const DESIGN_SIZE := Vector2(1280, 720)
# x, ground y, animation cell size. The player's larger foreground slot is drawn last.
const FORMATION := [Vector3(507, 575, 365), Vector3(218, 531, 271), Vector3(796, 536, 283), Vector3(1035, 519, 240)]
const COMPACT := [Vector3(369, 552, 287), Vector3(162, 518, 222), Vector3(602, 510, 214), Vector3(764, 485, 177)]
const SHEET := Color("1b100cef")
enum Drawer { CLOSED, CHARACTER, MEMBERS, RULES }

var _canvas := Control.new()
var _stage := Control.new()
var _hud := Control.new()
var _slots: Dictionary[int, MemberSlot] = {}
var _ids: Array = []
var _page := 0
var _drawer := Drawer.CLOSED
var _target := 0
var _candidate := -1
var _motion: StringName = &"idle"
var _committing := false

func _ready() -> void:
	accent = MemberSlot.MINT
	var backdrop := TextureRect.new()
	backdrop.texture = BACKDROP
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_canvas)
	_canvas.size = DESIGN_SIZE
	for layer: Control in [_stage, _hud]:
		_canvas.add_child(layer)
		layer.size = DESIGN_SIZE
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_fit_canvas)
	_fit_canvas()

func _fit_canvas() -> void:
	var factor := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	_canvas.scale = Vector2.ONE * factor
	_canvas.position = (size - DESIGN_SIZE * factor) * 0.5

func update_room(snapshot: Dictionary) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var lives_focus: String = focus.name if is_instance_valid(focus) and _hud.is_ancestor_of(focus) and String(focus.name).begins_with("PlayerLives_") else ""
	room = snapshot
	_ids = Session.ordered_ids(room.players)
	_page = clampi(_page, 0, maxi(0, ceili(_ids.size() / 4.0) - 1))
	if _drawer == Drawer.CHARACTER:
		if not room.players.has(_target):
			_close_drawer()
			return
		if _committing and _assigned(_target) == _candidate:
			_close_drawer()
			return
	_refresh()
	if not lives_focus.is_empty():
		_focus_button(lives_focus)

func _assigned(id: int) -> int:
	return room.players[id].get("character", _ids.find(id) % ANIMALS.frames.size())

func _editable(id: int) -> bool:
	return room.players.has(id) and (id == room.local_id or (room.host and room.players[id].get("is_ai", false)))

func _role(id: int) -> String:
	if room.players[id].get("is_ai", false): return "陪练 AI"
	if id == room.get("owner_id", 1): return "本人 · 房主" if id == room.local_id else "房主"
	return "本人" if id == room.local_id else "玩家"

func _bot_count() -> int:
	return room.players.values().filter(func(p): return p.get("is_ai", false)).size()

func _refresh() -> void:
	_place_members()
	for child in _hud.get_children():
		_hud.remove_child(child)
		child.queue_free()
	_build_header()
	_build_commands()
	if _drawer != Drawer.CLOSED:
		_build_drawer()

func _place_members() -> void:
	var visible_ids := _ids.slice(_page * 4, _page * 4 + 4)
	for id: int in _slots.keys():
		if not visible_ids.has(id):
			_stage.remove_child(_slots[id])
			_slots[id].queue_free()
			_slots.erase(id)
	var formation := FORMATION if _drawer == Drawer.CLOSED else COMPACT
	for index in visible_ids.size():
		var id: int = visible_ids[index]
		if not _slots.has(id):
			var slot := MemberSlot.new()
			slot.name = "Member_%d" % id
			slot.pressed.connect(_edit.bind(id))
			_stage.add_child(slot)
			_slots[id] = slot
		var slot := _slots[id]
		var pose: Vector3 = formation[index]
		var preview := _drawer == Drawer.CHARACTER and id == _target
		var character := _candidate if preview else _assigned(id)
		var detail := "%s · %s" % [_role(id), "已就绪" if room.players[id].ready else "未准备"]
		if preview and character != _assigned(id):
			detail = "预览中 · " + ANIMALS.animal_name(character)
		slot.arrange(Vector2(pose.x, pose.y), pose.z, index <= 1)
		slot.present(ANIMALS.frames[character], _motion if preview else &"idle",
			"%02d   %s" % [_page * 4 + index + 1, room.players[id].name], detail,
			preview or (_drawer == Drawer.CLOSED and id == room.local_id))
		slot.disabled = _drawer != Drawer.CLOSED
		slot.focus_mode = Control.FOCUS_NONE if slot.disabled else Control.FOCUS_ALL
	# Draw and hit-test near members in front of the more distant ones.
	if not visible_ids.is_empty():
		_stage.move_child(_slots[visible_ids[0]], -1)

func _bar(parent: Control, rect: Rect2, tint: Color) -> void:
	var bar := ColorRect.new()
	bar.color = tint
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(bar)
	bar.position = rect.position
	bar.size = rect.size

func _tab(text: String, x: int, view: Drawer) -> void:
	var tab := _button(_hud, text, Rect2(x, 12, 100, 43), _show_drawer.bind(view))
	tab.flat = true
	tab.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	if _drawer == view or (view == Drawer.CLOSED and _drawer == Drawer.CHARACTER):
		_bar(_hud, Rect2(x + 13, 57, 74, 3), accent)

func _build_header() -> void:
	_brand(_hud)
	_tab("备战大厅", 286, Drawer.CLOSED)
	_tab("成员管理", 404, Drawer.MEMBERS)
	_tab("房间规则", 522, Drawer.RULES)
	var network := "单机房间" if room.get("offline", false) else "联机房间"
	var count := _label(_hud, "●  %s     %02d / %02d" % [network, _ids.size(), Session.MAX_PLAYERS], Rect2(927, 13, 313, 38), 17)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar(_hud, Rect2(40, 61, 1200, 1), Color("d3a66d5c"))
	if not str(room.get("code", "")).is_empty():
		_button(_hud, "房间码 " + str(room.code) + "  ·  复制", Rect2(790, 108, 450, 42), func(): DisplayServer.clipboard_set(str(room.code)))
	_label(_hud, "峡谷前哨", Rect2(40, 109, 450, 54), 39)
	_label(_hud, "个人对抗   |   最后一名存活者获胜", Rect2(43, 162, 530, 29), 17)

func _build_commands() -> void:
	var expanded := _drawer == Drawer.CLOSED
	_bar(_hud, Rect2(40, 606, 1200 if expanded else 810, 1), Color("d3a66d5c"))
	if not expanded:
		_label(_hud, "按 Esc 返回大厅", Rect2(42, 640, 340, 40), 18)
		return
	_label(_hud, "点选自己的角色更换动物 · 房主可配置 AI" if room.host else "点选自己的角色更换动物 · 换角后需重新准备", Rect2(42, 618, 720, 30), 17)
	_button(_hud, "退出房间", Rect2(42, 659, 99, 40), func(): leave_requested.emit())
	if room.host:
		_button(_hud, "＋ 添加 AI", Rect2(151, 659, 110, 40), func(): ai_requested.emit(1)).disabled = _ids.size() >= Session.MAX_PLAYERS
		if _ids.size() == 1:
			_label(_hud, "单人开局将补入 3 个 AI", Rect2(285, 659, 320, 40), 16, MUTED)
	if _ids.size() > 4:
		var pager := _button(_hud, "席位 %s   ›" % ("01–04" if _page == 0 else "05–%02d" % _ids.size()),
			Rect2(543, 659, 160, 40), _next_page)
		pager.name = "MemberPager"
	var ready_count: int = room.players.values().filter(func(p): return p.ready).size()
	var ready := _label(_hud, "已就绪  %d / %d" % [ready_count, _ids.size()], Rect2(970, 615, 270, 32), 17)
	ready.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if room.host:
		var deploy := _button(_hud, "进入对局     →" if ready_count == _ids.size() else "等待成员准备", Rect2(994, 649, 246, 50), func(): start_requested.emit(), false, true)
		deploy.name = "Deploy"
		deploy.disabled = _ids.is_empty() or ready_count != _ids.size()
	else:
		var ready_now: bool = room.players.get(room.local_id, {}).get("ready", false)
		var prepare := _button(_hud, "取消准备" if ready_now else "准备就绪     →", Rect2(994, 649, 246, 50), func(): ready_requested.emit(not ready_now), false, true)
		prepare.name = "Ready"
		prepare.disabled = not room.players.has(room.local_id)

func _next_page() -> void:
	_page = 1 - _page
	_refresh()

func _edit(id: int) -> void:
	_target = id
	_candidate = _assigned(id)
	_motion = &"idle"
	_page = floori(_ids.find(id) / 4.0)
	_drawer = Drawer.CHARACTER
	_refresh()
	_focus_button("Animal_%d" % _candidate)

func _show_drawer(view: Drawer) -> void:
	if view == Drawer.CLOSED or view == _drawer:
		_close_drawer()
		return
	_target = 0
	_committing = false
	_drawer = view
	_refresh()
	_focus_button("CloseDrawer")

func dismiss_overlay() -> bool:
	if _drawer == Drawer.CLOSED:
		return false
	_close_drawer()
	return true

func _close_drawer() -> void:
	var previous := _target
	_target = 0
	_committing = false
	_drawer = Drawer.CLOSED
	_refresh()
	if _slots.has(previous):
		_slots[previous].grab_focus()

func _focus_button(button_name: String) -> void:
	var button := _hud.find_child(button_name, true, false) as Button
	if button:
		button.grab_focus()

func _build_drawer() -> void:
	var sheet := Panel.new()
	sheet.add_theme_stylebox_override("panel", box(SHEET, EDGE))
	_hud.add_child(sheet)
	sheet.position = Vector2(882, 62)
	sheet.size = Vector2(398, 658)
	var close := _button(sheet, "×", Rect2(345, 17, 34, 34), _close_drawer)
	close.name = "CloseDrawer"
	close.tooltip_text = "关闭面板"
	if _drawer == Drawer.CHARACTER:
		_build_editor(sheet)
	elif _drawer == Drawer.MEMBERS:
		_build_members(sheet)
	else:
		_build_rules(sheet)

func _build_editor(sheet: Control) -> void:
	var assigned := _assigned(_target)
	var editable := _editable(_target)
	var who := str(room.players[_target].name)
	_label(sheet, ("配置 " if editable else "查看 ") + who, Rect2(24, 52, 347, 53), 31)
	_label(sheet, "%02d 号席位   ·   当前角色  %s" % [_ids.find(_target) + 1, ANIMALS.animal_name(assigned)], Rect2(25, 105, 345, 31), 16, MUTED)
	_bar(sheet, Rect2(25, 142, 348, 1), EDGE)
	_label(sheet, "选择动物", Rect2(25, 152, 290, 30), 20)
	for index in ANIMALS.frames.size():
		var rect := Rect2(25 + index % 2 * 178, 192 + floori(index / 2.0) * 118, 169, 110)
		var card := _button(sheet, "", rect, _preview.bind(index), index == _candidate)
		card.name = "Animal_%d" % index
		card.disabled = not editable
		card.tooltip_text = ANIMALS.animal_name(index)
		_portrait(card, index, Rect2(37, -3, 94, 85))
		_label(card, "%02d" % (index + 1), Rect2(9, 3, 30, 19), 12, MUTED)
		_label(card, ANIMALS.animal_name(index), Rect2(10, 77, 78, 29), 17)
		var tag := "已分配" if index == assigned else "预览中" if index == _candidate else ""
		_label(card, tag, Rect2(104, 80, 62, 23), 13, accent)
	_label(sheet, "预览动作", Rect2(25, 443, 100, 32), 16, MUTED)
	for entry in [[&"idle", "待机", 146], [&"move", "走动", 263]]:
		var action: StringName = entry[0]
		var change := _button(sheet, entry[1], Rect2(entry[2], 442, 108, 36), _preview_motion.bind(action), _motion == action)
		change.name = "Preview_" + str(action)
	_bar(sheet, Rect2(25, 503, 348, 1), EDGE)
	_label(sheet, "待应用" if assigned != _candidate else "当前分配", Rect2(25, 514, 150, 28), 14, MUTED)
	_label(sheet, "%s  →  %s" % [ANIMALS.animal_name(assigned), ANIMALS.animal_name(_candidate)] if assigned != _candidate else ANIMALS.animal_name(assigned), Rect2(25, 544, 347, 35), 23)
	_button(sheet, "取消", Rect2(25, 601, 84, 40), _close_drawer)
	var apply := _button(sheet, "应用到 " + who, Rect2(120, 601, 253, 40), _apply, false, true)
	apply.name = "Apply"
	apply.disabled = not editable or _committing
	if not editable: apply.text = "该席位由其他玩家管理"
	apply.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

func _preview(index: int) -> void:
	if not _editable(_target): return
	_candidate = index
	_refresh()
	_focus_button("Animal_%d" % index)

func _preview_motion(action: StringName) -> void:
	_motion = action
	_refresh()
	_focus_button("Preview_" + str(action))

func _apply() -> void:
	if not _editable(_target) or _committing: return
	if _candidate == _assigned(_target):
		_close_drawer()
		return
	_committing = true
	character_requested.emit(_target, _candidate)

func _build_members(sheet: Control) -> void:
	_label(sheet, "成员管理", Rect2(24, 52, 340, 52), 31)
	for index in _ids.size():
		var id: int = _ids[index]
		var caption := "%02d  %s · %s · %s" % [index + 1, room.players[id].name, _role(id), "就绪" if room.players[id].ready else "未准备"]
		var row := _button(sheet, caption, Rect2(25, 117 + index * 52, 348, 43), _edit.bind(id))
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_button(sheet, "− 减少 AI", Rect2(25, 601, 166, 40), func(): ai_requested.emit(-1)).disabled = not room.host or _bot_count() <= (1 if room.get("offline", false) else 0)
	_button(sheet, "＋ 添加 AI", Rect2(206, 601, 167, 40), func(): ai_requested.emit(1)).disabled = not room.host or _ids.size() >= Session.MAX_PLAYERS

func _build_rules(sheet: Control) -> void:
	_label(sheet, "房间规则", Rect2(24, 52, 340, 52), 31)
	_label(sheet, "房主设置 · 对所有成员生效" if room.host else "由房主设置 · 当前仅可查看", Rect2(25, 94, 348, 26), 15, MUTED)
	var y := 126
	for key: String in RULES:
		var check := CheckButton.new()
		check.text = RULES[key]
		check.button_pressed = room.settings[key]
		check.disabled = not room.host
		check.toggled.connect(func(value: bool): settings_requested.emit({key: value}))
		sheet.add_child(check)
		check.position = Vector2(25, y)
		check.size = Vector2(348, 47)
		y += 58
	var row := Panel.new()
	row.add_theme_stylebox_override("panel", box(TILE, EDGE))
	sheet.add_child(row)
	row.position = Vector2(25, y)
	row.size = Vector2(348, 47)
	_label(row, "玩家命数", Rect2(10, 0, 103, 47), 16)
	var lives: int = room.settings.get("player_lives", Session.DEFAULT_SETTINGS.player_lives)
	for value in range(Session.MIN_PLAYER_LIVES, Session.MAX_PLAYER_LIVES + 1):
		var selected := value == lives
		var x := 114 + (value - Session.MIN_PLAYER_LIVES) * 45
		if room.host:
			var button := _button(row, str(value), Rect2(x, 6, 39, 35), _select_player_lives.bind(value), selected, selected)
			button.name = "PlayerLives_%d" % value
		else:
			var label := _label(row, str(value), Rect2(x, 6, 39, 35), 16, LIME if selected else MUTED)
			label.name = "PlayerLives_%d" % value
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _select_player_lives(value: int) -> void:
	if value != room.settings.get("player_lives", Session.DEFAULT_SETTINGS.player_lives):
		settings_requested.emit({"player_lives": value})
