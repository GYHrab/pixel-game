extends Node
class_name CombatComponent

signal attack_started(combo_step: int, aim: Vector2)
signal attack_hit(target: Node, combo_step: int, is_kill: bool)
signal pogo_bounced()
signal charge_tier_reached(tier: int)
signal charge_released(tier: int, is_perfect: bool, aim: Vector2)
signal charge_expired()

# 战斗手感参数（外置供 @export 和 F1 面板实时微调）
@export var allow_air_combo_charge: bool = true  # 空挥轻击也能攒连击存重斩（可在 F1 面板一键切换对比）
@export var combo_reset_time: float = 1.80
@export var attack_buffer_time: float = 0.14
@export var light_cooldown: float = 0.18
@export var heavy_cooldown: float = 0.34
@export var light_range: float = 54.0
@export var heavy_range: float = 72.0
@export var light_damage: int = 1
@export var heavy_damage: int = 2
@export var knockback_mult: float = 1.0
@export var lunge_speed: float = 115.0
@export var heavy_magnet_range: float = 115.0
@export var heavy_magnet_step: float = 28.0

# 长按 J 三段逐级蓄力重击参数（点按零延迟出刀，按住超过阈值无缝转蓄力）
@export var charge_hold_delay: float = 0.16      # 按住 J 超过此时间进入蓄力态
@export var charge_full_time: float = 1.55       # 满 3 段总时长（1段=28%, 2段=62%, 3段=100%）
@export var charge_perfect_window: float = 0.35  # 刚满 3 段后完美释放正反馈窗口
@export var charge_max_hold_after_full: float = 2.0  # 蓄满 3 段后超过 2s 不放自动消散
@export var charge_range: float = 96.0
@export var charge_lunge_speed: float = 270.0
@export var charge_cooldown: float = 0.42

# 顿帧与震屏基准值（会乘上 JuiceManager 的全局倍率）
@export var light_hitstop: float = 0.045
@export var heavy_hitstop: float = 0.095
@export var kill_hitstop: float = 0.115
@export var light_shake: float = 3.2
@export var heavy_shake: float = 7.5
@export var kill_shake: float = 9.5

var body: CharacterBody2D = null
var weapon_vfx: WeaponVfxBase = null

var hit_combo_count: int = 0  # 仅命中敌人时递增：0 -> 1 -> 2（满2后下一刀为重斩）
var combo_step: int = 0
var _light_swing_toggle: int = 0
var _attack_cd: float = 0.0
var _combo_timer: float = 0.0
var _attack_buffer: float = 0.0
var _air_hang_left: int = 1  # 每次滞空最多 1 次微托举，防止空中狂砍起飞

# 蓄力状态（0=未达1段，1=青光1段，2=品红2段，3=金白满蓄3段）
var is_charging: bool = false
var charge_elapsed: float = 0.0
var charge_tier: int = 0
var _hold_time: float = 0.0
var _charge_cancelled_until_release: bool = false
var _charge_spark_timer: float = 0.0
var _counter_max_charge_timer: float = 0.0  # 精准弹反后接平A直出满蓄重击窗口

func _ready() -> void:
	body = get_parent() as CharacterBody2D
	for child in get_children():
		if child is WeaponVfxBase:
			weapon_vfx = child
			break

func set_weapon_vfx(vfx_module: WeaponVfxBase) -> void:
	weapon_vfx = vfx_module

func get_charge_ratio() -> float:
	return clamp(charge_elapsed / max(charge_full_time, 0.1), 0.0, 1.0)

func is_charge_perfect_window() -> bool:
	return is_charging and charge_tier >= 3 and charge_elapsed <= (charge_full_time + charge_perfect_window)

func is_charge_expiring_soon() -> bool:
	return is_charging and charge_tier >= 3 and charge_elapsed >= (charge_full_time + charge_max_hold_after_full - 0.6)

func cancel_charge() -> void:
	is_charging = false
	charge_elapsed = 0.0
	charge_tier = 0
	_hold_time = 0.0
	_charge_cancelled_until_release = true
	_charge_spark_timer = 0.0

func tick(delta: float, attack_pressed: bool, attack_held: bool, aim_dir: Vector2) -> void:
	if not body:
		return

	if body.is_on_floor() or body.is_on_wall_only():
		_air_hang_left = 1

	_attack_cd = max(0.0, _attack_cd - delta)
	_counter_max_charge_timer = max(0.0, _counter_max_charge_timer - delta)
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
			_charge_spark_timer = 0.0
			if released_tier >= 1:
				_execute_charge_attack(aim_dir, released_tier, is_perfect)
			return

	# 点按 J 零延迟瞬发出刀（带输入缓冲）
	if attack_pressed:
		_attack_buffer = attack_buffer_time
		_hold_time = 0.0
	else:
		_attack_buffer = max(0.0, _attack_buffer - delta)

	if not is_charging and _attack_buffer > 0.0 and _attack_cd <= 0.0:
		_attack_buffer = 0.0
		_execute_attack(aim_dir)

	# 按住 J 超过阈值无缝转入三段蓄力
	if attack_held and not _charge_cancelled_until_release:
		_hold_time += delta
		if not is_charging and _hold_time >= charge_hold_delay:
			is_charging = true
			charge_elapsed = 0.0
			charge_tier = 0
			_charge_spark_timer = 0.0
		if is_charging:
			charge_elapsed += delta
			# 满蓄力后超过 2s 未释放：自动消散取消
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

func is_heavy_ready() -> bool:
	return hit_combo_count >= 2

func is_counter_ready() -> bool:
	return _counter_max_charge_timer > 0.0

func grant_perfect_counter() -> void:
	# 精准弹反超高正反馈：1.8s 内点按平 A 直接瞬发 3 段满蓄力重击！
	_counter_max_charge_timer = 1.8

func _execute_attack(aim_dir: Vector2) -> void:
	# 精准弹反派生：直接瞬发满蓄力重击！
	if _counter_max_charge_timer > 0.0:
		_counter_max_charge_timer = 0.0
		_execute_charge_attack(aim_dir, 3, true)
		return

	var aim = aim_dir.normalized() if aim_dir.length() > 0.01 else Vector2.RIGHT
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

	_attack_cd = heavy_cooldown if is_heavy else light_cooldown

	# 第三段重斩软吸附：攻击方向前方小范围内有敌人时，轻轻吸过去一点点（不穿墙）
	if is_heavy and heavy_magnet_step > 0.0:
		var best_enemy: Node2D = _find_magnet_target(aim)
		if best_enemy != null:
			var to_target = best_enemy.global_position - body.global_position
			var dist = to_target.length()
			if dist > 26.0:
				var pull_dir = to_target.normalized()
				var pull_dist = min(dist - 24.0, heavy_magnet_step)
				JuiceManager.spawn_afterimage(body.get_parent(), body.global_position, Vector2(14, 22), Color(1.0, 0.3, 0.8), 0.12)
				body.move_and_collide(pull_dir * pull_dist)
				aim = pull_dir

	# 挥刀微前冲；空中每次滞空最多给 1 次轻托举（绝不向上拉升，防止狂按起飞）
	if body.is_on_floor():
		body.velocity.x += aim.x * lunge_speed * (1.25 if is_heavy else 1.0)
	elif _air_hang_left > 0:
		_air_hang_left -= 1
		body.velocity.x += aim.x * lunge_speed * 0.55
		if body.velocity.y > 25.0:
			body.velocity.y = 25.0

	# 播放模块化武器特效 & 挥刀风声
	if weapon_vfx:
		weapon_vfx.play_swing(body.get_parent(), body.global_position, aim, combo_step)
	JuiceManager.play_swing_sfx(combo_step)
	emit_signal("attack_started", combo_step, aim)

	# 命中判定（接入 LoadoutComponent 的范围/增伤/骨刺叠层被动）
	var loadout: LoadoutComponent = body.loadout if ("loadout" in body) else null
	var in_slowmo = JuiceManager.is_in_slowmo()
	var reach = heavy_range if is_heavy else (light_range * (loadout.get_light_range_mult() if loadout else 1.0))
	var dmg = (heavy_damage if is_heavy else light_damage) + (loadout.get_attack_bonus_damage(is_heavy, in_slowmo) if loadout else 0)
	var kb_power = (310.0 if is_heavy else 190.0) * knockback_mult
	var kb_up = (-150.0 if is_heavy else -90.0) * knockback_mult

	var hit_any = false
	var killed_any = false

	# 挥刀也能顺手劈爆可破门与高爆罐
	for door in get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			var to_d = door.global_position - body.global_position
			if to_d.length() <= reach + 12.0 and (to_d.length() < 24.0 or to_d.normalized().dot(aim) > 0.1):
				door.smash(aim.x if abs(aim.x) > 0.1 else sign(to_d.x))
	for barrel in get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			var to_b = barrel.global_position - body.global_position
			if to_b.length() <= reach + 10.0 and (to_b.length() < 22.0 or to_b.normalized().dot(aim) > 0.1):
				barrel.detonate()
	for laser in get_tree().get_nodes_in_group("lasers"):
		if is_instance_valid(laser) and laser.is_active:
			if laser.get_switch_pos().distance_to(body.global_position) <= reach + 12.0:
				laser.disable_gate()

	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var to_enemy = enemy.global_position - body.global_position
		var dist = to_enemy.length()
		if dist <= reach and (dist < 18.0 or to_enemy.normalized().dot(aim) > 0.1):
			hit_any = true
			var kb = aim * kb_power + Vector2(0.0, kb_up)
			var killed = h.take_damage(dmg, kb, is_heavy)
			if not is_heavy and loadout:
				loadout.on_light_hit()
			if killed:
				killed_any = true
				if is_heavy and loadout:
					loadout.on_heavy_or_skill_kill()
			if weapon_vfx:
				weapon_vfx.play_hit(body.get_parent(), enemy.global_position, aim, combo_step, killed)
			emit_signal("attack_hit", enemy, combo_step, killed)

	# 6 层打击感触发（顿帧 + 震屏 + 音效，按轻/重/击杀分级）
	if hit_any:
		# 关闭“空挥可存”时，仅轻斩实际命中敌人才累积连击
		if not is_heavy and not allow_air_combo_charge:
			hit_combo_count = min(hit_combo_count + 1, 2)
			_combo_timer = combo_reset_time

		# 空中下劈命中敌人：触发下劈弹跳（Pogo）并刷新滞空托举
		if aim.y > 0.6 and not body.is_on_floor():
			body.velocity.y = -325.0
			_air_hang_left = 1
			emit_signal("pogo_bounced")

		if killed_any:
			JuiceManager.hitstop(kill_hitstop)
			JuiceManager.shake(kill_shake)
			JuiceManager.play_hit_sfx(combo_step, true)
		elif is_heavy:
			JuiceManager.hitstop(heavy_hitstop)
			JuiceManager.shake(heavy_shake)
			JuiceManager.play_hit_sfx(combo_step, false)
		else:
			JuiceManager.hitstop(light_hitstop)
			JuiceManager.shake(light_shake)
			JuiceManager.play_hit_sfx(combo_step, false)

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

	# 随段位递进的前冲突进与残影（空中同样限制滞空次数，防止靠蓄力起飞）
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

	# 3 段满蓄力重击 / 弹反派生满蓄反击：自带 0.32s 短暂无敌帧 + 范围震慑冲击波（无处决拖节奏，怪堆放心输出！）
	if tier >= 3 and body.has_method("grant_invuln"):
		body.grant_invuln(0.32)
		JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 96.0, 5.0, Color(1.0, 0.9, 0.35), 0.24)

	var range_mult = loadout.get_charge_range_mult() if loadout else 1.0
	var reach = (74.0 if tier == 1 else (90.0 if tier == 2 else (charge_range * (1.22 if is_perfect else 1.08)))) * range_mult
	if blackout_blast:
		reach *= 1.35
		JuiceManager.spawn_shockwave(body.get_parent(), body.global_position, 130.0, 7.0, Color(1.0, 0.2, 0.55), 0.30)
	# 蓄力伤害严格高于平 A 第 3 下(2伤)：1段=3, 2段=4, 3段=5, 完美/弹反派生=6 + 装备/骨刺加成
	var base_dmg = 3 if tier == 1 else (4 if tier == 2 else (6 if is_perfect else 5))
	var dmg = base_dmg + bone_bonus + (3 if blackout_blast else 0) + (loadout.get_attack_bonus_damage(true, in_slowmo) if loadout else 0)
	var stun_dur = 0.45 if tier == 1 else (0.85 if tier == 2 else (1.5 if is_perfect else 1.25))
	var kb_power = (260.0 if tier == 1 else (340.0 if tier == 2 else (440.0 if is_perfect else 380.0))) * knockback_mult
	var kb_up = (-125.0 if tier == 1 else (-160.0 if tier == 2 else (-200.0 if is_perfect else -175.0))) * knockback_mult

	var hit_any = false
	var killed_any = false
	for door in get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			var to_d = door.global_position - body.global_position
			if to_d.length() <= reach + 16.0 and (to_d.length() < 28.0 or to_d.normalized().dot(aim) > -0.1):
				door.smash(aim.x if abs(aim.x) > 0.1 else sign(to_d.x))
	for barrel in get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			var to_b = barrel.global_position - body.global_position
			if to_b.length() <= reach + 14.0 and (to_b.length() < 28.0 or to_b.normalized().dot(aim) > -0.1):
				barrel.detonate()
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
