@tool
extends EditorPlugin

const Builder := preload("builder.gd")
const MENU_ITEM := "重建动物动画资源"


func _enter_tree() -> void:
	add_tool_menu_item(MENU_ITEM, _rebuild_animations)


func _exit_tree() -> void:
	remove_tool_menu_item(MENU_ITEM)


func _rebuild_animations() -> void:
	var result := Builder.build_all()
	for warning in result["warnings"]:
		push_warning(warning)
	for error in result["errors"]:
		push_error(error)
	EditorInterface.get_resource_filesystem().scan()
	if result["errors"].is_empty():
		print("美术动画资源已更新：%d 套，%d 个动画。" % [
			result["generated"].size(),
			result["animation_count"],
		])
