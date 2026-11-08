extends "res://scripts/ui/room_controls.gd"

const MemberSlot := preload("res://scripts/ui/lobby_member.gd")
const BACKDROP := preload("res://assets/ui/备战室 背景图.jpg")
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
	backdrop.material = CrayonStyle.make_material(1.0, 0.3, true)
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

func _assigned(id: int) -> int:
	return room.players[id].get("character", _ids.find(id) % ANIMALS.frames.size())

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
		var detail := "本人 · 房主" if id == room.local_id else "陪练 · 已就绪"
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
	for i in 4:
		var h: int = [12, 23, 30, 18][i]
		_bar(_hud, Rect2(38 + 6 * i, 32 - h / 2.0, 3, h), accent)
	_label(_hud, "COLGAME", Rect2(70, 10, 137, 45), 25)
	_tab("备战大厅", 208, Drawer.CLOSED)
	_tab("成员管理", 326, Drawer.MEMBERS)
	_tab("房间规则", 444, Drawer.RULES)
	var count := _label(_hud, "●  离线房间     %02d / 04" % _ids.size(), Rect2(927, 13, 313, 38), 17)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bar(_hud, Rect2(40, 61, 1200, 1), Color("d3a66d5c"))
	_label(_hud, "RALLY POINT     /     01", Rect2(42, 87, 330, 21), 13, Color("e0c6aa"))
	_label(_hud, "峡谷前哨", Rect2(40, 109, 450, 54), 39)
	_label(_hud, "个人对抗   |   最后一名存活者获胜", Rect2(43, 162, 530, 29), 17)

func _build_commands() -> void:
	var expanded := _drawer == Drawer.CLOSED
	_bar(_hud, Rect2(40, 606, 1200 if expanded else 810, 1), Color("d3a66d5c"))
	if not expanded:
		_label(_hud, "按 Esc 返回大厅", Rect2(42, 640, 340, 40), 18)
		return
	_label(_hud, "点选角色或名牌，更换该席位的动物", Rect2(42, 618, 540, 30), 17)
	_button(_hud, "退出房间", Rect2(42, 659, 99, 40), func(): leave_requested.emit())
	_button(_hud, "＋ 添加 AI", Rect2(151, 659, 110, 40), func(): ai_requested.emit(1)).disabled = _ids.size() >= Session.MAX_PLAYERS
	if _ids.size() > 4:
		var pager := _button(_hud, "席位 %s   ›" % ("01–04" if _page == 0 else "05–%02d" % _ids.size()),
			Rect2(543, 659, 160, 40), _next_page)
		pager.name = "MemberPager"
	var ready_count: int = room.players.values().filter(func(p): return p.ready).size()
	var ready := _label(_hud, "已就绪  %d / %d" % [ready_count, _ids.size()], Rect2(970, 615, 270, 32), 17)
	ready.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var deploy := _button(_hud, "进入对局     →", Rect2(994, 649, 246, 50), func(): start_requested.emit(), false, true)
	deploy.name = "Deploy"
	deploy.disabled = ready_count != _ids.size()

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
	var who := str(room.players[_target].name)
	_label(sheet, "MEMBER SETUP     /     %02d" % (_ids.find(_target) + 1), Rect2(25, 21, 290, 24), 13, accent)
	_label(sheet, "配置 " + who, Rect2(24, 52, 347, 53), 31)
	_label(sheet, "%02d 号席位   ·   当前角色  %s" % [_ids.find(_target) + 1, ANIMALS.animal_name(assigned)], Rect2(25, 105, 345, 31), 16, MUTED)
	_bar(sheet, Rect2(25, 142, 348, 1), EDGE)
	_label(sheet, "选择动物", Rect2(25, 152, 290, 30), 20)
	for index in ANIMALS.frames.size():
		var rect := Rect2(25 + index % 2 * 178, 192 + floori(index / 2.0) * 118, 169, 110)
		var card := _button(sheet, "", rect, _preview.bind(index), index == _candidate)
		card.name = "Animal_%d" % index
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
	apply.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

func _preview(index: int) -> void:
	_candidate = index
	_refresh()
	_focus_button("Animal_%d" % index)

func _preview_motion(action: StringName) -> void:
	_motion = action
	_refresh()
	_focus_button("Preview_" + str(action))

func _apply() -> void:
	if _candidate == _assigned(_target):
		_close_drawer()
		return
	_committing = true
	character_requested.emit(_target, _candidate)

func _build_members(sheet: Control) -> void:
	_label(sheet, "ROOM MEMBERS     /     %02d" % _ids.size(), Rect2(25, 21, 290, 24), 13, accent)
	_label(sheet, "成员管理", Rect2(24, 52, 340, 52), 31)
	for index in _ids.size():
		var id: int = _ids[index]
		var caption := "%02d    %s    ·    %s" % [index + 1, room.players[id].name, ANIMALS.animal_name(_assigned(id))]
		var row := _button(sheet, caption, Rect2(25, 117 + index * 52, 348, 43), _edit.bind(id))
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_button(sheet, "− 减少 AI", Rect2(25, 601, 166, 40), func(): ai_requested.emit(-1)).disabled = _ids.size() <= 2
	_button(sheet, "＋ 添加 AI", Rect2(206, 601, 167, 40), func(): ai_requested.emit(1)).disabled = _ids.size() >= Session.MAX_PLAYERS

func _build_rules(sheet: Control) -> void:
	_label(sheet, "MATCH RULES", Rect2(25, 21, 290, 24), 13, accent)
	_label(sheet, "房间规则", Rect2(24, 52, 340, 52), 31)
	var y := 126
	for key: String in RULES:
		var check := CheckButton.new()
		check.text = RULES[key]
		check.button_pressed = room.settings[key]
		check.toggled.connect(func(value: bool): settings_requested.emit({key: value}))
		sheet.add_child(check)
		check.position = Vector2(25, y)
		check.size = Vector2(348, 47)
		y += 58
