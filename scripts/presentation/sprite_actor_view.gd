extends ActorView
class_name SpriteActorView
## Optional adapter: child AnimatedSprite2D with idle/move/dash/dead animations.
## Author frame textures in SpriteFrames; gameplay never waits for animation.
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

func present(next_state: ActorState) -> void:
	state = next_state
	var animation: StringName = [&"idle", &"move", &"dash", &"dead", &"charge", &"climb"][state.action]
	if not sprite.sprite_frames.has_animation(animation):
		animation = &"idle"
	sprite.animation = animation
	sprite.stop()
	var count := sprite.sprite_frames.get_frame_count(animation)
	if count > 0:
		var speed := sprite.sprite_frames.get_animation_speed(animation)
		var frame := int(state.action_age_ticks * speed / 60.0)
		sprite.frame = frame % count if sprite.sprite_frames.get_animation_loop(animation) else mini(frame, count - 1)
	sprite.flip_h = state.facing.x < 0.0

func _draw() -> void:
	pass
