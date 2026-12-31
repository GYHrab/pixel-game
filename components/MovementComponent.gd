extends Node
class_name MovementComponent

signal jumped(is_double: bool)
signal bhopped(speed: float)
signal wall_jumped(normal: Vector2, is_boosted: bool)
signal dashed(dir: Vector2)
signal phase_dashed(dir: Vector2)
signal phase_evaded()
signal dash_jumped(dir: Vector2)
signal landed(impact_speed: float)

# ===== 核心移动参数（全部外置给 @export 与 F1 开发者面板） =====
@export var max_run_speed: float = 235.0
@export var ground_accel: float = 2400.0
@export var ground_turn_accel: float = 4200.0
@export var ground_friction: float = 2100.0
@export var air_accel: float = 1550.0
@export var air_turn_accel: float = 2400.0
@export var air_drag_over_max: float = 110.0

# ===== 跳跃与非对称重力（拒绝发飘） =====
@export var gravity: float = 1150.0
@export var fall_gravity_mult: float = 1.68
@export var jump_cut_mult: float = 2.6
@export var apex_threshold: float = 45.0
@export var apex_gravity_mult: float = 0.55
@export var max_fall_speed: float = 560.0
@export var fast_fall_speed: float = 780.0
@export var fast_fall_gravity_mult: float = 2.6
@export var charge_air_fall_speed: float = 115.0    # 空中长按 K 蓄力时的缓降速度上限
@export var charge_air_gravity_mult: float = 0.42   # 空中蓄力时的柔和重力倍率
@export var charge_move_speed_mult: float = 0.16    # 蓄力期间水平只能微调一点点
@export var crouch_speed_mult: float = 0.35
@export var jump_velocity: float = -365.0
@export var double_jump_velocity: float = -330.0
@export var double_jump_cooldown: float = 0.75

# ===== 贴墙与蹬墙跳 =====
@export var wall_slide_speed: float = 135.0
@export var wall_jump_x: float = 310.0
@export var wall_jump_y: float = -360.0
@export var wall_coyote_time: float = 0.13
@export var wall_jump_lock_time: float = 0.09

# ===== 冲刺、冲刺跳与 B-Hop =====
@export var dash_speed: float = 560.0
@export var dash_duration: float = 0.125
@export var dash_end_speed: float = 290.0
@export var dash_cooldown: float = 0.70
@export var dash_jump_keep_ratio: float = 0.86
@export var dash_jump_grace_time: float = 0.09
@export var bhop_window: float = 0.11

# ===== 输入容错与隐形边缘修正 =====
@export var coyote_time: float = 0.11
@export var jump_buffer_time: float = 0.12
@export var dash_buffer_time: float = 0.10
@export var ledge_assist_px: float = 10.0    # 脚尖差几像素上不去高台时自动无痕踏上
@export var corner_correct_px: float = 8.0   # 头顶擦到上方平台角时自动滑过去

var body: CharacterBody2D = null
var facing: float = 1.0
var is_locked: bool = false
var is_crouching: bool = false
var is_fast_falling: bool = false
var is_phase_dash: bool = false
var active_rope: Node2D = null  # 当前抓住的垂吊钢索
var _rope_dist: float = 0.0
var _rope_regrab_timer: float = 0.0

var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _dash_buffer_timer: float = 0.0
var _can_double_jump: bool = true
var _double_jump_cd: float = 0.0
var _can_air_dash: bool = true
var _was_on_floor: bool = false
var _last_y_vel: float = 0.0
var _pre_land_vx: float = 0.0
var _bhop_timer: float = 0.0

var _wall_coyote_timer: float = 0.0
var _last_wall_normal: Vector2 = Vector2.ZERO
var _wall_lock_timer: float = 0.0

var _dash_timer: float = 0.0
var _dash_cd: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _dash_grace_timer: float = 0.0
var _phase_grace_timer: float = 0.0
var _afterimage_timer: float = 0.0
var _drop_through_timer: float = 0.0  # 下穿青色铁网计时器
var _grate_drop_hold: float = 0.0     # 铁网上单按 S 的 0.09s 组合键辨别窗（防 Shift+S 误掉）
var _dash_elapsed: float = 0.0        # 冲刺已持续时间（起手 0.07s 内补按 S 可转低身瞬身）
var _launch_chase_timer: float = 0.0  # W+J 挑飞命中后的免费「追空高跳」窗口（0.55s 内按空格直达浮空怪高度！）
var _rope_launch_grace: float = 0.0   # 绳索高速甩跳后的防粘墙保护窗口（0.34s 内绝不粘死在墙上，且加大踏台容错！）
var _rope_grab_blend: float = 0.0     # 抓绳首 0.07s 平滑吸附手部，消除瞬移闪屏感！
var _wall_stick_time: float = 0.0     # 贴墙持续时长（需主动贴住 0.08s 才缓慢滑墙，高速擦墙绝不粘住！）
var _voluntary_jump_active: bool = false # 仅主动按空格起跳时启用松键小跳截断，绝不误伤下劈弹跳/挑飞追空/绳索甩跳！

func _ready() -> void:
	body = get_parent() as CharacterBody2D

func set_locked(locked: bool) -> void:
	is_locked = locked

func apply_impulse(vec: Vector2) -> void:
	if body:
		if vec.y < -50.0:
			_voluntary_jump_active = false
		body.velocity += vec

func refresh_air_mobility() -> void:
	_can_double_jump = true
	_can_air_dash = true
	_dash_cd = 0.0
	_double_jump_cd = 0.0

func grant_launch_chase(duration: float = 0.55) -> void:
	_launch_chase_timer = max(_launch_chase_timer, duration)

func cancel_dash_for_action() -> void:
	if _dash_timer > 0.0:
		_dash_timer = 0.0
		if is_phase_dash:
			_phase_grace_timer = 0.08
			is_phase_dash = false
		is_crouching = false

func get_dash_cd() -> float:
	return _dash_cd

func get_double_jump_cd() -> float:
	return _double_jump_cd

func is_phase_evading() -> bool:
	return is_phase_dash or _phase_grace_timer > 0.0

func trigger_phase_evade() -> void:
	# 极限擦弹正反馈：返还 50% 冲刺 CD
	_dash_cd = max(0.0, _dash_cd - dash_cooldown * 0.5)
	emit_signal("phase_evaded")

func is_overdrive() -> bool:
	return body != null and abs(body.velocity.x) > max_run_speed * 1.18

func get_state_name() -> String:
	if is_instance_valid(active_rope):
		return "攀爬钢索"
	if is_phase_dash:
		return "低身瞬身"
	if _dash_timer > 0.0:
		return "冲刺中"
	if is_fast_falling:
		return "快速下降"
	if body and body.is_on_floor():
		return "超速滑行" if is_overdrive() else "地面"
	if body and body.is_on_wall_only():
		return "贴墙"
	return "超速滞空" if is_overdrive() else "空中"

func tick(delta: float, input_x: float, up_held: bool, down_held: bool, jump_pressed: bool, jump_held: bool, dash_pressed: bool, slow_fall: bool = false) -> void:
	if not body or is_locked:
		return

	# 各类计时器更新（赛博 2 件共振加速冲刺冷却！）
	var cd_mult = 1.0
	if body and "loadout" in body and body.loadout:
		cd_mult = body.loadout.get_cd_speed_mult()
	_dash_cd = max(0.0, _dash_cd - delta * cd_mult)
	_double_jump_cd = max(0.0, _double_jump_cd - delta)
	_wall_lock_timer = max(0.0, _wall_lock_timer - delta)
	_dash_grace_timer = max(0.0, _dash_grace_timer - delta)
	_phase_grace_timer = max(0.0, _phase_grace_timer - delta)
	_bhop_timer = max(0.0, _bhop_timer - delta)
	_rope_regrab_timer = max(0.0, _rope_regrab_timer - delta)
	_launch_chase_timer = max(0.0, _launch_chase_timer - delta)
	_rope_launch_grace = max(0.0, _rope_launch_grace - delta)

	# ===== 垂吊钢索摆荡与滑爬模式（顺摆加速不自刹 + 80%惯性峰值甩跳 + 冲刺可直接抓绳！） =====
	if is_instance_valid(active_rope):
		is_crouching = false
		is_fast_falling = false
		body.set_collision_mask_value(4, false)
		# 沿绳身距离上下滑爬（丝滑无跳变）
		if up_held:
			_rope_dist -= 235.0 * delta
		elif down_held:
			_rope_dist += 320.0 * delta
		active_rope.active_dist = _rope_dist

		# A/D 发力荡秋千（顺向猛推、逆向不自刹、静止秒起摆！）
		if input_x != 0.0:
			facing = sign(input_x)
			if active_rope.has_method("pump_linear"):
				active_rope.pump_linear(input_x, _rope_dist, delta)

		# 爬出顶/底端自动脱手
		if _rope_dist < 12.0 or _rope_dist > active_rope.rope_length + 4.0:
			var carry_vx = active_rope.get_swing_velocity_x(_rope_dist)
			if active_rope.has_method("on_player_release"):
				active_rope.on_player_release(-carry_vx * 0.4)
			active_rope = null
			_rope_regrab_timer = 0.24
			_rope_launch_grace = 0.32
			body.velocity = Vector2(carry_vx, -145.0 if _rope_dist < 12.0 else 70.0)
			return

		# 首 0.07s 柔和对齐绳身，之后紧锁单摆弧线；撞到侧墙柔和回弹
		var target_pt: Vector2 = active_rope.get_point_at_dist(_rope_dist)
		var snap_rate = 1.0
		if _rope_grab_blend > 0.0:
			_rope_grab_blend = max(0.0, _rope_grab_blend - delta)
			snap_rate = min(1.0, delta * 28.0)
		var move_vec = (target_pt - body.global_position) * snap_rate
		var hit_col = body.move_and_collide(move_vec)
		if hit_col != null:
			var n = hit_col.get_normal()
			if abs(n.x) > 0.5 and sign(active_rope.sway_vel) != sign(n.x):
				active_rope.sway_vel = -active_rope.sway_vel * 0.28
		body.velocity = Vector2(active_rope.get_swing_velocity_x(_rope_dist), 0.0)

		if jump_pressed:
			# 继承 80% 真实切向甩速（含高点峰值记忆容错，高点晚按几帧一样帅气飞出去！）
			_voluntary_jump_active = false
			var launch_v: Vector2 = active_rope.get_launch_velocity(_rope_dist, input_x, facing)
			if active_rope.has_method("on_player_release"):
				active_rope.on_player_release(-facing * 180.0)
			active_rope = null
			_rope_regrab_timer = 0.26
			_rope_launch_grace = 0.34
			refresh_air_mobility()
			var dir_nudge = (input_x if input_x != 0.0 else facing) * 115.0
			var out_vx = clamp(launch_v.x + dir_nudge, -525.0, 525.0)
			var out_vy = clamp(jump_velocity * 0.88 + min(launch_v.y, 0.0), -475.0, -255.0)
			body.velocity = Vector2(out_vx, out_vy)
			emit_signal("jumped", false)
		elif dash_pressed and _dash_cd <= 0.0:
			# 绳索上直接 8 方向冲刺脱手
			if active_rope.has_method("on_player_release"):
				active_rope.on_player_release(-facing * 220.0)
			active_rope = null
			_rope_regrab_timer = 0.26
			_rope_launch_grace = 0.34
			var dy = -1.0 if up_held else (1.0 if down_held else 0.0)
			var dx = sign(input_x) if input_x != 0.0 else (0.0 if dy != 0.0 else facing)
			_dash_dir = Vector2(dx, dy).normalized()
			if dx != 0.0:
				facing = sign(dx)
			_dash_timer = dash_duration
			_dash_cd = dash_cooldown
			emit_signal("dashed", _dash_dir)
		return
	elif up_held and _rope_regrab_timer <= 0.0 and not is_phase_dash:
		# 支持冲刺途中按住 W 直接抓绳荡走（丝滑取消冲刺转泰山大摆荡！）
		for rope in body.get_tree().get_nodes_in_group("ropes"):
			if is_instance_valid(rope) and rope.has_method("is_point_near") and rope.is_point_near(body.global_position):
				var incoming_vel = body.velocity
				if _dash_timer > 0.0:
					_dash_timer = 0.0
				active_rope = rope
				_rope_grab_blend = 0.07
				_rope_dist = clamp((body.global_position - rope.global_position).length(), 16.0, rope.rope_length - 8.0)
				if rope.has_method("on_player_grab"):
					rope.on_player_grab(body.global_position, incoming_vel, _rope_dist)
				body.velocity = Vector2.ZERO
				return

	# 单向青色铁网穿透总控（Layer 4 = bit 8）：
	# 1) 站在青色铁网上按 S：先等 0.09s 辨别是不是要按 Shift+S 瞬身！没按 Shift 才丝滑下穿，绝不误掉平台！
	# 2) 空中上升中(velocity.y < -10) -> 关闭碰撞，100% 自由往上穿绝不卡边
	# 3) 空中按住 S 速降 -> 关闭碰撞，直接一路砸穿多层铁网！
	if _drop_through_timer > 0.0:
		_drop_through_timer = max(0.0, _drop_through_timer - delta)
	var trying_phase = dash_pressed or _dash_buffer_timer > 0.0 or is_phase_dash or _dash_timer > 0.0
	if body.is_on_floor() and down_held and not trying_phase and _drop_through_timer <= 0.0 and _is_standing_on_oneway():
		_grate_drop_hold += delta
		if _grate_drop_hold >= 0.095:
			_grate_drop_hold = 0.0
			body.set_collision_mask_value(4, false)
			_drop_through_timer = 0.24
			body.global_position.y += 4.0
			body.velocity.y = 180.0
	else:
		_grate_drop_hold = 0.0
	var allow_grate_solid = (_drop_through_timer <= 0.0) and (body.velocity.y >= -10.0) and not ((not body.is_on_floor()) and down_held and not is_phase_dash)
	body.set_collision_mask_value(4, allow_grate_solid)

	if input_x != 0.0 and _wall_lock_timer <= 0.0:
		facing = sign(input_x)

	# 地面检测与落地瞬间记录（支持 B-Hop 保速）
	var on_floor = body.is_on_floor()
	if on_floor and not _was_on_floor:
		if _last_y_vel > 120.0:
			emit_signal("landed", _last_y_vel)
		if abs(_pre_land_vx) > max_run_speed * 1.1:
			_bhop_timer = bhop_window
	_was_on_floor = on_floor

	if on_floor:
		_coyote_timer = coyote_time
		_can_double_jump = true
		_can_air_dash = true
		if body.velocity.y >= 0.0:
			_voluntary_jump_active = false
	else:
		_coyote_timer = max(0.0, _coyote_timer - delta)

	# 贴墙土狼时间（防止松开方向键那 1 帧吞掉蹬墙跳）+ 贴墙防粘计时
	if body.is_on_wall_only():
		_wall_coyote_timer = wall_coyote_time
		_last_wall_normal = body.get_wall_normal()
		_wall_stick_time += delta
	else:
		_wall_coyote_timer = max(0.0, _wall_coyote_timer - delta)
		_wall_stick_time = 0.0

	# 跳跃与冲刺输入缓冲
	if jump_pressed:
		_jump_buffer_timer = jump_buffer_time
	else:
		_jump_buffer_timer = max(0.0, _jump_buffer_timer - delta)

	if dash_pressed:
		_dash_buffer_timer = dash_buffer_time
	else:
		_dash_buffer_timer = max(0.0, _dash_buffer_timer - delta)

	# 触发冲刺（地面随时受 CD 限制；空中每次滞空 1 次，落地或蹬墙刷新）
	if _dash_buffer_timer > 0.0 and _dash_cd <= 0.0 and _dash_timer <= 0.0:
		if on_floor or _can_air_dash:
			if not on_floor:
				_can_air_dash = false
			is_phase_dash = on_floor and down_held
			if is_phase_dash:
				# 地面 Shift+S 保持水平低身无敌瞬身（穿子弹/钻激光/绕后背刺）
				var px_dir = sign(input_x) if input_x != 0.0 else facing
				_dash_dir = Vector2(px_dir, 0.0)
				facing = sign(px_dir)
			else:
				# 真·8 方向冲刺（地面支持 W / W+A / W+D / A / D；空中全 8 方向！）
				var dy = 0.0
				if up_held:
					dy = -1.0
				elif down_held and not on_floor:
					dy = 1.0
				var dx = sign(input_x) if input_x != 0.0 else (0.0 if dy != 0.0 else facing)
				_dash_dir = Vector2(dx, dy).normalized()
				if dx != 0.0:
					facing = sign(dx)
				if dy > 0.1:
					# 空中向下/斜下冲刺时顺滑穿透青色铁网不卡脚
					_drop_through_timer = max(_drop_through_timer, 0.18)
					body.set_collision_mask_value(4, false)
			_dash_timer = dash_duration
			_dash_elapsed = 0.0
			var dash_red = body.loadout.get_dash_cd_reduction() if (body and "loadout" in body and body.loadout) else 0.0
			_dash_cd = max(0.20, dash_cooldown - dash_red)
			_dash_buffer_timer = 0.0
			_grate_drop_hold = 0.0
			_afterimage_timer = 0.0
			if is_phase_dash:
				emit_signal("phase_dashed", _dash_dir)
			else:
				emit_signal("dashed", _dash_dir)

	if _dash_timer > 0.0:
		_dash_elapsed += delta
		# 先按 Shift 再极快补按 S（0.075s 内）：水平地面冲刺丝滑转为低身无敌瞬身
		if not is_phase_dash and on_floor and down_held and abs(_dash_dir.y) < 0.1 and _dash_elapsed <= 0.075:
			is_phase_dash = true
			emit_signal("phase_dashed", _dash_dir)
		is_crouching = is_phase_dash  # 仅 Shift+S 低身瞬身时压低姿态
		is_fast_falling = false
		_dash_timer -= delta
		var eff_dash_spd = dash_speed * (0.86 if _dash_dir.y < -0.1 else 1.0)
		body.velocity = _dash_dir * eff_dash_spd
		_try_bash_doors(_dash_dir.x if abs(_dash_dir.x) > 0.1 else facing)
		_afterimage_timer -= delta
		if _afterimage_timer <= 0.0:
			var img_sz = Vector2(18, 12) if is_phase_dash else (Vector2(12, 22) if abs(_dash_dir.y) > 0.5 else Vector2(14, 22))
			var img_col = Color(0.65, 0.35, 1.0) if is_phase_dash else Color(0.2, 0.9, 1.0)
			JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, img_sz, img_col, 0.17)
			_afterimage_timer = 0.022 if is_phase_dash else 0.025

		# 冲刺中按跳：立刻取消冲刺触发冲刺跳 / 冲刺蹬墙跳
		if _jump_buffer_timer > 0.0:
			if _coyote_timer > 0.0:
				is_phase_dash = false
				_execute_dash_jump()
			elif _wall_coyote_timer > 0.0:
				_dash_timer = 0.0
				is_phase_dash = false
				_execute_wall_jump(true)
		elif _dash_timer <= 0.0:
			# 冲刺自然结束：收敛垂直余速防向上冲过头，下蹲瞬身多给 0.08s 尾部无敌保护
			if is_phase_dash:
				_phase_grace_timer = 0.08
				is_phase_dash = false
			body.velocity.x = _dash_dir.x * dash_end_speed
			if _dash_dir.y < -0.1:
				body.velocity.y = _dash_dir.y * dash_end_speed * 0.72
			elif _dash_dir.y > 0.1:
				body.velocity.y = _dash_dir.y * dash_end_speed * 1.05
			_dash_grace_timer = dash_jump_grace_time
	else:
		# 去掉地面原地下蹲，保留空中 S 快速下降
		is_crouching = false
		is_fast_falling = (not on_floor) and down_held and (not body.is_on_wall_only())

		# 1. 重力（非对称 + 顶点微滞空 + 松键小跳 + 空中 S 快速下降；高速甩跳/擦墙不粘墙！）
		if not on_floor:
			var want_wall_slide = (
				body.is_on_wall_only()
				and _rope_launch_grace <= 0.0
				and _wall_stick_time >= 0.08
				and body.velocity.y > 40.0
				and not down_held
				and input_x != 0.0
				and sign(input_x) == -sign(_last_wall_normal.x)
			)
			if want_wall_slide:
				body.velocity.y = min(body.velocity.y + gravity * 0.55 * delta, wall_slide_speed)
			else:
				var g = gravity
				var cap = max_fall_speed
				if is_fast_falling:
					g *= fast_fall_gravity_mult
					cap = fast_fall_speed
					if body.velocity.y < 180.0:
						body.velocity.y = max(body.velocity.y, 180.0)
				elif slow_fall and body.velocity.y > 0.0:
					# 空中长按 K 蓄力缓降：下落变慢，松手立刻恢复正常
					g *= charge_air_gravity_mult
					cap = charge_air_fall_speed
					if body.velocity.y > cap:
						body.velocity.y = move_toward(body.velocity.y, cap, 1600.0 * delta)
				elif abs(body.velocity.y) < apex_threshold:
					_voluntary_jump_active = false
					g *= apex_gravity_mult
				elif body.velocity.y > 0.0:
					_voluntary_jump_active = false
					g *= fall_gravity_mult
				elif _voluntary_jump_active and not jump_held and body.velocity.y < -65.0:
					# 主动跳松开空格瞬间干脆削减上升余速，高低跳指哪打哪，同时绝不误伤下劈弹跳！
					body.velocity.y *= 0.56
					_voluntary_jump_active = false
					g *= jump_cut_mult
				body.velocity.y = min(body.velocity.y + g * delta, cap)

		# 2. 水平速度（蓄力时压低水平移动只允许微调；正常态保留急转加速与超速动量）
		var eff_input = 0.0 if _wall_lock_timer > 0.0 else input_x
		if slow_fall:
			# 蓄力期间水平只允许极小幅度微调，并迅速收稳起手惯性（空中下落逻辑不变）
			var charge_cap = max_run_speed * charge_move_speed_mult
			var charge_target = eff_input * charge_cap
			var damp = 1800.0 if on_floor else 950.0
			body.velocity.x = move_toward(body.velocity.x, charge_target, damp * delta)
		else:
			var run_cap = max_run_speed * (crouch_speed_mult if is_crouching else 1.0)
			if eff_input != 0.0:
				var target = eff_input * run_cap
				var is_turning = body.velocity.x != 0.0 and sign(body.velocity.x) != sign(eff_input)
				if not is_turning and abs(body.velocity.x) > run_cap:
					var decay = air_drag_over_max
					if on_floor:
						if is_crouching:
							decay = 360.0  # 低姿态保速衰减，Shift+S 不呆滞急刹
						else:
							decay = 240.0 if _bhop_timer > 0.0 else ground_friction * 0.45
					body.velocity.x = move_toward(body.velocity.x, target, decay * delta)
				else:
					var accel: float
					if on_floor:
						accel = ground_turn_accel if is_turning else ground_accel
					else:
						var apex_bonus = 1.2 if abs(body.velocity.y) < apex_threshold else 1.0
						accel = (air_turn_accel if is_turning else air_accel) * apex_bonus
					body.velocity.x = move_toward(body.velocity.x, target, accel * delta)
			else:
				if on_floor:
					var fric = 360.0 if (is_crouching and abs(body.velocity.x) > max_run_speed * 0.6) else (320.0 if _bhop_timer > 0.0 else ground_friction)
					body.velocity.x = move_toward(body.velocity.x, 0.0, fric * delta)
				else:
					body.velocity.x = move_toward(body.velocity.x, 0.0, 140.0 * delta)

		# 3. 跳跃 / 挑飞免费追空高跳 / 冲刺跳容错 / B-Hop / 蹬墙跳 / 二段跳
		if _jump_buffer_timer > 0.0:
			if _launch_chase_timer > 0.0:
				# 鬼泣式挑飞追空跃击：不耗二段跳，直接一步送到浮空怪齐平高度！
				_voluntary_jump_active = false
				_launch_chase_timer = 0.0
				_coyote_timer = 0.0
				_jump_buffer_timer = 0.0
				body.velocity.y = -440.0
				body.velocity.x = facing * max(abs(body.velocity.x), 95.0)
				JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(12, 24), Color(0.35, 0.96, 1.0), 0.18)
				emit_signal("jumped", false)
			elif _coyote_timer > 0.0:
				if _dash_grace_timer > 0.0:
					_execute_dash_jump()
				elif _bhop_timer > 0.0 and abs(_pre_land_vx) > max_run_speed * 1.1:
					# 落地瞬间连跳：保留超速并微幅加速（B-Hop）
					var keep_dir = sign(input_x) if input_x != 0.0 else sign(_pre_land_vx)
					var boosted_vx = min(abs(_pre_land_vx) * 1.04, dash_speed * 0.95)
					body.velocity.x = keep_dir * boosted_vx
					body.velocity.y = jump_velocity * 0.97
					_voluntary_jump_active = true
					_coyote_timer = 0.0
					_jump_buffer_timer = 0.0
					_bhop_timer = 0.0
					emit_signal("bhopped", boosted_vx)
				else:
					body.velocity.y = jump_velocity
					_voluntary_jump_active = true
					_coyote_timer = 0.0
					_jump_buffer_timer = 0.0
					emit_signal("jumped", false)
			elif _wall_coyote_timer > 0.0:
				_execute_wall_jump(is_overdrive())
			elif _can_double_jump and _double_jump_cd <= 0.0:
				body.velocity.y = double_jump_velocity
				_voluntary_jump_active = true
				if input_x != 0.0 and abs(body.velocity.x) < max_run_speed:
					body.velocity.x = input_x * max_run_speed
				_can_double_jump = false
				_double_jump_cd = double_jump_cooldown
				_jump_buffer_timer = 0.0
				emit_signal("jumped", true)

		# 超速状态或快速下降拖尾残影
		if is_overdrive():
			_afterimage_timer -= delta
			if _afterimage_timer <= 0.0:
				JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(14, 22), Color(1.0, 0.85, 0.25), 0.12)
				_afterimage_timer = 0.045
		elif is_fast_falling and body.velocity.y > 420.0:
			_afterimage_timer -= delta
			if _afterimage_timer <= 0.0:
				JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(12, 24), Color(0.35, 0.75, 1.0), 0.10)
				_afterimage_timer = 0.035

	if not on_floor:
		_pre_land_vx = body.velocity.x
	_last_y_vel = body.velocity.y

	# 隐形边缘容错：头顶擦边修正（按当帧真实位移提前探测）+ 高台边缘微抬
	if not on_floor:
		_try_corner_correction(delta, input_x)
		_try_ledge_assist(input_x)

	body.move_and_slide()

func _is_standing_on_oneway() -> bool:
	# 用脚下短射线精确检测：踩着青色铁网(Layer 4)且脚下不是实心水泥地板(Layer 1)
	var space = body.get_world_2d().direct_space_state
	var foot_from = body.global_position + Vector2(0.0, 6.0)
	var foot_to = body.global_position + Vector2(0.0, 18.0)
	var q_solid = PhysicsRayQueryParameters2D.create(foot_from, foot_to, 1)
	q_solid.exclude = [body]
	if not space.intersect_ray(q_solid).is_empty():
		return false
	var q_grate = PhysicsRayQueryParameters2D.create(foot_from, foot_to, 8)
	q_grate.exclude = [body]
	return not space.intersect_ray(q_grate).is_empty()

func _try_bash_doors(dir_x: float) -> void:
	for door in body.get_tree().get_nodes_in_group("doors"):
		if not is_instance_valid(door) or not door.has_method("smash"):
			continue
		var rel = door.global_position - body.global_position
		if abs(rel.x) <= 28.0 and abs(rel.y) <= 46.0:
			door.smash(dir_x)

func _try_corner_correction(delta: float, input_x: float) -> void:
	if corner_correct_px <= 0.0 or body.velocity.y >= -25.0:
		return
	var xf = body.global_transform
	# 按当帧真实向上步长（至少 -4px）探测，彻底堵死起跳首帧走 -6.1px 却只测 -3px 导致的漏判顶头！
	var step_y = min(-4.0, body.velocity.y * delta - 1.0)
	var step_x = body.velocity.x * delta
	if not body.test_move(xf, Vector2(step_x, step_y)):
		return
	var max_step = int(corner_correct_px)
	var dirs = [1.0, -1.0] if input_x >= 0.0 else [-1.0, 1.0]
	for offset in range(2, max_step + 1, 2):
		for dir in dirs:
			# 若玩家正在主动按方向键横移，偏移较大时不往玩家反方向硬拽
			if input_x != 0.0 and dir == -sign(input_x) and offset > 4:
				continue
			var shifted = xf.translated(Vector2(dir * offset, 0.0))
			if not body.test_move(xf, Vector2(dir * offset, 0.0)) and not body.test_move(shifted, Vector2(0.0, step_y)):
				body.global_position.x += dir * offset
				return

func _try_ledge_assist(input_x: float) -> void:
	if ledge_assist_px <= 0.0:
		return
	# 仅在朝高台方向移动（或冲刺）且处于跳跃中后段/平飞时生效，避免影响正常蹬墙
	var move_dir = sign(input_x) if input_x != 0.0 else (sign(body.velocity.x) if abs(body.velocity.x) > 80.0 else 0.0)
	if move_dir == 0.0:
		return
	if body.velocity.y < -190.0 or body.velocity.y > 165.0:
		return

	var xf = body.global_transform
	# 确认前方确实撞到了台边
	if not body.test_move(xf, Vector2(move_dir * 3.0, 0.0)):
		return

	var max_lift = int(ledge_assist_px + (8.0 if _rope_launch_grace > 0.0 else 0.0))
	for lift in range(2, max_lift + 1, 2):
		# 上移 lift 像素不撞顶
		if body.test_move(xf, Vector2(0.0, -lift)):
			return
		var lifted_xf = xf.translated(Vector2(0.0, -lift))
		# 上移后向前 4 像素畅通（说明确实是高台顶边，而不是高墙）
		if not body.test_move(lifted_xf, Vector2(move_dir * 4.0, 0.0)):
			var forward_xf = lifted_xf.translated(Vector2(move_dir * 4.0, 0.0))
			# 确认前方脚下真有台面可以踩
			if body.test_move(forward_xf, Vector2(0.0, lift + 3.0)):
				body.global_position += Vector2(move_dir * 2.0, -lift)
				body.velocity.y = min(body.velocity.y, 0.0)
				return

func _execute_dash_jump() -> void:
	_dash_timer = 0.0
	_dash_grace_timer = 0.0
	_jump_buffer_timer = 0.0
	_coyote_timer = 0.0
	_voluntary_jump_active = true
	body.velocity.y = jump_velocity * 0.94
	var horiz = sign(_dash_dir.x) if abs(_dash_dir.x) > 0.1 else 0.0
	body.velocity.x = horiz * (dash_speed * dash_jump_keep_ratio)
	emit_signal("dash_jumped", _dash_dir)

func _execute_wall_jump(is_boosted: bool) -> void:
	var boost = 1.25 if is_boosted else 1.0
	body.velocity.x = _last_wall_normal.x * wall_jump_x * boost
	body.velocity.y = wall_jump_y * (1.06 if is_boosted else 1.0)
	_voluntary_jump_active = true
	facing = sign(_last_wall_normal.x)
	_can_double_jump = true
	_can_air_dash = true  # 蹬墙刷新空中冲刺，方便空中连段
	_wall_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_wall_lock_timer = wall_jump_lock_time
	emit_signal("wall_jumped", _last_wall_normal, is_boosted)
