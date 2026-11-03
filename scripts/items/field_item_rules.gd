class_name FieldItemRules extends Resource
## 道具共用一格携带栏。距离使用世界单位，时间使用 60 Hz 模拟步。
enum Kind { EMPTY, CAN, BELL }
const WAVE_RANGE := 384.0
const WAVE_SPEED := 576.0
const WAVE_BOUNCES := 3

@export_group("使用")
## 地面站定准备时间。18 步为 0.3 秒。
@export_range(1, 180) var prepare_ticks := 18
## 每位参赛者对应的初始地面道具数，两种道具交替分配至随机位置。
@export_range(1, 6) var drops_per_player := 2
## 空手时自动拾取地面道具的距离。角色与道具之间须没有障碍。
@export_range(12.0, 64.0) var pickup_reach := 28.0
@export_group("响饵罐")
## 初投速度。256 世界单位/秒为 8 米/秒。
@export_range(1.0, 1024.0) var throw_speed := 256.0
## 主动冲撞重新击飞的速度。
@export_range(1.0, 1024.0) var kick_speed := 384.0
## 线性滚动减速度。128 世界单位/秒² 为 4 米/秒²。
@export_range(1.0, 1024.0) var deceleration := 128.0
## 反弹后保留的速度比例。
@export_range(0.0, 1.0) var bounce_retention := 0.8
## 罐体碰撞和探测半径。6.4 世界单位为 0.2 米。
@export_range(1.0, 12.0) var can_radius := 6.4
## 停下后继续发声的时间。
@export_range(1, 600) var tail_ticks := 120
## 假脚步间隔。再次击飞不重置节拍。
@export_range(1, 600) var can_interval := 48
@export_group("探路铃")
## 完成放置后存在的时间。
@export_range(1, 3600) var bell_lifetime := 1200
## 轮廓从声波接触目标时开始显示的时间。
@export_range(1, 120) var bell_hold := 45
## 铃体冲撞与探测半径。
@export_range(1.0, 12.0) var bell_radius := 8.0

static func label(kind: int) -> String:
	return ["空", "响饵罐", "探路铃"][kind]
