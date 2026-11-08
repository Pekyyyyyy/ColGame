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
const MENU_BACKGROUND := preload("res://assets/ui/封面图/封面.jpg")
const MENU_BUTTONS := preload("res://assets/ui/封面图/封面按钮.png")
const BATTLE_FRAME := preload("res://assets/ui/战斗界面/技能和基础.png")
const ZONE_WARNING := preload("res://assets/ui/战斗界面/警告在安全区外.png")
const SAFE_DIRECTION := preload("res://assets/ui/战斗界面/指向安全区.png")
const ELIMINATION_ART := preload("res://assets/ui/淘汰页/淘汰艺术字＋死因.png")
const DEATH_ICONS := {
	"玩家冲撞": preload("res://assets/ui/淘汰页/死于玩家冲撞图标.png"),
	"陷阱": preload("res://assets/ui/淘汰页/死于陷阱图标.png"),
	"怪物攻击": preload("res://assets/ui/淘汰页/死于怪物攻击图标.png"),
	"圈外超时": preload("res://assets/ui/淘汰页/死于在安全区外图标.png"),
}
const UI_DESIGN_SIZE := Vector2(1280, 720)
const BATTLE_STATUS_REGION := Rect2(0, 0, 900, 180)
const BATTLE_ACTION_REGION := Rect2(1680, 1000, 880, 440)
const SAFE_ARROW_REGION := Rect2(953, 452, 640, 724)
const HUD_TEXT := Color("fff2df")
const HUD_OUTLINE := Color("2b1913")
const COOLDOWN_FILL := Color("8f492fb0")
const READY_FILL := Color("c8ef73d4")
var board: RoomControls
var root: Control
var panel: PanelContainer
var content: VBoxContainer
var notice_label: Label
var page_art: TextureRect
var menu_layout: Control
var menu_buttons: TextureRect
var menu_hotspots: Control
var battle_status_frame: TextureRect
var battle_frame: TextureRect
var zone_warning_frame: TextureRect
var zone_arrow: TextureRect
var battle_portrait: TextureRect
var hud: Control
var alive_label: Label
var timer_label: Label
var zone_label: Label
var action_bar: HBoxContainer
var item_caption: Label
var item_icon: TextureRect
var skill_fill_clip: Control
var skill_fill: ColorRect
var skill_caption: Label
var countdown_overlay: Control
var countdown_number: Label
var countdown_subtitle: Label
var elimination_overlay: Control
var elimination_layout: Control
var elimination_reason: Label
var elimination_icon: TextureRect
var _elimination_shown := false
var _elimination_tween: Tween
var page := "menu"
var _room: Dictionary = {}
var _name := "Player"
var _address := "127.0.0.1"
var _mode := 0
var _ai_count := 3
var _options := {"rear_hit": false, "environment": true, "high_points": true, "zone": true}
var _cooldown_progress := 1.0

func _ready() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = preload("res://resources/ui_theme.tres")
	add_child(root)
	var crayon_ui := preload("res://scripts/presentation/crayon_ui.gd").new()
	add_child(crayon_ui)
	crayon_ui.watch(root)
	page_art = TextureRect.new()
	page_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	page_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	page_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(page_art)
	menu_layout = Control.new()
	menu_layout.name = "MenuArtLayer"
	menu_layout.size = UI_DESIGN_SIZE
	menu_layout.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(menu_layout)
	menu_buttons = TextureRect.new()
	menu_buttons.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_buttons.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	menu_buttons.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	menu_buttons.texture = MENU_BUTTONS
	menu_buttons.material = CrayonStyle.make_material(1.0, 0.4, true)
	menu_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_layout.add_child(menu_buttons)
	menu_hotspots = Control.new()
	menu_hotspots.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_hotspots.mouse_filter = Control.MOUSE_FILTER_PASS
	menu_layout.add_child(menu_hotspots)
	_menu_hotspot("开始游戏", Rect2(0.553, 0.467, 0.322, 0.228), show_setup)
	_menu_hotspot("退出", Rect2(0.585, 0.706, 0.278, 0.142), func(): get_tree().quit())
	_menu_hotspot("制作人员", Rect2(0.588, 0.850, 0.247, 0.095), show_credits)
	root.resized.connect(_layout_menu_layer)
	_layout_menu_layer()
	_layout_menu_layer.call_deferred()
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
	hud = Control.new()
	hud.name = "TopStatusHUD"
	hud.size = BATTLE_STATUS_REGION.size * 0.5
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	alive_label = _status_box_label(hud, Rect2(28, 18, 114, 40), 17)
	timer_label = _status_box_label(hud, Rect2(164, 18, 74, 40), 19)
	zone_label = _status_box_label(hud, Rect2(259, 18, 149, 40), 16)
	action_bar = HBoxContainer.new()
	action_bar.name = "ActionHUD"
	action_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	action_bar.offset_left = -314
	action_bar.offset_top = -122
	action_bar.offset_right = -26
	action_bar.offset_bottom = -24
	action_bar.alignment = BoxContainer.ALIGNMENT_END
	action_bar.add_theme_constant_override("separation", 8)
	action_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(action_bar)
	var item_surface := _action_surface(action_bar, Vector2(132, 98))
	item_caption = _action_caption(item_surface, "道具栏")
	item_icon = TextureRect.new()
	item_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	item_icon.offset_left = 24
	item_icon.offset_top = 12
	item_icon.offset_right = -24
	item_icon.offset_bottom = -12
	item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	item_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	item_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_surface.add_child(item_icon)
	item_icon.hide()
	var skill_surface := _action_surface(action_bar, Vector2(136, 98))
	skill_fill_clip = Control.new()
	skill_fill_clip.name = "DashCooldownFill"
	skill_fill_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	skill_fill_clip.offset_left = 3
	skill_fill_clip.offset_top = 3
	skill_fill_clip.offset_right = -3
	skill_fill_clip.offset_bottom = -3
	skill_fill_clip.clip_contents = true
	skill_fill_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_surface.add_child(skill_fill_clip)
	skill_fill = ColorRect.new()
	skill_fill.color = READY_FILL
	skill_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_fill_clip.add_child(skill_fill)
	skill_fill_clip.resized.connect(_refresh_skill_fill)
	skill_caption = _action_caption(skill_surface, "冲撞冷却")
	battle_status_frame = TextureRect.new()
	battle_status_frame.name = "BattleStatusArt"
	battle_status_frame.texture = _atlas_region(BATTLE_FRAME, BATTLE_STATUS_REGION)
	battle_status_frame.material = CrayonStyle.make_material(1.0, 0.8, true)
	battle_status_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	battle_status_frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	battle_status_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle_status_frame.position = Vector2.ZERO
	battle_status_frame.size = BATTLE_STATUS_REGION.size * 0.5
	battle_status_frame.hide()
	root.add_child(battle_status_frame)
	battle_frame = TextureRect.new()
	battle_frame.name = "BattleHUDArt"
	battle_frame.texture = _atlas_region(BATTLE_FRAME, BATTLE_ACTION_REGION)
	battle_frame.material = CrayonStyle.make_material(1.0, 0.8, true)
	battle_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	battle_frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	battle_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle_frame.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	battle_frame.offset_left = -BATTLE_ACTION_REGION.size.x * 0.5
	battle_frame.offset_top = -BATTLE_ACTION_REGION.size.y * 0.5
	battle_frame.offset_right = 0
	battle_frame.offset_bottom = 0
	battle_frame.hide()
	root.add_child(battle_frame)
	zone_warning_frame = TextureRect.new()
	zone_warning_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	zone_warning_frame.texture = ZONE_WARNING
	zone_warning_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	zone_warning_frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	zone_warning_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zone_warning_frame.hide()
	root.add_child(zone_warning_frame)
	var arrow_texture := AtlasTexture.new()
	arrow_texture.atlas = SAFE_DIRECTION
	arrow_texture.region = SAFE_ARROW_REGION
	zone_arrow = TextureRect.new()
	zone_arrow.texture = arrow_texture
	zone_arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	zone_arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	zone_arrow.size = Vector2(104, 118)
	zone_arrow.pivot_offset = zone_arrow.size * 0.5
	zone_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zone_arrow.hide()
	root.add_child(zone_arrow)
	battle_portrait = TextureRect.new()
	battle_portrait.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	battle_portrait.offset_left = 24
	battle_portrait.offset_right = 224
	battle_portrait.offset_top = -270
	battle_portrait.offset_bottom = -70
	battle_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	battle_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	battle_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	battle_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle_portrait.hide()
	root.add_child(battle_portrait)
	var battle_layers: Array[Control] = [battle_status_frame, battle_frame, zone_warning_frame, zone_arrow, battle_portrait]
	for layer_index in battle_layers.size():
		root.move_child(battle_layers[layer_index], 3 + layer_index)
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
	var elimination_backdrop := ColorRect.new()
	elimination_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	elimination_backdrop.color = Color("080604c9")
	elimination_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elimination_overlay.add_child(elimination_backdrop)
	elimination_layout = Control.new()
	elimination_layout.name = "EliminationCanvas"
	elimination_layout.size = UI_DESIGN_SIZE
	elimination_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elimination_overlay.add_child(elimination_layout)
	var elimination_art := TextureRect.new()
	elimination_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	elimination_art.texture = ELIMINATION_ART
	elimination_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	elimination_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	elimination_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elimination_layout.add_child(elimination_art)
	elimination_icon = TextureRect.new()
	elimination_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	elimination_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	elimination_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	elimination_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	elimination_layout.add_child(elimination_icon)
	elimination_reason = _status_label(elimination_layout, 34, RoomBoard.WHITE)
	# The authored death panel runs from x=462 to x=813; the colon ends at x=599.
	elimination_reason.position = Vector2(600, 421)
	elimination_reason.size = Vector2(212, 62)
	elimination_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	elimination_reason.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	elimination_reason.rotation = 0.0
	elimination_reason.add_theme_color_override("font_color", Color("fff1dc"))
	elimination_reason.add_theme_constant_override("outline_size", 3)
	elimination_reason.add_theme_color_override("font_outline_color", Color("4d291d"))
	root.resized.connect(_layout_elimination_layer)
	_layout_elimination_layer()
	_layout_elimination_layer.call_deferred()
	elimination_overlay.hide()
	show_menu()

func _menu_hotspot(label: String, normalized_rect: Rect2, callback: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.anchor_left = normalized_rect.position.x
	button.anchor_top = normalized_rect.position.y
	button.anchor_right = normalized_rect.end.x
	button.anchor_bottom = normalized_rect.end.y
	button.offset_left = 0
	button.offset_top = 0
	button.offset_right = 0
	button.offset_bottom = 0
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = label
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	button.add_theme_stylebox_override("focus", RoomBoard.box(Color(0, 0, 0, 0), RoomBoard.LIME))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, Color.TRANSPARENT)
	button.pressed.connect(callback)
	menu_hotspots.add_child(button)

func _layout_menu_layer() -> void:
	if not is_instance_valid(menu_layout) or not is_instance_valid(root):
		return
	var factor := minf(root.size.x / UI_DESIGN_SIZE.x, root.size.y / UI_DESIGN_SIZE.y)
	menu_layout.scale = Vector2.ONE * factor
	menu_layout.position = (root.size - UI_DESIGN_SIZE * factor) * 0.5

func _layout_elimination_layer() -> void:
	if not is_instance_valid(elimination_layout) or not is_instance_valid(root):
		return
	var factor := maxf(root.size.x / UI_DESIGN_SIZE.x, root.size.y / UI_DESIGN_SIZE.y)
	elimination_layout.scale = Vector2.ONE * factor
	elimination_layout.position = (root.size - UI_DESIGN_SIZE * factor) * 0.5

func _atlas_region(texture: Texture2D, region: Rect2) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = region
	return atlas

func _status_box_label(parent: Control, rect: Rect2, font_size: int) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", HUD_TEXT)
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", HUD_OUTLINE)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _set_status_text(label: Label, text: String, max_font_size: int) -> void:
	label.text = text
	var font := label.get_theme_font("font")
	if font == null:
		return
	for font_size in range(max_font_size, 9, -1):
		if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= label.size.x - 4:
			label.add_theme_font_size_override("font_size", font_size)
			return
	label.add_theme_font_size_override("font_size", 10)

func _action_surface(parent: Control, minimum: Vector2) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = minimum
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	parent.add_child(panel)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	panel.add_child(margin)
	var surface := Control.new()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(surface)
	return surface

func _action_caption(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", HUD_TEXT)
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", HUD_OUTLINE)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _set_cooldown_fill(progress: float) -> void:
	_cooldown_progress = clampf(progress, 0.0, 1.0)
	_refresh_skill_fill()

func _refresh_skill_fill() -> void:
	if not is_instance_valid(skill_fill_clip) or not is_instance_valid(skill_fill):
		return
	var available := skill_fill_clip.size
	skill_fill.position = Vector2(0, available.y * (1.0 - _cooldown_progress))
	skill_fill.size = Vector2(available.x, available.y * _cooldown_progress)
	skill_fill.color = READY_FILL if _cooldown_progress >= 0.999 else COOLDOWN_FILL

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
	page_art.hide()
	menu_layout.hide()
	menu_buttons.hide()
	menu_hotspots.hide()
	battle_status_frame.hide()
	battle_frame.hide()
	zone_warning_frame.hide()
	zone_arrow.hide()
	battle_portrait.hide()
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
	panel.hide()
	page_art.texture = MENU_BACKGROUND
	page_art.modulate = Color.WHITE
	page_art.show()
	_layout_menu_layer()
	menu_layout.show()
	menu_buttons.show()
	menu_hotspots.show()

func show_setup() -> void:
	page = "setup"
	_clear()
	page_art.texture = MENU_BACKGROUND
	page_art.modulate = Color(0.44, 0.44, 0.44, 1.0)
	page_art.show()
	panel.custom_minimum_size = UI_DESIGN_SIZE
	panel.add_theme_stylebox_override("panel", RoomBoard.box(Color("1a120eeb"), RoomBoard.EDGE))
	_label("COLGAME     /     CONNECTION", 14).add_theme_color_override("font_color", RoomBoard.LIME)
	_label("连接设置", 34)
	_label("进入备战室后可以选择角色、配置陪练和调整规则。", 17)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 32)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(columns)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 320
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	columns.add_child(left)
	_label("连接方式", 16, left)
	var mode := OptionButton.new()
	for option in ["离线 · 与 AI 游玩", "局域网 · 创建房间", "联机 · 加入房间 / DS"]:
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
		_label("房主或服务器地址", 16, left)
		var address := LineEdit.new()
		address.placeholder_text = "IPv4 或主机名，端口 24870"
		address.text = _address
		address.text_changed.connect(func(value): _address = value)
		left.add_child(address)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	columns.add_child(right)
	_label("可用角色  /  04", 16, right)
	var portraits := GridContainer.new()
	portraits.columns = 2
	portraits.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	portraits.add_theme_constant_override("h_separation", 14)
	portraits.add_theme_constant_override("v_separation", 14)
	right.add_child(portraits)
	for index in Session.ANIMALS.portraits.size():
		portraits.add_child(_character_preview_card(index))
	var enter := _button("连接房间" if _mode == 2 else "进入备战室   →", func(): setup_requested.emit(_mode, _address, _name, _ai_count, _options.duplicate()))
	enter.add_theme_stylebox_override("normal", RoomBoard.box(RoomBoard.LIME, RoomBoard.LIME))
	enter.add_theme_color_override("font_color", RoomBoard.INK)
	_button("返回主界面", show_menu)

func _character_preview_card(index: int) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(220, 190)
	card.add_theme_stylebox_override("panel", RoomBoard.box(Color("241712e8"), RoomBoard.EDGE))
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	card.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	margin.add_child(column)
	var portrait := TextureRect.new()
	portrait.texture = Session.ANIMALS.portrait(index)
	portrait.custom_minimum_size = Vector2(0, 145)
	portrait.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	column.add_child(portrait)
	var name := _status_label(column, 18, RoomBoard.WHITE)
	name.text = "%02d  %s" % [index + 1, Session.ANIMALS.animal_name(index)]
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return card

func show_credits() -> void:
	page = "credits"
	_clear()
	page_art.texture = MENU_BACKGROUND
	page_art.modulate = Color(0.38, 0.38, 0.38, 1.0)
	page_art.show()
	panel.custom_minimum_size = Vector2(760, 500)
	panel.add_theme_stylebox_override("panel", RoomBoard.box(Color("1a120eeb"), RoomBoard.EDGE))
	_label("COLGAME     /     CREDITS", 14).add_theme_color_override("font_color", RoomBoard.LIME)
	_label("制作人员", 36)
	_label("策划、程序、美术与测试", 20)
	_label("ColGame 团队", 18, null).add_theme_color_override("font_color", RoomBoard.MUTED)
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
			page_art.hide()
			menu_layout.hide()
			menu_buttons.hide()
			menu_hotspots.hide()
			hud.hide()
			action_bar.show()
			battle_status_frame.show()
			battle_frame.show()
			battle_portrait.texture = Session.ANIMALS.portrait(_local_character_index())
			battle_portrait.show()
			zone_warning_frame.hide()
			zone_arrow.hide()
			countdown_overlay.show()
			countdown_number.text = ""
			item_caption.show()
			item_icon.hide()
			_set_cooldown_fill(0.0)
			notice_label.text = "WASD 移动 · 鼠标瞄准 · 空格蓄力 · E 攀梯或使用道具 · G 丢弃 · Tab 切换观战 · Esc 退出"

func show_status(data: Dictionary) -> void:
	var countdown: int = data.get("countdown", 0)
	if countdown > 0:
		hud.hide()
		countdown_overlay.show()
		elimination_overlay.hide()
		_elimination_shown = false
		countdown_number.text = str(countdown)
		item_caption.show()
		item_icon.hide()
		_set_cooldown_fill(0.0)
		zone_warning_frame.hide()
		zone_arrow.hide()
		return
	countdown_overlay.hide()
	var dead: bool = data.get("dead", false)
	hud.visible = not dead
	action_bar.visible = not dead
	battle_portrait.visible = not dead
	battle_status_frame.visible = not dead
	battle_frame.visible = not dead
	if dead:
		var wait: float = data.get("supply_wait", 0.0)
		item_icon.texture = null
		item_icon.hide()
		var supply_text := "空投就绪" if wait <= 0.0 else "空投 %.1f 秒" % wait
		notice_label.text = "淘汰观战 · 机位 %d/%d · %s    |    Tab 切换机位 · 左键投放补给 · Esc 退出" % [data.get("station", 1), data.get("station_count", 1), supply_text]
		_update_zone_warning(data, false)
		if not _elimination_shown:
			_show_elimination(data.get("death_cause", ""))
		return
	_update_status_boxes(data)
	_update_zone_warning(data, true)
	_set_cooldown_fill(float(data.get("cooldown", 0.0)))
	var item_kind: int = data.get("item_kind", FieldItemRules.Kind.EMPTY)
	item_icon.texture = WorldPropArt.texture(item_kind)
	item_icon.visible = item_icon.texture != null
	item_caption.visible = not item_icon.visible

func _update_status_boxes(data: Dictionary) -> void:
	var alive: int = int(data.get("alive", 0))
	var total: int = int(data.get("total", 0))
	var seconds: int = maxi(0, int(data.get("seconds", 0)))
	var zone_text: String = str(data.get("zone", "安全区"))
	var outside: float = float(data.get("outside", -1.0))
	if outside >= 0.0:
		zone_text = "圈外 %.1f 秒" % outside
	_set_status_text(alive_label, "%d/%d 存活" % [alive, total], 17)
	_set_status_text(timer_label, "%02d:%02d" % [seconds / 60, seconds % 60], 19)
	_set_status_text(zone_label, zone_text if not zone_text.is_empty() else "安全区", 16)

func _show_elimination(cause: String) -> void:
	_elimination_shown = true
	hud.hide()
	action_bar.hide()
	battle_portrait.hide()
	battle_status_frame.hide()
	zone_warning_frame.hide()
	zone_arrow.hide()
	battle_frame.hide()
	elimination_reason.text = cause if not cause.is_empty() else "未知"
	elimination_icon.texture = DEATH_ICONS.get(cause, null)
	elimination_overlay.modulate = Color.WHITE
	elimination_overlay.show()
	if _elimination_tween and _elimination_tween.is_valid():
		_elimination_tween.kill()
	_elimination_tween = create_tween()
	_elimination_tween.tween_interval(2.4)
	_elimination_tween.tween_property(elimination_overlay, "modulate:a", 0.0, 0.45)
	_elimination_tween.tween_callback(_finish_elimination)

func _finish_elimination() -> void:
	if _elimination_tween and _elimination_tween.is_valid() and _elimination_tween.is_running():
		_elimination_tween.kill()
	_elimination_tween = null
	elimination_overlay.hide()
	if page == "playing":
		hud.hide()
		action_bar.hide()
		battle_portrait.hide()
		battle_status_frame.hide()
		battle_frame.hide()

func _update_zone_warning(data: Dictionary, can_show: bool) -> void:
	var outside: float = data.get("outside", -1.0)
	var visible_now := can_show and outside >= 0.0
	zone_warning_frame.visible = visible_now
	zone_arrow.visible = visible_now
	if not visible_now:
		return
	var direction: Vector2 = data.get("outside_direction", Vector2.ZERO)
	if direction.length_squared() <= 0.001:
		zone_arrow.hide()
		return
	direction = direction.normalized()
	var center := root.size * 0.5
	var radius := clampf(minf(root.size.x, root.size.y) * 0.2, 96.0, 145.0)
	zone_arrow.position = center + direction * radius - zone_arrow.size * 0.5
	var margin := Vector2(16, 16)
	zone_arrow.position.x = clampf(zone_arrow.position.x, margin.x, root.size.x - zone_arrow.size.x - margin.x)
	zone_arrow.position.y = clampf(zone_arrow.position.y, margin.y, root.size.y - zone_arrow.size.y - margin.y)
	# The authored arrow points up-left before rotation.
	zone_arrow.rotation = direction.angle() + PI * 0.75

func _local_character_index() -> int:
	var local_id: int = _room.get("local_id", 0)
	return int(_room.get("players", {}).get(local_id, {}).get("character", 0))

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
