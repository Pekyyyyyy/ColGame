extends ActorView
class_name TimelineActorView
## Optional Skeleton2D/AnimationPlayer adapter with the same action names.
@onready var animator: AnimationPlayer = $AnimationPlayer

func present(next_state: ActorState) -> void:
	state = next_state
	var animation: StringName = [&"idle", &"move", &"dash", &"dead", &"charge", &"climb"][state.action]
	if not animator.has_animation(animation):
		return
	if animator.current_animation != animation:
		animator.play(animation)
	animator.pause()
	var clip := animator.get_animation(animation)
	var time := state.action_age_ticks / 60.0
	animator.seek(fmod(time, clip.length) if clip.loop_mode != Animation.LOOP_NONE else minf(time, clip.length), true)

func _draw() -> void:
	pass
