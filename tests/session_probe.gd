extends "res://tests/app_probe.gd"

var mode := "client-leaves"
var was_playing := false
var saved := false

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="): mode = arg.get_slice("=", 1)
	super._ready()

func _begin_round(tick: int) -> void:
	super._begin_round(tick)
	was_playing = true
	if (mode == "host-leaves" and probe_index == 0) or (mode == "client-leaves" and probe_index == 1):
		await get_tree().create_timer(6.0).timeout
		Session.leave()

func _result(_data: Dictionary) -> void:
	pass

func _room_changed(snapshot: Dictionary) -> void:
	if not was_playing:
		super._room_changed(snapshot)
		return
	if snapshot.phase == "menu" or (mode == "client-leaves" and probe_index == 0 and snapshot.phase == "lobby"):
		_save.call_deferred()

func _save() -> void:
	if saved: return
	saved = true
	await get_tree().process_frame
	if is_instance_valid(game):
		_fail("match survived disconnect")
		return
	var file := FileAccess.open("res://build/session-%d.json" % probe_index, FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed": true, "mode": mode, "phase": Session.phase}))
	file.close()
	Session.leave()
	get_tree().quit()
