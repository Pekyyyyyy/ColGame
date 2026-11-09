extends "res://scripts/main.gd"
## Render actual pages and gameplay at four aspect ratios, including eight-player results.

func _ready() -> void:
	super._ready()
	get_window().mode = Window.MODE_WINDOWED
	var sizes := [Vector2i(960, 540), Vector2i(1920, 1080), Vector2i(1024, 768), Vector2i(1728, 720)]
	var players: Dictionary = {}
	var scores: Dictionary = {}
	for id in range(1, 9):
		players[id] = {"name": "Player %d" % id, "ready": true, "is_ai": id > 1}
		scores[id] = 0
	var room := {"phase": "lobby", "players": players, "host": true, "offline": true, "local_id": 1, "settings": Session.DEFAULT_SETTINGS}
	for size in sizes:
		get_window().size = size
		for page_name in ["menu", "setup", "room", "result"]:
			match page_name:
				"menu": ui.show_menu()
				"setup": ui.show_setup()
				"room": ui.show_room(room)
				"result": ui.show_result({"winner_id": 1, "survivors": [1], "scores": scores, "elapsed": 60.0, "deaths": {}})
			await _settle_layout()
			if page_name == "result":
				assert(ui.result_background.texture.resource_path.ends_with("结算背景.jpg"), "Result background was not shown")
				assert(ui.result_layout.visible and not ui.panel.visible, "Result still uses the legacy centered panel")
				assert(is_equal_approx(ui.result_layout.get_global_rect().size.x / ui.result_layout.get_global_rect().size.y, 16.0 / 9.0), "Result layout is not authored at 16:9")
				assert(ui.result_layout.get_node_or_null("ResultPanel") == null, "Legacy result panel still exists")
				assert(_has_label_text(ui.result_layout, "Player 1"), "Result winner data was not moved into the champion banner")
				assert(_has_label_text(ui.result_layout, "01  Player 1") and _has_label_text(ui.result_layout, "04  Player 4"), "First result page does not fill the four authored rows")
				var champion := ui.result_layout.find_child("ChampionName", true, false) as Label
				assert(champion != null and champion.position.is_equal_approx(Vector2(617, 143)) and champion.size.is_equal_approx(Vector2(270, 121)) and champion.get_theme_font_size("font_size") >= 48, "Champion name is not large or centered in the authored banner slot")
				assert(not _has_label_text(ui.result_layout, "05  Player 5"), "Fifth player leaked onto the first result page")
				assert(_has_label_text(ui.result_layout, "第 1 / 2 页"), "Result page indicator was not shown")
				ui._change_result_page(1)
				assert(_has_label_text(ui.result_layout, "05  Player 5") and _has_label_text(ui.result_layout, "08  Player 8"), "Second result page does not show players five through eight")
				assert(not _has_label_text(ui.result_layout, "01  Player 1"), "First-page players remained after paging forward")
				ui._change_result_page(-1)
			if page_name == "room" and ui.board != null:
				assert(ui.board.find_children("*", "TextureRect", true, false).any(func(node): return node.texture != null and node.texture.resource_path.ends_with("备战室背景.jpg")), "New lobby background was not applied")
			if ui.panel.visible:
				var bounds := ui.panel.get_global_rect()
				assert(ui.root.get_global_rect().encloses(bounds), "Page clipped: " + page_name)
				assert(bounds.get_center().distance_to(ui.root.size * 0.5) < 2.0, "Page not centered")
			elif page_name == "menu":
				assert(ui.page_art.visible and ui.menu_buttons.visible, "Menu art was not shown full screen: art=%s buttons=%s page=%s" % [ui.page_art.visible, ui.menu_buttons.visible, ui.page])
				assert(ui.root.get_global_rect().encloses(ui.menu_layout.get_global_rect()), "Menu controls left the viewport")
				assert(is_equal_approx(ui.menu_layout.get_global_rect().size.x / ui.menu_layout.get_global_rect().size.y, 16.0 / 9.0), "Menu buttons no longer follow their authored 16:9 layout")
				assert(ui.menu_buttons.get_child_count() == 3, "Homepage split buttons were not installed")
				for hotspot in ui.menu_buttons.get_children():
					assert(hotspot is TextureButton and hotspot.texture_normal is AtlasTexture and hotspot.texture_hover is AtlasTexture, "Homepage button is missing its authored states")
					assert(ui.menu_layout.get_global_rect().encloses(hotspot.get_global_rect()), "Menu hotspot detached from the button art")
			get_viewport().get_texture().get_image().save_png("res://build/%s-%dx%d.png" % [page_name, size.x, size.y])
	var short_scores := {1: 2, 2: 1, 3: 0}
	ui.show_result({"winner_id": 2, "survivors": [], "scores": short_scores, "elapsed": 60.0, "deaths": {}})
	await _settle_layout()
	assert(_has_label_text(ui.result_layout, "Player 2"), "Mutual elimination did not show the designated champion")
	assert(_has_label_text(ui.result_layout, "03  Player 3") and not _has_label_text(ui.result_layout, "04  Player 4"), "Short result did not fit on one page")
	assert(not _has_label_text(ui.result_layout, "第 1 / 2 页"), "Short result showed an unnecessary pager")
	assert(Session.ANIMALS.portrait(0) is AtlasTexture and Session.ANIMALS.portrait(0).get_width() < Session.ANIMALS.portraits[0].get_width(), "Portrait transparent margins were not cropped")
	game = ColGameMatch.new()
	# Exercise the baseline zero outline cooldown and four visible steps.
	# Designers tune both independently in the playtest preset.
	game.rules = GameRules.new()
	game.name = "Match"
	add_child(game)
	game.build([1, 2], 1)
	for platform in game.arena.platforms:
		assert(game.arena.platform_art_rect(platform).encloses(platform), "Climbable platform art does not cover its gameplay footprint")
	_check_animal_poses(game.actors[0].view, game.actors[1].view)
	game.actors[0].position = Vector2(800, 300)
	game.actors[0]._view_position = Vector2(800, 300)
	game.actors[0].facing = Vector2.RIGHT
	game.actors[1].position = Vector2(700, 300)
	game.actors[1]._view_position = Vector2(700, 300)
	var perception := LocalPerception.new()
	game.add_child(perception)
	perception.initialize(game)
	perception.set_process(false)
	perception.light.position = Vector2(800, 300)
	var baseline_zoom := minf(perception.get_viewport_rect().size.x / 960.0, perception.get_viewport_rect().size.y / 720.0)
	assert(is_equal_approx(perception.camera.zoom.y, baseline_zoom * 1.9), "Gameplay camera is not tuned to the target player scale")
	await get_tree().physics_frame
	await get_tree().physics_frame
	RapierPhysicsServer2D.space_step(game.get_world_2d().space, 1.0 / 60.0)
	RapierPhysicsServer2D.space_flush_queries(game.get_world_2d().space)
	await _settle_layout()
	var event := {"id": "preview:charge:1", "type": "charge", "actor": 1, "position": Vector2(800, 300), "intensity": 1.0, "tick": 0}
	perception.play_event(event)
	perception.play_event(event)
	assert(perception.waves.size() == 1, "Duplicate sound emitted duplicate rays")
	assert(perception.waves[0].paths.size() == 128 and perception.waves[0].visual_count == 32)
	perception._advance_echoes(0.20)
	assert(perception.enemy_marks.has(2), "Hidden enemy contact cue was not produced")
	var contact_position: Vector2 = perception.enemy_marks[2].position
	for size in sizes:
		get_window().size = size
		ui.show_room({"phase": "playing", "players": players})
		ui.show_status({"alive": 2, "total": 2, "seconds": 243, "dead": false, "cooldown": 0.0, "countdown": 5})
		await _settle_layout()
		assert(ui.countdown_overlay.visible and not ui.hud.visible, "Opening countdown leaked into the top-left HUD")
		assert(ui.countdown_number.text == "5", "Opening countdown did not show the remaining seconds")
		assert(ui.countdown_number.get_global_rect().size.x > 100.0, "Opening countdown text has no drawable width")
		assert(absf(ui.countdown_number.get_global_rect().get_center().x - ui.root.size.x * 0.5) < 2.0, "Opening countdown is not horizontally centered")
		assert(ui.root.get_global_rect().encloses(ui.battle_status_frame.get_global_rect()), "Top HUD art left the viewport")
		assert(ui.battle_status_frame.size.x == 244.0 and ui.battle_status_frame.get_global_rect().encloses(ui.timer_label.get_global_rect()), "Top HUD art must end after the timer box")
		assert(ui.root.get_global_rect().encloses(ui.action_bar.get_global_rect()), "Action HUD art left the viewport")
		var action_rect := ui.action_bar.get_global_rect()
		assert(action_rect.size.is_equal_approx(ui.action_bar.size * 0.85), "Action HUD did not scale as a group")
		assert(action_rect.end.is_equal_approx(ui.root.get_global_rect().end - Vector2(24, 28)), "Scaled Action HUD lost its bottom-right margins")
		assert(ui.item_slot.get_global_rect().encloses(ui.item_caption.get_global_rect()) and ui.dash_slot.get_global_rect().encloses(ui.skill_caption.get_global_rect()), "Action readouts detached from their artwork")
		get_viewport().get_texture().get_image().save_png("res://build/countdown-%dx%d.png" % [size.x, size.y])
		ui.show_status({"alive": 2, "total": 2, "seconds": 243, "dead": false, "cooldown": 1.0, "zone": "安全区稳定"})
		perception.queue_redraw()
		await _settle_layout()
		assert(not ui.countdown_overlay.visible and ui.hud.visible, "Opening countdown remained visible after the match began")
		assert(ui.notice_label.text.is_empty(), "Playing HUD still displays the bottom-left control guide")
		assert(ui.alive_label.text == "2/2 存活" and ui.timer_label.text == "04:03" and ui.battle_alert_label.text.is_empty(), "Top HUD showed unexpected status")
		assert(_label_fits(ui.alive_label) and _label_fits(ui.timer_label), "Top HUD text left its authored box")
		var ready_stage := ui.dash_slot.texture as AtlasTexture
		assert(ready_stage.atlas.resource_path.ends_with("/Space/S5.png"), "Ready dash did not use its final authored stage")
		assert((ui.item_slot.texture as AtlasTexture).atlas.resource_path.ends_with("/E/E1.png"), "Empty inventory did not use its authored empty stage")
		assert(ui.item_caption.text == "道具栏" and ui.item_caption.visible, "Empty item frame lost its center caption")
		var interaction_caption := ui.item_caption.get_node("InteractionCaption") as Label
		assert(interaction_caption.text == "交互" and interaction_caption.is_visible_in_tree(), "Empty item frame lost its second line")
		assert(interaction_caption.get_theme_font_size("font_size") == ui.item_caption.get_theme_font_size("font_size"), "Item slot captions must use the same font size")
		assert(_label_fits(interaction_caption) and ui.item_slot.get_global_rect().encloses(interaction_caption.get_global_rect()), "Interaction caption left the slot")
		assert(ui.skill_caption.text == "冲撞冷却" and ui.skill_caption.visible, "Dash frame lost its center caption")
		assert(ui.skill_caption.get_parent() == ui.dash_slot, "Cooldown caption was not drawn over its slot")
		var center := game.get_viewport().get_canvas_transform() * Vector2(800, 300)
		assert(center.distance_to(game.get_viewport_rect().size * 0.5) < 2.0, "Camera must follow the observed player")
		get_viewport().get_texture().get_image().save_png("res://build/echo-%dx%d.png" % [size.x, size.y])
		ui.show_status({"alive": 2, "total": 2, "seconds": 241, "dead": false, "cooldown": 0.5, "zone": "安全区收缩中", "outside": 2.4, "outside_direction": Vector2.LEFT, "pressure": "怪物高压 · 12 秒", "environment_interaction": "靠近梯口按 E", "item_name": "空手", "item_hint": "靠近道具自动拾取"})
		await _settle_layout()
		assert(ui.zone_warning_frame.visible and ui.zone_arrow.visible, "Outside-zone warning art was not shown")
		assert(ui.root.get_global_rect().grow(1.0).encloses(ui.zone_arrow.get_global_rect()), "Safe-zone arrow was clipped")
		assert(ui.battle_alert_label.text.is_empty(), "Outside timer remained under the status boxes")
		var zone_label := ui.zone_warning_label
		assert(zone_label.text == "圈外 2.4 秒" and zone_label.is_visible_in_tree() and _label_fits(zone_label), "Outside timer did not fit the warning banner")
		var warning_frame := ui.zone_warning_frame.get_global_rect()
		var warning_banner := Rect2(warning_frame.position + warning_frame.size * Vector2(0.35, 0.075), warning_frame.size * Vector2(0.3, 0.09))
		assert(warning_banner.encloses(zone_label.get_global_rect()), "Outside timer left the warning banner")
		for label in [ui.alive_label, ui.timer_label, zone_label]:
			assert("怪物" not in label.text and "梯口" not in label.text, "Non-survival information leaked into the top HUD")
		var middle_stage := ui.dash_slot.texture as AtlasTexture
		assert(middle_stage.atlas.resource_path.ends_with("/Space/S3.png"), "Half cooldown did not use the middle authored stage")
		get_viewport().get_texture().get_image().save_png("res://build/zone-warning-%dx%d.png" % [size.x, size.y])
		ui.show_status({"alive": 1, "total": 2, "seconds": 242, "dead": true, "death_cause": "陷阱", "cooldown": 0.0, "observer": 2})
		await _settle_layout()
		assert(ui.elimination_overlay.visible, "Elimination notice was not shown")
		assert(ui.elimination_reason.text == "陷阱", "Elimination notice did not show the death cause")
		assert(ui.elimination_reason.get_theme_font_size("font_size") >= 32 and is_zero_approx(ui.elimination_reason.rotation), "Elimination cause is not large and upright")
		var cause_slot_center: Vector2 = ui.elimination_layout.get_global_transform() * Vector2(706, 452)
		assert(ui.elimination_reason.get_global_rect().get_center().distance_to(cause_slot_center) < 2.0, "Elimination cause is not centered after the authored colon")
		ui.elimination_reason.text = "玩家冲撞"
		assert(_label_fits(ui.elimination_reason), "Long elimination cause does not fit the authored blank slot")
		ui.elimination_reason.text = "陷阱"
		assert(not ui.hud.visible and not ui.action_bar.visible and not ui.battle_status_frame.visible, "Living HUD remained during the elimination notice")
		get_viewport().get_texture().get_image().save_png("res://build/elimination-%dx%d.png" % [size.x, size.y])
		ui._finish_elimination()
		await _settle_layout()
		assert(not ui.elimination_overlay.visible and not ui.hud.visible and not ui.action_bar.visible and not ui.battle_status_frame.visible, "Living HUD returned after elimination")
		assert(ui.spectator_banner.visible, "Dedicated spectator banner was not shown")
		assert("淘汰观战" in ui.notice_label.text and "左键投放补给" in ui.notice_label.text and "Tab 切换机位" not in ui.notice_label.text, "Post-elimination spectator controls were not shown correctly")
	game.actors[1].view.position += Vector2(50, 0)
	assert(perception.enemy_marks[2].position == contact_position, "Contact snapshot tracked hidden movement")
	game.actors[1].view.position -= Vector2(50, 0)
	perception._advance_echoes(0.26)
	assert(not perception.enemy_marks.has(2), "Enemy echo did not expire")
	perception.waves.clear()
	event.id = "preview:charge:2"
	perception.play_event(event)
	perception._advance_echoes(0.20)
	assert(perception.enemy_marks.has(2), "Independent wave was incorrectly rate-limited")
	_check_density_budget(perception)
	perception.waves.clear()
	perception.enemy_marks.clear()
	perception.play_event({"id": "blocked", "type": "charge", "actor": 2, "position": Vector2(920, 300), "intensity": 1.0, "tick": 0})
	perception._advance_echoes(0.67)
	assert(perception.displayed_waves().is_empty() and perception.enemy_marks.is_empty(), "Inaudible remote wave leaked through wall")
	_check_impact_view(perception)
	await _check_collision_feedback(perception)
	print("PRESENTATION PASS: main/settings/room/eight-player result resize; hidden contact snapshot/expiry/new wave; sparse draw budget independent of detection")
	_close_round()
	get_tree().quit()

func _settle_layout() -> void:
	for index in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw

func _label_fits(label: Label) -> bool:
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= label.size.x - 3.0

func _has_label_text(root: Node, text: String) -> bool:
	return root.find_children("*", "Label", true, false).any(func(node): return node.text == text)

func _check_collision_feedback(perception: LocalPerception) -> void:
	var feedback := perception.collision_feedback
	feedback.set_process(false)
	var cue := {"id": "impact:local", "type": "impact", "actor": 1, "target": 0, "height": 0, "position": Vector2(832, 300), "normal": Vector2.LEFT, "surface": "wall", "intensity": 1.0, "tick": NetworkTime.tick}
	var wave_count := perception.waves.size()
	game._confirm_event(cue)
	game._confirm_event(cue)
	feedback.play_event(cue)
	assert(feedback.bursts.size() == 1 and feedback.voices.filter(func(voice): return voice.playing).size() == 1, "Repeated confirmation duplicated collision effects")
	assert(perception.waves.size() == wave_count, "Cosmetic collision changed echo gameplay")
	var heavy_volume := feedback.voices[0].volume_db
	assert(feedback.voices[0].stream in CollisionFeedback.WALL_SOUNDS, "Wall contact used the wrong sound family")
	feedback.clear()
	cue.id = "impact:glance"
	cue.intensity = 0.25
	feedback.play_event(cue)
	assert(feedback.voices[0].volume_db < heavy_volume - 5.0 and feedback.bursts[0].particles.size() < 8, "Glancing contact was not softened")
	assert(feedback.voices[0].stream in CollisionFeedback.GRAZE_SOUNDS, "Skimming a wall played a full knock")
	feedback.clear()
	cue.actor = 2
	cue.id = "impact:behind-wall"
	cue.position = Vector2(920, 300)
	feedback.play_event(cue)
	assert(feedback.bursts.is_empty() and feedback.voices.all(func(voice): return not voice.playing), "Occluded impact leaked position or sound")
	cue.id = "impact:nearby-rear"
	cue.position = Vector2(760, 300)
	feedback.play_event(cue)
	assert(feedback.bursts.is_empty() and feedback.voices.any(func(voice): return voice.playing), "Nearby rear impact should be heard without revealing particles")
	feedback.clear()
	cue.id = "impact:received"
	cue.target = 1
	cue.surface = "body"
	cue.intensity = 1.0
	ui.hide()
	await _settle_layout()
	var before := get_viewport().get_texture().get_image()
	feedback.play_event(cue)
	assert(feedback.bursts.size() == 1 and feedback.voices[0].stream in CollisionFeedback.BODY_SOUNDS, "Victim missed body feedback")
	var death := {"id": "death:received", "type": "death", "actor": 1, "tick": cue.tick, "cause": "玩家冲撞", "position": cue.position, "intensity": 1.0}
	var children := perception.get_child_count()
	var waves := perception.waves.size()
	perception.play_event(death)
	assert(perception.waves.size() == waves + 1 and perception.get_child_count() == children, "Knockout must keep its wave without doubling the impact sound")
	feedback._process(0.07)
	await _settle_layout()
	var after := get_viewport().get_texture().get_image()
	var center := Vector2i(get_viewport().get_canvas_transform() * Vector2(cue.position))
	var bright := 0
	for y in range(center.y - 48, center.y + 48):
		for x in range(center.x - 48, center.x + 48):
			if after.get_pixel(x, y).get_luminance() > before.get_pixel(x, y).get_luminance() + 0.18:
				bright += 1
	assert(bright >= 100, "Own rear impact disappeared in the dark: %d lit pixels" % bright)
	ui.show()
	feedback.clear()
	cue.target = 0
	cue.position = Vector2(824, 300)
	for index in 20:
		cue.id = "impact:budget:%d" % index
		feedback.play_event(cue)
	assert(feedback.bursts.size() == CollisionFeedback.MAX_BURSTS and feedback.voices.size() == CollisionFeedback.MAX_VOICES, "Collision feedback exceeded its budget")
	feedback._process(0.5)
	assert(feedback.bursts.is_empty(), "Collision particles did not expire")
	feedback.clear()
	var volume := game.rules.impact_sound_db
	game.rules.impact_sound_db = -60
	game.rules.impact_effect_scale = 0
	cue.id = "impact:disabled"
	feedback.play_event(cue)
	assert(feedback.bursts.is_empty() and feedback.voices.all(func(voice): return not voice.playing), "Designer disable settings were ignored")
	game.rules.impact_sound_db = volume
	game.rules.impact_effect_scale = 1.0
	get_window().size = Vector2i(1280, 720)
	perception._fit_camera()
	ui.show_status({"alive": 2, "total": 2, "seconds": 243, "dead": false, "cooldown": 0.0, "zone": "安全区稳定"})
	ui.elimination_overlay.hide()
	for surface in ["wall", "body"]:
		feedback.clear()
		cue.id = "impact:preview:" + surface
		cue.surface = surface
		cue.actor = 1
		cue.position = Vector2(832, 300) if surface == "wall" else Vector2(818, 300)
		feedback.play_event(cue)
		feedback._process(0.045)
		await _settle_layout()
		get_viewport().get_texture().get_image().save_png("res://build/impact-%s.png" % surface)
	feedback.clear()
	cue.id = "impact:finisher"
	feedback.play_event(cue)
	game.ended = true
	perception._process(0)
	cue.id = "impact:after-round"
	feedback.play_event(cue)
	assert(feedback.bursts.size() == 1 and feedback.focus_remaining() > 0 and feedback.voices[0].playing, "Final contact was cut off or a late event replayed")
	_show_impact_result({"winner_id": 1, "survivors": [1], "scores": {}, "elapsed": 1.0, "deaths": {}}, game, feedback)
	assert(ui.page != "result", "Result panel covered the first frame of the finishing hit")
	await get_tree().create_timer(CollisionFeedback.CONTACT_FOCUS + 0.05).timeout
	assert(ui.page == "result", "Result panel did not open after the finishing hit")
	feedback._process(0.5)
	assert(feedback.bursts.is_empty(), "Final contact failed to expire")
	game.ended = false
	print("COLLISION FEEDBACK PASS: confirmation/deduplication/materials/strength/occlusion/budgets/expiry/disabled/end")

func _check_impact_view(perception: LocalPerception) -> void:
	var actor := game.actors[0]
	var tick := NetworkTime.tick
	var sprite := (actor.view as SpriteActorView).sprite
	var rest := sprite.position
	game.actors[1].mark_impact(tick, Vector2.LEFT)
	perception._process(0)
	assert(perception.camera.offset == Vector2.ZERO, "Hidden impacts moved the observer camera")
	perception.camera.zoom = Vector2.ONE * 1.5
	perception.camera.force_update_scroll()
	actor.command.game_start_tick = tick
	actor.command._gather(0, tick)
	var aim := actor.command.aim
	var cursor := actor.get_global_mouse_position() - perception.camera.offset
	var model_center := actor.view.global_position + actor.view.state.aim_offset
	if model_center.distance_squared_to(cursor) > 1:
		assert(aim.is_equal_approx(model_center.direction_to(cursor)), "Mouse aim missed the rendered model center")
	actor.mark_impact(tick, Vector2.LEFT)
	perception._update_impact_camera(tick)
	var peak := game.rules.impact_camera_offset
	assert(perception.camera.offset.is_equal_approx(Vector2.LEFT * peak), "Observer missed directional camera feedback")
	var duration := LocalPerception.IMPACT_SHAKE_SECONDS * NetworkTime.tickrate
	perception._update_impact_camera(tick + duration * 0.125)
	assert(perception.camera.offset.y != 0.0, "Impact shake has no lateral motion")
	perception.camera.force_update_scroll()
	actor.command._gather(0, tick)
	assert(actor.command.aim.distance_to(aim) < 0.001, "Camera shake changed mouse aim")
	perception._update_impact_camera(tick + duration * 0.25)
	var backswing := perception.camera.offset.x
	perception._update_impact_camera(tick + duration * 0.75)
	assert(backswing > 0 and backswing < peak and perception.camera.offset.x > 0 and perception.camera.offset.x < backswing, "Shake did not reverse and decay")
	perception._update_impact_camera(tick + duration * 0.25)
	assert(is_equal_approx(perception.camera.offset.x, backswing), "Resampling an impact changed camera shake")
	actor.view.present(actor.snapshot())
	assert(sprite.animation == &"launched" and sprite.position.y < rest.y, "Impact pose did not lift the artwork")
	perception._update_player_light(actor.view.global_position)
	var impact_center := actor.view.global_position + actor.view.aim_offset + sprite.position - rest
	assert((impact_center - perception.light.global_position).is_equal_approx(actor.facing * actor.rules.view_origin_setback), "Impact displaced the sprite away from its sight axis")
	actor.mark_impact(tick + 1, Vector2.LEFT * 0.5)
	perception._update_impact_camera(tick + 1)
	assert(is_equal_approx(perception.camera.offset.length(), peak * 0.25), "Glancing contact did not soften the shake")
	game.rules.impact_camera_offset = 0
	perception._update_impact_camera(tick + 1)
	assert(perception.camera.offset == Vector2.ZERO, "Zero amplitude did not disable camera shake")
	game.rules.impact_camera_offset = peak
	perception._update_impact_camera(tick + 1 + duration)
	actor.impact_tick = tick - PlayerActor.IMPACT_POSE_TICKS
	actor.view.present(actor.snapshot())
	assert(perception.camera.offset == Vector2.ZERO and sprite.position == rest and sprite.animation != &"launched", "Impact pose or camera did not settle")

func _check_animal_poses(pig: SpriteActorView, dog: SpriteActorView) -> void:
	var state := ActorState.new()
	state.alive = true
	state.velocity = Vector2.LEFT
	state.facing = Vector2.RIGHT
	state.action = ActorState.Action.MOVE
	state.action_age_ticks = 12
	dog.present(state)
	assert(dog.sprite.flip_h and dog.sprite.animation == &"move" and dog.sprite.frame == 1, "Walk must follow the tick and face the aim")
	var rest_scale := dog.sprite.scale
	state.action = ActorState.Action.CHARGE
	state.action_progress = 0.75
	pig.present(state)
	dog.present(state)
	assert(pig.sprite.animation == &"charge" and pig.sprite.frame == 3)
	assert(dog.sprite.animation == &"charge" and dog.sprite.scale == rest_scale, "Imported charge clip must keep its authored scale")
	state.facing = Vector2.LEFT
	state.action = ActorState.Action.DASH
	pig.present(state)
	dog.present(state)
	assert(not pig.sprite.flip_h and pig.sprite.animation == &"dash")
	assert(dog.sprite.animation == &"dash" and is_zero_approx(dog.sprite.rotation), "Imported dash clip must keep its authored rotation")
	state.action = ActorState.Action.CLIMB
	dog.present(state)
	assert(dog.sprite.animation == &"move" and is_zero_approx(dog.sprite.rotation))
	state.alive = false
	state.action = ActorState.Action.DEAD
	state.action_age_ticks = 120
	pig.present(state)
	dog.present(state)
	assert(pig.sprite.animation == &"dead" and pig.sprite.frame == 3)
	assert(dog.sprite.animation == &"dead" and is_zero_approx(dog.sprite.rotation), "Imported death clip must keep its authored rotation")
	var dead_loop := dog.sprite.sprite_frames.get_animation_loop(&"dead")
	dog.sprite.sprite_frames.set_animation_loop(&"dead", true)
	state.action_age_ticks = 1200
	dog.present(state)
	assert(dog.sprite.frame == dog.sprite.sprite_frames.get_frame_count(&"dead") - 1, "Dead animation reused an imported loop flag")
	dog.sprite.sprite_frames.set_animation_loop(&"dead", dead_loop)
	state.alive = true
	state.action = ActorState.Action.IDLE
	dog.present(state)
	assert(dog.sprite.animation == &"idle" and dog.sprite.scale.is_equal_approx(rest_scale) and is_zero_approx(dog.sprite.rotation))

func _check_density_budget(perception: LocalPerception) -> void:
	perception.waves.clear()
	var event := {"id": "density", "type": "step", "actor": 1, "position": Vector2(800, 300), "intensity": 0.45, "tick": 0}
	for id in range(1, 9):
		event.id = "density:step:%d" % id
		perception.play_event(event)
	assert(perception.waves.size() == 8 and perception.displayed_waves().size() == 4, "Drawing budget must preserve all gameplay waves")
	assert(perception.waves[0].paths.size() == 128 and perception.waves[0].visual_count == 16)
	event.type = "charge"
	event.intensity = 1.0
	for id in range(1, 13):
		event.id = "density:charge:%d" % id
		perception.play_event(event)
	assert(perception.waves.size() == 20 and perception.displayed_waves().size() == 8)
	for wave in perception.displayed_waves():
		assert(wave.kind == "charge", "Quiet steps displaced strong events")
