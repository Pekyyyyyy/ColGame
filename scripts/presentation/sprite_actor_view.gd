extends ActorView
class_name SpriteActorView
## Sprite clips and substitute poses are sampled from the simulation snapshot.
const ACTION_CLIPS := [&"idle", &"move", &"dash", &"dead", &"charge", &"climb"]

## 槽位按数组顺序循环分配。留空时使用子节点上配置的动画。
@export var slot_frames: Array[SpriteFrames] = []
## 房间与对局共用的动物列表。未指定时沿用场景的槽位动画。
@export var lineup: AnimalLineup
var character_index := -1
## 原画朝左时开启，精灵会在瞄准右侧时水平翻转。
@export var art_faces_left := false

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _rest_scale := sprite.scale
@onready var _rest_position := sprite.position


func _ready() -> void:
	sprite.use_parent_material = false
	sprite.material = CrayonStyle.make_material(_rest_scale.x)
	var choices := lineup.frames if lineup else slot_frames
	if not choices.is_empty():
		var index := character_index if character_index >= 0 and character_index < choices.size() else slot % choices.size()
		var selected := choices[index]
		if selected != null:
			sprite.sprite_frames = selected
			if selected.has_animation(&"idle"):
				sprite.animation = &"idle"
	sprite.pause()


func present(next_state: ActorState) -> void:
	super.present(next_state)
	var frames := sprite.sprite_frames
	var action_clip: StringName = ACTION_CLIPS[state.action]
	var animation := action_clip
	var pose_scale := Vector2.ONE
	var tilt := 0.0
	if absf(state.facing.x) > 0.01:
		sprite.flip_h = (state.facing.x > 0.0) == art_faces_left
	if not frames.has_animation(action_clip):
		animation = &"base" if frames.has_animation(&"base") else &"idle"
		match state.action:
			ActorState.Action.CHARGE:
				pose_scale = Vector2(1.12, 0.85).lerp(Vector2(1.22, 0.70), state.action_progress)
			ActorState.Action.DASH:
				pose_scale = Vector2(1.22, 0.82)
				tilt = 0.22
			ActorState.Action.CLIMB:
				if frames.has_animation(&"move"):
					animation = &"move"
			ActorState.Action.DEAD:
				tilt = PI * 0.45
	var impact := state.impact.length()
	if (impact > 0.3 or state.air_lift > 0) and frames.has_animation(&"launched"):
		animation = &"launched"
	sprite.position = _rest_position + pose_translation(state.impact, state.air_lift)
	sprite.scale = _rest_scale * pose_scale * Vector2(1.0 + impact * 0.18, 1.0 - impact * 0.18)
	var faces_right := sprite.flip_h if art_faces_left else not sprite.flip_h
	sprite.rotation = tilt if faces_right else -tilt
	sprite.self_modulate = Color("999999") if state.action == ActorState.Action.DEAD else Color.WHITE
	sprite.animation = animation
	var count := frames.get_frame_count(animation)
	if count > 0:
		var frame := int(state.action_age_ticks * frames.get_animation_speed(animation) / 60.0)
		if animation == &"charge":
			frame = int(state.action_progress * count)
		# Death is a terminal pose regardless of the imported clip's loop flag.
		var loops := frames.get_animation_loop(animation) and animation != &"dead"
		sprite.frame = frame % count if loops else mini(frame, count - 1)

func pose_translation(impact: Vector2, air_lift: float) -> Vector2:
	return impact * 4.0 + Vector2.UP * maxf(8.0 * impact.length(), air_lift)

func _draw() -> void:
	if state == null:
		return
	if state.air_lift > 0:
		draw_set_transform(Vector2.ZERO, 0, Vector2(1, 0.42))
		draw_circle(Vector2.ZERO, state.radius, Color(0.04, 0.07, 0.08, 0.55), true, -1, true)
		draw_set_transform(Vector2.ZERO)
	if not state.alive:
		return
	var forward := state.facing.normalized()
	var tip := state.aim_offset + forward * (state.radius + 7.0)
	var back := tip - forward * 4.5
	var side := forward.orthogonal() * 3.0
	draw_polyline(PackedVector2Array([back - side, tip, back + side]), state.color.lerp(Color.WHITE, _flash), 1.8, true)
	_draw_action_cues()
