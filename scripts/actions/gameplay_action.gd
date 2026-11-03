class_name GameplayAction extends Node
## 道具和技能共用的即时动作场景。调用者负责持有权与输入去重。

## 使用成功后按列表顺序执行的效果。可拖入效果资源，或在检查器内创建具体效果。
@export var effects: Array[GameplayActionEffect] = []

@onready var _chart: StateChart = $StateChart
@onready var _available: AtomicState = $StateChart/Phases/Available
@onready var _applying: AtomicState = $StateChart/Phases/Applying


func try_use(user: PlayerActor, tick: int) -> bool:
	if not is_instance_valid(user) or not is_node_ready() or not _available.active:
		return false
	if effects.is_empty() or effects.has(null):
		return false
	_chart.send_event(&"use")
	if not _applying.active:
		return false
	for effect in effects:
		effect.apply(user, tick)
	_chart.send_event(&"finished")
	return true
