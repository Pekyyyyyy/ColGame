extends RefCounted
class_name ActorState
## View snapshot; animation implementations must treat it as read-only.

enum Action { IDLE, MOVE, DASH, DEAD, CHARGE, CLIMB }

var actor_id: int
var position: Vector2
var aim_offset: Vector2
var velocity: Vector2
var impact := Vector2.ZERO
## Height for views that specifically display a low-obstacle vault.
var vault_lift := 0.0
var air_lift := 0.0
var facing: Vector2
var action: Action
var action_start_tick: int
var action_progress: float
var action_age_ticks: int
var cooldown_progress: float
var alive: bool
var color: Color
var radius: float = 11.2
var height_layer: int = 0
