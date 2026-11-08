extends RefCounted
class_name CrayonStyle
## Shared mode affects existing and newly created materials, without per-frame work.
const LEVELS := [0.0, 0.65, 1.25]
const LABELS := ["原版", "轻度蜡笔", "明显蜡笔"]
const DEFAULT_MODE := 1
static var mode := DEFAULT_MODE

static func set_mode(value: int) -> void:
	mode = posmod(value, LEVELS.size())
	RenderingServer.global_shader_parameter_set("crayon_amount", LEVELS[mode])

static func make_material(scale_value: float = 1.0, intensity: float = 1.0, unlit: bool = false, world: bool = false) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = preload("res://shaders/crayon_unshaded.gdshader") if unlit else preload("res://shaders/crayon.gdshader")
	result.set_shader_parameter("grain_scale", scale_value)
	result.set_shader_parameter("strength", intensity)
	result.set_shader_parameter("world_space", world)
	return result
