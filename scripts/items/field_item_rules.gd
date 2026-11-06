class_name FieldItemRules extends Resource
## 道具共用一格携带栏。距离使用世界单位，时间使用 60 Hz 模拟步。
enum Kind { EMPTY, CAN, BELL }
const WAVE_RANGE := 384.0
const WAVE_SPEED := 576.0
const WAVE_BOUNCES := 3

@export_category("道具参数")
@export_group("投放与拾取")
## 每名参赛者对应的初始地面道具数。默认 2，两种道具交替分配至随机可达位置；受场地净空限制时实际投放数可能较少。
@export_range(1, 6) var drops_per_player := 2
## 自动拾取距离。单位：世界单位，32 = 1 米。默认 28，即 0.875 米；空手且位于地面时生效，角色与道具之间须有通路。
@export_range(12.0, 64.0) var pickup_reach := 28.0
@export_group("观战空投")
## 成功投放后每人的冷却时间，单位为秒。切换机位沿用同一冷却。
@export_range(1.0, 60.0, 0.5) var supply_cooldown := 12.0
## 落点在所选位置周围的最大随机偏移，单位为世界单位。32 世界单位为 1 米。
@export_range(0, 96, 1) var supply_scatter := 32.0
## 从投放到可拾取的时间，单位为秒。
@export_range(0.1, 3.0, 0.1) var supply_flight := 0.6
@export_group("使用准备")
## 使用准备时间步。60 步 = 1 秒。默认 18，即 0.3 秒；准备期间可瞄准，不能主动移动或冲撞，完成时仍存活才部署。
@export_range(1, 180) var prepare_ticks := 18
@export_group("响饵罐")
## 初投速度。单位：世界单位/秒。默认 256，即 8 米/秒；与滚动减速度共同决定无障碍时的滚动距离。
@export_range(1.0, 1024.0) var throw_speed := 256.0
## 冲撞击飞速度。单位：世界单位/秒。默认 384，即 12 米/秒；主动冲撞命中时沿冲撞方向重新运动，同一次冲撞只击飞一次。
@export_range(1.0, 1024.0) var kick_speed := 384.0
## 滚动减速度。单位：世界单位/秒²。默认 128，即 4 米/秒²；速度线性减至 0 后开始计算停后发声时间。
@export_range(1.0, 1024.0) var deceleration := 128.0
## 反弹保速比例。范围 0～1，默认 0.8，即保留撞墙时速度的 80%；0 表示碰墙即停，1 表示反弹时不损失速度。
@export_range(0.0, 1.0) var bounce_retention := 0.8
## 罐体半径。单位：世界单位。默认 6.4，即 0.2 米；用于碰墙、冲撞和探路铃的真实轮廓探测。
@export_range(1.0, 12.0) var can_radius := 6.4
## 停后发声时间步。60 步 = 1 秒。默认 120，即 2 秒；到期移除罐体，再次击飞后从下一次停止时重新计时。
@export_range(1, 600) var tail_ticks := 120
## 假脚步间隔时间步。60 步 = 1 秒。默认 48，即 0.8 秒；部署时立即发声，后续按此间隔发声，再次击飞不重置节拍。
@export_range(1, 600) var can_interval := 48
@export_group("探路铃")
## 铃的寿命时间步。60 步 = 1 秒。默认 1200，即 20 秒；从部署完成起计时，冲撞或怪物攻击可提前摧毁。铃声间隔读取 GameRules 的「玩家脚步发波间隔」。
@export_range(1, 3600) var bell_lifetime := 1200
## 轮廓显示时间步。60 步 = 1 秒。默认 45，即 0.75 秒；从声波接触目标起计时，显示接触位置的快照，迟到接收者只显示剩余时间。
@export_range(1, 120) var bell_hold := 45
## 铃体半径。单位：世界单位。默认 8，即 0.25 米；用于冲撞命中和声波探测。
@export_range(1.0, 12.0) var bell_radius := 8.0

static func label(kind: int) -> String:
	return ["空", "响饵罐", "探路铃"][kind]
