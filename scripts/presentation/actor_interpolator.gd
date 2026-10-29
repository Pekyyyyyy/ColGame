extends TickInterpolator
## Actors configure all properties before insertion. Initialize immediately so
## leaving during loading cannot race netfox's deferred signal connection.

func _enter_tree() -> void:
	if Engine.is_editor_hint():
		return
	process_settings()
	_connect_signals()
	if record_first_state:
		teleport()
