extends Node
class_name SceneAudio
## Client-only scene music and UI feedback. Gains are authored, never exposed as room settings.

const MENU := preload("res://assets/audio/menu.ogg") # Grand_Project - funky_30sec
const BATTLE := preload("res://assets/audio/battle.ogg") # Darren_Hirst - Magic forest
const VICTORY := preload("res://assets/audio/victory.ogg")
const DEFEAT := preload("res://assets/audio/defeat.ogg")
const BUTTON := preload("res://assets/audio/button.ogg")
const MENU_DB := -4.0
const BATTLE_DB := -10.0
const MUSIC_FADE := 1.0
const RESULT_FADE := 0.35

var menu: AudioStreamPlayer
var battle: AudioStreamPlayer
var result: AudioStreamPlayer
var button: AudioStreamPlayer
var _ui: ColGameUI
var _mode := ""
var _result_played := false
var _last_button_msec := -100
var _fades: Dictionary = {}


func initialize(ui: ColGameUI) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ui = ui
	menu = _player("MenuMusic", MENU, &"Music", true)
	battle = _player("BattleMusic", BATTLE, &"Music", true)
	result = _player("ResultSound", VICTORY, &"Results")
	button = _player("ButtonSound", BUTTON, &"Interface")
	button.volume_db = 0.0
	result.finished.connect(_result_finished)
	ui.page_changed.connect(_page_changed)
	ui.result_presented.connect(_present_result)
	get_tree().node_added.connect(_watch_button)
	_watch_existing(ui)
	_page_changed(ui.page)


func _player(label: String, stream: AudioStream, bus: StringName, looping := false) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = label
	player.bus = bus
	player.stream = stream.duplicate()
	(player.stream as AudioStreamOggVorbis).loop = looping
	player.volume_linear = 0.0
	add_child(player)
	return player


func _page_changed(page: String) -> void:
	var mode := "battle" if page == "playing" else "result" if page == "result" else "menu"
	if mode == _mode:
		return
	_mode = mode
	if mode != "result":
		_result_played = false
		_fade_to(result, 0.0, 0.18)
	_fade_to(menu, db_to_linear(MENU_DB) if mode == "menu" else 0.0, RESULT_FADE if mode == "result" else MUSIC_FADE)
	_fade_to(battle, db_to_linear(BATTLE_DB) if mode == "battle" else 0.0, RESULT_FADE if mode == "result" else MUSIC_FADE)


func _present_result(won: bool) -> void:
	if _mode != "result" or _result_played:
		return
	_result_played = true
	_cancel_fade(result)
	result.stop()
	result.stream = VICTORY if won else DEFEAT
	result.volume_linear = 0.0
	_fade_to(result, 1.0, 0.025)


func _result_finished() -> void:
	if _mode == "result":
		_fade_to(menu, db_to_linear(MENU_DB), MUSIC_FADE)


func _fade_to(player: AudioStreamPlayer, gain: float, duration: float) -> void:
	_cancel_fade(player)
	if gain > 0.0 and not player.playing:
		player.play()
	elif gain == 0.0 and not player.playing:
		return
	var fade := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fades[player] = fade
	fade.tween_property(player, "volume_linear", gain, duration)
	if gain == 0.0:
		fade.tween_callback(player.stop)


func _cancel_fade(player: AudioStreamPlayer) -> void:
	var fade: Tween = _fades.get(player)
	if fade and fade.is_valid():
		fade.kill()
	_fades.erase(player)


func _watch_existing(node: Node) -> void:
	_watch_button(node)
	for child in node.get_children():
		_watch_existing(child)


func _watch_button(node: Node) -> void:
	if node is BaseButton and _ui.is_ancestor_of(node) and not node.pressed.is_connected(_play_button):
		node.pressed.connect(_play_button)


func _play_button() -> void:
	# Covers mouse, keyboard and toggle buttons, without hover/rebuild chatter.
	var now := Time.get_ticks_msec()
	if now - _last_button_msec < 60:
		return
	_last_button_msec = now
	button.play()
