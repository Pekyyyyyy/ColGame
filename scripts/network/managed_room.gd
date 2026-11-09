extends Node
## Local-only bridge between the supervisor and one dedicated process.
var directory := ""
var used: Dictionary = {}

func configure(path: String) -> bool:
	var config = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not config is Dictionary or not config.get("directory", "") is String:
		return false
	directory = config.get("directory", "")
	if directory.is_empty() or not DirAccess.dir_exists_absolute(directory):
		return false
	Session.room_code = str(config.get("code", ""))
	Session.admission_check = admit
	Session.awaiting_creator = true
	Session.changed.connect(func(_snapshot): publish())
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.timeout.connect(publish)
	add_child(timer)
	timer.start()
	return true

func admit(ticket: String, display_name: String) -> bool:
	if ticket.is_empty() or used.has(ticket):
		return false
	var tickets = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("tickets.json")))
	if not tickets is Dictionary:
		return false
	var entry: Dictionary = tickets.get(ticket, {})
	if entry.get("name", "") != display_name or float(entry.get("expires", 0)) < Time.get_unix_time_from_system():
		return false
	used[ticket] = float(entry.expires)
	if entry.get("creator", false):
		Session.awaiting_creator = false
	return true

func publish() -> void:
	if not multiplayer.is_server():
		return
	var now := Time.get_unix_time_from_system()
	if Session.awaiting_creator and Session.human_count() > 0:
		var tickets = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("tickets.json")))
		if tickets is Dictionary:
			var creator_pending := false
			for entry in tickets.values():
				creator_pending = creator_pending or (entry.get("creator", false) and float(entry.get("expires", 0)) > now)
			if not creator_pending:
				Session.awaiting_creator = false
				for id in Session.ordered_ids(Session.roster):
					if id > 1:
						Session.room_owner_id = id
						Session.roster[id].ready = true
						break
				Session._publish()
	for ticket in used.keys():
		if used[ticket] < now:
			used.erase(ticket)
	var data := {"updated": now, "phase": Session.phase, "occupied": Session.roster.size(),
		"humans": Session.human_count(), "build": Session.BUILD, "used_tickets": used.keys()}
	var temporary := directory.path_join("status.tmp")
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data))
	file.close()
	DirAccess.rename_absolute(temporary, directory.path_join("status.json"))
