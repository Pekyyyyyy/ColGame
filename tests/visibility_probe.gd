extends Node2D

var game: ColGameMatch

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	game = ColGameMatch.new()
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
	game.actors[0].height_layer = 1
	game.actors[0].platform_index = 0
	game.world.frame.pads[0].end = 360
	await settle()
	pixels = get_viewport().get_texture().get_image()
	pixels.save_png("res://build/visibility-elevated.png")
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
	print("VISIBILITY PASS: ground cone/range/shadows; elevated circle/low-wall override; immediate expiry")
	get_tree().quit()

func settle() -> void:
	for frame in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw

func sample(pixels: Image, point: Vector2) -> float:
	var pixel := game.get_viewport().get_canvas_transform() * (point + Vector2(0, -5))
	return pixels.get_pixelv(Vector2i(pixel)).get_luminance()
