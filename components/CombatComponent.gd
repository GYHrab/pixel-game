extends Node
class_name CombatComponent

signal attack_started(combo_step: int, aim: Vector2)
signal attack_hit(target: Node, combo_step: int, is_kill: bool)
signal pogo_bounced()

# 战斗手感参数（外置供 @export 和 F1 面板实时微调）
@export var combo_reset_time: float = 0.70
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

func _ready() -> void:
	body = get_parent() as CharacterBody2D
	for child in get_children():
		if child is WeaponVfxBase:
			weapon_vfx = child
			break

func set_weapon_vfx(vfx_module: WeaponVfxBase) -> void:
	weapon_vfx = vfx_module

func tick(delta: float, attack_pressed: bool, aim_dir: Vector2) -> void:
	if not body:
		return

	_attack_cd = max(0.0, _attack_cd - delta)
	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			hit_combo_count = 0
			combo_step = 0

	if attack_pressed:
		_attack_buffer = attack_buffer_time
	else:
		_attack_buffer = max(0.0, _attack_buffer - delta)

	if _attack_buffer > 0.0 and _attack_cd <= 0.0:
		_attack_buffer = 0.0
		_execute_attack(aim_dir)

func is_heavy_ready() -> bool:
	return hit_combo_count >= 2

func grant_heavy_ready() -> void:
	# 精准弹反正反馈：直接填满重斩就绪！
	hit_combo_count = 2
	_combo_timer = max(combo_reset_time, 1.4)

func _execute_attack(aim_dir: Vector2) -> void:
	var aim = aim_dir.normalized() if aim_dir.length() > 0.01 else Vector2.RIGHT
	var is_heavy = (hit_combo_count >= 2)
	if is_heavy:
		combo_step = 3
		hit_combo_count = 0
		_combo_timer = 0.0
	else:
		_light_swing_toggle = (_light_swing_toggle % 2) + 1
		combo_step = _light_swing_toggle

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

	# 挥刀微前冲；空中挥刀给一点滞空托举，方便空中连招
	body.velocity.x += aim.x * lunge_speed * (1.25 if is_heavy else 1.0)
	if not body.is_on_floor() and body.velocity.y > -40.0:
		body.velocity.y = min(body.velocity.y, -55.0)

	# 播放模块化武器特效 & 挥刀风声
	if weapon_vfx:
		weapon_vfx.play_swing(body.get_parent(), body.global_position, aim, combo_step)
	JuiceManager.play_swing_sfx(combo_step)
	emit_signal("attack_started", combo_step, aim)

	# 命中判定
	var reach = heavy_range if is_heavy else light_range
	var dmg = heavy_damage if is_heavy else light_damage
	var kb_power = (310.0 if is_heavy else 190.0) * knockback_mult
	var kb_up = (-150.0 if is_heavy else -90.0) * knockback_mult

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
		if dist <= reach and (dist < 18.0 or to_enemy.normalized().dot(aim) > 0.1):
			hit_any = true
			var kb = aim * kb_power + Vector2(0.0, kb_up)
			var killed = h.take_damage(dmg, kb, is_heavy)
			if killed:
				killed_any = true
			if weapon_vfx:
				weapon_vfx.play_hit(body.get_parent(), enemy.global_position, aim, combo_step, killed)
			emit_signal("attack_hit", enemy, combo_step, killed)

	# 6 层打击感触发（顿帧 + 震屏 + 音效，按轻/重/击杀分级）
	if hit_any:
		# 仅轻斩实际命中敌人时累积连击，空挥不攒重击
		if not is_heavy:
			hit_combo_count = min(hit_combo_count + 1, 2)
			_combo_timer = combo_reset_time

		# 空中下劈命中敌人：触发下劈弹跳（Pogo）
		if aim.y > 0.6 and not body.is_on_floor():
			body.velocity.y = -325.0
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
