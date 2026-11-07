extends Node2D
class_name ActorView
## Replace this scene/script to use sprites, Skeleton2D, or AnimationTree.
## All animation code consumes snapshots; it never drives simulation.

## 身体中心相对脚点的偏移（世界单位）。地面视野、鼠标瞄准和方向箭头共用此点。
@export var aim_offset := Vector2(0, -8)
var slot: int
var state: ActorState
var _flash: float = 0.0
var _seen_events: Dictionary[String, bool] = {}

func pose_translation(_impact: Vector2, _air_lift: float) -> Vector2:
	return Vector2.ZERO

func present(next_state: ActorState) -> void:
	state = next_state
	queue_redraw()


func play_event(event: Dictionary) -> void:
	var event_id := str(event.id)
	if _seen_events.has(event_id):
		return
	_seen_events[event_id] = true
	_flash = 1.0


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 4.0)
		queue_redraw()


func _draw() -> void:
	if state == null:
		return
	var tint := state.color.lerp(Color.WHITE, _flash * 0.65)
	if not state.alive:
		draw_circle(Vector2.ZERO, 12.0, tint.darkened(0.65), false, 2.0)
		draw_line(Vector2(-6, -6), Vector2(6, 6), tint, 2.0)
		draw_line(Vector2(-6, 6), Vector2(6, -6), tint, 2.0)
		return
	draw_set_transform(Vector2(0, 9), 0, Vector2(1, 0.45))
	draw_circle(Vector2.ZERO, 20.0, Color(0.0, 0.0, 0.0, 0.45))
	draw_set_transform(Vector2.ZERO)
	var radius := state.radius + (2.0 if state.action == ActorState.Action.DASH else 0.0)
	draw_circle(Vector2(0, -5), radius, tint.darkened(0.35))
	draw_circle(Vector2(0, -8), radius - 2.0, tint)
	var forward := state.facing.normalized()
	var side := forward.orthogonal()
	draw_circle(Vector2(0, -8) + forward * 9 + side * 5, 3.5, Color("101827"))
	draw_circle(Vector2(0, -8) + forward * 9 - side * 5, 3.5, Color("101827"))
	_draw_action_cues()


func _draw_action_cues() -> void:
	var radius := state.radius
	var forward := state.facing.normalized()
	if state.action == ActorState.Action.CHARGE:
		draw_arc(Vector2.ZERO, radius + 8, -PI / 2, -PI / 2 + TAU * state.action_progress, 32, Color("ffd17a"), 2, true)
		draw_line(state.aim_offset, state.aim_offset + forward * 45, Color("ffd17a"), 2)
	if state.action == ActorState.Action.CLIMB:
		draw_arc(Vector2.ZERO, radius + 6, -PI / 2, -PI / 2 + TAU * state.action_progress, 24, Color("a8d8e7"), 2, true)
	if state.action == ActorState.Action.DASH:
		var side := forward.orthogonal()
		var extension := clampf(state.action_age_ticks / 3.0, 0.2, 1.0)
		for i in 3:
			var head := Vector2.UP * 7 - forward * radius + side * (i - 1) * 6.0
			var tail := head - forward * (27.0 if i == 1 else 18.0) * extension
			draw_colored_polygon(PackedVector2Array([head + side * 1.6, tail, head - side * 1.6]),
				Color(state.color.lerp(Color.WHITE, 0.6), 0.72))
		draw_arc(Vector2(0, -8), 24, forward.angle() - 0.7, forward.angle() + 0.7, 14, Color.WHITE, 2.0, true)
