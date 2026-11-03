extends RefCounted
## Local sound visualization: trace static walls once, sweep moving bodies as
## each wavefront advances, then draw short trails by accumulated distance.

const SURFACE_OFFSET := 0.2
const PATH_COUNT := 128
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
var visual_count: int = 24
var event: Dictionary = {}
var audible := false
var _hit_actors: Dictionary = {}


func initialize(space: PhysicsDirectSpaceState2D, source: Dictionary, rules: GameRules, excluded: Array[RID], traced_paths: Array = []) -> void:
	event = source.duplicate()
	kind = source.type
	emitter_id = source.get("actor", 0)
	intensity = source.intensity
	speed = source.get("speed", rules.echo_speed)
	distance = source.get("range", rules.echo_distance)
	trail_length = rules.echo_trail_length * lerpf(0.6, 1.0, intensity)
	reflection_gain = rules.echo_reflection_gain
	bounce_count = source.get("bounces", rules.echo_bounces)
	visual_count = int(rules.echo_ray_count * (4.0 / 3.0 if kind in ["dash", "charge"] else 2.0 / 3.0 if kind in ["step", "can_step", "item_use", "monster_step"] else 1.0))
	if not traced_paths.is_empty():
		paths = traced_paths
		return
	var count := PATH_COUNT
	# Use the same directions as the gameplay acoustic query; only drawing is sparse.
	var phase := 0.0
	for index in count:
		var direction := Vector2.from_angle(phase + TAU * index / count)
		paths.append(trace_path(space, source.position, direction, distance, bounce_count, excluded))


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
	# Conservative broad phase: reflected paths cannot reach farther than their
	# travelled length. Swept boxes also retain fast crossings between samples.
	var origin := Vector2.INF
	for path in paths:
		if not path.is_empty():
			origin = path[0].from
			break
	if not origin.is_finite():
		return hits
	var candidates: Array = []
	for target in targets:
		if target.get("kind") == "trap" or (kind == "bell" and target.get("height", 0) != 0):
			continue
		if target.id == emitter_id or _hit_actors.has(target.id):
			continue
		var nearest := Geometry2D.get_closest_point_to_segment(origin, target.previous, target.position)
		if nearest.distance_squared_to(origin) > pow(new_head + float(target.radius), 2):
			continue
		candidates.append({"target": target, "bounds": Rect2(target.previous, Vector2.ZERO).expand(target.position).grow(target.radius)})
	if candidates.is_empty():
		return hits
	for index in paths.size():
		for segment in paths[index]:
			var start := maxf(old_head, segment.start)
			var end := minf(new_head, segment.end)
			if end <= start:
				continue
			var length: float = segment.end - segment.start
			var from: Vector2 = segment.from.lerp(segment.to, (start - segment.start) / length)
			var to: Vector2 = segment.from.lerp(segment.to, (end - segment.start) / length)
			var sweep_box := Rect2(from, Vector2.ZERO).expand(to).grow(0.001)
			for candidate in candidates:
				var target: Dictionary = candidate.target
				if _hit_actors.has(target.id) or not sweep_box.intersects(candidate.bounds, true):
					continue
				# Sweep in relative space: a moving enemy can cross the wavefront
				# between frames. Native geometry solves the circle intersection.
				var center_from: Vector2 = target.previous.lerp(target.position, (start - old_head) / (new_head - old_head))
				var center_to: Vector2 = target.previous.lerp(target.position, (end - old_head) / (new_head - old_head))
				var relative := from - center_from
				var fraction := 0.0 if relative.length_squared() <= float(target.radius) ** 2 else Geometry2D.segment_intersects_circle(relative, to - center_to, Vector2.ZERO, target.radius)
				if fraction < 0.0:
					continue
				var center := center_from.lerp(center_to, fraction)
				var point := from.lerp(to, fraction)
				var normal := (point - center).normalized()
				if normal.is_zero_approx():
					normal = -from.direction_to(to)
				_hit_actors[target.id] = true
				var disguise: bool = kind != "bell" and target.get("kind", "") == "can"
				hits.append({"id": target.id, "kind": "player" if disguise else target.get("kind", "player"), "height": target.get("height", -1), "position": center, "point": point, "normal": normal, "radius": target.get("disguise_radius", target.radius) if disguise else target.radius, "age": (new_head - lerpf(start, end, fraction)) / speed})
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
		if index % maxi(1, ceili(float(paths.size()) / visual_count)) != 0:
			continue
		for segment in paths[index]:
			var start := maxf(tail, segment.start)
			var end := minf(head, segment.end)
			if end <= start:
				continue
			var length: float = segment.end - segment.start
			batches[segment.bounce].append(segment.from.lerp(segment.to, (start - segment.start) / length))
			batches[segment.bounce].append(segment.from.lerp(segment.to, (end - segment.start) / length))
	return batches


func impact_lines() -> PackedVector2Array:
	var lines := PackedVector2Array()
	if kind == "bell":
		return lines
	for index in paths.size():
		if index % maxi(1, ceili(float(paths.size()) / visual_count)) != 0:
			continue
		for segment in paths[index]:
			var since_hit: float = age - segment.end / speed
			if not segment.hit or since_hit < 0.0 or since_hit > 0.25:
				continue
			var tangent: Vector2 = segment.normal.orthogonal() * 8.0
			lines.append(segment.to - tangent)
			lines.append(segment.to + tangent)
	return lines
