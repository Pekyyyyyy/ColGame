extends NetworkRigidBody2D
class_name TerrainKnockbackBody
## One rollback timeline drives the horizontal slide, the visual arc and low-obstacle vaults.
const TERRAIN_STATE := [":knockback_start", ":knockback_until", ":knockback_direction", ":knockback_peak", ":vault_start", ":vault_end", ":vault_from", ":vault_to", ":vault_entry_lift"]
var knockback_start := -1
var knockback_until := -1
var knockback_direction := Vector2.ZERO
var knockback_peak := 0.0
var vault_start := -1
var vault_end := -1
var vault_from := Vector2.ZERO
var vault_to := Vector2.ZERO
var vault_entry_lift := 0.0

func in_flight(tick: int) -> bool:
	return tick <= maxi(knockback_until, vault_end)

func begin_knockback(tick: int, direction: Vector2, speed: float, rules: GameRules) -> void:
	if speed <= 0 or vault_end >= 0:
		return
	# Rapier already resolved contact. Top up the outward speed only once.
	var missing := maxf(0, speed - direct_state.linear_velocity.dot(direction))
	direct_state.apply_central_impulse(direction * missing * mass)
	knockback_direction = direction
	knockback_start = tick
	var braking := rules.knockback_braking * GameRules.UNITS_PER_METER
	knockback_until = tick + maxi(1, ceili(speed * 60.0 / braking))
	knockback_peak = rules.knockback_height * clampf(speed / (rules.dash_speed * rules.dash_knockback), 0, 1)

func step_knockback(tick: int, delta: float, rules: GameRules, eligible: bool) -> bool:
	var sliding := eligible and tick > knockback_start and tick <= knockback_until
	if sliding:
		var velocity: Vector2 = direct_state.linear_velocity
		if tick > knockback_start + 1:
			# Undo the preceding Rapier step's 1/(1 + drag*dt) walking damping.
			# Keep the actual contact velocity so a wall can still stop or deflect the body.
			velocity *= 1.0 + direct_state.total_linear_damp * delta
		direct_state.linear_velocity = velocity.move_toward(Vector2.ZERO, rules.knockback_braking * GameRules.UNITS_PER_METER * delta)
	return sliding

func step_terrain(arena: ColGameArena, delta: float, tick: int, radius: float, grounded: bool) -> bool:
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
		vault_entry_lift = air_lift(tick)
		vault_from = origin
		vault_to = landing
		vault_start = tick
		vault_end = tick + clampi(ceili(origin.distance_to(landing) * 60.0 / maxf(direct_state.linear_velocity.length(), 1)), 10, 42)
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

func air_lift(tick: int) -> float:
	if vault_end > vault_start and vault_start >= 0:
		return vault_lift(tick)
	if knockback_start >= 0 and tick > knockback_start and tick < knockback_until:
		var t := float(tick - knockback_start) / (knockback_until - knockback_start)
		return 4.0 * t * (1.0 - t) * knockback_peak
	return 0.0

func vault_lift(tick: int) -> float:
	if vault_end <= vault_start or vault_start < 0:
		return 0.0
	var t := clampf(float(tick - vault_start) / (vault_end - vault_start), 0, 1)
	return (1.0 - t) * vault_entry_lift + 4.0 * t * (1.0 - t) * clampf(vault_from.distance_to(vault_to) * 0.35, 18, 48)
