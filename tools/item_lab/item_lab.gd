extends Control

signal suite_finished(passed: bool)
signal initialized
const Trial = preload("res://tools/item_lab/trial.gd")
## 运行时使用规则的副本。此处可以替换为策划的实验配置。
@export var rules: GameRules = preload("res://resources/default_rules.tres")
## 两个出生点依次对应操作者、靶标。试验场使用平地与静态障碍。
@export var layout: ArenaLayout = preload("res://tools/item_lab/lane.tres")
## 每项继承 trial.gd，提供道具种类、操作序列和观察项。
@export var scenarios: Array[Script] = [preload("res://tools/item_lab/can_trial.gd"), preload("res://tools/item_lab/bell_trial.gd")]
enum Mode { FREE, REPLAY, SUITE }
const MINT := Color("#83edc7")
const GOLD := Color("#ffd393")
const ERROR := Color("#ff9c93")
const MUTED := Color("#a1bbb9")
@onready var sim = %Simulation
@onready var board = %Map
var mode := Mode.FREE
var index := 0
var paused := false
var ready_to_step := false
var settle := 0
var single_step := false
var pending_case := -1
var suite_results: Array[String] = []
var suite_ok := true
var rows: Array[Label] = []
var tones := {}

func _ready() -> void:
	board.sim = sim
	if scenarios.is_empty() or scenarios.any(func(s): return s == null or not s.can_instantiate() or not s.new() is Trial):
		%Brief.text = "未找到可运行的用例，请检查场景的「测试用例」列表。"
		set_physics_process(false)
		return
	if layout == null or not layout.validation_error(2).is_empty() or rules == null or rules.item_rules == null:
		%Brief.text = "请配置有效的玩法规则和至少两个场内出生点。"
		set_physics_process(false)
		return
	for scenario in scenarios:
		%Selector.add_item(FieldItemRules.label(scenario.new().kind))
	%Selector.item_selected.connect(func(i): start_case(i, Mode.FREE))
	%Reset.pressed.connect(func(): start_case(index, Mode.FREE))
	%Replay.pressed.connect(func(): start_case(index, Mode.REPLAY))
	%Suite.pressed.connect(start_suite)
	%Pause.pressed.connect(func(): paused = not paused; _refresh())
	%Step.pressed.connect(func(): paused = true; single_step = true; _refresh())
	%Use.pressed.connect(command.bind("use"))
	%Drop.pressed.connect(command.bind("drop"))
	%Dash.pressed.connect(command.bind("dash"))
	sim.item_sound.connect(_audition)
	%Audition.toggled.connect(func(on: bool): if not on: %SourceSound.stop())
	start_case(0, Mode.FREE)

func _audition(kind: String) -> void:
	if mode == Mode.SUITE or not %Audition.button_pressed:
		return
	var tone := "step" if kind in ["can_step", "item_use"] else kind
	if not tones.has(tone):
		tones[tone] = LocalPerception.make_tone(tone)
	%SourceSound.stream = tones[tone]
	%SourceSound.play()

func start_suite() -> void:
	suite_results.clear()
	suite_ok = true
	start_case(0, Mode.SUITE)

func start_case(i: int, next_mode: Mode) -> void:
	%SourceSound.stop()
	pending_case = -1
	index = i
	mode = next_mode
	paused = false
	single_step = false
	ready_to_step = false
	settle = 2
	%Selector.select(i)
	sim.reset(rules, layout, scenarios[i])
	for row in rows:
		%Checks.remove_child(row)
		row.queue_free()
	rows.clear()
	for caption in sim.trial.checklist:
		var row := Label.new()
		row.add_theme_font_size_override("font_size", 15)
		rows.append(row)
		%Checks.add_child(row)
	%Brief.text = sim.trial.brief
	%RunTitle.text = FieldItemRules.label(sim.trial.kind)
	_refresh()

func _physics_process(_delta: float) -> void:
	if pending_case >= 0:
		start_case(pending_case, Mode.SUITE)
	if settle > 0:
		settle -= 1
		if settle == 0:
			ready_to_step = true
			initialized.emit()
		return
	if not ready_to_step or (paused and not single_step) or (mode != Mode.FREE and sim.trial.done):
		return
	var count := 32 if mode == Mode.SUITE and not single_step else 1
	single_step = false
	for _n in count:
		if mode == Mode.FREE:
			_read_controls()
		sim.step(mode != Mode.FREE)
		if mode != Mode.FREE and sim.trial.done:
			_finish_case()
			break
	if mode != Mode.FREE or sim.tick % 6 == 0 or paused:
		_refresh()
	board.queue_redraw()

func _read_controls() -> void:
	var movement := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	movement.x += int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A))
	movement.y += int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	sim.player.command.movement = movement.limit_length(1)
	if Rect2(Vector2.ZERO, board.size).has_point(board.get_local_mouse_position()):
		var aim: Vector2 = sim.player.direct_state.transform.origin.direction_to(board.mouse_world())
		if not aim.is_zero_approx():
			sim.player.command.aim = aim

func _finish_case() -> void:
	if mode != Mode.SUITE:
		return
	var passed: bool = sim.trial.success()
	suite_ok = suite_ok and passed
	var total: int = rows.size()
	var n := 0
	for i in total:
		if sim.trial.passed(i):
			n += 1
		else:
			print("ITEM LAB mismatch: %s / %s (%s)" % [%RunTitle.text, sim.trial.checklist[i], sim.trial.failures.get(i, "未观察到")])
	suite_results.append("%s   %d / %d" % [%RunTitle.text, n, total])
	print("ITEM LAB %s: %s, tick=%d" % ["PASS" if passed else "FAIL", suite_results[-1], sim.tick])
	if index + 1 < scenarios.size():
		pending_case = index + 1
	else:
		_refresh()
		suite_finished.emit(suite_ok)

func command(action: String) -> void:
	if mode != Mode.FREE or not ready_to_step:
		return
	match action:
		"use": sim.player.command.interact_sequence += 1
		"drop": sim.player.command.drop_sequence += 1
		"dash": sim.player.command.dash_sequence += 1

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_E: command("use")
			KEY_G: command("drop")
			KEY_SPACE: command("dash")

func _refresh() -> void:
	var t = sim.trial
	var active := mode != Mode.FREE
	var finished: bool = active and t.done
	var status := "自由试玩" if not active else ("批量复测" if mode == Mode.SUITE else "复现中")
	if finished:
		status = "复测通过" if t.success() else "复测失败"
	elif paused:
		status = "已暂停"
	%Status.text = status
	%Status.modulate = (MINT if t.success() else ERROR) if finished else GOLD if paused else MINT
	%Clock.text = "%06d  /  %.2f s" % [sim.tick, sim.tick / 60.0]
	%Pause.text = "继续" if paused else "暂停"
	%Pause.disabled = finished
	%Step.disabled = finished
	for btn in [%Use, %Drop, %Dash]:
		btn.disabled = active
	%Slot.text = FieldItemRules.label(sim.player.held_item)
	var item: Dictionary = sim.device()
	if sim.player.item_until >= 0:
		%Device.text = "准备中"
	elif item.is_empty():
		%Device.text = "待部署" if sim.tracked_path.is_empty() else "已移除"
	else:
		%Device.text = "滚动" if item.velocity != Vector2.ZERO else "静止"
	%Speed.text = "—" if item.is_empty() else "%.1f m/s" % (item.velocity.length() / 32.0)
	%Notes.text = "\n".join(sim.log_lines.slice(0, 2)) if not sim.log_lines.is_empty() else "等待道具事件…"
	for i in rows.size():
		var ok: bool = t.passed(i)
		var fail: bool = t.failures.has(i) or (finished and not ok)
		rows[i].text = "%s   %s%s" % ["×" if fail else "✓" if ok else "·", t.checklist[i], "   #%d" % t.evidence[i] if ok else ""]
		rows[i].modulate = ERROR if fail else MINT if ok else MUTED
		rows[i].tooltip_text = t.failures.get(i, "本轮未观察到" if fail else "")
	%Summary.text = "  ·  ".join(suite_results) if not suite_results.is_empty() else "尚无批量结果"
	%Summary.modulate = MINT if suite_ok and not suite_results.is_empty() else ERROR if not suite_ok else MUTED
	board.queue_redraw()
