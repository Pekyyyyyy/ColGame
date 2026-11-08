extends AnimatedSprite2D
## The axe's contact drawing is frame 3. Sample the AI's rollback clock so
## seeking backwards or skipping ahead shows the pose for the actual damage window.
const ART_SCALE := 0.14
const FEET := Vector2(213, 425)

func _init() -> void:
	material = CrayonStyle.make_material(ART_SCALE)
	sprite_frames = preload("res://assets/Arts/Animations/monster.tres")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	centered = false
	offset = -FEET
	scale = Vector2.ONE * ART_SCALE
	animation = &"base"

func present(mind: Dictionary, tick: int, velocity: Vector2, flying: bool, lift: float, push: Vector2) -> void:
	var intent: Vector2 = mind.velocity
	var committed := MonsterStrategy.committed(mind)
	var look: Vector2 = mind.direction if committed else intent.normalized()
	if absf(look.x) > 0.08 and (committed or not flying):
		flip_h = look.x < 0
	position = Vector2.UP * lift
	rotation = 0.25 * push.x * clampf(lift / 32.0, 0, 1)

	var clip := &"base"
	var pose := 0
	match mind.phase:
		"warning":
			clip = &"attack"
			var age := MonsterStrategy.WARNING_TICKS - (int(mind.until) - tick)
			pose = clampi(floori(age * 3.0 / MonsterStrategy.WARNING_TICKS), 0, 2)
		"attack":
			clip = &"attack"
			pose = 3
		"recover":
			clip = &"attack"
			pose = 4
		_:
			if not flying and intent.length_squared() > 1 and velocity.length_squared() > 4:
				clip = &"move"
				pose = floori(maxi(0, tick) * sprite_frames.get_animation_speed(clip) / 60.0) % sprite_frames.get_frame_count(clip)
	animation = clip
	frame = pose
	# Mirror around the feet, which sit off-center in the authored canvas.
	offset.x = FEET.x - sprite_frames.get_frame_texture(clip, pose).get_width() if flip_h else -FEET.x
