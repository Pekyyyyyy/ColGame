extends NetworkRigidBody2D
class_name TerrainKnockbackBody
## A swept low-obstacle vault is a simulation trajectory, sampled identically on replay.
const TERRAIN_STATE := [":knockback_until", ":knockback_direction", ":vault_start", ":vault_end", ":vault_from", ":vault_to"]
var knockback_until := -1
var knockback_direction := Vector2.ZERO
var vault_start := -1
var vault_end := -1
var vault_from := Vector2.ZERO
var vault_to := Vector2.ZERO

func step_terrain(arena: ColGameArena, delta: float, tick: int, radius: float, speed: float, grounded: bool) -> bool:
	if vault_end < 0:
		if not grounded or tick > knockback_until:
			return false
		var motion: Vector2 = direct_state.linear_velocity * delta
		if motion.dot(knockback_direction) <= 0.1:
			return false
		var origin: Vector2 = direct_state.transform.origin
		var landing := arena.vault_landing(origin, motion, radius)
		if not landing.is_finite():
			return false
		vault_from = origin
		vault_to = landing
		vault_start = tick
		vault_end = tick + clampi(ceili(origin.distance_to(landing) * 60.0 / maxf(speed, 1)), 10, 42)
		knockback_until = -1
	var progress := clampf(float(tick - vault_start) / (vault_end - vault_start), 0, 1)
	direct_state.linear_velocity = Vector2.ZERO
	direct_state.transform = Transform2D(0, vault_from.lerp(vault_to, progress))
	if tick >= vault_end:
		vault_end = -1
	else:
		collision_layer = 0
		collision_mask = 0
	return true

func vault_lift(tick: int) -> float:
	if vault_end <= vault_start or vault_start < 0:
		return 0.0
	var progress := clampf(float(tick - vault_start) / (vault_end - vault_start), 0, 1)
	return 4.0 * progress * (1.0 - progress) * clampf(vault_from.distance_to(vault_to) * 0.35, 18, 48)
