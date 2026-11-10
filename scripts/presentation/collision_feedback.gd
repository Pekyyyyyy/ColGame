extends Node2D
class_name CollisionFeedback
## Confirmed, local-only feedback. Never emits gameplay sound waves or changes time scale.

const Burst := preload("res://scripts/presentation/impact_burst.gd")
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
const GRAZE_SOUNDS := [
	preload("res://assets/feedback/audio/graze_01.ogg"),
	preload("res://assets/feedback/audio/graze_02.ogg"),
]
const MAX_BURSTS := 12
const MAX_VOICES := 6
const NEARBY_DISTANCE := 64.0
const CONTACT_FOCUS := 0.20

var perception: LocalPerception
var bursts: Array[Burst] = []
var voices: Array[AudioStreamPlayer2D] = []
var _seen: Dictionary = {}
var _heard_body_tick: Dictionary = {}

func initialize(owner_perception: LocalPerception) -> void:
	perception = owner_perception
	for index in MAX_VOICES:
		var voice := AudioStreamPlayer2D.new()
		voice.bus = &"Gameplay"
		add_child(voice)
		voices.append(voice)

func play_event(event: Dictionary) -> void:
	var observer := perception.observer
	if perception.match_node.ended or (perception.station_index < 0 and not is_instance_valid(observer)) or _seen.has(event.id):
		return
	_seen[event.id] = true
	var involved: bool = is_instance_valid(observer) and (event.actor == observer.actor_id or event.get("target", 0) == observer.actor_id)
	var point: Vector2 = event.position
	var visible_now := _visible(point)
	if not involved and not visible_now:
		if perception.station_index >= 0:
			return
		var listener := observer.view.global_position
		if listener.distance_to(point) > NEARBY_DISTANCE or observer.height_layer != event.get("height", 0):
			return
		if not perception.match_node.arena.has_clear_sight(listener, point):
			return
	_play_sound(event)
	var size := perception.match_node.rules.impact_effect_scale
	if size <= 0 or (not involved and not visible_now):
		return
	var burst := Burst.new()
	burst.setup(event, involved, size)
	# A participant feels contact even behind their sight cone. Other sparks obey
	# per-pixel world lighting as well as the direct-sight check on their origin.
	if involved:
		burst.material = perception.material
	if bursts.size() >= MAX_BURSTS:
		_retire(0)
	add_child(burst)
	bursts.append(burst)

func _play_sound(event: Dictionary) -> void:
	var rules := perception.match_node.rules
	if rules.impact_sound_db <= -60.0:
		return
	var strength := clampf(event.intensity, 0, 1)
	var volume := rules.impact_sound_db + linear_to_db(lerpf(0.22, 1.0, strength))
	var voice := _available_voice(volume)
	if voice == null:
		return
	var bank := WALL_SOUNDS
	if event.surface == "body":
		bank = BODY_SOUNDS
	elif strength < Burst.GRAZE_LIMIT:
		bank = GRAZE_SOUNDS
	var rng := RandomNumberGenerator.new()
	rng.seed = str(event.id).hash()
	voice.stream = bank[rng.randi_range(0, bank.size() - 1)]
	voice.global_position = event.position
	voice.max_distance = rules.hearing_distance
	voice.attenuation = 1.3
	voice.volume_db = volume
	voice.pitch_scale = rng.randf_range(0.95, 1.05) * lerpf(1.06, 0.97, strength)
	voice.play()
	if event.surface == "body" and event.get("target", 0) != 0 and voice.global_position.distance_to(perception.listener.global_position) < voice.max_distance:
		_heard_body_tick[event.target] = event.tick

func heard_knockout(event: Dictionary) -> bool:
	return event.type == "death" and event.get("cause") == "玩家冲撞" and _heard_body_tick.get(event.actor, -1) == event.tick

func _available_voice(volume: float) -> AudioStreamPlayer2D:
	var quietest := voices[0]
	for voice in voices:
		if not voice.playing:
			return voice
		if voice.volume_db < quietest.volume_db:
			quietest = voice
	if quietest.volume_db > volume:
		return null
	quietest.stop()
	return quietest

func _visible(point: Vector2) -> bool:
	return perception.visible_from_view(point)

func focus_remaining() -> float:
	var time := 0.0
	for burst in bursts:
		if burst.involved:
			time = maxf(time, CONTACT_FOCUS - burst.age)
	return time

func _retire(index: int) -> void:
	var burst := bursts[index]
	bursts.remove_at(index)
	burst.hide()
	burst.queue_free()

func clear() -> void:
	_heard_body_tick.clear()
	while not bursts.is_empty():
		_retire(bursts.size() - 1)
	for voice in voices:
		voice.stop()

func _process(delta: float) -> void:
	for i in range(bursts.size() - 1, -1, -1):
		var burst := bursts[i]
		burst.age += delta
		if burst.age >= Burst.LIFETIME or (perception.station_index < 0 and not is_instance_valid(perception.observer)):
			_retire(i)
			continue
		burst.visible = burst.involved or _visible(burst.contact)
		burst.queue_redraw()
