extends Node2D
class_name CollisionFeedback
## Confirmed, local-only feedback. Never emits gameplay sound waves or changes time scale.

const WALL_SOUNDS := [
	preload("res://assets/feedback/audio/wall_01.ogg"),
	preload("res://assets/feedback/audio/wall_02.ogg"),
	preload("res://assets/feedback/audio/wall_03.ogg"),
]
const BODY_SOUNDS := [
	preload("res://assets/feedback/audio/body_01.ogg"),
	preload("res://assets/feedback/audio/body_02.ogg"),
	preload("res://assets/feedback/audio/body_03.ogg"),
]
const SPARK := preload("res://assets/feedback/particles/spark.png")
const DUST := preload("res://assets/feedback/particles/dust.png")
const MAX_BURSTS := 12
const MAX_VOICES := 6
const LIFETIME := 0.42
const NEARBY_DISTANCE := 64.0

var perception: LocalPerception
var bursts: Array[Dictionary] = []
var voices: Array[AudioStreamPlayer2D] = []
var seen: Dictionary = {}
var elapsed := 0.0

func initialize(owner_perception: LocalPerception) -> void:
	perception = owner_perception
	# Gate the whole effect by sight and shade each fragment against walls as well.
	material = CanvasItemMaterial.new()
	for index in MAX_VOICES:
		var voice := AudioStreamPlayer2D.new()
		add_child(voice)
		voices.append(voice)

func play_event(event: Dictionary) -> void:
	if perception.match_node.ended or seen.has(event.id):
		return
	seen[event.id] = elapsed
	var observer := perception.observer
	if not is_instance_valid(observer):
		return
	var involved: bool = event.actor == observer.actor_id or event.get("target", 0) == observer.actor_id
	var visible_now := _visible(event)
	var point: Vector2 = event.position
	var nearby: bool = observer.view.global_position.distance_to(point) <= NEARBY_DISTANCE and observer.height_layer == event.get("height", 0) and perception.match_node.arena.has_clear_sight(observer.view.global_position, point)
	if not involved and not visible_now and not nearby:
		return
	var strength := clampf(float(event.intensity), 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = str(event.id).hash()
	_play_sound(event, strength, rng)
	if (not involved and not visible_now) or perception.match_node.rules.impact_effect_scale <= 0.0:
		return
	var burst := event.duplicate()
	burst.age = 0.0
	burst.strength = strength
	burst.involved = involved
	burst.particles = []
	var normal: Vector2 = event.normal
	for index in int(lerpf(4, 11, strength)):
		var direction := normal.rotated(rng.randf_range(-1.3, 1.3))
		if event.surface == "body":
			direction = Vector2.RIGHT.rotated(rng.randf_range(0, TAU))
		burst.particles.append({"velocity": direction * rng.randf_range(35, 95) * lerpf(0.45, 1.0, strength), "size": rng.randf_range(2.5, 5.5), "rotation": rng.randf_range(-PI, PI), "dust": index % 3 == 0})
	if bursts.size() >= MAX_BURSTS:
		bursts.pop_front()
	bursts.append(burst)
	queue_redraw()

func _play_sound(event: Dictionary, strength: float, rng: RandomNumberGenerator) -> void:
	var rules := perception.match_node.rules
	if rules.impact_sound_db <= -60.0:
		return
	var voice: AudioStreamPlayer2D
	for candidate in voices:
		if not candidate.playing:
			voice = candidate
			break
	# Dense simultaneous collisions keep the louder contacts; never stack unlimited voices.
	var volume := rules.impact_sound_db + linear_to_db(lerpf(0.22, 1.0, strength))
	if voice == null:
		voice = voices[0]
		for candidate in voices:
			if candidate.volume_db < voice.volume_db:
				voice = candidate
		if voice.volume_db > volume:
			return
		voice.stop()
	var sounds := BODY_SOUNDS if event.surface == "body" else WALL_SOUNDS
	voice.stream = sounds[rng.randi_range(0, sounds.size() - 1)]
	voice.global_position = event.position
	voice.max_distance = rules.hearing_distance
	voice.attenuation = 1.3
	voice.volume_db = volume
	voice.pitch_scale = rng.randf_range(0.94, 1.06) * lerpf(1.14, 0.96, strength)
	voice.play()

func _visible(event: Dictionary) -> bool:
	return BotPerception.can_see(perception.observer, perception.match_node.arena, event.position, NetworkTime.tick)

func clear() -> void:
	bursts.clear()
	for voice in voices:
		voice.stop()
	queue_redraw()

func _process(delta: float) -> void:
	elapsed += delta
	for id in seen.keys():
		if elapsed - float(seen[id]) > 8.0:
			seen.erase(id)
	if not is_instance_valid(perception) or not is_instance_valid(perception.observer):
		return
	if perception.match_node.ended:
		clear()
		return
	var had_bursts := not bursts.is_empty()
	for burst in bursts:
		burst.age += delta
	bursts = bursts.filter(func(burst): return burst.age < LIFETIME)
	if had_bursts:
		queue_redraw()

func _draw() -> void:
	if not is_instance_valid(perception) or not is_instance_valid(perception.observer):
		return
	for burst in bursts:
		if not burst.involved and not _visible(burst):
			continue
		_draw_burst(burst)
	draw_set_transform(Vector2.ZERO)

func _draw_burst(burst: Dictionary) -> void:
	var age: float = burst.age
	var progress := age / LIFETIME
	var strength: float = burst.strength
	var size := perception.match_node.rules.impact_effect_scale * lerpf(0.55, 1.0, strength)
	if size <= 0.0:
		return
	var tint := Color("ffd68a") if burst.surface == "wall" else Color("b9eeff")
	var origin: Vector2 = burst.position
	var angle: float = burst.normal.angle()
	# A crisp flash, then an expanding contact arc and directional flecks.
	draw_set_transform(origin, angle, Vector2.ONE * size)
	if age < 0.10:
		var flash_size := lerpf(27, 8, age / 0.10)
		draw_texture_rect(SPARK, Rect2(Vector2.ONE * -flash_size * 0.5, Vector2.ONE * flash_size), false, Color(1, 0.96, 0.83, (1.0 - age / 0.10) * 0.9))
	if age < 0.24:
		var ring := age / 0.24
		var arc := PI * 0.62 if burst.surface == "wall" else PI
		draw_arc(Vector2.ZERO, lerpf(5, 25, ring), -arc, arc, 24, Color(tint, (1.0 - ring) * 0.85), lerpf(2.4, 0.7, ring), true)
	for particle in burst.particles:
		var offset: Vector2 = particle.velocity * age * (1.0 - progress * 0.45)
		var diameter: float = particle.size * (lerpf(1.5, 4.0, progress) if particle.dust else 1.0 - progress * 0.65)
		var alpha := (1.0 - progress) ** 2 * (0.35 if particle.dust else 0.95)
		draw_set_transform(origin + offset * size, particle.rotation + age * 2.0, Vector2.ONE * size)
		draw_texture_rect(DUST if particle.dust else SPARK, Rect2(Vector2.ONE * -diameter * 0.5, Vector2.ONE * diameter), false, Color(tint, alpha))
