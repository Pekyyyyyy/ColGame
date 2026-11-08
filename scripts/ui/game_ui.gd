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
const START_NORMAL := preload("res://assets/ui/封面图/首页按钮/开始游戏_普通.png")
const START_HIGHLIGHT := preload("res://assets/ui/封面图/首页按钮/开始游戏_高亮.png")
const EXIT_NORMAL := preload("res://assets/ui/封面图/首页按钮/退出_普通.png")
const EXIT_HIGHLIGHT := preload("res://assets/ui/封面图/首页按钮/退出_高亮.png")
const CREDITS_NORMAL := preload("res://assets/ui/封面图/首页按钮/制作人员_普通.png")
const CREDITS_HIGHLIGHT := preload("res://assets/ui/封面图/首页按钮/制作人员_高亮.png")
const BATTLE_FRAME := preload("res://assets/ui/战斗界面/技能和基础.png")
const SKILL_COOLDOWN_FRAMES := [
	preload("res://assets/ui/战斗界面/技能冷却/冲撞冷却_01.png"),
	preload("res://assets/ui/战斗界面/技能冷却/冲撞冷却_02.png"),
	preload("res://assets/ui/战斗界面/技能冷却/冲撞冷却_03.png"),
	preload("res://assets/ui/战斗界面/技能冷却/冲撞冷却_04.png"),
	preload("res://assets/ui/战斗界面/技能冷却/冲撞冷却_05.png"),
]
const ZONE_WARNING := preload("res://assets/ui/战斗界面/警告在安全区外.png")
const SAFE_DIRECTION := preload("res://assets/ui/战斗界面/指向安全区.png")
const SPECTATE_BANNER := preload("res://assets/ui/观战/观战横幅.png")
const ELIMINATION_ART := preload("res://assets/ui/淘汰页/淘汰艺术字＋死因.png")
const RESULT_BACKGROUND := preload("res://assets/ui/结算/结算背景.jpg")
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
const START_BUTTON_REGION := Rect2(1387, 656, 866, 366)
const START_BUTTON_RECT := Rect2(693.5, 328, 433, 183)
const EXIT_BUTTON_REGION := Rect2(1480, 992, 678, 254)
const EXIT_BUTTON_RECT := Rect2(740, 496, 339, 127)
const CREDITS_BUTTON_REGION := Rect2(1486, 1216, 666, 160)
const CREDITS_BUTTON_RECT := Rect2(743, 608, 333, 80)
const HUD_TEXT := Color("fff2df")
const HUD_OUTLINE := Color("2b1913")
var board: RoomControls
var root: Control
var panel: PanelContainer
var content: VBoxContainer
var notice_label: Label
var page_art: TextureRect
var menu_layout: Control
var menu_buttons: Control
var result_layout: Control
var result_background: TextureRect
var result_content: Control
var battle_status_frame: TextureRect
var action_hud_art: TextureRect
var zone_warning_frame: TextureRect
var zone_arrow: TextureRect
var spectator_banner: TextureRect
var battle_portrait: TextureRect
var hud: Control
var alive_label: Label
var timer_label: Label
var zone_label: Label
var action_bar: HBoxContainer
var item_caption: Label
var item_icon: TextureRect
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
var _result_data: Dictionary = {}
var _result_page := 0
var _name := "Player"
var _address := "127.0.0.1"
var _mode := 0
var _ai_count := 3
var _options := {"rear_hit": false, "environment": true, "high_points": true, "zone": true}
var _cooldown_progress := 1.0
var _cooldown_stage := 5

func _ready() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = preload("res://resources/ui_theme.tres")
	add_child(root)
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
	menu_buttons = Control.new()
	menu_buttons.name = "HomepageButtons"
	menu_buttons.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_buttons.mouse_filter = Control.MOUSE_FILTER_PASS
	menu_layout.add_child(menu_buttons)
	_menu_texture_button("开始游戏", START_BUTTON_RECT, START_NORMAL, START_HIGHLIGHT, START_BUTTON_REGION, show_setup)
	_menu_texture_button("退出", EXIT_BUTTON_RECT, EXIT_NORMAL, EXIT_HIGHLIGHT, EXIT_BUTTON_REGION, func(): get_tree().quit())
	_menu_texture_button("制作人员", CREDITS_BUTTON_RECT, CREDITS_NORMAL, CREDITS_HIGHLIGHT, CREDITS_BUTTON_REGION, show_credits)
	root.resized.connect(_layout_menu_layer)
	_layout_menu_layer()
	_layout_menu_layer.call_deferred()
	result_layout = Control.new()
	result_layout.name = "ResultLayout"
	result_layout.size = UI_DESIGN_SIZE
	result_layout.mouse_filter = Control.MOUSE_FILTER_PASS
	result_background = TextureRect.new()
	result_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_background.texture = RESULT_BACKGROUND
	result_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	result_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_layout.add_child(result_background)
	result_content = Control.new()
	result_content.name = "ResultContent"
	result_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_content.mouse_filter = Control.MOUSE_FILTER_PASS
	result_layout.add_child(result_content)
	result_layout.hide()
	root.add_child(result_layout)
	root.resized.connect(_layout_result_layer)
	_layout_result_layer()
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
	alive_label = _status_box_label(hud, Rect2(28, 20, 114, 40), 17)
	timer_label = _status_box_label(hud, Rect2(164, 20, 74, 40), 19)
	zone_label = _status_box_label(hud, Rect2(259, 20, 149, 40), 16)
	action_bar = HBoxContainer.new()
	action_bar.name = "ActionHUD"
	action_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	action_bar.offset_left = -316
	action_bar.offset_top = -122
	action_bar.offset_right = -28
	action_bar.offset_bottom = -24
	action_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	action_bar.add_theme_constant_override("separation", 22)
	action_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(action_bar)
	var item_surface := _action_surface(action_bar, Vector2(130, 98))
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
	skill_caption = _action_caption(skill_surface, "冲撞冷却")
	battle_status_frame = TextureRect.new()
	battle_status_frame.name = "BattleStatusArt"
	battle_status_frame.texture = _atlas_region(BATTLE_FRAME, BATTLE_STATUS_REGION)
	battle_status_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	battle_status_frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	battle_status_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle_status_frame.position = Vector2.ZERO
	battle_status_frame.size = BATTLE_STATUS_REGION.size * 0.5
	battle_status_frame.hide()
	root.add_child(battle_status_frame)
	action_hud_art = TextureRect.new()
	action_hud_art.name = "ActionHUDArt"
	action_hud_art.texture = _atlas_region(SKILL_COOLDOWN_FRAMES[4], BATTLE_ACTION_REGION)
	action_hud_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	action_hud_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	action_hud_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_hud_art.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	action_hud_art.offset_left = -BATTLE_ACTION_REGION.size.x * 0.5
	action_hud_art.offset_top = -BATTLE_ACTION_REGION.size.y * 0.5
	action_hud_art.offset_right = 0
	action_hud_art.offset_bottom = 0
	action_hud_art.hide()
	root.add_child(action_hud_art)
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
	spectator_banner = TextureRect.new()
	spectator_banner.name = "SpectatorBanner"
	spectator_banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spectator_banner.texture = SPECTATE_BANNER
	spectator_banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	spectator_banner.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	spectator_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spectator_banner.hide()
	root.add_child(spectator_banner)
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
	var battle_layers: Array[Control] = [battle_status_frame, action_hud_art, zone_warning_frame, zone_arrow, spectator_banner, battle_portrait]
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

func _menu_texture_button(label: String, rect: Rect2, normal: Texture2D, highlighted: Texture2D, texture_region: Rect2, callback: Callable) -> void:
	var button := TextureButton.new()
	button.name = label
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = label
	button.texture_normal = _atlas_region(normal, texture_region)
	button.texture_hover = _atlas_region(highlighted, texture_region)
	button.texture_pressed = _atlas_region(highlighted, texture_region)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.position = rect.position
	button.size = rect.size
	button.pressed.connect(callback)
	menu_buttons.add_child(button)

func _layout_menu_layer() -> void:
	if not is_instance_valid(menu_layout) or not is_instance_valid(root):
		return
	var factor := minf(root.size.x / UI_DESIGN_SIZE.x, root.size.y / UI_DESIGN_SIZE.y)
	menu_layout.scale = Vector2.ONE * factor
	menu_layout.position = (root.size - UI_DESIGN_SIZE * factor) * 0.5

func _layout_result_layer() -> void:
	if not is_instance_valid(result_layout) or not is_instance_valid(root):
		return
	var factor := minf(root.size.x / UI_DESIGN_SIZE.x, root.size.y / UI_DESIGN_SIZE.y)
	result_layout.scale = Vector2.ONE * factor
	result_layout.position = (root.size - UI_DESIGN_SIZE * factor) * 0.5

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

func _set_cooldown_progress(progress: float) -> void:
	_cooldown_progress = clampf(progress, 0.0, 1.0)
	_cooldown_stage = clampi(ceili(_cooldown_progress * SKILL_COOLDOWN_FRAMES.size()), 1, SKILL_COOLDOWN_FRAMES.size())
	action_hud_art.texture = _atlas_region(SKILL_COOLDOWN_FRAMES[_cooldown_stage - 1], BATTLE_ACTION_REGION)
	action_hud_art.modulate = Color.WHITE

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
	if is_instance_valid(result_layout):
		for child in result_content.get_children():
			result_content.remove_child(child)
			child.queue_free()
		result_layout.hide()
	panel.show()
	hud.hide()
	action_bar.hide()
	page_art.hide()
	menu_layout.hide()
	menu_buttons.hide()
	battle_status_frame.hide()
	action_hud_art.hide()
	zone_warning_frame.hide()
	zone_arrow.hide()
	spectator_banner.hide()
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
			hud.hide()
			action_bar.show()
			battle_status_frame.show()
			action_hud_art.show()
			battle_portrait.texture = Session.ANIMALS.portrait(_local_character_index())
			battle_portrait.show()
			zone_warning_frame.hide()
			zone_arrow.hide()
			spectator_banner.hide()
			countdown_overlay.show()
			countdown_number.text = ""
			item_caption.show()
			item_icon.hide()
			_set_cooldown_progress(0.0)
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
		_set_cooldown_progress(0.0)
		zone_warning_frame.hide()
		zone_arrow.hide()
		spectator_banner.hide()
		return
	countdown_overlay.hide()
	var dead: bool = data.get("dead", false)
	hud.visible = not dead
	action_bar.visible = not dead
	battle_portrait.visible = not dead
	battle_status_frame.visible = not dead
	action_hud_art.visible = not dead
	if dead:
		var wait: float = data.get("supply_wait", 0.0)
		item_icon.texture = null
		item_icon.hide()
		var supply_text := "空投就绪" if wait <= 0.0 else "空投 %.1f 秒" % wait
		notice_label.text = "淘汰观战 · 机位 %d/%d · %s    |    左键投放补给 · Esc 退出" % [data.get("station", 1), data.get("station_count", 1), supply_text]
		spectator_banner.visible = not elimination_overlay.visible
		_update_zone_warning(data, false)
		if not _elimination_shown:
			_show_elimination(data.get("death_cause", ""))
		return
	_update_status_boxes(data)
	_update_zone_warning(data, true)
	spectator_banner.hide()
	_set_cooldown_progress(float(data.get("cooldown", 0.0)))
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
	action_hud_art.hide()
	spectator_banner.hide()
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
		action_hud_art.hide()
		spectator_banner.show()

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
	_result_data = result.duplicate(true)
	_result_page = 0
	page = "result"
	_clear()
	panel.hide()
	_render_result_page()
	result_layout.show()
	_layout_result_layer()

func _render_result_page() -> void:
	for child in result_content.get_children():
		result_content.remove_child(child)
		child.queue_free()
	var result := _result_data
	var names: PackedStringArray = []
	for id in result.get("survivors", []):
		names.append(_room.players.get(id, {}).get("name", str(id)))
	var winner_text := ", ".join(names) if names.size() == 1 else "平局"
	var winner := _result_label(result_content, winner_text, Rect2(617, 143, 270, 121), 52, HUD_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	winner.name = "ChampionName"
	_set_status_text(winner, winner_text, 52)
	winner.add_theme_constant_override("outline_size", 3)
	winner.add_theme_color_override("font_outline_color", Color("4d291d"))
	var ids: Array = result.get("scores", {}).keys()
	ids.sort()
	var page_count := maxi(1, ceili(ids.size() / 4.0))
	_result_page = clampi(_result_page, 0, page_count - 1)
	for slot in 4:
		var index: int = _result_page * 4 + slot
		if index >= ids.size():
			break
		_result_row(result_content, ids[index], index, result, ids[index] in result.get("survivors", []))
	if page_count > 1:
		_result_label(result_content, "第 %d / %d 页" % [_result_page + 1, page_count], Rect2(1038, 520, 196, 24), 15, Color("6c2f20"), HORIZONTAL_ALIGNMENT_CENTER)
		var previous := _result_button(result_content, "上一页", Rect2(1040, 550, 92, 38), _change_result_page.bind(-1))
		previous.disabled = _result_page == 0
		var next := _result_button(result_content, "下一页", Rect2(1140, 550, 92, 38), _change_result_page.bind(1))
		next.disabled = _result_page >= page_count - 1
	var host: bool = _room.get("host", false)
	if host:
		_result_button(result_content, "返回房间", Rect2(1038, 608, 94, 40), func(): lobby_requested.emit(), true)
		_result_button(result_content, "主界面", Rect2(1140, 608, 92, 40), func(): leave_requested.emit())
	else:
		_result_label(result_content, "等待房主", Rect2(1038, 582, 196, 22), 14, Color("6c2f20"), HORIZONTAL_ALIGNMENT_CENTER)
		_result_button(result_content, "返回主界面", Rect2(1090, 608, 142, 40), func(): leave_requested.emit())

func _change_result_page(delta: int) -> void:
	_result_page += delta
	_render_result_page()

func _result_label(parent: Control, text: String, rect: Rect2, font_size: int, tint := RoomBoard.WHITE, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := _status_label(parent, font_size, tint)
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = alignment
	return label

func _result_row(parent: Control, id: int, index: int, result: Dictionary, winner: bool) -> void:
	var slot := index % 4
	var top: float = [381.0, 459.0, 536.0, 611.0][slot]
	if winner:
		var accent := ColorRect.new()
		accent.position = Vector2(133, top + 3)
		accent.size = Vector2(4, 58)
		accent.color = RoomBoard.LIME
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(accent)
	var player: Dictionary = _room.players.get(id, {})
	var character: int = int(player.get("character", index % Session.ANIMALS.frames.size()))
	var portrait := TextureRect.new()
	portrait.texture = Session.ANIMALS.portrait(character)
	portrait.position = Vector2(142, top + 10)
	portrait.size = Vector2(44, 44)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(portrait)
	var name := _result_label(parent, "%02d  %s" % [index + 1, player.get("name", str(id))], Rect2(188, top, 142, 64), 20, HUD_TEXT)
	_set_status_text(name, name.text, 20)
	name.add_theme_constant_override("outline_size", 2)
	name.add_theme_color_override("font_outline_color", Color("4d291d"))
	var ink := Color("5a2b1f")
	_result_label(parent, str(result.scores.get(id, 0)), Rect2(410, top, 120, 64), 26, ink, HORIZONTAL_ALIGNMENT_CENTER)
	var record: Dictionary = result.get("deaths", {}).get(id, {})
	_result_label(parent, "%.1f 秒" % float(record.get("time", result.get("elapsed", 0.0))), Rect2(613, top, 190, 64), 23, ink, HORIZONTAL_ALIGNMENT_CENTER)
	_result_label(parent, str(record.get("cause", "存活")), Rect2(875, top, 155, 64), 22, ink, HORIZONTAL_ALIGNMENT_CENTER)

func _result_button(parent: Control, text: String, rect: Rect2, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", RoomBoard.box(RoomBoard.LIME if primary else Color("3a241c"), RoomBoard.LIME if primary else RoomBoard.EDGE))
	button.add_theme_stylebox_override("hover", RoomBoard.box(Color("ffd27a") if primary else Color("573725"), RoomBoard.LIME))
	button.add_theme_stylebox_override("pressed", RoomBoard.box(Color("d99c34") if primary else Color("70462c"), RoomBoard.LIME))
	button.add_theme_color_override("font_color", RoomBoard.INK if primary else RoomBoard.WHITE)
	button.pressed.connect(callback)
	parent.add_child(button)
	button.position = rect.position
	button.size = rect.size
	return button

func show_notice(message: String) -> void:
	notice_label.text = message
