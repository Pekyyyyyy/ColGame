extends "res://scripts/ui/room_controls.gd"

const Stage := preload("res://scripts/ui/room_stage.gd")

var member := 0
var motion: StringName = &"idle"
var show_rules := false
var roster_scroll: ScrollContainer

func _init() -> void:
	custom_minimum_size = Vector2(1040, 528)

func update_room(snapshot: Dictionary) -> void:
	room = snapshot
	var players: Dictionary = room.players
	var focused := get_viewport().gui_get_focus_owner()
	var focus_path := get_path_to(focused) if focused and is_ancestor_of(focused) else NodePath()
	if not players.has(member):
		member = room.local_id if players.has(room.local_id) else 0
	var scroll := roster_scroll.scroll_vertical if is_instance_valid(roster_scroll) else 0
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var ids := Session.ordered_ids(players)
	_label(self, "HEY，BUMP     /     FIELD OPERATIONS", Rect2(0, 0, 430, 19), 13, LIME)
	_label(self, "行动备战室", Rect2(0, 18, 520, 48), 34)
	var network := "单机训练" if room.get("offline", false) else "独立服务器房间" if room.get("dedicated", false) else "局域网房间"
	var mode_label := _label(self, "%s    /    %02d 席已占用" % [network, ids.size()], Rect2(710, 24, 330, 34), 17, MUTED)
	mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_build_roster(ids, scroll)
	if member != 0:
		var character: int = players[member].get("character", ids.find(member) % ANIMALS.frames.size())
		_build_stage(character)
		_build_choices(character)
	_build_footer()
	if not focus_path.is_empty():
		var replacement := get_node_or_null(focus_path) as Button
		if replacement and not replacement.disabled:
			replacement.grab_focus()
	queue_redraw()

func _draw() -> void:
	for y in [75, 463]:
		draw_line(Vector2(0, y), Vector2(1040, y), EDGE)
	draw_rect(Rect2(0, 73, 48, 3), LIME)

func _build_roster(ids: Array, scroll: int) -> void:
	_label(self, "参赛成员", Rect2(0, 88, 165, 31), 21)
	_label(self, "%02d / 04" % ids.size(), Rect2(180, 90, 74, 28), 15, MUTED)
	roster_scroll = ScrollContainer.new()
	roster_scroll.name = "Members"
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(roster_scroll)
	roster_scroll.position = Vector2(0, 128)
	roster_scroll.size = Vector2(248, 269)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	roster_scroll.add_child(rows)
	var bots := 0
	for slot in ids.size():
		var id: int = ids[slot]
		var player: Dictionary = room.players[id]
		var is_bot: bool = player.get("is_ai", false)
		bots += int(is_bot)
		var character: int = player.get("character", slot % ANIMALS.frames.size())
		var row := _button(rows, "", Rect2(), _select_member.bind(id), id == member)
		row.name = "Member_%d" % id
		row.custom_minimum_size.y = 55
		row.tooltip_text = str(player.name)
		_portrait(row, character, Rect2(3, 1, 55, 53))
		_label(row, str(player.name), Rect2(61, 3, 121, 25), 17)
		var role := "陪练 AI" if is_bot else "你" if id == room.local_id else "房主" if id == room.get("owner_id", 1) else "玩家"
		_label(row, "%02d   /   %s · %s" % [slot + 1, role, ANIMALS.animal_name(character)], Rect2(61, 28, 155, 20), 12, MUTED)
		_label(row, "就绪" if player.ready else "等待", Rect2(184, 6, 42, 20), 12, LIME if player.ready else MUTED)
	roster_scroll.set_deferred("scroll_vertical", scroll)
	if room.host:
		_button(self, "−  AI", Rect2(0, 409, 116, 37), func(): ai_requested.emit(-1)).disabled = bots <= (1 if room.get("offline", false) else 0)
		_button(self, "+  AI", Rect2(124, 409, 124, 37), func(): ai_requested.emit(1)).disabled = ids.size() >= Session.MAX_PLAYERS
	else:
		_label(self, "房主管理陪练席位", Rect2(0, 408, 244, 38), 15, MUTED)

func _select_member(id: int) -> void:
	member = id
	update_room(room)

func _build_stage(character: int) -> void:
	var stage := Stage.new()
	stage.name = "Stage"
	add_child(stage)
	stage.position = Vector2(270, 94)
	stage.size = Vector2(490, 352)
	stage.animal.sprite_frames = ANIMALS.frames[character]
	stage.animal.play(motion)
	_label(stage, "FIELD GUIDE     /     %02d" % (character + 1), Rect2(18, 10, 330, 22), 12, LIME)
	_label(stage, ANIMALS.animal_name(character), Rect2(16, 32, 180, 47), 34)
	var code := _label(stage, ANIMALS.callsign(character), Rect2(310, 13, 161, 23), 15, MUTED)
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label(stage, "动作预览", Rect2(17, 300, 110, 32), 16, MUTED)
	for entry in [[&"idle", "待机"], [&"move", "走动"]]:
		var action: StringName = entry[0]
		var button := _button(stage, entry[1], Rect2(325 if action == &"idle" else 401, 302, 68, 30), _select_motion.bind(action), motion == action)
		button.name = "Preview_" + str(action)

func _select_motion(action: StringName) -> void:
	motion = action
	update_room(room)

func _build_choices(current: int) -> void:
	var editable: bool = member == room.local_id or (room.host and room.players[member].get("is_ai", false))
	_label(self, "选择角色" if editable else "查看角色", Rect2(782, 88, 258, 32), 21)
	_label(self, "当前席位   /   " + str(room.players[member].name), Rect2(782, 124, 255, 28), 15, MUTED)
	for index in ANIMALS.frames.size():
		var rect := Rect2(782 + (index % 2) * 132, 166 + floori(index / 2.0) * 117, 125, 108)
		var card := _button(self, "", rect, func(): character_requested.emit(member, index), index == current)
		card.name = "Animal_%d" % index
		card.disabled = not editable
		card.tooltip_text = ANIMALS.animal_name(index)
		_portrait(card, index, Rect2(19, -4, 86, 80))
		_label(card, "%02d" % (index + 1), Rect2(8, 4, 35, 20), 11, LIME if index == current else MUTED)
		var label := _label(card, ANIMALS.animal_name(index), Rect2(0, 72, 125, 28), 17)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if index == current:
			_label(card, "●", Rect2(104, 3, 18, 21), 11, LIME)
	_label(self, "点击角色即可分配到当前席位" if editable else "该席位由其他玩家管理", Rect2(782, 406, 258, 35), 14, MUTED)

func _build_footer() -> void:
	_button(self, "退出房间", Rect2(0, 480, 110, 43), func(): leave_requested.emit())
	_button(self, "房间规则", Rect2(122, 480, 114, 43), _toggle_rules, show_rules)
	if room.host:
		var ready_to_go: bool = room.players.values().all(func(p): return p.ready)
		if room.players.size() == 1:
			var hint := _label(self, "单人开局将补入 3 个 AI", Rect2(460, 484, 350, 35), 15, MUTED)
			hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var start := _button(self, "进入对局   →" if ready_to_go else "等待成员准备", Rect2(834, 478, 206, 47), func(): start_requested.emit(), false, true)
		start.name = "Deploy"
		start.disabled = not ready_to_go
	else:
		var ready_now: bool = room.players.get(room.local_id, {}).get("ready", false)
		_button(self, "取消准备" if ready_now else "准备就绪   →", Rect2(834, 478, 206, 47), func(): ready_requested.emit(not ready_now), false, true)
	if show_rules:
		var rules_panel := Panel.new()
		rules_panel.add_theme_stylebox_override("panel", box(INK, EDGE))
		add_child(rules_panel)
		rules_panel.position = Vector2(270, 94)
		rules_panel.size = Vector2(490, 352)
		_label(rules_panel, "MATCH RULES", Rect2(24, 20, 200, 24), 13, LIME)
		_label(rules_panel, "房间规则", Rect2(24, 44, 250, 40), 26)
		var row := 0
		for key: String in RULES:
			var check := CheckButton.new()
			check.text = RULES[key]
			check.button_pressed = room.get("settings", {}).get(key, false)
			check.disabled = not room.host
			check.toggled.connect(func(value): settings_requested.emit({key: value}))
			rules_panel.add_child(check)
			check.position = Vector2(24, 95 + row * 47)
			check.size = Vector2(440, 40)
			row += 1
		_button(rules_panel, "返回预览", Rect2(330, 292, 135, 38), _toggle_rules)

func _toggle_rules() -> void:
	show_rules = not show_rules
	update_room(room)
