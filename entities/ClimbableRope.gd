extends Node2D
class_name ClimbableRope

# 高张力工业钢索物理（既有钢索的韧性微弯，又像真实秋千一样在最高点丝滑减速回落、绝不撞硬墙卡顿！）：
# 1) 彻底取消最高点硬截断撞墙（不再 clamp 卡死角速度），由重力 + 钢索渐进张力自然把角速度平滑减到 0 再柔顺回摆；
# 2) 高刚度钢索抗弯约束：整体挺括利落，仅在高速甩动和脱手时带克制的钢索弹性微弧（最大形变严控在数像素内，绝不软塌像面条）。

@export var rope_length: float = 190.0

var sway_angle: float = 0.0
var sway_vel: float = 0.0
var active_dist: float = 0.0
var peak_swing_vx: float = 0.0
var _peak_decay_timer: float = 0.0

const SOFT_PEAK_ANGLE: float = 0.74     # 理想摆幅约 42 度（在此附近推力平滑归零，纯靠重力自然回落！）
const PENDULUM_GRAVITY: float = 2450.0  # 重力势能恢复常数
const MAX_TANGENTIAL_SPD: float = 560.0 # 最低点峰值线速度
const SEG_COUNT: int = 14

# 钢索微弹性形变偏移（仅记录相对于钢索主轴线的横向微挠度，严控钢索刚性！）
var _flex_offset: PackedFloat32Array = PackedFloat32Array()
var _flex_vel: PackedFloat32Array = PackedFloat32Array()

func _ready() -> void:
	add_to_group("ropes")
	z_index = 2
	_flex_offset.resize(SEG_COUNT + 1)
	_flex_vel.resize(SEG_COUNT + 1)
	for i in range(SEG_COUNT + 1):
		_flex_offset[i] = 0.0
		_flex_vel[i] = 0.0
	queue_redraw()

func get_effective_length() -> float:
	return clamp(active_dist if active_dist > 10.0 else rope_length * 0.65, 95.0, 380.0)

func get_grip_local(dist: float) -> Vector2:
	var d = clamp(dist, 0.0, rope_length)
	return Vector2(sin(sway_angle) * d, cos(sway_angle) * d)

func _get_node_local(idx: int) -> Vector2:
	var t = float(idx) / float(SEG_COUNT)
	var d = t * rope_length
	var axis = Vector2(sin(sway_angle), cos(sway_angle))
	var perp = Vector2(cos(sway_angle), -sin(sway_angle))
	return axis * d + perp * _flex_offset[idx]

func get_point_at_dist(dist: float) -> Vector2:
	var d = clamp(dist, 0.0, rope_length)
	if active_dist > 10.0:
		return global_position + get_grip_local(d)
	var idx_f = clamp((d / max(rope_length, 1.0)) * float(SEG_COUNT), 0.0, float(SEG_COUNT))
	var i0 = int(floor(idx_f))
	var i1 = min(i0 + 1, SEG_COUNT)
	return global_position + _get_node_local(i0).lerp(_get_node_local(i1), idx_f - float(i0))

func get_swing_velocity_x(dist: float) -> float:
	var d = clamp(dist, 0.0, rope_length)
	return clamp(cos(sway_angle) * sway_vel * d, -MAX_TANGENTIAL_SPD, MAX_TANGENTIAL_SPD)

func get_swing_velocity(dist: float) -> Vector2:
	var d = clamp(dist, 0.0, rope_length)
	var v = Vector2(cos(sway_angle), -sin(sway_angle)) * (sway_vel * d)
	if v.length() > MAX_TANGENTIAL_SPD:
		v = v.normalized() * MAX_TANGENTIAL_SPD
	return v

func get_launch_velocity(dist: float, input_x: float, facing: float) -> Vector2:
	var v = get_swing_velocity(dist)
	var out_vx = v.x
	if abs(peak_swing_vx) > abs(out_vx):
		var want_dir = sign(input_x) if input_x != 0.0 else facing
		if sign(peak_swing_vx) == want_dir:
			out_vx = peak_swing_vx * 0.82
	var out_vy = min(v.y, -abs(out_vx) * 0.26)
	return Vector2(out_vx, out_vy) * 0.80

func is_point_near(p: Vector2) -> bool:
	var lp = p - global_position
	if lp.y < -10.0 or lp.y > rope_length + 18.0 or abs(lp.x) > rope_length + 24.0:
		return false
	for i in range(SEG_COUNT):
		var a = _get_node_local(i)
		var b = _get_node_local(i + 1)
		var ab = b - a
		var t = clamp((lp - a).dot(ab) / max(ab.length_squared(), 0.01), 0.0, 1.0)
		if lp.distance_to(a + ab * t) <= 26.0:
			return true
	return false

func on_player_grab(player_world_pos: Vector2, player_vel: Vector2, dist: float) -> void:
	var was_idle = (active_dist <= 10.0)
	active_dist = dist
	if was_idle:
		var lp = player_world_pos - global_position
		var rope_pt = get_grip_local(dist)
		var grab_ang = atan2(lerpf(rope_pt.x, lp.x, 0.4), max(rope_pt.y, 24.0))
		sway_angle = clamp(grab_ang, -0.75, 0.75)
	apply_linear_impulse(player_vel.x * 0.90, dist)
	# 抓握瞬间给钢索下半段一个极克制的钢丝颤振（上限 ±10px，绝不软塌）
	var kick = clamp(player_vel.x * 0.14, -45.0, 45.0)
	var grip_ratio = dist / max(rope_length, 1.0)
	for i in range(1, SEG_COUNT + 1):
		var r = float(i) / float(SEG_COUNT)
		if r > grip_ratio:
			_flex_vel[i] -= kick * (r - grip_ratio)

func on_player_release(release_kick_vx: float) -> void:
	# 蹬离瞬间钢索受反作用力回弹微颤
	var grip_ratio = clamp(active_dist / max(rope_length, 1.0), 0.1, 1.0)
	apply_linear_impulse(release_kick_vx * 0.45, max(active_dist, 95.0))
	var wave = clamp(release_kick_vx * 0.22, -65.0, 65.0)
	for i in range(1, SEG_COUNT + 1):
		var r = float(i) / float(SEG_COUNT)
		var w = 1.0 - min(abs(r - grip_ratio) * 2.2, 0.85)
		_flex_vel[i] += wave * w
	active_dist = 0.0

func apply_linear_impulse(vx: float, dist: float) -> void:
	var eff_l = clamp(dist, 95.0, 380.0)
	var max_w = MAX_TANGENTIAL_SPD / eff_l
	sway_vel = clamp(sway_vel + (vx * cos(sway_angle)) / eff_l, -max_w, max_w)

func pump_linear(input_x: float, dist: float, delta: float) -> void:
	if input_x == 0.0:
		return
	var eff_l = clamp(dist, 95.0, 380.0)
	var max_w = MAX_TANGENTIAL_SPD / eff_l
	# 静止垂挂时轻推起摆
	if abs(sway_angle) < 0.07 and abs(sway_vel) < 0.22:
		sway_vel += (input_x * 150.0 / eff_l)
	# 顺向发力，且随角度接近最高点平滑衰减到 0（让重力在高点自然接管减速，彻底消除到头撞墙僵硬感！）
	if sway_vel * input_x >= -0.10:
		var ratio = clamp(abs(sway_angle) / SOFT_PEAK_ANGLE, 0.0, 1.0)
		var smooth_taper = (1.0 - ratio * ratio)
		if sign(sway_angle) != sign(input_x):
			# 从对面高点往回荡过最低点前：全程饱满发力！
			smooth_taper = 1.0
		var accel = 1350.0 * smooth_taper
		sway_vel = clamp(sway_vel + (input_x * accel / eff_l) * delta, -max_w, max_w)

func _physics_process(delta: float) -> void:
	var eff_l = get_effective_length()
	var max_w = MAX_TANGENTIAL_SPD / eff_l

	# 1. 丝滑无硬墙的真实单摆解算：
	#    重力项 -(g/L)sinθ + 超出理想摆角后的钢索渐进柔性张力（连续可导，高点速度自然滑过 0.0 回落，绝不生硬卡顿！）
	var grav_acc = -(PENDULUM_GRAVITY / eff_l) * sin(sway_angle)
	var over = max(0.0, abs(sway_angle) - SOFT_PEAK_ANGLE)
	var cable_tension_acc = -sign(sway_angle) * (over * over * 26.0)
	var angular_acc = grav_acc + cable_tension_acc

	var prev_vel = sway_vel
	sway_vel += angular_acc * delta
	sway_vel *= pow(0.93 if active_dist > 10.0 else 0.55, delta)
	sway_vel = clamp(sway_vel, -max_w, max_w)
	sway_angle += sway_vel * delta

	# 记录近期同向峰值速度供高点甩跳继承
	if active_dist > 10.0:
		var cur_vx = get_swing_velocity_x(active_dist)
		if abs(cur_vx) > abs(peak_swing_vx):
			peak_swing_vx = cur_vx
			_peak_decay_timer = 0.22
		_peak_decay_timer -= delta
		if _peak_decay_timer <= 0.0:
			peak_swing_vx = lerpf(peak_swing_vx, cur_vx, min(1.0, delta * 7.5))
	else:
		peak_swing_vx = 0.0

	# 2. 高刚度钢索微弹性波动解算（强回弹刚度 + 严控横向挠度上限，既有钢索颤劲又绝不软塌！）
	var ang_accel_est = (sway_vel - prev_vel) / max(delta, 0.001)
	var grip_ratio = clamp(active_dist / max(rope_length, 1.0), 0.0, 1.0)
	_flex_offset[0] = 0.0
	_flex_vel[0] = 0.0

	for i in range(1, SEG_COUNT + 1):
		var r = float(i) / float(SEG_COUNT)
		if active_dist > 10.0 and r <= grip_ratio + 0.02:
			# 抓握点及上方钢索：受人体重拉紧，仅允许极轻微张力微弧（≤ 2.5px）
			var up_t = r / max(grip_ratio, 0.05)
			var target_bow = clamp(-sway_vel * 1.1, -2.5, 2.5) * sin(up_t * PI)
			_flex_offset[i] = lerpf(_flex_offset[i], target_bow, min(1.0, delta * 24.0))
			_flex_vel[i] = 0.0
		else:
			# 手部以下悬空尾段（或整根空绳）：高刚度钢丝弦回弹（尾端最大弹性微弯仅 ±11px）
			var free_r = (r - grip_ratio) / max(1.0 - grip_ratio, 0.1) if active_dist > 10.0 else r
			var inertia_drive = clamp(-ang_accel_est * rope_length * 0.018 * free_r, -95.0, 95.0)
			var spring_k = 145.0  # 高刚度钢索回弹系数
			var damp_c = 13.5     # 钢索内阻尼，迅速收敛不乱抖
			_flex_vel[i] += (inertia_drive - spring_k * _flex_offset[i] - damp_c * _flex_vel[i]) * delta
			_flex_offset[i] = clamp(_flex_offset[i] + _flex_vel[i] * delta, -11.0 * free_r, 11.0 * free_r)

	# 邻节平滑耦合（消除任何折角，整根钢索呈顺滑钢丝流线）
	for _pass in range(2):
		for i in range(1, SEG_COUNT):
			if active_dist > 10.0 and abs(float(i) / float(SEG_COUNT) - grip_ratio) < 0.06:
				continue
			_flex_offset[i] = _flex_offset[i] * 0.6 + (_flex_offset[i - 1] + _flex_offset[i + 1]) * 0.2

	# 空绳时玩家高速冲刺掠过：触发克制的钢索拨弦微颤
	if active_dist <= 10.0:
		for p in get_tree().get_nodes_in_group("player"):
			if is_instance_valid(p) and "velocity" in p and abs(p.velocity.x) > 95.0:
				var lp = p.global_position - global_position
				if lp.y > 0.0 and lp.y < rope_length + 10.0 and abs(lp.x) < 32.0:
					var hit_i = clamp(int(round((lp.y / max(rope_length, 1.0)) * float(SEG_COUNT))), 1, SEG_COUNT)
					_flex_vel[hit_i] = clamp(_flex_vel[hit_i] + p.velocity.x * 0.16, -55.0, 55.0)

	queue_redraw()

func _draw() -> void:
	# 顶部工业钢索吊耳锚座
	draw_rect(Rect2(-5, -3, 10, 5), Color(0.45, 0.55, 0.65))
	draw_circle(Vector2.ZERO, 2.5, Color(0.78, 0.88, 0.98))

	var pts = PackedVector2Array()
	pts.resize(SEG_COUNT + 1)
	for i in range(SEG_COUNT + 1):
		pts[i] = _get_node_local(i)

	# 工业绞股钢索渲染（挺括金属质感 + 压接钢套节 + 底部重锤吊头）
	draw_polyline(pts, Color(0.14, 0.19, 0.25, 0.94), 3.6, true)
	draw_polyline(pts, Color(0.64, 0.78, 0.88, 0.98), 2.0, true)
	for i in range(2, SEG_COUNT, 3):
		draw_circle(pts[i], 1.4, Color(0.88, 0.96, 1.0, 0.70))
	var tail = pts[SEG_COUNT]
	draw_circle(tail, 2.7, Color(0.90, 0.66, 0.30, 0.95))
