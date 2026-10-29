extends "res://addons/netfox.extras/network-simulator.gd"
## Test-only extension of netfox's UDP proxy. Queue timestamps add bounded
## jitter in the proxy thread; transport and loss remain upstream netfox code.
var jitter_ms := 0
var _jitter_rng := RandomNumberGenerator.new()

func _read_client_to_server_packets(current_time: int) -> void:
	var first := _client_to_server_queue.size()
	super._read_client_to_server_packets(current_time)
	for index in range(first, _client_to_server_queue.size()):
		_client_to_server_queue[index].queued_at += _jitter_rng.randi_range(-jitter_ms, jitter_ms)

func _read_server_to_client_packets(current_time: int) -> void:
	var first := _server_to_client_queue.size()
	super._read_server_to_client_packets(current_time)
	for index in range(first, _server_to_client_queue.size()):
		_server_to_client_queue[index].queued_at += _jitter_rng.randi_range(-jitter_ms, jitter_ms)
