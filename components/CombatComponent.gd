extends Node
class_name CombatComponent

const KatanaVfxScript = preload("res://vfx/KatanaVfx.gd")
const HammerVfxScript = preload("res://vfx/HammerVfx.gd")

signal attack_started(combo_step: int, aim: Vector2)
signal attack_hit(target: Node, combo_step: int, is_kill: bool)
signal pogo_bounced()
signal charge_tier_reached(tier: int)
signal charge_released(tier: int, is_perfect: bool, aim: Vector2)
signal charge_expired()
signal weapon_switched(weapon_id: String, is_cancel_entry: bool)
signal combo_tech_triggered(text: String)

# 战斗手感参数（外置供 @export 和 F1 面板实时微调，切武器时按 WeaponDB 动态刷新）
@export var allow_air_combo_charge: bool = true
@export var combo_reset_time: float = 1.80
@export var attack_buffer_time: float = 0.14
@export var light_cooldown: float = 0.18
@export var heavy_cooldown: float = 0.34
@export var light_range: float = 54.0
@export var heavy_range: float = 74.0
@export var light_damage: int = 1
@export var heavy_damage: int = 2
@export var knockback_mult: float = 1.0
@export var lunge_speed: float = 115.0
@export var heavy_magnet_range: float = 115.0
@export var heavy_magnet_step: float = 28.0

# 长按 J 三段逐级蓄力参数
@export var charge_hold_delay: float = 0.16
@export var charge_full_time: float = 1.55
@export var charge_perfect_window: float = 0.35
@export var charge_max_hold_after_full: float = 2.0
@export var charge_range: float = 98.0
@export var charge_lunge_speed: float = 270.0
@export var charge_cooldown: float = 0.42

# 顿帧与震屏基准值
@export var light_hitstop: float = 0.045
@export var heavy_hitstop: float = 0.095
@export var kill_hitstop: float = 0.115
@export var light_shake: float = 3.2
@export var heavy_shake: float = 7.5
@export var kill_shake: float = 9.5

var body: CharacterBody2D = null
var weapon_vfx: WeaponVfxBase = null
var _vfx_map: Dictionary = {}

# ===== 双武器槽位（000号开局只有断刃，拿到第 2 把武器解锁 Q 键秒切！） =====
var weapons: Array[String] = ["katana"]
var active_idx: int = 0

var hit_combo_count: int = 0
var combo_step: int = 0
var _light_swing_toggle: int = 0
var _attack_cd: float = 0.0
var _combo_timer: float = 0.0
var _attack_buffer: float = 0.0
var _air_hang_left: int = 1

# ===== 6 套按键衔接状态 =====
var _since_last_attack: float = 9.0         # 鬼泣式停顿派生计时（动态基于当前武器 light_cooldown！）
var _pause_cue_played: bool = false         # 停顿窗口开启瞬间的刀身金闪提示（零误触、节奏清晰！）
var _switch_cancel_timer: float = 0.0       # Q 键瞬切派生窗口（挥刀/冲刺/弹反/慢放后 0.58s 内）
var _meteor_cd: float = 0.0                 # 空中切重锤陨星砸地防无限刷冷却
var _meteor_trail_timer: float = 0.0        # 陨星下坠火焰拖尾计时
var _dash_attack_timer: float = 0.0         # Shift 冲刺后 0.38s 内接 J 触发冲刺突刺
var _meteor_slam_active: bool = false       # 空中瞬切重锤「陨星砸地」下坠状态
var _air_hit_streak: int = 0                # 空中命中连击计数（触发登龙下劈）
var _fast_charge_active: bool = false       # 黑猴式切手技：连击命中后长按J蓄力翻倍
var _fast_charge_window: float = 0.0        # 命中2刀后保留 1.25s 切手技快蓄资格（彻底修复第3下吞层数Bug！）

# 蓄力状态
var is_charging: bool = false
var charge_elapsed: float = 0.0
var charge_tier: int = 0
var _hold_time: float = 0.0
var _charge_cancelled_until_release: bool = false
var _charge_spark_timer: float = 0.0
var _counter_max_charge_timer: float = 0.0

func _ready() -> void:
	body = get_parent() as CharacterBody2D
	for child in get_children():
		if child is WeaponVfxBase:
			weapon_vfx = child
			_vfx_map["katana"] = child
			break
	if not _vfx_map.has("katana"):
		var kv = KatanaVfxScript.new()
		add_child(kv)
		_vfx_map["katana"] = kv
		weapon_vfx = kv
	var hv = HammerVfxScript.new()
	add_child(hv)
	_vfx_map["hammer"] = hv
	_apply_weapon_stats("katana")

func get_active_weapon_id() -> String:
	return weapons[active_idx] if active_idx < weapons.size() else "katana"

func get_active_weapon_data() -> Dictionary:
	return WeaponDB.get_weapon(get_active_weapon_id())

func has_second_weapon() -> bool:
	return weapons.size() >= 2

func get_offhand_weapon_id() -> String:
	if weapons.size() < 2:
		return ""
	return weapons[(active_idx + 1) % weapons.size()]

func add_weapon(weapon_id: String) -> bool:
	if weapons.has(weapon_id):
		return false
	if weapons.size() < 2:
		weapons.append(weapon_id)
	else:
		weapons[active_idx] = weapon_id
		_apply_weapon_stats(weapon_id)
	return true

func _apply_weapon_stats(weapon_id: String) -> void:
	var w = WeaponDB.get_weapon(weapon_id)
	light_cooldown = w["light_cd"]
	heavy_cooldown = w["heavy_cd"]
	light_range = w["light_range"]
	heavy_range = w["heavy_range"]
	light_damage = w["light_damage"]
	heavy_damage = w["heavy_damage"]
	charge_full_time = w["charge_full_time"]
	charge_range = w["charge_range"]
	knockback_mult = w["knockback_mult"]
	lunge_speed = w["lunge_speed"]
	heavy_magnet_step = w["magnet_step"]
	if _vfx_map.has(weapon_id):
		weapon_vfx = _vfx_map[weapon_id]

func notify_dashed() -> void:
	_dash_attack_timer = 0.38
	open_switch_cancel_window(0.45)

func open_switch_cancel_window(dur: float = 0.58) -> void:
	_switch_cancel_timer = max(_switch_cancel_timer, dur)

func is_pause_combo_window() -> bool:
	# 动态基于当前武器轻击间隔：狂按 J-J-J 必出正常第 3 段重斩；刻意稍停 0.16s~0.64s 必出节奏衍生技！
	var p_start = light_cooldown + 0.16
	var p_end = light_cooldown + 0.64
	return hit_combo_count >= 2 and _since_last_attack >= p_start and _since_last_attack <= p_end and not is_charging

func get_charge_ratio() -> float:
	return clamp(charge_elapsed / max(charge_full_time, 0.1), 0.0, 1.0)

func is_charge_perfect_window() -> bool:
	return is_charging and charge_tier >= 3 and charge_elapsed <= (charge_full_time + charge_perfect_window)

func is_charge_expiring_soon() -> bool:
	return is_charging and charge_tier >= 3 and charge_elapsed >= (charge_full_time + charge_max_hold_after_full - 0.6)

func is_heavy_ready() -> bool:
	return hit_combo_count >= 2

func is_counter_ready() -> bool:
	return _counter_max_charge_timer > 0.0

func grant_perfect_counter() -> void:
	_counter_max_charge_timer = 1.8
	open_switch_cancel_window(0.85)

func cancel_charge() -> void:
	is_charging = false
	charge_elapsed = 0.0
	charge_tier = 0
	_hold_time = 0.0
	_fast_charge_active = false
	_charge_cancelled_until_release = true
	_charge_spark_timer = 0.0

func try_switch_weapon(aim_dir: Vector2) -> bool:
	if weapons.size() < 2 or body == null:
		return false
	cancel_charge()
	_charge_cancelled_until_release = false
	active_idx = (active_idx + 1) % weapons.size()
	var new_id = get_active_weapon_id()
	_apply_weapon_stats(new_id)

	var is_air_hammer_drop = (new_id == "hammer" and not body.is_on_floor() and _meteor_cd <= 0.0)
	var is_cancel = _switch_cancel_timer > 0.0 or JuiceManager.is_in_slowmo() or is_air_hammer_drop
	_switch_cancel_timer = 0.0
	_attack_cd = 0.08
	emit_signal("weapon_switched", new_id, is_cancel)

	if is_cancel:
		if is_air_hammer_drop:
			_meteor_cd = 0.85
		_execute_switch_entry(new_id, aim_dir)
	else:
		JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 24.0, 2.5, Color(0.7, 0.9, 1.0), 0.14)
		JuiceManager.play_swing_sfx(1)
	return true

func tick(delta: float, attack_pressed: bool, attack_held: bool, aim_dir: Vector2) -> void:
	if not body:
		return

	if body.is_on_floor() or body.is_on_wall_only():
		_air_hang_left = 1
		if body.is_on_floor():
			_air_hit_streak = 0
			# 陨星下砸落地爆发！
			if _meteor_slam_active:
				_meteor_slam_active = false
				_detonate_meteor_slam()
	elif _meteor_slam_active:
		# 陨星下砸途中持续喷射熔岩烈焰残影！
		_meteor_trail_timer -= delta
		if _meteor_trail_timer <= 0.0:
			_meteor_trail_timer = 0.022
			JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(18, 24), Color(1.0, 0.42, 0.15), 0.16)
			JuiceManager.spawn_burst(body.get_parent(), body.global_position, Vector2.UP, Color(1.0, 0.78, 0.25), 3, 0.15, 0.8)

	_attack_cd = max(0.0, _attack_cd - delta)
	_counter_max_charge_timer = max(0.0, _counter_max_charge_timer - delta)
	_switch_cancel_timer = max(0.0, _switch_cancel_timer - delta)
	_dash_attack_timer = max(0.0, _dash_attack_timer - delta)
	_fast_charge_window = max(0.0, _fast_charge_window - delta)
	_meteor_cd = max(0.0, _meteor_cd - delta)
	_since_last_attack += delta

	# 鬼泣停顿窗口刚开启时：触发一次清脆刀锷金闪 + 提示微音，让节奏点肉眼可见！
	if is_pause_combo_window() and not _pause_cue_played:
		_pause_cue_played = true
		JuiceManager.spawn_shockwave(body.get_parent(), body.global_position + aim_dir * 12.0, 22.0, 2.5, Color(1.0, 0.92, 0.32), 0.15)
		JuiceManager.play_charge_ready_sfx(1)

	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			hit_combo_count = 0
			combo_step = 0

	if not attack_held:
		_charge_cancelled_until_release = false
		_hold_time = 0.0
		if is_charging:
			var released_tier = charge_tier
			var is_perfect = is_charge_perfect_window()
			is_charging = false
			charge_elapsed = 0.0
			charge_tier = 0
			_fast_charge_active = false
			_charge_spark_timer = 0.0
			if released_tier >= 1:
				_execute_charge_attack(aim_dir, released_tier, is_perfect)
			return

	if attack_pressed:
		_attack_buffer = attack_buffer_time
		_hold_time = 0.0
	else:
		_attack_buffer = max(0.0, _attack_buffer - delta)

	if not is_charging and _attack_buffer > 0.0 and _attack_cd <= 0.0:
		_attack_buffer = 0.0
		_execute_attack(aim_dir)

	# 长按 J 转入三段蓄力（黑猴式切手技：连段命中后 1.25s 内长按 J 蓄力速度翻倍且直接 1 段起蓄！）
	if attack_held and not _charge_cancelled_until_release:
		_hold_time += delta
		if not is_charging and _hold_time >= charge_hold_delay:
			is_charging = true
			_fast_charge_active = (hit_combo_count >= 2 or _fast_charge_window > 0.0)
			_fast_charge_window = 0.0
			# 切手技直接从 1 段起蓄并双倍加速！
			charge_elapsed = charge_full_time * 0.32 if _fast_charge_active else 0.0
			charge_tier = 1 if _fast_charge_active else 0
			_charge_spark_timer = 0.0
			if _fast_charge_active:
				JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 34.0, 3.5, Color(0.35, 0.98, 1.0), 0.18)
				JuiceManager.play_charge_ready_sfx(1)
				emit_signal("combo_tech_triggered", "切手技·极速蓄力!")
		if is_charging:
			var rate = 2.05 if _fast_charge_active else 1.0
			charge_elapsed += delta * rate
			if charge_elapsed >= charge_full_time + charge_max_hold_after_full:
				cancel_charge()
				JuiceManager.spawn_burst(body.get_parent(), body.global_position, Vector2.UP, Color(0.65, 0.7, 0.8), 10, 0.24, 0.7)
				emit_signal("charge_expired")
				return
			var ratio = get_charge_ratio()
			var new_tier = 0
			if ratio >= 1.0:
				new_tier = 3
			elif ratio >= 0.62:
				new_tier = 2
			elif ratio >= 0.28:
				new_tier = 1
			if new_tier > charge_tier:
				charge_tier = new_tier
				JuiceManager.play_charge_ready_sfx(charge_tier)
				emit_signal("charge_tier_reached", charge_tier)

			if charge_tier >= 2:
				_charge_spark_timer -= delta
				if _charge_spark_timer <= 0.0:
					var col = Color(1.0, 0.95, 0.45) if charge_tier >= 3 else Color(1.0, 0.35, 0.85)
					JuiceManager.spawn_burst(body.get_parent(), body.global_position, Vector2.UP, col, 3 if charge_tier == 2 else 5, 0.16, 0.65)
					_charge_spark_timer = 0.10 if charge_tier >= 3 else 0.16

func _execute_attack(aim_dir: Vector2) -> void:
	# 1. 精准弹反派生：直接瞬发满蓄力重击！
	if _counter_max_charge_timer > 0.0:
		_counter_max_charge_timer = 0.0
		_execute_charge_attack(aim_dir, 3, true)
		return

	var aim = aim_dir.normalized() if aim_dir.length() > 0.01 else Vector2.RIGHT

	# 2. 鬼泣式节奏停顿派生（J -> J -> 稍停 0.24s~0.68s -> J）
	if is_pause_combo_window():
		_execute_pause_combo(aim)
		return

	var is_dash_atk = _dash_attack_timer > 0.0
	_dash_attack_timer = 0.0
	if is_dash_atk and "movement" in body and body.movement and body.movement.has_method("cancel_dash_for_action"):
		body.movement.cancel_dash_for_action()
	var in_slowmo = JuiceManager.is_in_slowmo()

	var is_heavy = (hit_combo_count >= 2)
	if is_heavy:
		combo_step = 3
		hit_combo_count = 0
		_combo_timer = 0.0
	else:
		_light_swing_toggle = (_light_swing_toggle % 2) + 1
		combo_step = _light_swing_toggle
		if allow_air_combo_charge:
			hit_combo_count = min(hit_combo_count + 1, 2)
			_combo_timer = combo_reset_time

	_since_last_attack = 0.0
	_pause_cue_played = false
	_attack_cd = heavy_cooldown if is_heavy else light_cooldown
	open_switch_cancel_window(0.55)

	# 轻重击智能微追身磁吸（消除差几像素挥空的割裂感！）
	var mag_step = heavy_magnet_step if is_heavy else 14.0
	if mag_step > 0.0 and abs(aim.y) < 0.5:
		var best_enemy: Node2D = _find_magnet_target(aim)
		if best_enemy != null:
			var to_target = best_enemy.global_position - body.global_position
			var dist = to_target.length()
			if dist > 26.0 and dist <= (heavy_magnet_range if is_heavy else light_range + 22.0):
				var pull_dir = Vector2(sign(to_target.x), 0.0) if body.is_on_floor() else to_target.normalized()
				var pull_dist = min(dist - 24.0, mag_step)
				if is_heavy:
					JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(14, 22), Color(1.0, 0.3, 0.8), 0.12)
				body.move_and_collide(pull_dir * pull_dist)

	# 挥刀前冲（冲刺接 J 获得全 8 方向高速贯穿突刺；空中限 1 次托举防起飞）
	if is_dash_atk:
		body.velocity = aim * 290.0 if not body.is_on_floor() else Vector2(aim.x * 310.0, min(body.velocity.y, aim.y * 180.0))
		JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(14, 22), Color(0.35, 0.98, 1.0), 0.16)
	elif body.is_on_floor():
		body.velocity.x += aim.x * lunge_speed * (1.25 if is_heavy else 1.0)
	elif _air_hang_left > 0:
		_air_hang_left -= 1
		body.velocity.x += aim.x * lunge_speed * 0.55
		if body.velocity.y > 25.0:
			body.velocity.y = 25.0

	if weapon_vfx:
		if is_dash_atk:
			weapon_vfx.play_dash_attack(body.get_parent(), body.global_position, aim)
		else:
			weapon_vfx.play_swing(body.get_parent(), body.global_position, aim, combo_step)
	JuiceManager.play_swing_sfx(3 if is_dash_atk else combo_step)
	emit_signal("attack_started", combo_step, aim)

	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var reach = (heavy_range if is_heavy else (light_range * (loadout.get_light_range_mult() if loadout else 1.0))) * (1.32 if is_dash_atk else 1.0)
	var base_dmg = heavy_damage if is_heavy else light_damage
	var dmg = base_dmg + (1 if is_dash_atk else 0) + (loadout.get_attack_bonus_damage(is_heavy or is_dash_atk, in_slowmo) if loadout else 0)
	if in_slowmo:
		dmg = int(ceil(float(dmg) * 1.6))  # 慢放背刺暴击派生！

	var is_launcher = (aim.y < -0.6)  # W+J / 斜上斩自带强力挑飞浮空效果！
	var is_down_slash = (aim.y > 0.6 and not body.is_on_floor())
	var kb_power = (310.0 if is_heavy else 190.0) * knockback_mult
	var kb_up = -465.0 if is_launcher else ((-150.0 if is_heavy else -90.0) * knockback_mult)
	var reach_eff = reach * (1.20 if (is_launcher or is_down_slash) else 1.0)

	_hit_world_props(reach_eff, aim)

	var hit_any = false
	var killed_any = false
	var launched_any = false
	var juggled_air_hit = false
	var facing_x = body.movement.facing if ("movement" in body and body.movement) else (sign(aim.x) if abs(aim.x) > 0.1 else 1.0)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var to_enemy = enemy.global_position - body.global_position
		var dist = to_enemy.length()
		var in_cone = dist < 26.0 or to_enemy.normalized().dot(aim) > 0.1
		# W+J 上挑宽扇形捞人 & S+J 空中下劈宽容错箱
		if not in_cone and is_launcher:
			if to_enemy.x * facing_x >= -16.0 and to_enemy.y <= 26.0 and to_enemy.y >= -reach_eff:
				in_cone = true
		elif not in_cone and is_down_slash:
			if abs(to_enemy.x) <= 34.0 and to_enemy.y >= -10.0 and to_enemy.y <= reach_eff:
				in_cone = true
		if dist <= reach_eff and in_cone:
			# 持盾防暴兵正面盾判定：重锤重击 / 重锤冲刺猛击 / 慢放背刺均可直接破盾！
			var breaks_shield = (get_active_weapon_id() == "hammer" and (is_heavy or is_dash_atk)) or in_slowmo
			if enemy.has_method("check_front_shield"):
				var shield_res = enemy.check_front_shield(body.global_position, breaks_shield)
				if shield_res == "blocked":
					body.velocity.x = -sign(to_enemy.x) * 140.0
					continue
			hit_any = true
			var enemy_airborne = not enemy.is_on_floor()
			var kb = Vector2(facing_x * 26.0 if is_launcher else aim.x * kb_power, kb_up)
			if not is_launcher and not is_down_slash and enemy_airborne:
				# 空中平A打浮空怪：水平微收拢，垂直托住不掉下来！
				kb = Vector2(facing_x * 42.0, -165.0)
			var killed = h.take_damage(dmg, kb, is_heavy or is_launcher or in_slowmo)
			if not killed:
				if is_launcher:
					launched_any = true
					var ideal_x = body.global_position.x + facing_x * 32.0
					var l_vy = -395.0 if ("is_heavy" in enemy and enemy.is_heavy) else -465.0
					if enemy.has_method("apply_launch_juggle"):
						enemy.apply_launch_juggle(l_vy, 0.90, ideal_x)
					# 脚底拔地冲击圈 + 垂直升龙气柱线！
					var epos = enemy.global_position
					JuiceManager.spawn_shockwave(body.get_parent(), epos + Vector2(0, 10), 38.0, 3.5, Color(0.35, 0.96, 1.0), 0.18)
					JuiceManager.spawn_burst(body.get_parent(), epos + Vector2(0, 8), Vector2.UP, Color(0.5, 0.98, 1.0), 14, 0.28, 1.35)
				elif is_down_slash and enemy_airborne and enemy.has_method("apply_aerial_spike"):
					# 空中 S+J 命中浮空怪：暴力扣杀砸向地面！
					enemy.apply_aerial_spike(aim.x * 130.0, 640.0)
				elif enemy_airborne:
					juggled_air_hit = true
					if enemy.has_method("apply_launch_juggle"):
						enemy.apply_launch_juggle(-165.0, 0.55)
			if not is_heavy and loadout:
				loadout.on_light_hit()
			if killed:
				killed_any = true
				if is_heavy and loadout:
					loadout.on_heavy_or_skill_kill()
			if weapon_vfx:
				weapon_vfx.play_hit(body.get_parent(), enemy.global_position, aim, combo_step, killed)
			emit_signal("attack_hit", enemy, combo_step, killed)

	if hit_any:
		open_switch_cancel_window(0.58)
		# 只要连击命中，刷新 1.25s 黑猴切手技快蓄窗口！
		if is_heavy or hit_combo_count >= 2:
			_fast_charge_window = 1.25
		if launched_any:
			# 挑飞命中正反馈：玩家微垫步上提 + 开启 0.55s 免费追空高跳窗口！
			if body.is_on_floor():
				body.velocity.y = min(body.velocity.y, -115.0)
			elif body.velocity.y > -150.0:
				body.velocity.y = -150.0
			if "movement" in body and body.movement and body.movement.has_method("grant_launch_chase"):
				body.movement.grant_launch_chase(0.55)
		elif juggled_air_hit and not body.is_on_floor() and not is_down_slash:
			# 空中追砍浮空怪：玩家同步微滞空（仅命中真怪触发，空挥绝不飞天！）
			body.velocity.y = min(body.velocity.y, -125.0)

		if is_dash_atk:
			emit_signal("combo_tech_triggered", "冲刺突刺斩!")
		elif in_slowmo:
			emit_signal("combo_tech_triggered", "慢放暴击背刺!")
		elif launched_any:
			emit_signal("combo_tech_triggered", "升龙挑飞! 按[空格]追空连斩!")

		if not is_heavy and not allow_air_combo_charge:
			hit_combo_count = min(hit_combo_count + 1, 2)
			_combo_timer = combo_reset_time
			if hit_combo_count >= 2:
				_fast_charge_window = 1.25

		if not body.is_on_floor():
			_air_hit_streak += 1

		# 空中下劈命中敌人：触发 POGO（附 0.18s 防换血无敌保护）；若已有空中连击则派生「登龙扣杀下劈」！
		if is_down_slash:
			body.velocity.y = -340.0
			_air_hang_left = 1
			if body.has_method("grant_invuln"):
				body.grant_invuln(0.18)
			if _air_hit_streak >= 2:
				JuiceManager.spawn_shockwave(body.get_parent(), body.global_position + Vector2(0, 18), 82.0, 5.5, Color(0.3, 0.95, 1.0), 0.24)
				emit_signal("combo_tech_triggered", "登龙扣杀下劈!")
			emit_signal("pogo_bounced")

		if killed_any:
			JuiceManager.hitstop(kill_hitstop)
			JuiceManager.shake(kill_shake)
			JuiceManager.play_hit_sfx(combo_step, true)
		elif is_heavy or is_dash_atk or launched_any or in_slowmo:
			JuiceManager.hitstop(0.075 if (launched_any or is_dash_atk) else heavy_hitstop)
			JuiceManager.shake(6.2 if (launched_any or is_dash_atk) else heavy_shake)
			JuiceManager.play_hit_sfx(3, false)
		else:
			JuiceManager.hitstop(light_hitstop)
			JuiceManager.shake(light_shake)
			JuiceManager.play_hit_sfx(combo_step, false)

# ===== 鬼泣式节奏停顿派生（J -> J -> 稍停 0.25s -> J） =====
func _execute_pause_combo(aim: Vector2) -> void:
	hit_combo_count = 0
	_combo_timer = 0.0
	_since_last_attack = 0.0
	_attack_cd = heavy_cooldown + 0.05
	var w_id = get_active_weapon_id()
	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var bonus = loadout.get_attack_bonus_damage(true, JuiceManager.is_in_slowmo()) if loadout else 0

	if weapon_vfx:
		weapon_vfx.play_pause_combo(body.get_parent(), body.global_position, aim)
	JuiceManager.play_charge_release_sfx(2, false)
	open_switch_cancel_window(0.55)

	if w_id == "hammer":
		# 重锤节奏派生：「三连走廊地震波」（沿前方 210px 地面炸翻一排敌人！）
		emit_signal("combo_tech_triggered", "节奏派生·三连地震波!")
		var dir_x = sign(aim.x) if abs(aim.x) > 0.1 else 1.0
		_hit_world_props(140.0, Vector2(dir_x, 0.0))
		var hit_any = false
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
				continue
			var h: HealthComponent = enemy.get_health()
			if h == null or h.is_dead:
				continue
			var rel = enemy.global_position - body.global_position
			if abs(rel.y) <= 60.0 and rel.x * dir_x >= -15.0 and rel.x * dir_x <= 215.0:
				if enemy.has_method("check_front_shield"):
					enemy.check_front_shield(body.global_position, true)
				hit_any = true
				var killed = h.take_damage(4 + bonus, Vector2(dir_x * 260.0, -240.0), true)
				if not killed and enemy.has_method("apply_parry_stun"):
					enemy.apply_parry_stun(1.1, Vector2(dir_x, 0.0))
				if killed and loadout:
					loadout.on_heavy_or_skill_kill()
				emit_signal("attack_hit", enemy, 3, killed)
		JuiceManager.hitstop(0.09 if hit_any else 0.04)
		JuiceManager.shake(9.5)
	else:
		# 太刀节奏派生：「剑鞘拼刀斩」（自带 0.14s 自动弹反窗口 + 宽弧 3 伤斩！）
		emit_signal("combo_tech_triggered", "节奏派生·剑鞘拼刀斩!")
		if "parry" in body and body.parry:
			body.parry.active_elapsed = 0.0  # 进攻自带精准弹反窗口！
		_hit_world_props(85.0, aim)
		var hit_any = false
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
				continue
			var h: HealthComponent = enemy.get_health()
			if h == null or h.is_dead:
				continue
			var to_e = enemy.global_position - body.global_position
			if to_e.length() <= 82.0 and (to_e.length() < 26.0 or to_e.normalized().dot(aim) > -0.1):
				hit_any = true
				var killed = h.take_damage(3 + bonus, aim * 280.0 + Vector2(0, -140.0), true)
				if killed and loadout:
					loadout.on_heavy_or_skill_kill()
				emit_signal("attack_hit", enemy, 3, killed)
		if hit_any:
			JuiceManager.hitstop(0.085)
			JuiceManager.shake(7.5)
			JuiceManager.play_hit_sfx(3, false)

# ===== Q 键双武器瞬切派生（Switch Cancel） =====
func _execute_switch_entry(new_weapon_id: String, aim_dir: Vector2) -> void:
	var aim = aim_dir.normalized() if aim_dir.length() > 0.01 else Vector2.RIGHT
	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var bonus = loadout.get_attack_bonus_damage(true, JuiceManager.is_in_slowmo()) if loadout else 0

	if new_weapon_id == "hammer":
		if not body.is_on_floor():
			# 空中瞬切重锤：「陨星垂直下砸」高速砸地爆 130px 熔岩大震荡波！
			_meteor_slam_active = true
			body.velocity = Vector2(aim.x * 90.0, 680.0)
			if body.has_method("grant_invuln"):
				body.grant_invuln(0.35)
			emit_signal("combo_tech_triggered", "瞬切重锤·陨星砸地!")
			JuiceManager.play_swing_sfx(3)
			return
		# 地面瞬切重锤：震荡横扫
		emit_signal("combo_tech_triggered", "瞬切重锤·震荡横扫!")
		if weapon_vfx:
			weapon_vfx.play_switch_entry(body.get_parent(), body.global_position, aim, false)
		_hit_world_props(92.0, aim)
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
				continue
			var h: HealthComponent = enemy.get_health()
			if h == null or h.is_dead:
				continue
			var rel = enemy.global_position - body.global_position
			if rel.length() <= 96.0:
				if enemy.has_method("check_front_shield"):
					enemy.check_front_shield(body.global_position, true)
				var d = rel.normalized() if rel.length() > 2.0 else aim
				var killed = h.take_damage(3 + bonus, d * 340.0 + Vector2(0, -160.0), true)
				if not killed and enemy.has_method("apply_parry_stun"):
					enemy.apply_parry_stun(0.9, d)
				if killed and loadout:
					loadout.on_heavy_or_skill_kill()
				emit_signal("attack_hit", enemy, 3, killed)
		JuiceManager.hitstop(0.085)
		JuiceManager.shake(8.5)
		JuiceManager.play_charge_release_sfx(2, false)
	else:
		# 瞬切太刀：「居合拉回斩」（双弧十字斩 + 真空回吸把前方怪直接拽回刀前！）
		emit_signal("combo_tech_triggered", "瞬切太刀·居合拉回斩!")
		body.velocity.x = aim.x * 210.0
		if weapon_vfx:
			weapon_vfx.play_switch_entry(body.get_parent(), body.global_position, aim, false)
		_hit_world_props(92.0, aim)
		var face_x = sign(aim.x) if abs(aim.x) > 0.1 else (body.movement.facing if "movement" in body else 1.0)
		var snap_x = body.global_position.x + face_x * 30.0
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
				continue
			var h: HealthComponent = enemy.get_health()
			if h == null or h.is_dead:
				continue
			var rel = enemy.global_position - body.global_position
			if rel.length() <= 96.0 and (rel.length() < 30.0 or rel.normalized().dot(aim) > -0.1):
				var killed = h.take_damage(2 + bonus, Vector2(-face_x * 120.0, -185.0), true)
				if not killed:
					enemy.global_position.x = lerpf(enemy.global_position.x, snap_x, 0.65)
					if enemy.has_method("apply_launch_juggle"):
						enemy.apply_launch_juggle(-185.0, 0.42, snap_x)
				if killed and loadout:
					loadout.on_heavy_or_skill_kill()
				emit_signal("attack_hit", enemy, 2, killed)
		JuiceManager.hitstop(0.075)
		JuiceManager.shake(6.5)
		JuiceManager.play_blink_slash_sfx()

func _detonate_meteor_slam() -> void:
	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var bonus = loadout.get_attack_bonus_damage(true, JuiceManager.is_in_slowmo()) if loadout else 0
	if weapon_vfx:
		weapon_vfx.play_switch_entry(body.get_parent(), body.global_position, Vector2.DOWN, true)
	_hit_world_props(135.0, Vector2.DOWN)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var rel = enemy.global_position - body.global_position
		if rel.length() <= 135.0:
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(body.global_position, true)
			var d = rel.normalized() if rel.length() > 2.0 else Vector2.UP
			var killed = h.take_damage(4 + bonus, d * 360.0 + Vector2(0, -240.0), true)
			if not killed and enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.4, d)
			if killed and loadout:
				loadout.on_heavy_or_skill_kill()
			emit_signal("attack_hit", enemy, 3, killed)
	JuiceManager.hitstop(0.115)
	JuiceManager.shake(12.0)
	JuiceManager.play_charge_release_sfx(3, true)

func _hit_world_props(reach: float, aim: Vector2) -> void:
	for door in get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			var to_d = door.global_position - body.global_position
			if to_d.length() <= reach + 14.0 and (to_d.length() < 28.0 or to_d.normalized().dot(aim) > -0.1):
				door.smash(aim.x if abs(aim.x) > 0.1 else sign(to_d.x))
	for barrel in get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			var to_b = barrel.global_position - body.global_position
			if to_b.length() <= reach + 12.0 and (to_b.length() < 28.0 or to_b.normalized().dot(aim) > -0.1):
				barrel.detonate()
	for laser in get_tree().get_nodes_in_group("lasers"):
		if is_instance_valid(laser) and laser.is_active:
			if laser.get_switch_pos().distance_to(body.global_position) <= reach + 12.0:
				laser.disable_gate()

func _find_magnet_target(aim: Vector2) -> Node2D:
	var best: Node2D = null
	var best_dist: float = heavy_magnet_range
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var to_e = enemy.global_position - body.global_position
		var dist = to_e.length()
		if dist <= best_dist and dist > 1.0 and to_e.normalized().dot(aim) > 0.25:
			best_dist = dist
			best = enemy
	return best

func _execute_charge_attack(aim_dir: Vector2, tier: int, is_perfect: bool) -> void:
	var aim = aim_dir.normalized() if aim_dir.length() > 0.01 else Vector2.RIGHT
	_attack_cd = 0.24 if tier == 1 else (0.34 if tier == 2 else charge_cooldown)
	hit_combo_count = 0
	_combo_timer = 0.0
	_since_last_attack = 0.0

	var lunge_mult = 0.55 if tier == 1 else (0.85 if tier == 2 else (1.3 if is_perfect else 1.05))
	if body.is_on_floor():
		body.velocity.x = aim.x * charge_lunge_speed * lunge_mult
	elif _air_hang_left > 0:
		_air_hang_left -= 1
		body.velocity.x = aim.x * charge_lunge_speed * lunge_mult * 0.65
		if body.velocity.y > 20.0:
			body.velocity.y = 20.0
	var img_col = Color(0.25, 0.95, 1.0) if tier == 1 else (Color(1.0, 0.3, 0.85) if tier == 2 else Color(1.0, 0.92, 0.3))
	JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(16, 22), img_col, 0.16)

	if weapon_vfx:
		weapon_vfx.play_charge_release(body.get_parent(), body.global_position, aim, tier, is_perfect)
	JuiceManager.play_charge_release_sfx(tier, is_perfect)
	emit_signal("charge_released", tier, is_perfect, aim)

	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var in_slowmo = JuiceManager.is_in_slowmo()
	var bone_bonus = loadout.consume_bone_stacks(in_slowmo) if loadout else 0
	var blackout_blast = (loadout != null and loadout.has_combo_blackout and in_slowmo)

	if tier >= 3 and body.has_method("grant_invuln"):
		body.grant_invuln(0.32)
		JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 96.0, 5.0, Color(1.0, 0.9, 0.35), 0.24)

	var range_mult = loadout.get_charge_range_mult() if loadout else 1.0
	var reach = (74.0 if tier == 1 else (90.0 if tier == 2 else (charge_range * (1.22 if is_perfect else 1.08)))) * range_mult
	if blackout_blast:
		reach *= 1.35
		JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 130.0, 7.0, Color(1.0, 0.2, 0.55), 0.30)

	var hammer_bonus = 2 if get_active_weapon_id() == "hammer" else 0
	var base_dmg = (3 if tier == 1 else (4 if tier == 2 else (6 if is_perfect else 5))) + hammer_bonus
	var dmg = base_dmg + bone_bonus + (3 if blackout_blast else 0) + (loadout.get_attack_bonus_damage(true, in_slowmo) if loadout else 0)
	var stun_dur = 0.45 if tier == 1 else (0.85 if tier == 2 else (1.5 if is_perfect else 1.25))
	var kb_power = (260.0 if tier == 1 else (340.0 if tier == 2 else (440.0 if is_perfect else 380.0))) * knockback_mult
	var kb_up = (-125.0 if tier == 1 else (-160.0 if tier == 2 else (-200.0 if is_perfect else -175.0))) * knockback_mult

	_hit_world_props(reach, aim)

	var hit_any = false
	var killed_any = false
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var to_enemy = enemy.global_position - body.global_position
		var dist = to_enemy.length()
		var hit_cone = (tier >= 3 or blackout_blast or dist < 34.0 or to_enemy.normalized().dot(aim) > -0.1)
		if dist <= reach and hit_cone:
			# 任何蓄力重击都可以直接砸碎持盾防暴兵的正面盾！
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(body.global_position, true)
			hit_any = true
			var kb = (to_enemy.normalized() if dist > 2.0 else aim) * kb_power + Vector2(0.0, kb_up)
			var killed = h.take_damage(dmg, kb, true)
			if killed:
				killed_any = true
				if loadout:
					loadout.on_heavy_or_skill_kill()
			if enemy.has_method("apply_parry_stun") and not killed:
				enemy.apply_parry_stun(stun_dur, aim)
			if weapon_vfx:
				weapon_vfx.play_hit(body.get_parent(), enemy.global_position, aim, 3 if tier >= 2 else 2, killed)
			emit_signal("attack_hit", enemy, 3 if tier >= 2 else 2, killed)

	if hit_any:
		open_switch_cancel_window(0.55)
		if aim.y > 0.6 and not body.is_on_floor():
			body.velocity.y = -325.0 - float(tier) * 18.0
			emit_signal("pogo_bounced")
		var hs = 0.06 if tier == 1 else (0.10 if tier == 2 else (0.15 if (is_perfect or killed_any) else 0.12))
		var sh = 5.0 if tier == 1 else (8.0 if tier == 2 else (12.0 if (is_perfect or killed_any) else 9.5))
		JuiceManager.hitstop(hs)
		JuiceManager.shake(sh)
		JuiceManager.play_hit_sfx(3 if tier >= 2 else 2, killed_any)
	else:
		JuiceManager.shake(1.5 if tier == 1 else (3.0 if tier == 2 else (5.0 if is_perfect else 3.5)))
