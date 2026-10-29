extends Node2D

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	var game := ColGameMatch.new()
	add_child(game)
	game.build([1, 2, 3, 4, 5, 6], 1)
	# The wall blocks a target inside the new, shorter cone.
	var positions := [Vector2(800, 430), Vector2(825, 430), Vector2(700, 430), Vector2(920, 430), Vector2(1100, 430), Vector2(850, 340)]
	for index in positions.size():
		game.actors[index].position = positions[index]
		game.actors[index].facing = Vector2.RIGHT
		game.actors[index]._view_position = positions[index]
	var perception := LocalPerception.new()
	game.add_child(perception)
	perception.initialize(game)
	for frame in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var pixels := get_viewport().get_texture().get_image()
	pixels.save_png("res://build/visibility.png")
	var front := pixels.get_pixel(825, 422).get_luminance()
	var rear := pixels.get_pixel(700, 422).get_luminance()
	var occluded := pixels.get_pixel(920, 422).get_luminance()
	var distant := pixels.get_pixel(1100, 422).get_luminance()
	var outside_cone := pixels.get_pixel(850, 332).get_luminance()
	var passed := front > 0.05 and rear < 0.01 and occluded < 0.01 and distant < 0.01 and outside_cone < 0.01
	print("VISIBILITY ", JSON.stringify({"passed": passed, "front": front, "rear": rear, "wall": occluded, "distant": distant, "outside_cone": outside_cone}))
	get_tree().quit(0 if passed else 1)
