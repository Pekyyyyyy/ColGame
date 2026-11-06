extends Node2D
## One confirmed contact at a fixed world point. Local +X points away from the surface.
const SPARK := preload("res://assets/feedback/particles/spark.png")
const DUST := preload("res://assets/feedback/particles/dust.png")
const INK := Color("302635")
const CREAM := Color("fff1c6")
const WALL := Color("f4aa58")
const BODY := Color("8be6db")
const LIFETIME := 0.46
const GRAZE_LIMIT := 0.5

var age := 0.0
var contact: Vector2
var involved: bool
var strength: float
var body: bool
var graze: bool
var skim_sign := 1.0
var particles: Array[Dictionary] = []

func setup(event: Dictionary, participant: bool, effect_scale: float) -> void:
	contact = event.position
	involved = participant
	strength = clampf(event.intensity, 0, 1)
	body = event.surface == "body"
	graze = not body and strength < GRAZE_LIMIT
	var normal: Vector2 = event.normal
	var slide: Vector2 = event.get("slide", normal.orthogonal())
	skim_sign = -1.0 if slide.dot(normal.orthogonal()) < 0 else 1.0
	position = contact + Vector2.UP * (7 if body else 4)
	rotation = normal.angle()
	scale = Vector2.ONE * effect_scale * lerpf(0.56, 1.0, strength)
	var rng := RandomNumberGenerator.new()
	rng.seed = str(event.id).hash()
	var count := roundi(lerpf(4, 11, strength))
	for i in count:
		var angle := rng.randf_range(-1.32, 1.32)
		if body:
			angle = TAU * i / count + rng.randf_range(-0.18, 0.18)
		elif graze:
			angle = skim_sign * rng.randf_range(0.9, 1.48)
		particles.append({"dir": Vector2.from_angle(angle), "reach": rng.randf_range(22, 52),
			"width": rng.randf_range(2.0, 4.2), "dust": i % 3 == 0})

func _draw() -> void:
	var life := clampf(age / LIFETIME, 0, 1)
	var travel := 1.0 - (1.0 - life) ** 2
	var tint := BODY if body else WALL
	for particle in particles:
		var direction: Vector2 = particle.dir
		var point: Vector2 = direction * particle.reach * travel
		var width: float = particle.width
		if particle.dust:
			var diameter := lerpf(10, 22, life)
			draw_texture_rect(DUST, Rect2(point - Vector2.ONE * diameter / 2, Vector2.ONE * diameter),
				false, Color(tint, 0.72 * (1.0 - life)))
		else:
			_streak(point, direction, lerpf(13, 4, life), width * (1.0 - life), tint, 1.0 - life)

	if graze:
		# Skim along the actual slide tangent, leaving two short parallel scratches.
		var tangent := Vector2(0.18, skim_sign).normalized()
		var start := tangent * 24 * travel
		_streak(start, tangent, 27 * (1 - life), 2.2, CREAM, 1 - life)
		_streak(start + Vector2(4, 0), tangent, 17 * (1 - life), 1.4, WALL, 1 - life)
	elif body:
		_draw_body(travel)
	else:
		_draw_wall(travel)

func _draw_wall(travel: float) -> void:
	var flash := clampf(1.0 - age / 0.19, 0, 1)
	if flash <= 0:
		return
	for i in 3:
		var direction := Vector2.from_angle((i - 1) * 0.79)
		var length := (34.0 if i == 1 else 23.0) * (0.65 + travel)
		_streak(direction * (2.0 + 13.0 * travel), direction, length, 4.2 * flash, CREAM, flash)
	draw_texture_rect(SPARK, Rect2(-14, -14, 28, 28), false, Color(CREAM, flash))

func _draw_body(travel: float) -> void:
	var ring := clampf(age / 0.29, 0, 1)
	if ring < 1.0:
		var radius := lerpf(13, 34, 1.0 - (1.0 - ring) ** 2)
		for offset in [0.16, PI + 0.16]:
			draw_arc(Vector2.ZERO, radius, offset, offset + 2.32, 16, Color(BODY, 1.0-ring), 2.8, true)
	var flash := clampf(1.0 - age / 0.20, 0, 1)
	if flash <= 0:
		return
	# A squash-shaped ink outline reads above both animals at normal camera zoom.
	var star := PackedVector2Array()
	for i in 14:
		var radius := (21.0 if i % 2 == 0 else 8.0) * (0.70 + travel) * sqrt(flash)
		star.append(Vector2.from_angle(TAU * i / 14) * Vector2(1.2, 0.86) * radius)
	draw_colored_polygon(star, Color(CREAM, flash))
	star.append(star[0])
	draw_polyline(star, Color(INK, flash), 1.6, true)

func _streak(start: Vector2, dir: Vector2, length: float, width: float, tint: Color, alpha: float) -> void:
	if width < 0.15 or length < 0.5 or alpha < 0.015:
		return
	var side := dir.orthogonal() * width
	var shape := PackedVector2Array([start, start + dir * length * 0.22 + side,
		start + dir * length, start + dir * length * 0.32 - side])
	draw_colored_polygon(shape, Color(tint, alpha))
	if width > 1.5:
		draw_line(shape[2], shape[3], Color(INK, alpha * 0.7), 1, true)
