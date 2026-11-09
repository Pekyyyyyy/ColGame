extends RollbackSynchronizer
class_name SpaceRollbackSynchronizer
## netfox's default confirmation is per object. All bodies here share contacts,
## so authoritative transmission waits for the input watermark of the space.
## Uses the pinned netfox composite API; covered by the multiprocess probes.

var _confirmed_send_tick := -1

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
	elif not root.is_multiplayer_authority() and _get_owned_input_props().is_empty():
		# Late relayed input cannot invalidate an already authoritative snapshot.
		# Replaying before it needlessly expands the shared physics rollback range.
		NetworkRollback.notify_resimulation_start(maxi(
			_history_transmitter.get_earliest_input_tick(),
			_history_transmitter.get_latest_state_tick()))
	else:
		super._notify_resim()

func _on_record_tick(tick: int) -> void:
	_history_recorder.record_state(tick)
	if root.is_multiplayer_authority():
		var predicted := false
		for actor in root.get_parent().actors:
			if not NetworkRollback.has_input_for_tick(actor, tick - 1):
				predicted = true
				break
		if not predicted:
			_confirmed_send_tick = tick

func _after_rollback_loop() -> void:
	# Keep every simulated tick locally, but send only the newest confirmed
	# snapshot once per loop. Sending each replay floods high-latency links.
	# Encoders read the recorded tick, not the current predicted scene state.
	if _confirmed_send_tick >= 0:
		# An ACK can still be in our history while its reference expires at the
		# receiver during transit. Reserve half the window for network delay;
		# clearing an old ACK makes the pinned transmitter send a full snapshot.
		var oldest_reference := NetworkTime.tick - maxi(1, floori(NetworkRollback.history_limit * 0.5))
		for peer in _history_transmitter._ackd_state.keys():
			if _history_transmitter._ackd_state[peer] < oldest_reference:
				_history_transmitter._ackd_state.erase(peer)
		_history_transmitter.set_predicted_tick(false)
		_history_transmitter.transmit_state(_confirmed_send_tick)
		_confirmed_send_tick = -1
	super._after_rollback_loop()
