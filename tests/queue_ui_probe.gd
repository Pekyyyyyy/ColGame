extends "res://scripts/main.gd"
var age := 0.0
var tokens: Array[String] = []

func _ready() -> void:
	super._ready()
	for index in 4:
		var entry: Dictionary = await OnlineLobby._request("/queue", HTTPClient.METHOD_POST, {"name": "Queue Fixture", "title": "Queue capacity test", "build": Session.BUILD})
		assert(entry.has("queue_token"), str(entry))
		tokens.append(str(entry.queue_token))
		var allocation: Dictionary = await OnlineLobby._request("/queue/poll", HTTPClient.METHOD_POST, {"queue_token": tokens.back()})
		assert(allocation.has("ticket"), str(allocation))
	ui.show_setup()
	var form = ui.connection_setup
	form.player_name = "Queue UI"
	form._submit()
	while form.queue_label.text.is_empty():
		await get_tree().process_frame
	assert(form.busy and form.queue_cancel.visible)
	assert("1" in form.queue_label.text)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://build/queue-ui.png")
	form.queue_cancel_requested.emit()
	assert(not form.busy)
	await get_tree().create_timer(1.0).timeout
	form._submit()
	while form.queue_label.text.is_empty():
		await get_tree().process_frame
	await OnlineLobby._request("/queue/cancel", HTTPClient.METHOD_POST, {"queue_token": tokens.pop_front()})
	while Session.phase != "lobby":
		await get_tree().process_frame
	assert(Session.room_code.length() == 6)
	assert(Session.room_owner_id == multiplayer.get_unique_id())
	Session.leave()
	for token in tokens:
		await OnlineLobby._request("/queue/cancel", HTTPClient.METHOD_POST, {"queue_token": token})
	print("QUEUE UI PASS: four-room cap, queue position, cancel, retry, auto admission")
	get_tree().quit()

func _process(delta: float) -> void:
	age += delta
	if age > 55:
		push_error("Queue UI timeout phase=" + Session.phase)
		get_tree().quit(1)
