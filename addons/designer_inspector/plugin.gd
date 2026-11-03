@tool
extends EditorPlugin

const Inspector = preload("res://addons/designer_inspector/inspector.gd")
var _inspector: EditorInspectorPlugin


func _enter_tree() -> void:
	_inspector = Inspector.new()
	add_inspector_plugin(_inspector)
	add_tool_menu_item("道具试验场", _play_item_lab)


func _exit_tree() -> void:
	remove_tool_menu_item("道具试验场")
	remove_inspector_plugin(_inspector)
	_inspector = null


func _play_item_lab() -> void:
	EditorInterface.play_custom_scene("res://tools/item_lab/item_lab.tscn")
