extends Node
## Apply to each control's own drawing, including controls created by room drawers.
## Child text does not inherit the stronger material used by its containing panel.
var root: Control

func watch(target: Control) -> void:
	root = target
	get_tree().node_added.connect(_node_added)
	_visit(root)

func _visit(node: Node) -> void:
	_node_added(node)
	for child in node.get_children(): _visit(child)

func _node_added(node: Node) -> void:
	if node is Control and (node == root or root.is_ancestor_of(node)):
		_apply.call_deferred(weakref(node))

func _apply(reference: WeakRef) -> void:
	var control := reference.get_ref() as Control
	if not is_instance_valid(control) or control.is_queued_for_deletion(): return
	# Authored artwork already has its own intensity, and layouts draw nothing.
	if control.material != null or control is TextureRect or control.get_class() == "Control" and control.get_script() == null:
		return
	var text := control is Label or control is RichTextLabel or control is LineEdit or control is TextEdit
	var intensity := 0.75
	var wear := 0.10
	if text:
		var font_size := control.get_theme_font_size("normal_font_size" if control is RichTextLabel else "font_size")
		var large := font_size >= 26
		intensity = 0.85 if large else 0.32
		wear = 0.60 if large else 0.24
	elif control is BaseButton:
		intensity = 0.65
		wear = 0.16
	control.material = CrayonStyle.make_material(1.0, intensity, true)
	control.material.set_shader_parameter("pigment_wear", wear)
