extends Node2D
## Runs one host or client in an independent OS process. See tools/test-m0.ps1.

const BODY := preload("res://tests/network_probe_body.gd")
const INPUT := preload("res://tests/network_probe_input.gd")
var bodies: Array[Node] = []
var driver: ColGamePhysicsDriver
var start_tick: int = 0
var elapsed: float = 0.0
var ready_peers: int = 0
var result_path: String
var host_mode: bool = false
var reported: bool = false
var report_tick: int = 0
var confirmed_samples: Dictionary = {}
var completed_peers: Dictionary = {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	host_mode = args.has("--host")
	result_path = "res://build/m0-host.json" if host_mode else "res://build/m0-client.json"
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(24871, 1) if host_mode else peer.create_client("127.0.0.1", 24871)
	if error != OK:
		_finish({"passed": false, "error": error})
		return
	multiplayer.multiplayer_peer = peer
	if host_mode:
		multiplayer.peer_connected.connect(_connected)
		await NetworkTime.start()
	else:
		multiplayer.connected_to_server.connect(_client_connected)
		multiplayer.connection_failed.connect(func(): _finish({"passed": false, "error": "connect failed"}))


func _client_connected() -> void:
	await NetworkTime.start()
	_client_ready.rpc_id(1)


func _connected(_peer: int) -> void:
	pass


@rpc("any_peer", "reliable")
func _client_ready() -> void:
	if multiplayer.is_server():
		var ids := [1, multiplayer.get_remote_sender_id()]
		_build.rpc(ids, NetworkTime.tick + 90)


@rpc("authority", "call_local", "reliable")
func _build(ids: Array, tick: int) -> void:
	start_tick = tick
	driver = ColGamePhysicsDriver.new()
	driver.name = "PhysicsDriver"
	add_child(driver)
	# Install the space restoration hook before synchronizers' deferred hooks.
	for index in range(ids.size()):
		var body := BODY.new()
		body.name = "Player%d" % index
		body.position = Vector2(100 + index * 160, 100)
		body.gravity_scale = 0.0
		body.lock_rotation = true
		body.can_sleep = false
		body.linear_damp = 2.0
		var shape := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 20.0
		shape.shape = circle
		body.add_child(shape)
		var command := INPUT.new()
		command.name = "Input"
		command.slot = index
		command.start_tick = tick
		command.set_multiplayer_authority(int(ids[index]))
		body.command = command
		body.add_child(command)
		add_child(body)
		bodies.append(body)
	driver.initialize(self, bodies, tick)
	for body in bodies:
		var sync := RollbackSynchronizer.new()
		sync.name = "Rollback"
		sync.root = body
		sync.enable_prediction = true
		sync.enable_input_broadcast = true
		sync.state_properties = [":physics_state", ":applied_sequence", ":impulse_count"]
		sync.input_properties = ["Input:movement", "Input:impulse_sequence"]
		body.add_child(sync)
	NetworkTime.after_tick_loop.connect(_observe)


func _observe() -> void:
	if bodies.is_empty() or reported:
		return
	if NetworkTime.tick >= start_tick + 420:
		reported = true
		var states: Array = []
		var passed := true
		for body in bodies:
			var position_value: Vector2 = body.direct_state.transform.origin
			var velocity_value: Vector2 = body.direct_state.linear_velocity
			states.append({"position": [position_value.x, position_value.y], "velocity": [velocity_value.x, velocity_value.y], "impulses": body.impulse_count})
			passed = passed and body.impulse_count == 1 and position_value.is_finite()
		var data := {"passed": passed, "states": states, "steps": driver.step_count, "replays": driver.replay_count, "tick": NetworkTime.tick}
		_finish.call_deferred(data)


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > 18.0:
		_finish({"passed": false, "error": "timeout", "tick": NetworkTime.tick})


func _finish(data: Dictionary) -> void:
	print("M0_NETWORK ", JSON.stringify(data))
	var file := FileAccess.open(result_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	NetworkTime.stop()
	if is_instance_valid(driver):
		driver.shutdown()
	if not data.get("passed", false):
		get_tree().quit(1)
		return
	# Neither peer may close the connection while the other is one tick short
	# of sampling; both simulations must be stopped before transport teardown.
	_probe_done.rpc_id(1)

@rpc("any_peer", "call_local", "reliable")
func _probe_done() -> void:
	if not multiplayer.is_server(): return
	var sender := multiplayer.get_remote_sender_id()
	completed_peers[1 if sender == 0 else sender] = true
	if completed_peers.size() == 2:
		_quit_probe.rpc()

@rpc("authority", "call_local", "reliable")
func _quit_probe() -> void:
	await get_tree().create_timer(1.0 if host_mode else 0.25).timeout
	get_tree().quit()
