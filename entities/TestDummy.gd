extends CharacterBody2D
class_name TestDummy

const ProjectileScript = preload("res://entities/Projectile.gd")

# 3 大真实战术兵种：
# 1) 默认(is_heavy=false, is_ranged=false) -> 激进刀手（高速追杀 + 跳台追击 + 快节奏 2 连斩）
# 2) is_heavy=true -> 持盾防暴兵（正面盾弹开普通平A！必须绕后/蓄力破盾/重锤砸碎/精准弹反）
# 3) is_ranged=true -> 红线狙击手（《武士零》细红激光瞄准线 -> 白闪锁定 -> 高速狙击弹 + 贴脸后跳拉扯）
@export var is_heavy: bool = false
@export var is_ranged: bool = false
@export var auto_respawn: bool = true
@export var respawn_delay: float = 2.0

@onready var health: HealthComponent = $HealthComponent

var spawn_pos: Vector2 = Vector2.ZERO
var body_size: Vector2 = Vector2(14, 22)
var facing: float = -1.0

var _respawn_timer: float = 0.0
var _hitstun_timer: float = 0.0
var _stun_timer: float = 0.0
var _patrol_dir: float = 1.0
var _patrol_timer: float = 0.0
var _alerted: bool = false

# 持盾防暴兵专属状态
var shield_intact: bool = false

# 攻击状态机（刀手2连斩 / 持盾重砸 / 狙击手红线锁定）
var _attack_cd: float = 0.7
var _windup_timer: float = 0.0
var _windup_duration: float = 0.36
var _combo_followup_left: int = 0
var _aim_dir: Vector2 = Vector2.LEFT
var _sniper_locked: bool = false
var _sniper_lock_point: Vector2 = Vector2.ZERO
var _jump_cd: float = 0.0
var _evade_cd: float = 0.0

const GRAVITY: float = 1150.0

func _ready() -> void:
	add_to_group("enemies")
	set_collision_mask_value(4, true)
	spawn_pos = global_position
	_init_archetype()
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	queue_redraw()

func _init_archetype() -> void:
	if is_heavy:
		body_size = Vector2(20, 28)
		health.max_hp = 5
		health.knockback_resist = 1.6
		shield_intact = true
		_windup_duration = 0.50
	elif is_ranged:
		body_size = Vector2(14, 22)
		health.max_hp = 3
		health.knockback_resist = 1.0
		shield_intact = false
		_windup_duration = 0.96  # 前 0.74s 红线追踪，最后 0.22s 白金线锁死预警！
	else:
		body_size = Vector2(14, 22)
		health.max_hp = 3
		health.knockback_resist = 1.0
		shield_intact = false
		_windup_duration = 0.34
	health.reset()
	_alerted = false
	_sniper_locked = false
	_combo_followup_left = 0

func get_health() -> HealthComponent:
	return health

# 供 CombatComponent 调用：判断是否被持盾防暴兵正面弹刀！
# 返回 "blocked"（正面弹刀，0 伤害）| "broken"（蓄力/重锤砸碎护盾！）| "pass"（正常命中）
func check_front_shield(attacker_pos: Vector2, is_shield_breaker: bool) -> String:
	if not shield_intact or _stun_timer > 0.0:
		return "pass"
	var from_dir_x = sign(attacker_pos.x - global_position.x)
	# 攻击者位于盾牌正面（绕后背刺直接绕开护盾！）
	if from_dir_x == facing or from_dir_x == 0.0:
		if is_shield_breaker:
			shield_intact = false
			apply_parry_stun(2.0, Vector2(-facing, 0.0))
			JuiceManager.spawn_shockwave(get_parent(), global_position + Vector2(facing * 10, 0), 54.0, 5.0, Color(0.3, 0.95, 1.0), 0.24)
			JuiceManager.spawn_burst(get_parent(), global_position + Vector2(facing * 10, 0), Vector2(-facing, 0), Color(0.4, 0.98, 1.0), 20, 0.32, 1.35)
			JuiceManager.play_door_break_sfx()
			for p in get_tree().get_nodes_in_group("player"):
				if is_instance_valid(p) and p.has_signal("tech_triggered"):
					p.emit_signal("tech_triggered", "破盾成功 SHIELD BREAK!")
			return "broken"
		else:
			# 正面普通平A被硬盾弹开！
			velocity.x = -facing * 40.0
			JuiceManager.spawn_burst(get_parent(), global_position + Vector2(facing * 11, 0), Vector2(facing, 0), Color(0.55, 0.95, 1.0), 10, 0.18, 1.0)
			JuiceManager.hitstop(0.04)
			JuiceManager.shake(2.5)
			JuiceManager.play_parry_sfx(false)
			for p in get_tree().get_nodes_in_group("player"):
				if is_instance_valid(p) and p.has_signal("tech_triggered"):
					p.emit_signal("tech_triggered", "正面格挡! 蓄力破盾 / 瞬身绕后!")
			return "blocked"
	return "pass"

func apply_parry_stun(duration: float, push_dir: Vector2) -> void:
	_windup_timer = 0.0
	_combo_followup_left = 0
	_sniper_locked = false
	_stun_timer = max(_stun_timer, duration)
	_attack_cd = max(_attack_cd, duration + 0.45)
	velocity = push_dir * (260.0 / max(health.knockback_resist, 0.5)) + Vector2(0, -110.0)
	health.visual_scale = Vector2(1.45, 0.62)
	queue_redraw()

func _on_damaged(_amount: int, knockback: Vector2, is_heavy_hit: bool) -> void:
	_alerted = true
	velocity = knockback
	_hitstun_timer = 0.26 if is_heavy_hit else 0.14
	if is_heavy_hit:
		_windup_timer = 0.0
		_combo_followup_left = 0
		_sniper_locked = false
	queue_redraw()

func _on_died(_pos: Vector2) -> void:
	visible = false
	_windup_timer = 0.0
	_stun_timer = 0.0
	_sniper_locked = false
	$CollisionShape2D.set_deferred("disabled", true)
	if auto_respawn:
		_respawn_timer = respawn_delay
	else:
		queue_free()

func _physics_process(delta: float) -> void:
	if health.is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			global_position = spawn_pos
			velocity = Vector2.ZERO
			_init_archetype()
			_stun_timer = 0.0
			_windup_timer = 0.0
			_attack_cd = 0.9
			visible = true
			$CollisionShape2D.disabled = false
			JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(0.5, 0.9, 1.0), 8, 0.2)
		return

	if not is_on_floor():
		velocity.y += GRAVITY * delta

	_attack_cd = max(0.0, _attack_cd - delta)
	_jump_cd = max(0.0, _jump_cd - delta)
	_evade_cd = max(0.0, _evade_cd - delta)

	# 眩晕态
	if _stun_timer > 0.0:
		_stun_timer = max(0.0, _stun_timer - delta)
		velocity.x = move_toward(velocity.x, 0.0, 680.0 * delta)
		move_and_slide()
		queue_redraw()
		return

	# 受击硬直
	if _hitstun_timer > 0.0:
		_hitstun_timer -= delta
		var fric = 680.0 if is_on_floor() else 140.0
		velocity.x = move_toward(velocity.x, 0.0, fric * delta)
		move_and_slide()
		queue_redraw()
		return

	var player = _get_player()
	var can_see = player != null and _can_detect_player(player)
	if can_see:
		_alerted = true

	# ===== 攻击蓄力前摇状态 =====
	if _windup_timer > 0.0:
		_windup_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, 950.0 * delta)
		if is_ranged and player != null:
			# 红线狙击手：前 0.74s 持续追踪目标，最后 0.22s 锁死激光变白金线预警！
			if _windup_timer > 0.22:
				if not _has_line_of_sight(player):
					# 玩家躲进掩体：中断瞄准！
					_windup_timer = 0.0
					_attack_cd = 0.45
					move_and_slide()
					queue_redraw()
					return
				_aim_dir = (player.global_position - global_position).normalized()
				facing = sign(_aim_dir.x) if abs(_aim_dir.x) > 0.05 else facing
				_sniper_lock_point = _raycast_laser_end(_aim_dir)
			elif not _sniper_locked:
				_sniper_locked = true
				JuiceManager.play_charge_ready_sfx(2)
		if _windup_timer <= 0.0:
			_fire_attack(player)
		move_and_slide()
		queue_redraw()
		return

	# ===== 三大兵种真实战斗 AI =====
	if _alerted and player != null and can_see:
		var to_p = player.global_position - global_position
		var dist = to_p.length()
		var dir_x = sign(to_p.x) if abs(to_p.x) > 4.0 else facing
		facing = dir_x
		_patrol_dir = dir_x

		if is_ranged:
			# 红线狙击手：太近立刻后跳拉开距离；中远距拉红线锁定狙击！
			if dist < 92.0 and is_on_floor() and _evade_cd <= 0.0:
				velocity = Vector2(-dir_x * 235.0, -230.0)
				_evade_cd = 1.6
			elif dist <= 420.0 and _attack_cd <= 0.0:
				_aim_dir = to_p.normalized()
				_sniper_locked = false
				_sniper_lock_point = _raycast_laser_end(_aim_dir)
				_windup_timer = _windup_duration
			else:
				var keep_dir = -dir_x if dist < 130.0 else (dir_x if dist > 340.0 else 0.0)
				velocity.x = move_toward(velocity.x, keep_dir * 75.0, 500.0 * delta)
		elif is_heavy:
			# 持盾防暴兵：稳步举盾压迫推进，贴近发动重盾猛砸！
			if dist <= 64.0 and abs(to_p.y) <= 42.0 and _attack_cd <= 0.0:
				_aim_dir = Vector2(dir_x, 0.0)
				_windup_timer = _windup_duration
			else:
				velocity.x = move_toward(velocity.x, dir_x * 82.0, 520.0 * delta)
		else:
			# 激进刀手：高速追杀 + 主动跳台追击 + 快节奏 2 连斩！
			if dist <= 56.0 and abs(to_p.y) <= 38.0 and _attack_cd <= 0.0:
				_aim_dir = Vector2(dir_x, 0.0)
				_combo_followup_left = 1  # 第 1 刀挥完立刻追第 2 刀！
				_windup_timer = _windup_duration
			else:
				velocity.x = move_toward(velocity.x, dir_x * 168.0, 920.0 * delta)
				# 玩家在上方高台且在可跳范围内：主动起跳追杀！
				if is_on_floor() and _jump_cd <= 0.0 and to_p.y < -36.0 and to_p.y > -115.0 and abs(to_p.x) < 120.0:
					velocity.y = -345.0
					_jump_cd = 0.85
				# 前方撞矮障碍自动跳
				elif is_on_floor() and is_on_wall() and _jump_cd <= 0.0:
					velocity.y = -310.0
					_jump_cd = 0.75
		move_and_slide()
		queue_redraw()
		return

	# 未警戒时平稳巡逻
	_patrol_timer += delta
	if _patrol_timer > 2.0 or is_on_wall():
		_patrol_dir = -_patrol_dir
		facing = _patrol_dir
		_patrol_timer = 0.0
	var idle_spd = 24.0 if (is_heavy or is_ranged) else 48.0
	velocity.x = move_toward(velocity.x, _patrol_dir * idle_spd, 420.0 * delta)
	move_and_slide()
	queue_redraw()

func _fire_attack(player: Node2D) -> void:
	if is_ranged:
		_sniper_locked = false
		_attack_cd = 1.65
		var proj = ProjectileScript.new()
		proj.setup(global_position + _aim_dir * 12.0, _aim_dir, 490.0, self)
		proj.damage = 2
		get_parent().add_child(proj)
		JuiceManager.spawn_burst(get_parent(), global_position + _aim_dir * 12.0, _aim_dir, Color(1.0, 0.92, 0.45), 10, 0.18, 1.3)
		JuiceManager.play_swing_sfx(3)
	else:
		# 挥刀前窜压迫感
		velocity.x = _aim_dir.x * (160.0 if is_heavy else 190.0)
		var arc = VfxNode.new()
		var arc_r = 44.0 if is_heavy else 36.0
		var arc_col = Color(1.0, 0.42, 0.15) if is_heavy else Color(1.0, 0.2, 0.32)
		arc.setup_slash_arc(global_position + _aim_dir * 12.0, _aim_dir.angle(), arc_r, 1.1, 8.0 if is_heavy else 6.0, arc_col, 1.0 if _combo_followup_left == 1 else -1.0, 0.14)
		get_parent().add_child(arc)
		JuiceManager.play_swing_sfx(2 if is_heavy else 1)

		var was_parried = false
		if player != null and is_instance_valid(player):
			var dist = global_position.distance_to(player.global_position)
			var reach = 70.0 if is_heavy else 60.0
			if dist <= reach:
				if player.has_method("try_parry_incoming") and player.parry.is_active():
					var tier = player.try_parry_incoming("melee", self)
					if tier == "perfect":
						shield_intact = false  # 精准弹反直接破掉持盾兵的盾！
						apply_parry_stun(2.0, -_aim_dir)
						return
					elif tier == "normal":
						apply_parry_stun(0.55, -_aim_dir)
						return
				elif player.has_method("try_phase_evade") and player.movement.is_phase_evading():
					player.try_phase_evade()
					was_parried = true
				elif player.has_method("receive_enemy_hit"):
					var dmg = 2 if is_heavy else 1
					player.receive_enemy_hit(dmg, _aim_dir * (270.0 if is_heavy else 210.0) + Vector2(0, -135.0))

		# 激进刀手第 2 连斩追击！
		if not is_heavy and _combo_followup_left > 0 and not was_parried:
			_combo_followup_left -= 1
			if player != null and is_instance_valid(player):
				var dx = sign(player.global_position.x - global_position.x)
				if dx != 0.0:
					facing = dx
					_aim_dir = Vector2(dx, 0.0)
			_windup_timer = 0.24
		else:
			_attack_cd = 1.45 if is_heavy else 0.95

func _can_detect_player(player: Node2D) -> bool:
	var max_sight = 430.0 if is_ranged else 290.0
	var to_p = player.global_position - global_position
	if to_p.length() > max_sight or abs(to_p.y) > 190.0:
		return false
	return _has_line_of_sight(player)

func _raycast_laser_end(dir: Vector2) -> Vector2:
	var space = get_world_2d().direct_space_state
	var target = global_position + dir * 440.0
	var ray = PhysicsRayQueryParameters2D.create(global_position, target, 1)
	ray.exclude = [self]
	var hit = space.intersect_ray(ray)
	return hit.position if not hit.is_empty() else target

func _get_player() -> Node2D:
	var list = get_tree().get_nodes_in_group("player")
	return list[0] if list.size() > 0 else null

func _has_line_of_sight(player: Node2D) -> bool:
	var space = get_world_2d().direct_space_state
	var ray = PhysicsRayQueryParameters2D.create(global_position, player.global_position, 1)
	ray.exclude = [self, player]
	return space.intersect_ray(ray).is_empty()

func _draw() -> void:
	if health.is_dead:
		return
	var sc = health.visual_scale
	var sz = Vector2(body_size.x * sc.x, body_size.y * sc.y)
	var top_left = Vector2(-sz.x * 0.5, body_size.y * 0.5 - sz.y)

	var col = Color(0.68, 0.22, 0.92) if is_ranged else (Color(0.95, 0.44, 0.14) if is_heavy else Color(0.92, 0.18, 0.34))
	if health.hp_ratio() <= 0.4:
		col = col.darkened(0.28)
	if _stun_timer > 0.0:
		col = Color(0.75, 0.72, 0.35)
	if health.is_flashing():
		col = Color(1.0, 1.0, 1.0)

	# 主体轮廓
	draw_rect(Rect2(top_left, sz), col)
	# 眼睛/目镜
	var eye_x = 3.0 * facing
	var eye_col = Color(1.0, 0.95, 0.35) if _alerted else Color(0.08, 0.08, 0.12)
	draw_rect(Rect2(Vector2(eye_x - 2.0, top_left.y + 5.0), Vector2(4.0, 3.0)), eye_col)

	# 持盾防暴兵：醒目的正面厚重青蓝能量防暴盾（盾碎消失！）
	if shield_intact and _stun_timer <= 0.0:
		var sx = facing * (sz.x * 0.5 + 3.0)
		draw_rect(Rect2(sx - 2.5, top_left.y + 1.0, 5.0, sz.y - 2.0), Color(0.22, 0.88, 1.0, 0.92))
		draw_rect(Rect2(sx - 1.0, top_left.y + 3.0, 2.0, sz.y - 6.0), Color(0.85, 0.98, 1.0))

	# 红线狙击手：《武士零》标志性激光瞄准线！
	if is_ranged and _windup_timer > 0.0:
		var local_end = _sniper_lock_point - global_position
		if _sniper_locked:
			# 最后 0.22s 白金爆闪预警线！
			draw_line(Vector2.ZERO, local_end, Color(1.0, 0.96, 0.55, 0.95), 2.8)
			draw_line(Vector2.ZERO, local_end, Color(1.0, 1.0, 1.0, 1.0), 1.2)
		else:
			draw_line(Vector2.ZERO, local_end, Color(1.0, 0.15, 0.22, 0.65), 1.2)
	elif _windup_timer > 0.0:
		# 近战前摇醒目红金闪光警告
		var prog = 1.0 - (_windup_timer / max(_windup_duration, 0.05))
		var warn_col = Color(1.0, 0.95, 0.3, 0.98) if prog > 0.55 else Color(1.0, 0.2, 0.25, 0.88)
		draw_circle(Vector2(0, top_left.y - 8.0), 3.0 + prog * 3.5, warn_col)
		draw_line(Vector2.ZERO, _aim_dir * (12.0 + prog * 14.0), warn_col, 2.2)

	# 眩晕金星标记
	if _stun_timer > 0.0:
		var t = Time.get_ticks_msec() * 0.008
		for i in range(3):
			var a = t + i * (TAU / 3.0)
			draw_circle(Vector2(cos(a) * 10.0, top_left.y - 7.0 + sin(a) * 2.5), 2.0, Color(1.0, 0.92, 0.25))

	if health.show_hp_bar:
		var bar_w = sz.x + 8.0
		draw_rect(Rect2(-bar_w * 0.5, top_left.y - 8.0, bar_w, 3.0), Color(0.15, 0.15, 0.2))
		draw_rect(Rect2(-bar_w * 0.5, top_left.y - 8.0, bar_w * health.hp_ratio(), 3.0), Color(1.0, 0.3, 0.35))
