extends RollbackSynchronizer
class_name SpaceRollbackSynchronizer
## netfox's default confirmation is per object. All bodies here share contacts,
## so authoritative transmission waits for the input watermark of the space.
## Uses the pinned netfox composite API; covered by the multiprocess probes.

func _init() -> void:
	diff_ack_interval = 6

func snapshot_at(tick: int) -> Dictionary:
	return _states.get_history(tick).as_dictionary().duplicate(true)

func restore_snapshot(data: Dictionary) -> void:
	_PropertySnapshot.from_dictionary(data).apply(_property_cache)

func _notify_resim() -> void:
	if input_properties.is_empty():
		# Environment objects have no input stream. The default earliest-input
		# watermark never advances for them and would replay from creation forever.
		NetworkRollback.notify_resimulation_start(_history_transmitter.get_latest_state_tick())
	else:
		super._notify_resim()

func _on_record_tick(tick: int) -> void:
	if root.is_multiplayer_authority():
		var predicted := false
		for actor in root.get_parent().actors:
			if not NetworkRollback.has_input_for_tick(actor, tick - 1):
				predicted = true
				break
		_history_transmitter.set_predicted_tick(predicted)
		if predicted and input_properties.is_empty():
			# netfox transmits inputless state even when marked predicted. Keep
			# local history, but confirm it only with the shared player watermark.
			_history_recorder.record_state(tick)
			return
	super._on_record_tick(tick)
