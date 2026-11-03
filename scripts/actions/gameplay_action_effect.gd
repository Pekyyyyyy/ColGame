@abstract
class_name GameplayActionEffect extends Resource
## 可复用的即时效果。资源只保存配置，运行状态由角色或世界的回滚快照持有。

## 在一次使用事件内同步结算。tick 是正在模拟或重放的对局步。
@abstract func apply(user: PlayerActor, tick: int) -> void
