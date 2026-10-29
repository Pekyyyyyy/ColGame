extends RollbackSynchronizer
class_name SpaceRollbackSynchronizer
## netfox's default confirmation is per object. All bodies here share contacts,
## so authoritative transmission waits for the input watermark of the space.
## Uses the pinned netfox composite API; covered by the multiprocess probes.

func _on_record_tick(tick: int) -> void:
	if root.is_multiplayer_authority():
		var predicted := false
		for actor in root.get_parent().actors:
			if not NetworkRollback.has_input_for_tick(actor, tick - 1):
				predicted = true
				break
		_history_transmitter.set_predicted_tick(predicted)
	super._on_record_tick(tick)
