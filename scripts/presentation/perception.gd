extends Node2D
class_name LocalPerception
## Local presentation only. Lighting never changes physics or replication.
var match_node: ColGameMatch
var observer: PlayerActor
var light: PointLight2D
var listener: AudioListener2D
var camera: Camera2D
var waves: Array = []
var seen: Dictionary = {}
var _predicted_dash := 0
var _tones: Dictionary = {}
var _excluded_bodies: Array[RID] = []
var enemy_marks: Dictionary = {}
var _previous_positions: Dictionary = {}
var _next_step: Dictionary = {}
var _next_enemy_mark: Dictionary = {}
var _elapsed := 0.0
const EchoPulse = preload("res://scripts/presentation/echo_pulse.gd")

func initialize(game: ColGameMatch) -> void:
	match_node = game
	observer = game.local_actor()
	# Keep the same physical arena on every aspect ratio. UI lives in CanvasLayer.
	camera = Camera2D.new()
	camera.position = Vector2(640, 360)
	add_child(camera)
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()
	for actor in game.actors:
		_excluded_bodies.append(actor.get_rid())
	var darkness := CanvasModulate.new()
	darkness.color = Color.BLACK
	add_child(darkness)
	light = PointLight2D.new()
	light.texture = _cone_texture(game.rules.view_cone_degrees)
	light.texture_scale = game.rules.view_distance / 256.0
	light.shadow_enabled = true
	light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	light.range_z_min = -1024
	light.range_z_max = 4096
	add_child(light)
	listener = AudioListener2D.new()
	add_child(listener)
	listener.make_current()
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded
	observer.view.material = unshaded
	z_index = 2000
	game.sound_event.connect(play_event)
	for kind in ["step", "dash", "death"]:
		_tones[kind] = _tone(kind)

func _process(delta: float) -> void:
	if not is_instance_valid(observer):
		return
	light.global_position = observer.view.global_position
	light.global_rotation = observer.facing.angle()
	listener.global_position = light.global_position
	if observer.dash_count > _predicted_dash:
		_predicted_dash = observer.dash_count
		play_event({"id": "%d:dash:%d:%d" % [match_node.round_id, observer.actor_id, observer.applied_dash_sequence], "type": "dash", "actor": observer.actor_id, "position": observer.view.global_position, "intensity": 1.0, "tick": NetworkTime.tick})
	_advance_echoes(delta)

func _advance_echoes(delta: float) -> void:
	_elapsed += delta
	for id in enemy_marks.keys():
		enemy_marks[id].age += delta
		if enemy_marks[id].age >= match_node.rules.echo_enemy_hold:
			enemy_marks.erase(id)
	var targets: Array = []
	for actor in match_node.actors:
		if actor.confirmed_dead:
			continue
		var position := actor.view.global_position
		targets.append({"id": actor.actor_id, "previous": _previous_positions.get(actor.actor_id, position), "position": position, "radius": actor.rules.body_radius})
		_previous_positions[actor.actor_id] = position
	for wave in waves:
		for hit in wave.advance(delta, targets):
			if hit.id == observer.actor_id or hit.age >= match_node.rules.echo_enemy_hold or _elapsed < _next_enemy_mark.get(hit.id, -1.0):
				continue
			enemy_marks[hit.id] = hit
			_next_enemy_mark[hit.id] = _elapsed - hit.age + match_node.rules.echo_enemy_cooldown
	waves = waves.filter(func(wave): return not wave.finished())
	queue_redraw()

func _fit_camera() -> void:
	var viewport_size := get_viewport_rect().size
	var fit := minf(viewport_size.x / 1280.0, viewport_size.y / 720.0)
	camera.zoom = Vector2.ONE * fit
	camera.force_update_scroll()

func play_event(event: Dictionary) -> void:
	if seen.has(event.id) or not is_instance_valid(observer):
		return
	seen[event.id] = true
	var distance := observer.view.global_position.distance_to(event.position)
	if distance > match_node.rules.hearing_distance * event.intensity:
		return
	_emit_wave(event)
	var player := AudioStreamPlayer2D.new()
	player.stream = _tones[event.type]
	player.position = event.position
	player.max_distance = match_node.rules.hearing_distance
	player.volume_db = -13.0 if event.type == "step" else -6.0
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

func _emit_wave(event: Dictionary) -> void:
	var emitter: int = event.get("actor", 0)
	if event.type == "step" and _elapsed < _next_step.get(emitter, -1.0):
		return
	var rules := match_node.rules
	_next_step[emitter] = _elapsed + rules.echo_step_interval
	# One footstep trace per emitter; louder actions replace its old footstep.
	waves = waves.filter(func(wave): return wave.kind != "step" or wave.emitter_id != emitter)
	var step_indexes: Array[int] = []
	for index in waves.size():
		if waves[index].kind == "step":
			step_indexes.append(index)
	if event.type == "step" and step_indexes.size() >= rules.echo_max_step_pulses:
		waves.remove_at(step_indexes[0])
	elif waves.size() >= rules.echo_max_pulses:
		if not step_indexes.is_empty():
			waves.remove_at(step_indexes[0])
		elif event.type == "step":
			return
		else:
			waves.pop_front()
	var pulse = EchoPulse.new()
	pulse.initialize(get_world_2d().direct_space_state, event, rules, _excluded_bodies)
	waves.append(pulse)

func _draw() -> void:
	for wave in waves:
		var tint := Color("ff8197") if wave.kind == "death" else Color("f1f5fa")
		var fade := pow(clampf(1.0 - wave.age * wave.speed / (wave.distance + wave.trail_length), 0.0, 1.0), 0.6)
		var batches: Array[PackedVector2Array] = wave.visible_lines()
		for bounce in batches.size():
			if batches[bounce].is_empty():
				continue
			tint.a = fade * (0.32 if wave.kind == "step" else 0.65) * pow(wave.reflection_gain, bounce)
			draw_multiline(batches[bounce], tint, 1.0, true)
		var impacts: PackedVector2Array = wave.impact_lines()
		if not impacts.is_empty():
			tint.a = fade * 0.25
			draw_multiline(impacts, tint, 1.0, true)
	for mark in enemy_marks.values():
		var progress: float = mark.age / match_node.rules.echo_enemy_hold
		var tint := Color("efbb76")
		tint.a = (1.0 - progress) * 0.85
		var angle: float = mark.normal.angle()
		# Contact-side echo only: a fixed last-known contour, not a lit actor.
		draw_arc(mark.position, mark.radius + 2.0, angle - 1.0, angle + 1.0, 14, tint, 1.8, true)
		draw_circle(mark.point, 1.6, tint)

func _cone_texture(degrees: float) -> ImageTexture:
	var image := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	var half_angle := deg_to_rad(degrees * 0.5)
	for y in 512:
		for x in 512:
			var p := Vector2(x - 256, y - 256)
			var radius := p.length()
			var angle := absf(p.angle())
			var intensity := clampf((256.0 - radius) / 40.0, 0.0, 1.0) * clampf((half_angle - angle) / 0.04, 0.0, 1.0)
			image.set_pixel(x, y, Color(intensity, intensity, intensity, 1.0))
	return ImageTexture.create_from_image(image)

func _tone(kind: String) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 22050
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var duration := 0.07 if kind == "step" else 0.18
	var frequency := 180.0 if kind == "step" else 430.0 if kind == "dash" else 90.0
	var samples := int(duration * stream.mix_rate)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for index in samples:
		var phase := float(index) / samples
		var value := sin(TAU * frequency * index / stream.mix_rate * (1.0 - phase * 0.2)) * sin(PI * phase) * (1.0 - phase)
		data.encode_s16(index * 2, int(value * 12000))
	stream.data = data
	return stream
