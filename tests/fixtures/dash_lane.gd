extends RefCounted
## Select an open, horizontal 100-unit dash opportunity on whichever map was drawn.
static func center(arena: ColGameArena) -> Vector2:
	var best := Vector2.INF
	var nearest := INF
	for y in range(-8, 9):
		for x in range(-8, 9):
			var offset := Vector2(x, y) * 16.0
			if offset.length_squared() >= nearest:
				continue
			var mid := arena.center + offset
			var from := mid - Vector2(66, 0)
			var to := mid + Vector2(66, 0)
			if not arena.can_land(from, 16) or not arena.can_land(to, 16) or not arena.has_clear_path(from, to, 16):
				continue
			if arena.traps.any(func(p): return p.distance_to(Geometry2D.get_closest_point_to_segment(p, from, to)) < 42):
				continue
			nearest = offset.length_squared()
			best = mid
	assert(best.is_finite(), "Map lacks a clear lane for the scripted dash fixture")
	return best
