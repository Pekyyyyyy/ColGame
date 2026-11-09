extends Resource
class_name GameRules
## Prototype defaults, deliberately editable without changing network code.

const UNITS_PER_METER := 32.0
const ZONE_INITIAL_RADIUS_METERS := 25.5
const ZONE_MIN_RADIUS_METERS := 8.0
const ZONE_SHRINK_STEPS := 5
const DASH_CONTACT_MARGIN := 0.5 # Sub-pixel tolerance for swept body and item contacts.
@export_category("玩法规则")
## 每名真人和陪练 AI 在一局中的初始命数。
@export_range(1, 5, 1) var player_lives: int = 1
@export_group("移动与物理")
## 移动速度。单位：世界单位/秒。默认 96，即 3 米/秒；这是力驱动的目标速度，实际速度还受碰撞影响。
@export var move_speed: float = 96.0
## 移动响应强度。将目标速度与当前速度的差值换算为驱动力的系数。越大越快跟上输入，仍受最大驱动力限制。默认 9。
@export var drive_gain: float = 9.0
## 最大移动驱动力。普通移动时的驱动力上限。默认 1800；与角色质量、移动响应强度共同影响加速和推挤。
@export var max_drive_force: float = 1800.0
## 角色质量。刚体质量，必须大于 0。默认 1；影响推挤和碰撞响应。
@export var body_mass: float = 1.0
## 角色碰撞半径。单位：世界单位。默认 11.2，即 0.35 米；影响碰撞、回声命中与导航净空，不会自动缩放替换后的美术素材。
@export var body_radius: float = 11.2
## 接触摩擦系数。角色物理材质的摩擦系数。默认 0.25；通常使用 0～1，越大越不易沿接触面滑动。
@export var friction: float = 0.25
## 碰撞弹性系数。角色物理材质的反弹系数。默认 0.15；通常使用 0～1，越大反弹越明显。
@export var bounce: float = 0.15
@export_group("冲撞与背击")
## 冲撞蓄力时间步。60 时间步 = 1 秒。默认 42，即 0.7 秒；蓄力期间不能主动移动，但可以瞄准。必须大于 0。
@export var charge_ticks: int = 42
## 冲撞速度。单位：世界单位/秒。默认 384，即 12 米/秒；起冲锁定方向，接触有效目标或墙体会提前停止。
@export var dash_speed: float = 384.0
## 冲撞持续时间步。60 时间步 = 1 秒。默认 24，即最多 0.4 秒；与冲撞速度共同决定无阻挡时的最大行程。必须大于 0。
@export var dash_ticks: int = 24
## 冲撞冷却时间步。60 时间步 = 1 秒。默认 240，即 4 秒；从冲撞结束时开始计算。必须大于 0。
@export var dash_cooldown_ticks: int = 240
## 正面冲撞后沿接触面法线弹回的速度比例。斜撞时按入射角减弱。
@export_range(0, 1, 0.05) var dash_rebound := 0.70
## 冲撞结束时沿接触面保留的速度比例。越大，擦墙后滑得越远。
@export_range(0, 1, 0.05) var dash_slide := 0.65
## 等质量目标正面受击时的最低推出速度，占冲撞速度的比例。斜撞和较重的目标获得较小的速度。
@export_range(0, 3, 0.05) var dash_knockback := 1.6
## 被撞目标每秒减少的滑行速度，单位为米/秒²。数值越小，飞得越远。仅作用于受击后的滑行。
@export_range(12.0, 96.0, 1.0) var knockback_braking := 40.0
## 等质量目标正面受击时的抛物线峰值，单位为世界单位，32 相当于 1 米。设为 0 可关闭平地腾空，擦碰和重目标按比例降低。
@export_range(0.0, 80.0, 1.0) var knockback_height := 32.0
## 正面碰撞后恢复完整移动驱动力所需的时间步。60 步为 1 秒，0 表示立即恢复。期间可瞄准和转向。
@export_range(0, 30) var impact_recovery_ticks := 12
## 仅背部命中可淘汰。开启后，玩家冲撞必须命中目标背部才可淘汰。正常开局时由房间中的同名开关覆盖。
@export var rear_hit_required := false
## 背部判定角度。单位：度。默认 100，表示以目标背向为中心的完整扇区角度；仅在启用背击规则时生效。
@export_range(1.0, 180.0) var rear_cone_degrees: float = 100.0
@export_group("直接视野")
## 地面视野角度。单位：度。默认 120，表示前方完整扇区角度；影响玩家直接视野和陪练感知。高点视野固定为全向。
@export_range(1.0, 360.0) var view_cone_degrees: float = 120.0
## 从角色身体中心沿正前方量到视野末端的距离。单位：世界单位。
@export var view_distance: float = 256.0
## 地面视野起点从身体中心沿瞄准反方向后移的距离。单位：世界单位。默认 24，即 0.75 米。设为 0 时从身体中心起算。靠近遮挡或地图边界时自动缩短。
@export_range(0.0, 128.0, 1.0) var view_origin_setback: float = 24.0
## 身体周围的全向弱光半径。单位：世界单位。默认 36，受遮挡约束，玩家和陪练均能发现范围内的目标。设为 0 可关闭。
@export_range(0.0, 64.0, 1.0) var view_near_distance: float = 36.0
## 扇区两侧向内渐暗的角度。单位：度。默认 24，数值越大，光束边缘越柔和。
@export_range(1.0, 45.0, 1.0) var view_edge_softness: float = 24.0
## 高点视野距离。单位：世界单位。默认 320，即 10 米；有效高点期间使用全向视野，可越过薄板，仍受高墙遮挡。
@export var elevated_view_distance: float = 320.0
@export_group("听声与发波")
## 音频最大播放距离。单位：世界单位。默认 650，约 20.31 米；用于声音播放的距离衰减。回声探测路程由「声波传播路程」控制。
@export var hearing_distance: float = 650.0
## 玩家脚步发波间隔。60 时间步 = 1 秒。默认 48，即 0.8 秒；30 表示 0.5 秒。移动时按每名玩家独立限频，停走不刷新门限；蓄力独立发波。探路铃与此间隔同步，响饵罐和怪物脚步使用各自的间隔。
@export var sound_interval_ticks: int = 48
@export_group("对局与功能开关")
## 对局最长时间步。60 时间步 = 1 秒。默认 14580，即 243 秒；到时结算，仍有多人存活则平局。缩圈跟随怪物卸压节奏，在第五次卸压结束后保持 8 米半径。
@export var round_ticks: int = 14580
## 圈外淘汰时间步。60 时间步 = 1 秒。默认 180，即连续圈外停留 3 秒淘汰；返回圈内立即清零，高点和攀爬也计时。
@export var outside_ticks: int = 180
## 启用怪物与陷阱。同时启用环境怪物和陷阱。正常开局时由房间中的「怪物与陷阱」开关覆盖。
@export var environment_enabled := true
## 启用高点争夺。启用平台、梯口与高点视野。正常开局时由房间中的「高点争夺」开关覆盖。
@export var high_points_enabled := true
## 启用安全区收缩。开启缩圈与圈外淘汰。正常开局时由房间中的「安全区收缩」开关覆盖；关闭后仍保留对局最长时间限制。
@export var zone_enabled := true
@export_group("高点争夺")
## 攀爬时间步。60 时间步 = 1 秒。默认 60，即 1 秒；上下高点共用，前后半程分别按出发层和目标层受击。必须大于 0。
@export var climb_ticks: int = 60
## 高点共享持续时间步。60 时间步 = 1 秒。默认 360，即 6 秒；首次登顶启动共享窗口，后续登顶不续时，到期强制下地。
@export var platform_window_ticks: int = 360
## 高点冷却时间步。60 时间步 = 1 秒。默认 1200，即 20 秒；共享窗口到期后进入冷却。
@export var platform_cooldown_ticks: int = 1200
@export_group("道具")
## 两种地面道具的准备时间、运动、寿命和探测参数。
@export var item_rules: FieldItemRules = preload("res://resources/items/default_item_rules.tres")
@export_group("陪练行为")
## 陪练行为配置。真人以外的陪练玩家使用此资源。展开可调整难度、行为风格、决策间隔和记忆；不控制环境怪物。
@export var bot_profile: BotProfile = preload("res://resources/ai/default_bot_profile.tres")
@export_group("AI 无目标游走")
## 游走参考步长。单位：世界单位。默认 128，即 4 米；陪练和怪物共用，每段随机取参考步长的 65%～100%，遇障碍可沿导航绕行。
@export_range(64, 256, 1) var ai_wander_distance := 128.0
## 向中心偏向。范围 0～1，默认 0.7；越大越倾向选择靠近地图中心的可达落点，进入一个参考步长的中心区域后随机探索。敌情、避险和怪物停追优先。
@export_range(0, 1, 0.05) var ai_wander_center_bias := 0.7
@export_group("角色表现")
## 正面冲撞时镜头震动的峰值，单位为世界单位。擦碰时振幅减小，设为 0 可关闭震动。
@export_range(0, 24, 0.5) var impact_camera_offset := 11.0
## 碰撞音量，单位为 dB。默认 -10；擦碰会进一步降低音量。设为 -60 可静音，不影响听声玩法。
@export_range(-60, 0, 1) var impact_sound_db := -10.0
## 碰撞闪光、冲击圈和飞散粒子的尺寸倍率。默认 1；设为 0 可关闭，不改变碰撞或回声探测。
@export_range(0, 2, 0.1) var impact_effect_scale := 1.0
## 玩家表现场景。真人与陪练共用。场景根必须继承 ActorView；可接序列帧或二维骨骼。动作名：idle、move、charge、dash、climb、dead。动画只表现状态，不驱动玩法。
@export var actor_view_scene: PackedScene = preload("res://scenes/actor_view.tscn")
@export_group("回声探测与表现")
## 可见线束密度基数。默认 24：脚步约 16 条，蓄力约 32 条；路径抽样会取整。仅影响绘制密度，实际探测固定使用 128 条路径。
@export_range(8, 160) var echo_ray_count: int = 24
## 声波传播速度。单位：世界单位/秒。默认 576，即 18 米/秒；越快越早到达目标，同时影响探测与听声。必须大于 0。
@export var echo_speed: float = 576.0
## 声波传播路程。单位：世界单位。默认 384，即 12 米；反射前后的路程累计计算，反射不会重置距离。
@export var echo_distance: float = 384.0
## 线束拖尾长度。单位：世界单位。默认 18，约 0.56 米；实际长度会按声源强度缩短。只调整线束表现，不扩大探测路程。
@export var echo_trail_length: float = 18.0
## 声波最大反射次数。默认 3，允许 0～6；0 表示不反射。影响探测路径与怪物听声，增加次数也会增加查询开销。
@export_range(0, 6) var echo_bounces: int = 3
## 反射亮度保留比例。默认 0.45；每反射一次，线束透明度乘以此值。0 表示不显示反射线束，1 表示不因反射变暗；不会关闭反射探测。
@export_range(0.0, 1.0) var echo_reflection_gain: float = 0.45
## 同时显示声波上限。默认 8；优先显示蓄力等强事件。只限制绘制，未显示的有效声波仍参与探测。
@export_range(1, 64) var echo_max_pulses: int = 8
## 同时显示脚步波上限。默认 4，包含玩家与怪物脚步波；同时受声波总显示上限限制，不改变发声间隔。
@export_range(1, 16) var echo_max_step_pulses: int = 4
## 探测轮廓保留秒数。单位：秒。默认 0.25；轮廓固定在接触位置，不追踪目标之后的移动。前 0.12 秒更亮。必须大于 0。
@export var echo_enemy_hold: float = 0.25
## 重复轮廓显示冷却秒数。单位：秒。默认 0，新波可再次显示同一对象；同一波始终只显示一次。调大后，同一对象的轮廓提示会更稀疏。
@export var echo_enemy_cooldown: float = 0.0

func safe_radius(elapsed_ticks: int) -> float:
	if not zone_enabled:
		return 100000.0
	var rhythm := AIRhythm.sample(elapsed_ticks)
	# A cycle counts the earlier releases. Calm follows this cycle's release.
	var steps := float(rhythm.cycle)
	if rhythm.phase == "release":
		steps += float(rhythm.age) / AIRhythm.RELEASE
	elif rhythm.phase == "calm":
		steps += 1.0
	var progress := clampf(steps / ZONE_SHRINK_STEPS, 0.0, 1.0)
	return lerpf(ZONE_INITIAL_RADIUS_METERS, ZONE_MIN_RADIUS_METERS, progress) * UNITS_PER_METER

func zone_phase(elapsed_ticks: int) -> String:
	var rhythm := AIRhythm.sample(elapsed_ticks)
	if rhythm.cycle < ZONE_SHRINK_STEPS:
		if rhythm.phase == "release":
			return "安全区收缩中"
		if rhythm.phase == "pressure" and rhythm.remaining <= 600:
			return "%d 秒后收缩" % ceili(rhythm.remaining / 60.0)
	return "安全区稳定"


func is_rear_hit(victim_facing: Vector2, victim_to_attacker: Vector2) -> bool:
	if victim_to_attacker.length_squared() < 0.0001:
		return false
	return victim_facing.normalized().dot(victim_to_attacker.normalized()) <= -cos(deg_to_rad(rear_cone_degrees * 0.5))
