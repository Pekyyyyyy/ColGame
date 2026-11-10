extends "res://scripts/main.gd"
## Exercise real UI events, rapid transitions, client winner identity and the mixer.

var recording: AudioEffectRecord


func _ready() -> void:
	super._ready()
	recording = AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, recording)
	recording.set_recording_active(true)
	await _wait(1.15)
	assert(scene_audio.menu.playing and not scene_audio.battle.playing, "Menu has no music")
	var menu_position := scene_audio.menu.get_playback_position()
	ui.show_setup()
	await _wait(0.12)
	assert(scene_audio.menu.get_playback_position() > menu_position, "Setup restarted menu music")
	var room := {"phase": "lobby", "players": {42: {"name": "Client", "ready": true, "is_ai": false}, 1: {"name": "Host", "ready": true, "is_ai": false}}, "host": false, "offline": false, "local_id": 42, "settings": Session.DEFAULT_SETTINGS}
	ui.show_room(room)
	room.phase = "playing"
	ui.show_room(room)
	await _wait(0.35)
	assert(scene_audio.menu.playing and scene_audio.battle.playing, "Music cut instead of crossfading")
	ui.show_menu()
	await _wait(0.15)
	ui.show_room(room)
	await _wait(1.1)
	assert(not scene_audio.menu.playing and scene_audio.battle.playing, "Interrupted transition left two tracks playing")
	assert(is_equal_approx(scene_audio.battle.volume_db, SceneAudio.BATTLE_DB), "Battle gain did not settle")
	# Jump across the encoded loop boundary; playback must wrap without finishing.
	scene_audio.battle.seek(scene_audio.battle.stream.get_length() - 0.25)
	await _wait(0.6)
	assert(scene_audio.battle.playing and scene_audio.battle.get_playback_position() < 1.0, "Battle loop stopped or failed to wrap")
	ui.show_status({"dead": true, "station": 1, "station_count": 6})
	assert(scene_audio.battle.playing and not scene_audio.result.playing, "Elimination prematurely played the final defeat")
	var result_data := {"winner_id": 42, "scores": {42: 1, 1: 0}, "elapsed": 30.0, "deaths": {}}
	ui.show_result(result_data)
	await _wait(0.4)
	assert(scene_audio.result.stream == SceneAudio.VICTORY and scene_audio.result.playing, "Remote client did not hear its victory")
	assert(not scene_audio.battle.playing, "Battle track continued over the result")
	var result_position := scene_audio.result.get_playback_position()
	ui._change_result_page(0)
	ui.show_result(result_data)
	await _wait(0.12)
	assert(scene_audio.result.get_playback_position() > result_position, "Result refresh replayed the stinger")
	await _wait(2.5)
	assert(not scene_audio.result.playing and scene_audio.menu.playing, "Result did not return to background music")
	ui.show_room(room)
	await _wait(0.2)
	result_data.winner_id = 1
	ui.show_result(result_data)
	await _wait(0.2)
	assert(scene_audio.result.stream == SceneAudio.DEFEAT and scene_audio.result.playing, "Client heard host victory instead of defeat")
	ui.show_menu()
	await _wait(0.25)
	assert(not scene_audio.result.playing, "Result continued after leaving")
	await _check_buttons()
	# End-to-end menu loop and a burst of gameplay effects through the output limiter.
	await _wait(1.1)
	scene_audio.menu.seek(scene_audio.menu.stream.get_length() - 0.2)
	await _wait(0.5)
	assert(scene_audio.menu.playing and scene_audio.menu.get_playback_position() < 1.0, "Menu loop stopped")
	for index in 6:
		var voice := AudioStreamPlayer.new()
		voice.stream = CollisionFeedback.BODY_SOUNDS[index % 3]
		voice.bus = &"Gameplay"
		voice.volume_db = -10.0
		add_child(voice)
		voice.finished.connect(voice.queue_free)
		voice.play()
	await _wait(0.5)
	recording.set_recording_active(false)
	var captured := recording.get_recording()
	assert(captured != null and captured.data.size() > 44100, "No audio was mixed")
	assert(captured.save_to_wav("res://build/scene-audio.wav") == OK)
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	print("scene_audio_probe PASS: loops, crossfades, spectator, client results, buttons, mixed capture")
	get_tree().quit()


func _check_buttons() -> void:
	# The button is created after initialization, as are lobby drawers and result controls.
	var control := CheckButton.new()
	control.text = "Audio probe"
	ui.root.add_child(control)
	control.grab_focus()
	await _wait(0.1)
	var before := scene_audio._last_button_msec
	_accept()
	await _wait(0.1)
	assert(control.button_pressed and scene_audio._last_button_msec > before, "Keyboard toggle did not produce selection feedback")
	control.disabled = true
	before = scene_audio._last_button_msec
	_accept()
	await _wait(0.1)
	assert(scene_audio._last_button_msec == before, "Disabled button produced a sound")
	control.disabled = false
	control.pressed.emit()
	var first := scene_audio._last_button_msec
	control.pressed.emit()
	assert(scene_audio._last_button_msec == first, "Same-frame activations stacked clicks")
	control.queue_free()


func _accept() -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = &"ui_accept"
		event.pressed = pressed
		get_viewport().push_input(event)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
