@tool
extends EditorInspectorPlugin
## Only replaces display labels. Native editors retain Undo/Redo, revert,
## resource drag/drop, typed arrays and the original serialized property names.

const Catalog = preload("res://addons/designer_inspector/property_catalog.gd")
var _building_native_editor := false


func _can_handle(object: Object) -> bool:
	return not _building_native_editor and not Catalog.fields_for(object.get_script()).is_empty()


func _parse_begin(object: Object) -> void:
	var shortcuts := VBoxContainer.new()
	if object.get_script().resource_path == "res://scripts/main.gd":
		for entry in [
			["打开玩法规则", "res://resources/default_rules.tres"],
			["打开陪练配置", "res://resources/ai/default_bot_profile.tres"],
			["打开岩块生成参数", "res://resources/maps/cave_parameters.tres"],
			["打开默认地图布局", "res://resources/maps/default_arena.tres"],
		]:
			var button := Button.new()
			button.text = entry[0]
			button.pressed.connect(_open_resource.bind(entry[1]))
			shortcuts.add_child(button)
	if _rules_for(object) != null:
		var button := Button.new()
		button.text = "打开道具参数"
		button.tooltip_text = "编辑当前玩法规则引用的道具配置，保存后重新运行生效。"
		button.pressed.connect(_open_item_rules.bind(object))
		shortcuts.add_child(button)
	if shortcuts.get_child_count() > 0:
		add_custom_control(shortcuts)
	else:
		shortcuts.free()


func _rules_for(object: Object) -> GameRules:
	if object is GameRules:
		return object
	match object.get_script().resource_path:
		"res://scripts/main.gd":
			return load("res://resources/default_rules.tres")
		"res://tools/item_lab/item_lab.gd":
			return object.get("rules") as GameRules
	return null


func _open_item_rules(object: Object) -> void:
	var rules := _rules_for(object)
	if rules != null and rules.item_rules != null:
		EditorInterface.edit_resource(rules.item_rules)


func _parse_property(object: Object, type: Variant.Type, name: String, hint_type: PropertyHint, hint_string: String, usage_flags: int, wide: bool) -> bool:
	var fields := Catalog.fields_for(object.get_script())
	if not fields.has(name):
		return false
	var entry: Array = fields[name]
	if entry.size() > 1:
		hint_type = PROPERTY_HINT_ENUM
		hint_string = entry[1]
	# This factory consults inspector plugins again. Skip ourselves during that
	# call so the built-in property editor handles the existing type and hints.
	_building_native_editor = true
	var editor := EditorInspector.instantiate_property_editor(object, type, name, hint_type, hint_string, usage_flags, wide)
	_building_native_editor = false
	if editor == null:
		return false
	add_property_editor(name, editor, false, entry[0])
	return true


func _open_resource(path: String) -> void:
	EditorInterface.edit_resource(load(path))
