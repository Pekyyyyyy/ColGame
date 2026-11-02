@tool
extends RefCounted
## Display-only metadata. Keys must remain the original serialized field names.
## Each entry is [Chinese label, optional integer enum labels].
## Hover descriptions live next to each exported field as native ## documentation.

const FIELDS := {
	"res://scripts/main.gd": {
		"map_generator": ["地图生成器"],
		"map_seed": ["地图随机种子"],
	},
	"res://scripts/game/game_rules.gd": {
		"move_speed": ["移动速度"],
		"drive_gain": ["移动响应强度"],
		"max_drive_force": ["最大移动驱动力"],
		"body_mass": ["角色质量"],
		"body_radius": ["角色碰撞半径"],
		"friction": ["接触摩擦系数"],
		"bounce": ["碰撞弹性系数"],
		"charge_ticks": ["冲撞蓄力时间步"],
		"dash_speed": ["冲撞速度"],
		"dash_ticks": ["冲撞持续时间步"],
		"dash_cooldown_ticks": ["冲撞冷却时间步"],
		"rear_hit_required": ["仅背部命中可淘汰"],
		"rear_cone_degrees": ["背部判定角度"],
		"view_cone_degrees": ["地面视野角度"],
		"view_distance": ["地面视野距离"],
		"elevated_view_distance": ["高点视野距离"],
		"hearing_distance": ["音频最大播放距离"],
		"sound_interval_ticks": ["玩家脚步发波间隔"],
		"round_ticks": ["对局最长时间步"],
		"outside_ticks": ["圈外淘汰时间步"],
		"environment_enabled": ["启用怪物与陷阱"],
		"high_points_enabled": ["启用高点争夺"],
		"zone_enabled": ["启用安全区收缩"],
		"climb_ticks": ["攀爬时间步"],
		"platform_window_ticks": ["高点共享持续时间步"],
		"platform_cooldown_ticks": ["高点冷却时间步"],
		"bot_profile": ["陪练行为配置"],
		"ai_wander_distance": ["游走参考步长"],
		"ai_wander_center_bias": ["向中心偏向"],
		"actor_view_scene": ["玩家表现场景"],
		"echo_ray_count": ["可见线束密度基数"],
		"echo_speed": ["声波传播速度"],
		"echo_distance": ["声波传播路程"],
		"echo_trail_length": ["线束拖尾长度"],
		"echo_bounces": ["声波最大反射次数"],
		"echo_reflection_gain": ["反射亮度保留比例"],
		"echo_max_pulses": ["同时显示声波上限"],
		"echo_max_step_pulses": ["同时显示脚步波上限"],
		"echo_enemy_hold": ["探测轮廓保留秒数"],
		"echo_enemy_cooldown": ["重复轮廓显示冷却秒数"],
	},
	"res://scripts/ai/bot_profile.gd": {
		"difficulty": ["陪练难度", "简单:0,标准:1,困难:2"],
		"style": ["行为风格", "自动分配:0,直追:1,截路:2,绕侧:3,拉扯:4"],
		"think_interval": ["决策间隔时间步"],
		"memory_ticks": ["线索记忆时间步"],
		"search_ticks": ["抵达后搜索预算时间步"],
		"investigation_ticks": ["单次调查上限时间步"],
		"regroup_ticks": ["整理时间步"],
		"target_hold_ticks": ["普通目标保持时间步"],
		"pressure_target_hold_ticks": ["高压目标保持时间步"],
		"target_switch_margin": ["切换目标评分优势"],
		"attack_distance": ["尝试冲撞距离"],
		"retreat_distance": ["恢复期间拉开距离"],
		"zone_margin": ["回圈安全余量"],
		"prediction_seconds": ["目标预测秒数"],
		"attack_retry_ticks": ["出手重试间隔时间步"],
	},
	"res://scripts/map/arena_generator.gd": {
		"template": ["地图布局模板"],
	},
	"res://scripts/map/cave_arena_generator.gd": {
		"parameters": ["岩块生成参数"],
	},
	"res://scripts/map/cave_generator_settings.gd": {
		"blob_min": ["初始岩块数量"],
		"blob_max": ["岩块数量增长上限"],
		"radius_min": ["岩块最小参考半径"],
		"radius_max": ["岩块最大参考半径"],
		"stretch_min": ["岩块最小拉伸倍率"],
		"stretch_max": ["岩块最大拉伸倍率"],
		"vertices_min": ["轮廓最少顶点数"],
		"vertices_max": ["轮廓最多顶点数"],
		"vertex_jitter": ["轮廓顶点扰动"],
		"edge_snap": ["贴边概率"],
		"merge_probability": ["连接已有岩块概率"],
		"overlap_min": ["连接最小重叠比例"],
		"overlap_max": ["连接最大重叠比例"],
		"minimum_passage": ["最小通道净宽"],
		"spawn_clearance": ["出生点净空半径"],
		"center_clearance": ["地图中心净空半径"],
		"open_min": ["最低开放率"],
		"open_max": ["最高开放率"],
		"minimum_routes": ["最低通路数量"],
		"max_attempts": ["整图生成尝试上限"],
		"placement_attempts": ["单次布局放置尝试上限"],
	},
	"res://scripts/map/arena_layout.gd": {
		"bounds": ["地图边界"],
		"obstacle_rects": ["矩形障碍列表"],
		"obstacle_polygons": ["多边形障碍列表"],
		"platforms": ["高点平台列表"],
		"traps": ["陷阱位置列表"],
		"player_spawns": ["玩家出生点列表"],
		"monster_spawns": ["怪物出生点列表"],
		"monster_patrol_points": ["怪物巡逻点列表"],
	},
}


static func fields_for(script: Script) -> Dictionary:
	var fields := {}
	while script != null:
		if FIELDS.has(script.resource_path):
			fields.merge(FIELDS[script.resource_path], false)
		script = script.get_base_script()
	return fields
