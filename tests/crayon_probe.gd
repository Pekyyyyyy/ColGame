extends "res://scripts/main.gd"
## Real renderer captures: same frozen lobby poses in each mode plus a detail comparison.
func _ready() -> void:
	super._ready()
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	var players := {1: {"name": "Player", "ready": true, "is_ai": false}, 2: {"name": "Bot", "ready": true, "is_ai": true}}
	ui.show_room({"phase": "lobby", "players": players, "host": true, "offline": true, "local_id": 1, "settings": Session.DEFAULT_SETTINGS})
	await settle()
	_freeze(ui)
	for mode in 3:
		CrayonStyle.set_mode(mode)
		await settle()
		get_viewport().get_texture().get_image().save_png("res://build/crayon-room-%d.png" % mode)
	ui.hide()
	CrayonStyle.set_mode(2)
	var background := ColorRect.new()
	background.color = Color("bba585")
	background.size = Vector2(1280, 720)
	add_child(background)
	for i in 3:
		var sprite := Sprite2D.new()
		sprite.texture = preload("res://assets/Arts/兔子/兔子 基础图.PNG")
		sprite.scale = Vector2.ONE * 0.21
		sprite.position = Vector2(213 + i * 426, 290)
		sprite.material = CrayonStyle.make_material(0.21, CrayonStyle.LEVELS[i] / 1.25, true)
		add_child(sprite)
		var title := Label.new()
		title.text = CrayonStyle.LABELS[i]
		title.position = Vector2(135 + i * 426, 45)
		title.add_theme_font_size_override("font_size", 28)
		add_child(title)
		var panel := TextureRect.new()
		var texture := AtlasTexture.new()
		texture.atlas = preload("res://assets/ui/战斗界面/技能和基础.png")
		texture.region = Rect2(1680, 1000, 880, 440)
		panel.texture = texture
		panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		panel.position = Vector2(30 + i * 426, 475)
		panel.size = Vector2(366, 183)
		panel.material = CrayonStyle.make_material(1, CrayonStyle.LEVELS[i] / 1.25, true)
		add_child(panel)
	await settle()
	get_viewport().get_texture().get_image().save_png("res://build/crayon-comparison.png")
	# Typography/control comparison uses the production UI watcher and theme.
	for child in get_children():
		if child is CanvasItem: child.hide()
	ui.show()
	for child in ui.root.get_children():
		if child is CanvasItem: child.hide()
	var columns: Array[Control] = []
	for i in 3:
		var column := Panel.new()
		column.position = Vector2(18 + i * 426, 30)
		column.size = Vector2(390, 650)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("543b2b")
		column.add_theme_stylebox_override("panel", style)
		ui.root.add_child(column)
		columns.append(column)
		for spec in [[CrayonStyle.LABELS[i], 24, 20], ["峡谷前哨", 48, 95], ["最后一名存活者获胜", 25, 180], ["准备好了吗？一起进入对局。", 20, 245], ["剩余时间  04:03", 18, 285], ["WASD 移动 · 空格冲撞", 14, 325]]:
			var label := Label.new()
			label.text = spec[0]
			label.position = Vector2(22, spec[2])
			label.add_theme_font_size_override("font_size", spec[1])
			column.add_child(label)
		var button := Button.new()
		button.text = "进入对局  →"
		button.position = Vector2(22, 390)
		button.size = Vector2(346, 62)
		var button_style := StyleBoxFlat.new()
		button_style.bg_color = Color("e6a53d")
		button.add_theme_stylebox_override("normal", button_style)
		button.add_theme_color_override("font_color", Color("302017"))
		column.add_child(button)
		var field := LineEdit.new()
		field.text = "Player 玩家名称"
		field.position = Vector2(22, 490)
		field.size = Vector2(346, 50)
		column.add_child(field)
	await settle()
	for i in 3:
		_scale_materials(columns[i], CrayonStyle.LEVELS[i] / 1.25)
	await settle()
	get_viewport().get_texture().get_image().save_png("res://build/crayon-ui-comparison.png")
	print("CRAYON PASS: rendered all presets and replacement lobby")
	get_tree().quit()

func _freeze(node: Node) -> void:
	if node is AnimatedSprite2D:
		node.pause()
	for child in node.get_children(): _freeze(child)

func _scale_materials(node: Node, factor: float) -> void:
	if node is Control and node.material is ShaderMaterial:
		var original: float = node.material.get_shader_parameter("strength")
		node.material.set_shader_parameter("strength", original * factor)
	for child in node.get_children(): _scale_materials(child, factor)

func settle() -> void:
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
