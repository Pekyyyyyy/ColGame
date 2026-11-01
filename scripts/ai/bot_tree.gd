@tool
extends BeehaveTree
## Release round-owned trees from the upstream debugger registry on every exit.
func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		get_tree().root.get_node("BeehaveGlobalDebugger").unregister_tree(self)
		blackboard.erase_value("controller")
	super._exit_tree()
