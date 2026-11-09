extends Node
## Only room discovery/allocation uses HTTP; gameplay keeps the ENet transport.
var endpoint := "http://127.0.0.1:8080"
signal queue_updated(position: int)
var _create_generation := 0
var _creating := false
var _queue_token := ""

func _ready() -> void:
	var config := ConfigFile.new()
	var path := "res://resources/online.cfg"
	if not OS.has_feature("editor"):
		var external := OS.get_executable_path().get_base_dir().path_join("online.cfg")
		if FileAccess.file_exists(external):
			path = external
	if config.load(path) == OK:
		endpoint = str(config.get_value("lobby", "url", endpoint)).trim_suffix("/")
	if not OS.get_environment("COLGAME_LOBBY_URL").is_empty():
		endpoint = OS.get_environment("COLGAME_LOBBY_URL").trim_suffix("/")
	# The editor plugin overrides only source-run clients, never exported players.
	if OS.has_feature("editor"):
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--editor-lobby-url="):
				endpoint = argument.trim_prefix("--editor-lobby-url=").trim_suffix("/")

func fetch_rooms() -> Dictionary:
	return await _request("/rooms", HTTPClient.METHOD_GET, {})

func create_room(display_name: String, title: String) -> Dictionary:
	if _creating:
		return {"error": "正在排队，请等待或取消后重试。"}
	_creating = true
	_create_generation += 1
	var generation := _create_generation
	var response := await _request("/queue", HTTPClient.METHOD_POST, {"name": display_name, "title": title, "build": Session.BUILD})
	var token := str(response.get("queue_token", ""))
	if generation != _create_generation:
		if not token.is_empty():
			await _request("/queue/cancel", HTTPClient.METHOD_POST, {"queue_token": token})
		return {"cancelled": true}
	_queue_token = token
	while response.has("queue_token") and not response.has("error"):
		queue_updated.emit(int(response.get("position", 1)))
		response = await _request("/queue/poll", HTTPClient.METHOD_POST, {"queue_token": token})
		if generation != _create_generation:
			return {"cancelled": true}
		if response.has("queue_token"):
			await get_tree().create_timer(2.0).timeout
			if generation != _create_generation:
				return {"cancelled": true}
	_creating = false
	_queue_token = ""
	if response.has("error") and not token.is_empty():
		await _request("/queue/cancel", HTTPClient.METHOD_POST, {"queue_token": token})
	if generation != _create_generation:
		return {"cancelled": true}
	return response

func cancel_create() -> void:
	_create_generation += 1
	_creating = false
	var token := _queue_token
	_queue_token = ""
	if not token.is_empty():
		await _request("/queue/cancel", HTTPClient.METHOD_POST, {"queue_token": token})

func join_room(display_name: String, code: String) -> Dictionary:
	code = code.strip_edges().to_upper()
	if code.length() != 6:
		return {"error": "请输入 6 位房间码。"}
	for character in code:
		if not character in "ABCDEFGHJKLMNPQRSTUVWXYZ23456789":
			return {"error": "房间码由 6 位字母和数字组成。"}
	return await _request("/join/" + code, HTTPClient.METHOD_POST, {"name": display_name, "build": Session.BUILD})

func _request(path: String, method: HTTPClient.Method, data: Dictionary) -> Dictionary:
	var request := HTTPRequest.new()
	request.timeout = 15.0
	request.body_size_limit = 65536
	add_child(request)
	var error := request.request(endpoint + path, ["Content-Type: application/json"], method, JSON.stringify(data) if method != HTTPClient.METHOD_GET else "")
	if error != OK:
		request.queue_free()
		return {"error": "暂时无法连接演示大厅，请稍后重试。"}
	var response: Array = await request.request_completed
	request.queue_free()
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return {"error": "演示大厅连接超时或不可用，请确认托管端已启动。"}
	var value = JSON.parse_string((response[3] as PackedByteArray).get_string_from_utf8())
	if not value is Dictionary:
		return {"error": "演示大厅返回了无法识别的数据。"}
	if int(response[1]) != 200 and not value.has("error"):
		return {"error": "演示大厅暂不可用，请稍后重试。"}
	return value
