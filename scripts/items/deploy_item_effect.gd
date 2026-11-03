class_name DeployItemEffect extends GameplayActionEffect
## 使用准备结束时，向当前对局投放指定道具。
@export_enum("响饵罐:1", "探路铃:2") var kind: int = FieldItemRules.Kind.CAN

func apply(user: PlayerActor, tick: int) -> void:
	user.get_parent().world.items.deploy(user, kind, tick)
