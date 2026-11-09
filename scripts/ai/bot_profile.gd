extends Resource
class_name BotProfile
## Distances use world units (32 = 1 metre); durations ending in ticks use 60 Hz.
enum Difficulty { EASY, STANDARD, HARD }
enum Style { AUTO, PURSUIT, INTERCEPT, FLANK, KITE }
@export_category("陪练配置")
@export_group("难度与决策")
## 陪练难度。默认标准；影响反应延迟、瞄准转速、出手概率和预测。简单档不进行位置预测。
@export var difficulty: Difficulty = Difficulty.STANDARD
## 行为风格。自动：按陪练槽位分配风格；也可统一指定直追、截路、绕侧或拉扯。
@export var style: Style = Style.AUTO
## 决策间隔时间步。60 时间步 = 1 秒。默认 6，即每 0.1 秒决策一次；增大会降低决策频率，也会影响反应延迟的取整。
@export_range(1, 30) var think_interval := 6
@export_group("记忆与调查")
## 线索记忆时间步。60 时间步 = 1 秒。默认 480，即 8 秒；线索过期后从记忆移除，不持续获取隐藏目标的新位置。
@export var memory_ticks := 480
## 抵达后搜索预算时间步。60 时间步 = 1 秒。默认 180，即 3 秒；限制到达线索附近后的搜索时间。
@export var search_ticks := 180
## 单次调查上限时间步。60 时间步 = 1 秒。默认 600，即 10 秒；限制整次线索调查，避免长期追查旧声音。
@export var investigation_ticks := 600
## 整理时间步。60 时间步 = 1 秒。默认 120，即 2 秒；冲空或结束调查后，用于脱离、重新观察和调整位置。
@export var regroup_ticks := 120
@export_group("目标选择")
## 普通目标保持时间步。60 时间步 = 1 秒。默认 72，即 1.2 秒；减少普通状态下频繁更换目标。
@export var target_hold_ticks := 72
## 高压目标保持时间步。60 时间步 = 1 秒。默认 90，即 1.5 秒；高压状态下使用的目标保持时间。
@export var pressure_target_hold_ticks := 90
## 切换目标评分优势。默认 0.2；新目标评分需要超过当前目标的优势门限，越大越不容易切换。
@export var target_switch_margin := 0.2
@export_group("战斗与回圈")
## 尝试冲撞距离。单位：世界单位。默认 112，即 3.5 米；超过此距离不尝试冲撞，还需满足路径、冷却和预测等条件。
@export var attack_distance := 112.0
## 恢复期间拉开距离。单位：世界单位。默认 160，即 5 米；冷却等恢复阶段用于保持距离，高压状态会适当缩短。
@export var retreat_distance := 160.0
## 回圈安全余量。单位：世界单位。默认 32，即 1 米；选择回圈位置时预留边界余量，小圈阶段会限制到半径的一半。
@export var zone_margin := 32.0
## 目标预测秒数。单位：秒。默认 0.6；简单档不预测，标准档最多 0.6 秒，困难档最多 0.8 秒。
@export var prediction_seconds := 0.6
## 出手重试间隔时间步。60 时间步 = 1 秒。默认 24，即 0.4 秒；限制陪练再次尝试出手的频率，不替代角色冲撞冷却。
@export var attack_retry_ticks := 24

@export_group("对局节奏与脱战")
## 交战意愿从这一秒开始平滑变化。
@export_range(0.0, 240.0, 1.0) var conflict_ramp_start_seconds := 60.0
## 到达这一秒后保持中段交战意愿。与中段结束时间一起设在首尾过渡时间之间时生效。
@export_range(0.0, 300.0, 1.0) var conflict_plateau_start_seconds := 0.0
## 从这一秒开始由中段值平滑过渡到后期值。
@export_range(0.0, 300.0, 1.0) var conflict_plateau_end_seconds := 0.0
## 到达这一秒后使用后期交战意愿。
@export_range(0.0, 300.0, 1.0) var conflict_ramp_end_seconds := 150.0
## 开局单次接触选择正面交战的概率；其余概率用于主动脱离。
@export_range(0.0, 1.0, 0.01) var early_conflict_chance := 0.15
## 中段单次接触选择正面交战的概率，实际值限制在开局值和后期值之间。
@export_range(0.0, 1.0, 0.01) var plateau_conflict_chance := 0.7
## 时间曲线结束后单次接触选择正面交战的概率。
@export_range(0.0, 1.0, 0.01) var late_conflict_chance := 0.8
## 目标或新鲜声音线索进入这一距离时，才开始考虑脱战。单位：世界单位。
@export_range(32.0, 320.0, 1.0) var nearby_threat_distance := 152.0
## 主动脱离时希望与目标保持的距离。单位：世界单位。
@export_range(64.0, 512.0, 1.0) var disengage_distance := 224.0
## 一次主动脱离的最短持续时间步。
@export_range(30, 300, 1) var disengage_ticks := 120
## 同一目标失察多久后允许视为一次新接触并重新判断。单位：时间步。
@export_range(10, 120, 1) var conflict_check_interval := 30
## 脱离结束后，暂时不主动重新挑战同一目标。单位：时间步。
@export_range(0, 600, 1) var same_target_cooldown_ticks := 180

func reaction_ticks(slot: int) -> int:
	var limits: Vector2i = [Vector2i(24, 36), Vector2i(12, 24), Vector2i(9, 15)][difficulty]
	# Align delivery to a decision tick so the configured delay includes thinking.
	var first := ceili(limits.x / float(think_interval))
	var last := floori(limits.y / float(think_interval))
	if first <= last:
		return (first + posmod(slot * 7 + 1, last - first + 1)) * think_interval
	return limits.x

func turn_speed() -> float:
	return deg_to_rad([240.0, 360.0, 540.0][difficulty])

func attack_probability(pressure: bool, blind: bool = false) -> float:
	if blind:
		return [0.05, 0.15, 0.25][difficulty]
	return [0.6, 0.85, 0.95][difficulty] if pressure else [0.35, 0.55, 0.75][difficulty]

func prediction_time() -> float:
	return 0.0 if difficulty == Difficulty.EASY else minf(prediction_seconds, 0.8 if difficulty == Difficulty.HARD else 0.6)
