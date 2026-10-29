extends RefCounted
## Local sound visualization: trace static walls once, sweep moving bodies as
## each wavefront advances, then draw short trails by accumulated distance.

const SURFACE_OFFSET := 0.2
var age := 0.0
var speed: float
var distance: float
var trail_length: float
var reflection_gain: float
var intensity: float
var kind: String
var paths: Array = []
var bounce_count: int
var emitter_id: int
var stopped_paths: Dictionary = {}
var _hit_actors: Dictionary = {}


func initialize(space: PhysicsDirectSpaceState2D, event: Dictionary, rules: GameRules, excluded: Array[RID]) -> void:
	kind = event.type
	emitter_id = event.get("actor", 0)
	intensity = event.intensity
	speed = rules.echo_speed
	distance = rules.echo_distance * lerpf(0.5, 1.0, intensity)
	trail_length = rules.echo_trail_length * lerpf(0.6, 1.0, intensity)
	reflection_gain = rules.echo_reflection_gain
	bounce_count = rules.echo_bounces
	var count := rules.echo_ray_count
	if kind == "dash":
		count = int(count * 4.0 / 3.0)
	elif kind == "step":
		count = int(count * 2.0 / 3.0)
	# Rotate successive emissions, so walking paints the room instead of spokes
	# repeatedly following exactly the same paths. No gameplay random state here.
	var phase := float(posmod(str(event.id).hash(), 1000)) / 1000.0 * TAU
	for index in count:
		var direction := Vector2.from_angle(phase + TAU * index / count)
		paths.append(trace_path(space, event.position, direction, distance, bounce_count, excluded))


static func trace_path(space: PhysicsDirectSpaceState2D, origin: Vector2, direction: Vector2, max_distance: float, bounces: int, excluded: Array[RID]) -> Array:
	var segments: Array = []
	var cursor := origin
	var query_from := origin
	var travelled := 0.0
	for bounce in bounces + 1:
		var endpoint := cursor + direction * (max_distance - travelled)
		var query := PhysicsRayQueryParameters2D.create(query_from, endpoint, 1, excluded)
		var hit := space.intersect_ray(query)
		var point: Vector2 = hit.get("position", endpoint)
		var length := cursor.distance_to(point)
		if length < 0.01:
			break
		var normal: Vector2 = hit.get("normal", Vector2.ZERO)
		segments.append({"from": cursor, "to": point, "start": travelled, "end": travelled + length, "bounce": bounce, "hit": not hit.is_empty(), "normal": normal})
		travelled += length
		if hit.is_empty() or travelled >= max_distance - SURFACE_OFFSET:
			break
		direction = direction.bounce(normal).normalized()
		cursor = point
		query_from = cursor + normal * SURFACE_OFFSET
	return segments


func advance(delta: float, targets: Array) -> Array:
	var old_head := age * speed
	age += delta
	var new_head := age * speed
	var hits: Array = []
	if new_head <= old_head:
		return hits
	for index in paths.size():
		if stopped_paths.has(index):
			continue
		for segment in paths[index]:
			var start := maxf(old_head, segment.start)
			var end := minf(new_head, segment.end)
			if end <= start:
				continue
			var length: float = segment.end - segment.start
			var from: Vector2 = segment.from.lerp(segment.to, (start - segment.start) / length)
			var to: Vector2 = segment.from.lerp(segment.to, (end - segment.start) / length)
			var first_hit: Dictionary = {}
			var earliest := 2.0
			for target in targets:
				if target.id == emitter_id:
					continue
				# Sweep in relative space: a moving enemy can cross the wavefront
				# between frames. Native geometry solves the circle intersection.
				var center_from: Vector2 = target.previous.lerp(target.position, (start - old_head) / (new_head - old_head))
				var center_to: Vector2 = target.previous.lerp(target.position, (end - old_head) / (new_head - old_head))
				var fraction := Geometry2D.segment_intersects_circle(from - center_from, to - center_to, Vector2.ZERO, target.radius)
				if fraction < 0.0 or fraction >= earliest:
					continue
				earliest = fraction
				var center := center_from.lerp(center_to, fraction)
				var point := from.lerp(to, fraction)
				var normal := (point - center).normalized()
				if normal.is_zero_approx():
					normal = -from.direction_to(to)
				first_hit = {"id": target.id, "position": center, "point": point, "normal": normal, "radius": target.radius, "age": (new_head - lerpf(start, end, fraction)) / speed}
			if not first_hit.is_empty():
				# A body absorbs the incoming visual ray; never keep drawing through it.
				stopped_paths[index] = lerpf(start, end, earliest)
				if not _hit_actors.has(first_hit.id):
					_hit_actors[first_hit.id] = true
					hits.append(first_hit)
				break
	return hits


func finished() -> bool:
	return age * speed > distance + trail_length


func visible_lines() -> Array[PackedVector2Array]:
	var batches: Array[PackedVector2Array] = []
	for bounce in bounce_count + 1:
		batches.append(PackedVector2Array())
	var head := age * speed
	var tail := maxf(0.0, head - trail_length)
	for index in paths.size():
		var stop: float = stopped_paths.get(index, distance)
		for segment in paths[index]:
			var start := maxf(tail, segment.start)
			var end := minf(minf(head, stop), segment.end)
			if end <= start:
				continue
			var length: float = segment.end - segment.start
			batches[segment.bounce].append(segment.from.lerp(segment.to, (start - segment.start) / length))
			batches[segment.bounce].append(segment.from.lerp(segment.to, (end - segment.start) / length))
	return batches


func impact_lines() -> PackedVector2Array:
	var lines := PackedVector2Array()
	for index in paths.size():
		var stop: float = stopped_paths.get(index, distance)
		for segment in paths[index]:
			var since_hit: float = age - segment.end / speed
			if not segment.hit or segment.end > stop or since_hit < 0.0 or since_hit > 0.1:
				continue
			var tangent: Vector2 = segment.normal.orthogonal() * 2.0
			lines.append(segment.to - tangent)
			lines.append(segment.to + tangent)
	return lines
