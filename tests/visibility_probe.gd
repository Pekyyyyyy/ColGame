extends Node2D

var game: ColGameMatch

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	game = ColGameMatch.new()
	game.rules = game.rules.duplicate()
	add_child(game)
	var layout: ArenaLayout = preload("res://resources/maps/prebuilt/default_arena.tres").duplicate(true)
	var trap := Vector2(833, 320)
	layout.traps.assign([trap])
	game.build([1, 2, 3, 4, 5, 6], 1, false, layout)
	game.world.frame.traps[0].phase = "warning"
	var positions := [Vector2(800, 300), Vector2(825, 300), Vector2(700, 300), Vector2(920, 300), Vector2(1100, 300), Vector2(810, 210)]
	for index in positions.size():
		game.actors[index].position = positions[index]
		game.actors[index].facing = Vector2.RIGHT
		game.actors[index]._view_position = positions[index]
	var perception := LocalPerception.new()
	game.add_child(perception)
	perception.initialize(game)
	await settle()
	var pixels := get_viewport().get_texture().get_image()
	pixels.save_png("res://build/visibility.png")
	var front := sample(pixels, positions[1])
	var rear := sample(pixels, positions[2])
	var occluded := sample(pixels, positions[3])
	var distant := sample(pixels, positions[4])
	var outside_cone := sample(pixels, positions[5])
	assert(front > 0.05 and rear < 0.01 and occluded < 0.01 and distant < 0.01 and outside_cone < 0.01, "Ground FOV/shadow leak")
	var trap_pixel := Vector2i(get_viewport().get_canvas_transform() * trap)
	assert(pixels.get_pixelv(trap_pixel).r > 0.4, "Trap warning must be visible in direct sight")
	var feet: Vector2 = positions[0]
	var center := feet + Vector2(0, -15)
	var rear_flank := center + Vector2(-9, -21)
	assert(perception.light.global_position.is_equal_approx(center - Vector2(24, 0)))
	assert(perception.camera.global_position == feet and perception.listener.global_position == feet)
	assert(perception.visible_from_view(rear_flank) and ground_pixel(pixels, rear_flank) > 0.02, "Near rear flank must be lit and discoverable")
	assert(not perception.visible_from_view(feet - Vector2(44, 0)) and ground_pixel(pixels, feet + Vector2(-44, 12)) < 0.01)
	var nearby := center + Vector2(-26, 6)
	assert(perception.visible_from_view(nearby) and ground_pixel(pixels, nearby) > 0.01, "Body light failed to reveal the nearby rear floor")
	# Aim along an open lane and measure along the centerline of the model.
	game.actors[0].facing = Vector2.DOWN
	await settle()
	var reach := game.rules.view_distance
	assert(perception.light.global_position.is_equal_approx(center - Vector2(0, 24)))
	assert(perception.visible_from_view(center + Vector2.DOWN * (reach - 1)) and not perception.visible_from_view(center + Vector2.DOWN * (reach + 1)))
	game.rules.view_origin_setback = 0
	game.rules.view_near_distance = 0
	await settle()
	assert(perception.light.global_position == center and not perception.visible_from_view(center + Vector2(2, -5)))
	game.rules.view_origin_setback = 24
	game.rules.view_near_distance = 36
	game.actors[0].facing = Vector2.RIGHT
	game.actors[0].height_layer = 1
	game.actors[0].platform_index = 0
	game.world.frame.pads[0].end = 360
	await settle()
	pixels = get_viewport().get_texture().get_image()
	pixels.save_png("res://build/visibility-elevated.png")
	assert(perception.light.global_position == feet)
	assert(not perception.near_light.visible)
	assert(sample(pixels, positions[2]) > 0.05 and sample(pixels, positions[3]) > 0.05, "Elevated view must be all-around and see over thin walls")
	# Expiry removes the benefit immediately, even while descent is pending.
	game.world.frame.pads[0].end = -1
	await settle()
	pixels = get_viewport().get_texture().get_image()
	assert(sample(pixels, positions[2]) < 0.01 and sample(pixels, positions[3]) < 0.01, "Expired high point kept enhanced vision")
	game.actors[0].facing = Vector2.LEFT
	await settle()
	assert(get_viewport().get_texture().get_image().get_pixelv(trap_pixel).get_luminance() < 0.01, "Turning away left a visible trap")
	perception.play_event({"id": "trap-visibility", "type": "charge", "actor": 1, "position": positions[0], "intensity": 1.0, "tick": 0})
	perception._advance_echoes(0.16)
	assert(not perception.enemy_marks.has(-200), "A passing wave revealed an out-of-view trap")
	# The desired origin at x=865 is beyond a thin wall spanning x=852..864.
	var actor: PlayerActor = game.actors[0]
	actor.position = Vector2(841, 300)
	await settle()
	var origin := perception.light.global_position
	assert(origin.x > 849 and origin.x < 852 and is_equal_approx(origin.y, 285), "Light crossed the wall behind the observer")
	pixels = get_viewport().get_texture().get_image()
	assert(perception.visible_from_view(Vector2(820, 310)) and ground_pixel(pixels, Vector2(820, 310)) > 0.02, "Backing against a wall blacked out the player's side")
	assert(not perception.visible_from_view(Vector2(870, 285)) and ground_pixel(pixels, Vector2(870, 285)) < 0.01, "Body light leaked through a nearby wall")
	actor.position = Vector2(12, 300)
	actor.facing = Vector2.RIGHT
	await settle()
	assert(perception.light.global_position.x >= 1 and perception.light.global_position.x < 2, "Rear origin escaped the map boundary")
	# Vertical correction must not move the body pivot to the other side of a wall.
	actor.position = Vector2(200, 424)
	actor.facing = Vector2.RIGHT
	await settle()
	assert(perception.light.global_position.y > 412 and perception.light.global_position.y < 414)
	await check_model_alignment(perception, actor)
	await check_light_gradient(perception, actor)
	check_airborne_alignment(actor)
	print("VISIBILITY PASS: model alignment, soft beam and distance gradients, near light and shadows, high point expiry and airborne replay")
	get_tree().quit()

func check_model_alignment(perception: LocalPerception, actor: PlayerActor) -> void:
	var feet := Vector2(576, 576)
	game.world.frame.pickups.clear()
	actor.position = feet
	var sprite := (actor.view as SpriteActorView).sprite
	var directions := [Vector2.RIGHT, Vector2.LEFT, Vector2(-1, -1).normalized(), Vector2.DOWN]
	var preview := Image.create(640, 480, false, Image.FORMAT_RGB8)
	for i in 4:
		sprite.sprite_frames = Session.ANIMALS.frames[i]
		actor.facing = directions[i]
		await settle()
		var pixels := get_viewport().get_texture().get_image()
		var transform := get_viewport().get_canvas_transform()
		# Measure the rendered silhouette in an empty patch of floor independently of the configured pivot.
		var sum := Vector2.ZERO
		var count := 0
		for y in range(-38, 3):
			for x in range(-18, 19):
				var point := feet + Vector2(x, y)
				var color := pixels.get_pixelv(Vector2i(transform * point))
				if maxf(color.r, maxf(color.g, color.b)) > 0.25:
					sum += point
					count += 1
		assert(count > 150)
		var art_center := sum / count
		var axis := Vector2.from_angle(perception.light.global_rotation)
		assert(absf(axis.cross(art_center - perception.light.global_position)) < 3.5, "Sight missed the rendered animal's body: " + Session.ANIMALS.animal_name(i))
		var pivot := feet + actor.view.state.aim_offset
		assert((pivot - perception.light.global_position).is_equal_approx(axis * 24))
		var crop_center := Vector2i(transform * pivot)
		pixels.convert(preview.get_format())
		preview.blit_rect(pixels, Rect2i(crop_center - Vector2i(160, 120), Vector2i(320, 240)), Vector2i(i % 2 * 320, (i / 2) * 240))
	preview.save_png("res://build/model-sight-alignment.png")

func check_light_gradient(perception: LocalPerception, actor: PlayerActor) -> void:
	actor.facing = Vector2.RIGHT
	await settle()
	var pixels := get_viewport().get_texture().get_image()
	var center := perception.near_light.global_position
	var core := ground_pixel(pixels, center + Vector2(20, 5))
	var middle := ground_pixel(pixels, center + Vector2(52, 5))
	var far := ground_pixel(pixels, center + Vector2(90, 5))
	var edge := ground_pixel(pixels, center + Vector2(126, 5))
	assert(core > middle * 1.3 and middle > far * 1.3 and far > edge, "Light has no gradual distance falloff")
	var inner_edge := ground_pixel(pixels, perception.light.global_position + Vector2.RIGHT.rotated(deg_to_rad(38)) * 90)
	var soft_edge := ground_pixel(pixels, perception.light.global_position + Vector2.RIGHT.rotated(deg_to_rad(50)) * 90)
	var outside := ground_pixel(pixels, perception.light.global_position + Vector2.RIGHT.rotated(deg_to_rad(65)) * 90)
	assert(inner_edge > soft_edge * 1.3 and soft_edge > outside and outside < 0.01, "Beam edge is hard or exceeds its view angle")
	assert(pixels.save_png("res://build/soft-light.png") == OK)

func check_airborne_alignment(actor: PlayerActor) -> void:
	var sight := preload("res://scripts/game/player_sight.gd").new()
	var view := actor.view as SpriteActorView
	var rest := view.sprite.position
	var feet := actor.view.global_position
	actor.begin_knockback(40, Vector2.RIGHT, actor.rules.dash_speed, actor.rules)
	var peak_tick := (40 + actor.knockback_until) / 2
	# Sample the same apex twice, including once after landing (rollback replay).
	for tick: int in [40, peak_tick, actor.knockback_until, peak_tick]:
		var state := actor.snapshot()
		state.air_lift = actor.air_lift(tick)
		view.present(state)
		sight.sample(actor, game.arena, feet, tick)
		var sprite_center := feet + view.aim_offset + view.sprite.position - rest
		assert((sprite_center - sight.origin).is_equal_approx(actor.facing * actor.rules.view_origin_setback))
		if tick == peak_tick:
			assert(state.air_lift > 10 and view.sprite.animation == &"launched")

func settle() -> void:
	for frame in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw

func sample(pixels: Image, point: Vector2) -> float:
	var pixel := game.get_viewport().get_canvas_transform() * (point + Vector2(0, -5))
	return pixels.get_pixelv(Vector2i(pixel)).get_luminance()

func ground_pixel(pixels: Image, point: Vector2) -> float:
	return pixels.get_pixelv(Vector2i(game.get_viewport().get_canvas_transform() * point)).get_luminance()
