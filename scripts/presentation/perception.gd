extends Node2D
class_name LocalPerception
## Local presentation only. Lighting never changes physics or replication.
var match_node: ColGameMatch
var observer: PlayerActor
var station_index := -1
var light: PointLight2D
var near_light: PointLight2D
var listener: AudioListener2D
var camera: Camera2D
var collision_feedback: CollisionFeedback
var waves: Array = []
var seen: Dictionary = {}
var _predicted_dash := 0
var _tones: Dictionary = {}
var _excluded_bodies: Array[RID] = []
var enemy_marks: Dictionary = {}
var bell_marks: Dictionary = {}
var _previous_positions: Dictionary = {}
var _next_enemy_mark: Dictionary = {}
var _elapsed := 0.0
var _cone: ImageTexture
var _circle: ImageTexture
var _sight := preload("res://scripts/game/player_sight.gd").new()
var _played: Dictionary = {}
const EchoPulse = preload("res://scripts/presentation/echo_pulse.gd")
const IMPACT_SHAKE_SECONDS := 0.25
const CAMERA_ZOOM_MULTIPLIER := 1.9

func initialize(game: ColGameMatch) -> void:
	match_node = game
	observer = game.local_actor()
	# Keep the same physical arena on every aspect ratio. UI lives in CanvasLayer.
	camera = Camera2D.new()
	camera.position = observer.position
	add_child(camera)
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()
	for actor in game.actors:
		_excluded_bodies.append(actor.get_rid())
	var darkness := CanvasModulate.new()
	darkness.color = Color.BLACK
	add_child(darkness)
	_cone = _cone_texture(game.rules.view_cone_degrees, game.rules.view_edge_softness)
	_circle = _cone_texture(360.0)
	light = _create_light()
	near_light = _create_light()
	near_light.texture = _circle
	near_light.color = Color(0.94, 0.97, 1.0)
	near_light.energy = 0.65
	_update_player_light(observer.global_position)
	listener = AudioListener2D.new()
	add_child(listener)
	listener.make_current()
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded
	observer.view.material = unshaded
	if observer.view is SpriteActorView:
		observer.view.sprite.material = CrayonStyle.make_material(observer.view.sprite.scale.x, 1.0, true)
	z_index = 2000
	game.sound_event.connect(play_event)
	collision_feedback = CollisionFeedback.new()
	add_child(collision_feedback)
	collision_feedback.initialize(self)
	game.impact_event.connect(collision_feedback.play_event)
	for kind in ["step", "dash", "charge", "death", "monster", "monster_step", "bell", "item_break", "item_kick"]:
		_tones[kind] = make_tone(kind)

func _process(delta: float) -> void:
	var following_launch := (is_instance_valid(observer) and observer.confirmed_dead
			and observer.death_cause == "玩家冲撞" and observer.in_flight(NetworkTime.tick)
			and NetworkTime.tick - observer.confirmed_death_tick < ColGameMatch.MAX_KNOCKOUT_VIEW_TICKS)
	if match_node.ended and not following_launch:
		camera.offset = Vector2.ZERO
		waves.clear()
		enemy_marks.clear()
		bell_marks.clear()
		queue_redraw()
		set_process(false)
		return
	if match_node.spectating():
		queue_redraw()
		if station_index < 0 and (following_launch or collision_feedback.focus_remaining() > 0):
			camera.global_position = observer.view.global_position
			_update_player_light(camera.global_position)
			listener.global_position = camera.global_position
			return
		if station_index != match_node.spectator_index:
			_select_station(match_node.spectator_index)
		return
	if not is_instance_valid(observer):
		return
	_update_player_light(observer.view.global_position)
	camera.position = observer.view.global_position
	# Rollback has simulated through tick - 1. Sample between ticks at render time.
	_update_impact_camera(NetworkTime.tick - 1 + NetworkTime.tick_factor)
	listener.global_position = observer.view.global_position
	if observer == match_node.local_actor() and observer.charge_count > _predicted_dash:
		_predicted_dash = observer.charge_count
		play_event({"id": "%d:charge:%d:%d" % [match_node.round_id, observer.actor_id, observer.applied_dash_sequence], "type": "charge", "actor": observer.actor_id, "position": observer.view.global_position, "intensity": 1.0, "tick": NetworkTime.tick})
	_advance_echoes(delta)

func _update_player_light(feet: Vector2) -> void:
	_sight.sample(observer, match_node.arena, feet, NetworkTime.tick)
	light.global_position = _sight.origin
	light.global_rotation = _sight.direction.angle()
	light.texture = _circle if _sight.elevated else _cone
	light.texture_scale = _sight.radius / 256.0
	light.shadow_item_cull_mask = 2 if _sight.elevated else 1
	light.color = Color.WHITE if _sight.elevated else Color(1.0, 0.96, 0.86)
	near_light.visible = _sight.near_radius > 0
	near_light.global_position = _sight.near_origin
	near_light.texture_scale = maxf(0.001, _sight.near_radius / 256.0)

func _create_light() -> PointLight2D:
	var source := PointLight2D.new()
	source.shadow_enabled = true
	source.shadow_filter = Light2D.SHADOW_FILTER_PCF13
	source.shadow_filter_smooth = 1.5
	source.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	source.range_z_min = -1024
	source.range_z_max = 4096
	add_child(source)
	return source

func _unhandled_input(event: InputEvent) -> void:
	if not match_node or not match_node.spectating() or event.is_echo():
		return
	if InputMap.has_action("spectate") and event.is_action_pressed("spectate"):
		var backwards: bool = event is InputEventWithModifiers and event.shift_pressed
		match_node.spectator_index = posmod(match_node.spectator_index + (-1 if backwards else 1), match_node.arena.layout.camera_count())
		_select_station(match_node.spectator_index)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and station_index >= 0:
		var point: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * event.position
		match_node.local_actor().command.request_supply(station_index, point)
		get_viewport().set_input_as_handled()

func _select_station(index: int) -> void:
	if is_instance_valid(observer):
		observer.view.material = null
	observer = null
	station_index = index
	near_light.hide()
	collision_feedback.clear()
	for child in get_children():
		if child is AudioStreamPlayer2D:
			child.stop()
			child.queue_free()
	waves.clear()
	enemy_marks.clear()
	bell_marks.clear()
	_next_enemy_mark.clear()
	var station := match_node.arena.layout.camera_at(index)
	var origin := Vector2(station.x, station.y)
	camera.global_position = origin
	camera.offset = Vector2.ZERO
	light.global_position = origin
	light.global_rotation = 0
	light.color = Color.WHITE
	light.texture = _circle
	light.texture_scale = station.z / 256.0
	light.shadow_enabled = match_node.arena.layout.camera_shadows
	light.shadow_item_cull_mask = 1
	listener.global_position = origin
	_fit_camera()
	queue_redraw()

func visible_from_view(point: Vector2) -> bool:
	if station_index >= 0:
		return match_node.arena.camera_sees(station_index, point)
	return is_instance_valid(observer) and _sight.sees(match_node.arena, point)

func _update_impact_camera(render_tick: float) -> void:
	var progress := (render_tick - observer.impact_tick) * NetworkTime.ticktime / IMPACT_SHAKE_SECONDS
	if observer.impact_tick < 0 or progress < 0.0 or progress >= 1.0:
		camera.offset = Vector2.ZERO
		return
	var impact := observer.impact_vector
	var phase := progress * TAU * 2.0
	var oscillation := impact * cos(phase) + impact.orthogonal() * (0.25 * sin(phase))
	camera.offset = oscillation * impact.length() * (1.0 - progress) ** 2 * match_node.rules.impact_camera_offset

func _advance_echoes(delta: float) -> void:
	_elapsed += delta
	for id in enemy_marks.keys():
		enemy_marks[id].age += delta
		if enemy_marks[id].age >= match_node.rules.echo_enemy_hold:
			enemy_marks.erase(id)
	for id in bell_marks.keys():
		var mark: Dictionary = bell_marks[id]
		mark.age = (NetworkTime.tick - mark.at) / 60.0
		if mark.age >= mark.hold or observer.height_layer != 0:
			bell_marks.erase(id)
	var targets: Array = []
	for actor in match_node.actors:
		if actor.confirmed_dead:
			continue
		var position := actor.view.global_position
		targets.append({"id": actor.actor_id, "previous": _previous_positions.get(actor.actor_id, position), "position": position, "radius": actor.rules.body_radius})
		_previous_positions[actor.actor_id] = position
	for monster in match_node.monsters:
		var point: Vector2 = monster.global_position
		var id: int = -100 - monster.index
		targets.append({"id": id, "kind": "monster", "position": point, "previous": _previous_positions.get(id, point), "radius": 14.0})
		_previous_positions[id] = point
	for item in match_node.world.frame.devices:
		targets.append({"id": item.id, "kind": "can" if item.kind == FieldItemRules.Kind.CAN else "bell", "position": item.position, "previous": item.previous, "radius": match_node.world.items.radius_of(item), "disguise_radius": match_node.rules.body_radius})
	for wave in waves:
		if wave.kind == "bell":
			_show_bell(wave, NetworkTime.tick)
			continue
		var hits: Array = wave.advance(delta, targets)
		if hits.any(func(hit): return hit.id == observer.actor_id):
			wave.audible = true
		for hit in hits:
			if hit.id == observer.actor_id:
				_play_audio(wave.event)
			if not wave.audible or hit.id == observer.actor_id or hit.age >= match_node.rules.echo_enemy_hold or _elapsed < _next_enemy_mark.get(hit.id, -1.0):
				continue
			enemy_marks[hit.id] = hit
			_next_enemy_mark[hit.id] = _elapsed - hit.age + match_node.rules.echo_enemy_cooldown
	waves = waves.filter(func(wave): return not wave.finished())
	queue_redraw()

func _show_bell(wave, now: int) -> void:
	if wave.event.get("sampled_tick", -1) == now:
		return
	wave.event.sampled_tick = now
	wave.age = maxf(0, (now - int(wave.event.tick)) / 60.0)
	var hold := match_node.rules.item_rules.bell_hold
	var frames: Array = match_node.bot_acoustics.sample(match_node, wave.event, now)
	var reception := BotAcoustics.bell_reception(frames, observer.actor_id, now, hold)
	wave.audible = reception.received and observer.height_layer == 0
	if not wave.audible:
		return
	_play_audio(wave.event)
	for hit in reception.hits:
		var previous: Dictionary = bell_marks.get(hit.id, {})
		if previous.get("at", -1) >= hit.contact:
			continue
		hit.age = (now - float(hit.contact)) / 60.0
		hit.at = hit.contact
		hit.hold = hold / 60.0
		bell_marks[hit.id] = hit

func _fit_camera() -> void:
	var viewport_size := get_viewport_rect().size
	var fit := minf(viewport_size.x / 960.0, viewport_size.y / 720.0) * CAMERA_ZOOM_MULTIPLIER
	if station_index >= 0:
		var radius := match_node.arena.layout.camera_at(station_index).z
		fit = minf(viewport_size.x, viewport_size.y) / (2.0 * radius)
	camera.zoom = Vector2.ONE * fit
	camera.force_update_scroll()

func play_event(event: Dictionary) -> void:
	if seen.has(event.id):
		return
	seen[event.id] = true
	if station_index >= 0:
		if visible_from_view(event.position):
			_play_audio(event)
		return
	if not is_instance_valid(observer):
		return
	if event.type in ["item_break", "item_kick"]:
		var location := observer.view.global_position
		if location.distance_to(event.position) <= 64.0 and match_node.arena.has_clear_sight(location, event.position):
			_play_audio(event)
		return
	_emit_wave(event)
	if event.actor == observer.actor_id:
		_play_audio(event)

func _play_audio(event: Dictionary) -> void:
	if _played.has(event.id):
		return
	_played[event.id] = true
	if collision_feedback.heard_knockout(event):
		return
	var player := AudioStreamPlayer2D.new()
	player.bus = &"Gameplay"
	player.stream = _tones.get(event.type, _tones.step)
	player.position = event.position
	player.max_distance = match_node.rules.hearing_distance
	player.volume_db = -18.0 if event.type in ["bell", "item_break", "item_kick"] else -13.0 if event.type in ["step", "can_step", "item_use"] else -6.0
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

func _emit_wave(event: Dictionary) -> void:
	var rules := match_node.rules
	# Retain every wave for contact detection. Only drawing is budgeted below.
	var pulse = EchoPulse.new()
	pulse.initialize(get_world_2d().direct_space_state, event, rules, _excluded_bodies, match_node.world._wave_paths(event))
	pulse.audible = event.actor == observer.actor_id
	waves.append(pulse)

func _draw() -> void:
	if match_node == null:
		return
	_draw_platform_cooldowns()
	if match_node.start_tick >= 0 and match_node.rules.zone_enabled:
		var radius := match_node.rules.safe_radius(NetworkTime.tick - match_node.start_tick)
		if radius > 0:
			draw_arc(match_node.arena.center, radius, 0, TAU, 128, Color("c37e6a"), 2.0, true)
		if is_instance_valid(observer) and observer.outside_since >= 0:
			var point := observer.view.global_position
			var direction := point.direction_to(match_node.arena.center)
			draw_line(point + direction * 25, point + direction * 60, Color("ffd17a"), 3)
	for wave in displayed_waves():
		var tint := Color("ff8197") if wave.kind in ["death", "monster"] else Color("a5dce8") if wave.kind == "charge" else Color("f1f5fa")
		var fade := pow(clampf(1.0 - wave.age * wave.speed / (wave.distance + wave.trail_length), 0.0, 1.0), 0.6)
		var batches: Array[PackedVector2Array] = wave.visible_lines()
		for bounce in batches.size():
			if batches[bounce].is_empty():
				continue
			tint.a = fade * (0.32 if wave.kind in ["step", "can_step", "item_use", "bell"] else 0.65) * pow(wave.reflection_gain, bounce)
			draw_multiline(batches[bounce], tint, 1.0, true)
		var impacts: PackedVector2Array = wave.impact_lines()
		if not impacts.is_empty():
			# A soft rim and a bright core make brief wall contacts readable in the dark.
			var glow := Color(tint, fade * 0.16)
			draw_multiline(impacts, glow, 4.0, true)
			tint = tint.lerp(Color.WHITE, 0.3)
			tint.a = fade * 0.75
			draw_multiline(impacts, tint, 1.6, true)
	var marks := enemy_marks if bell_marks.is_empty() else enemy_marks.merged(bell_marks, true)
	for mark in marks.values():
		var progress: float = mark.age / mark.get("hold", match_node.rules.echo_enemy_hold)
		var tint := Color("efbb76") if mark.get("kind", "player") == "player" else Color("ef7b79")
		tint.a = (1.0 - progress) * (1.0 if mark.age < 0.12 else 0.6)
		if mark.get("kind") in ["can", "bell"]:
			FieldItems.draw_device(self, FieldItemRules.Kind.CAN if mark.kind == "can" else FieldItemRules.Kind.BELL, mark.position, mark.radius, tint)
			continue
		if mark.id <= -1000 and _sees_marked_can(mark):
			continue
		# A fixed contact snapshot never tracks the actor's subsequent position.
		draw_arc(mark.position, mark.radius + 2.0, 0, TAU, 24, tint, 1.5, true)
		draw_circle(mark.point, 1.6, tint)

func _draw_platform_cooldowns() -> void:
	if match_node.ended or match_node.spectating() or not match_node.rules.high_points_enabled:
		return
	var local := match_node.local_actor()
	var duration := match_node.rules.platform_cooldown_ticks
	if local == null or duration <= 0:
		return
	var tick := NetworkTime.tick - 1.0 + NetworkTime.tick_factor
	for index in match_node.arena.platforms.size():
		var remaining := match_node.world.platform_cooldown_until(index, local.actor_id) - tick
		if remaining <= 0:
			continue
		var tower := match_node.arena.platforms[index]
		var center := tower.get_center()
		if visible_from_view(center):
			var elapsed := 1.0 - clampf(remaining / duration, 0.0, 1.0)
			var radius := minf(tower.size.x, tower.size.y) * 0.22
			draw_arc(center, radius, -PI / 2 + TAU * elapsed, -PI / 2 + TAU, 64, Color.WHITE, 3.0, true)

func _sees_marked_can(mark: Dictionary) -> bool:
	for device in match_node.world.frame.devices:
		if device.id == mark.id and device.position.distance_to(mark.position) <= 16:
			return visible_from_view(device.position)
	return false

func displayed_waves() -> Array:
	var selected: Array = []
	var candidates := waves.duplicate()
	candidates = candidates.filter(func(wave): return wave.audible)
	candidates.reverse()
	for wave in candidates:
		if wave.kind not in ["step", "can_step", "item_use", "monster_step"] and selected.size() < match_node.rules.echo_max_pulses:
			selected.append(wave)
	var steps := 0
	for wave in candidates:
		if wave.kind in ["step", "can_step", "item_use", "monster_step"] and steps < match_node.rules.echo_max_step_pulses and selected.size() < match_node.rules.echo_max_pulses:
			selected.append(wave)
			steps += 1
	return selected

func _cone_texture(degrees: float, feather_degrees: float = 24.0) -> ImageTexture:
	var image := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	var half_angle := deg_to_rad(degrees * 0.5)
	var feather := minf(deg_to_rad(feather_degrees), half_angle)
	for y in 512:
		for x in 512:
			var p := Vector2(x - 256, y - 256) / 256.0
			var radius := p.length()
			# Broad cubic falloff gives a bright core and a soft pool of light.
			var intensity := 1.0 - smoothstep(0.12, 1.0, radius)
			if degrees < 360.0:
				var angular := 1.0 - smoothstep(half_angle - feather, half_angle, absf(p.angle()))
				# Fade in from the virtual apex; the body light fills this area
				# so the source never looks like a bright triangle behind the sprite.
				intensity *= angular * smoothstep(0.0, 0.18, radius)
			image.set_pixel(x, y, Color(intensity, intensity, intensity, 1.0))
	return ImageTexture.create_from_image(image)

static func make_tone(kind: String) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 22050
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	var duration := 0.07 if kind == "step" else 0.18
	var frequencies := {"step": 180.0, "charge": 520.0, "dash": 430.0, "monster_step": 110.0, "monster": 240.0, "death": 90.0, "bell": 660.0, "item_break": 135.0, "item_kick": 270.0}
	var frequency: float = frequencies[kind]
	var samples := int(duration * stream.mix_rate)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for index in samples:
		var phase := float(index) / samples
		var value := sin(TAU * frequency * index / stream.mix_rate * (1.0 - phase * 0.2)) * sin(PI * phase) * (1.0 - phase)
		data.encode_s16(index * 2, int(value * 12000))
	stream.data = data
	return stream
