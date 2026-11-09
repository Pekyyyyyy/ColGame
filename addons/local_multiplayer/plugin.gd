@tool
extends EditorPlugin
## Clients remain native editor run instances, with their own debugger sessions.
const PORT := 18082
const URL := "http://127.0.0.1:18082"
var _button: Button
var _pid := -1
var _ready_to_play := false
var _runtime := ""

func _enter_tree() -> void:
	_button = Button.new()
	_button.text = "启动本地大厅"
	_button.tooltip_text = "源码联机调试：启动后，在调试菜单设置运行实例数，再按 F5。需要 Python 3.10+。"
	_button.pressed.connect(_toggle)
	add_control_to_container(CONTAINER_TOOLBAR, _button)

func _exit_tree() -> void:
	_stop()
	remove_control_from_container(CONTAINER_TOOLBAR, _button)
	_button.queue_free()

func _toggle() -> void:
	if _pid > 0:
		_stop()
		return
	var output: Array = []
	if OS.execute("python", PackedStringArray(["-c", "import sys; sys.exit(0 if sys.version_info >= (3,10) else 1)"]), output, true, false) != 0:
		push_error("本地大厅需要 PATH 中可用的 Python 3.10+。安装后请重新打开编辑器。")
		return
	var probe := TCPServer.new()
	if probe.listen(PORT, "127.0.0.1") != OK:
		push_error("本地调试端口 18082 已被占用。请先关闭另一个编辑器的调试大厅。")
		return
	probe.stop()
	_runtime = ProjectSettings.globalize_path("res://build/editor-online-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_runtime)
	var config := {
		"server_exe": OS.get_executable_path(),
		"project_path": ProjectSettings.globalize_path("res://"),
		"runtime": _runtime,
		"bind": "127.0.0.1", "public_host": "127.0.0.1",
		"http_port": PORT, "first_port": 24940, "max_rooms": 4,
		"empty_timeout": 60
	}
	var config_path := _runtime.path_join("lobby.json")
	var file := FileAccess.open(config_path, FileAccess.WRITE)
	if file == null:
		push_error("无法写入本地调试配置。")
		return
	file.store_string(JSON.stringify(config))
	file.close()
	_pid = OS.create_process("python", PackedStringArray([
		ProjectSettings.globalize_path("res://server/editor_lobby.py"),
		"--config", config_path, "--editor-pid", str(OS.get_process_id())
	]), false)
	if _pid <= 0:
		push_error("本地大厅进程启动失败。")
		return
	_button.text = "大厅启动中…"
	_button.disabled = true
	var request := HTTPRequest.new()
	request.timeout = 0.5
	add_child(request)
	for attempt in range(30):
		if not OS.is_process_running(_pid):
			break
		if request.request(URL + "/health") == OK:
			var response: Array = await request.request_completed
			if response[0] == HTTPRequest.RESULT_SUCCESS and response[1] == 200:
				_ready_to_play = true
				break
		await get_tree().create_timer(0.1).timeout
	request.queue_free()
	_button.disabled = false
	if _ready_to_play:
		_button.text = "停止本地大厅"
		print("本地大厅已就绪。调试 → 自定义运行实例：启用多实例并设置 2–4 个，然后按 F5。日志：", _runtime)
	else:
		push_error("本地大厅未就绪，请查看 %s/lobby.log" % _runtime)
		_stop()

func _stop() -> void:
	if _pid > 0:
		var file := FileAccess.open(_runtime.path_join("stop"), FileAccess.WRITE)
		if file:
			file.store_string("stop")
	_pid = -1
	_ready_to_play = false
	if is_instance_valid(_button):
		_button.text = "启动本地大厅"

func _run_scene(_scene: String, args: PackedStringArray) -> PackedStringArray:
	if _ready_to_play and _pid > 0 and OS.is_process_running(_pid):
		if not args.has("--"):
			args.append("--")
		args.append("--editor-lobby-url=" + URL)
	return args
