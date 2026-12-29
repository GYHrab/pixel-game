extends CharacterBody2D
class_name TestDummy

const ProjectileScript = preload("res://entities/Projectile.gd")

@export var is_heavy: bool = false
@export var is_ranged: bool = false
@export var auto_respawn: bool = true
@export var respawn_delay: float = 2.0

@onready var health: HealthComponent = $HealthComponent

var spawn_pos: Vector2 = Vector2.ZERO
var body_size: Vector2 = Vector2(14, 22)
var _respawn_timer: float = 0.0
var _hitstun_timer: float = 0.0
var _stun_timer: float = 0.0
var _patrol_dir: float = 1.0
var _patrol_timer: float = 0.0

# 攻击前摇与冷却（清晰红光提示，方便练习弹反）
var _attack_cd: float = 1.2
var _windup_timer: float = 0.0
var _windup_duration: float = 0.48
var _aim_dir: Vector2 = Vector2.LEFT

const GRAVITY: float = 1100.0

func _ready() -> void:
	add_to_group("enemies")
	set_collision_mask_value(4, true)  # 敌人同样可站立在单向钢架平台上
	spawn_pos = global_position
	if is_heavy:
		body_size = Vector2(20, 28)
		health.max_hp = 6
		health.knockback_resist = 1.45
		_windup_duration = 0.55
	elif is_ranged:
		body_size = Vector2(14, 22)
		health.max_hp = 3
		health.knockback_resist = 1.0
		_windup_duration = 0.52
	else:
		body_size = Vector2(14, 22)
		health.max_hp = 3
		health.knockback_resist = 1.0
		_windup_duration = 0.45
	health.reset()
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	queue_redraw()

func get_health() -> HealthComponent:
	return health

func apply_parry_stun(duration: float, push_dir: Vector2) -> void:
	_windup_timer = 0.0
	_stun_timer = max(_stun_timer, duration)
	_attack_cd = max(_attack_cd, duration + 0.6)
	velocity = push_dir * (260.0 / max(health.knockback_resist, 0.5)) + Vector2(0, -110.0)
	health.visual_scale = Vector2(1.45, 0.62)
	queue_redraw()

func _on_damaged(_amount: int, knockback: Vector2, is_heavy_hit: bool) -> void:
	velocity = knockback
	_hitstun_timer = 0.28 if is_heavy_hit else 0.18
	if is_heavy_hit:
		_windup_timer = 0.0
	queue_redraw()

func _on_died(_pos: Vector2) -> void:
	visible = false
	_windup_timer = 0.0
	_stun_timer = 0.0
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
			health.reset()
			_stun_timer = 0.0
			_windup_timer = 0.0
			_attack_cd = 1.1
			visible = true
			$CollisionShape2D.disabled = false
			JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(0.5, 0.9, 1.0), 8, 0.2)
		return

	if not is_on_floor():
		velocity.y += GRAVITY * delta

	_attack_cd = max(0.0, _attack_cd - delta)

	# 眩晕态（被精准弹反后定住，任玩家连招）
	if _stun_timer > 0.0:
		_stun_timer = max(0.0, _stun_timer - delta)
		velocity.x = move_toward(velocity.x, 0.0, 680.0 * delta)
		move_and_slide()
		queue_redraw()
		return

	if _hitstun_timer > 0.0:
		_hitstun_timer -= delta
		var fric = 650.0 if is_on_floor() else 140.0
		velocity.x = move_toward(velocity.x, 0.0, fric * delta)
		move_and_slide()
		queue_redraw()
		return

	var player = _get_player()
	# 蓄力前摇中（即将出手）
	if _windup_timer > 0.0:
		_windup_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		if _windup_timer <= 0.0:
			_fire_attack(player)
		move_and_slide()
		queue_redraw()
		return

	# 检测是否触发攻击前摇（必须有视线，隔着实墙/紧闭的门不会瞎射）
	if player != null and _attack_cd <= 0.0:
		var to_p = player.global_position - global_position
		var dist = to_p.length()
		if is_ranged and dist <= 320.0 and dist >= 45.0 and _has_line_of_sight(player):
			_patrol_dir = sign(to_p.x) if abs(to_p.x) > 1.0 else _patrol_dir
			_aim_dir = Vector2(_patrol_dir, 0.0) if abs(to_p.y) < 34.0 else to_p.normalized()
			_windup_timer = _windup_duration
			move_and_slide()
			queue_redraw()
			return
		elif not is_ranged and dist <= 56.0 and abs(to_p.y) <= 36.0 and _has_line_of_sight(player):
			_patrol_dir = sign(to_p.x) if abs(to_p.x) > 1.0 else _patrol_dir
			_aim_dir = Vector2(_patrol_dir, 0.0)
			_windup_timer = _windup_duration
			move_and_slide()
			queue_redraw()
			return

	# 常规巡逻
	_patrol_timer += delta
	if _patrol_timer > 1.8 or is_on_wall():
		_patrol_dir = -_patrol_dir
		_patrol_timer = 0.0
	var spd = 20.0 if (is_heavy or is_ranged) else 45.0
	velocity.x = move_toward(velocity.x, _patrol_dir * spd, 420.0 * delta)
	move_and_slide()
	queue_redraw()

func _fire_attack(player: Node2D) -> void:
	if is_ranged:
		_attack_cd = 1.9
		var proj = ProjectileScript.new()
		proj.setup(global_position + _aim_dir * 12.0, _aim_dir, 260.0, self)
		get_parent().add_child(proj)
		JuiceManager.spawn_burst(get_parent(), global_position + _aim_dir * 10.0, _aim_dir, Color(1.0, 0.3, 0.45), 6, 0.16)
	else:
		_attack_cd = 1.55
		# 近战挥击特效
		var arc = VfxNode.new()
		arc.setup_slash_arc(global_position + _aim_dir * 10.0, _aim_dir.angle(), 34.0, 0.9, 6.0, Color(1.0, 0.25, 0.3), 1.0, 0.14)
		get_parent().add_child(arc)

		if player != null and is_instance_valid(player):
			var dist = global_position.distance_to(player.global_position)
			if dist <= 62.0:
				if player.has_method("try_parry_incoming") and player.parry.is_active():
					var tier = player.try_parry_incoming("melee", self)
					if tier == "perfect":
						apply_parry_stun(1.8, -_aim_dir)
						return
					elif tier == "normal":
						apply_parry_stun(0.55, -_aim_dir)
						return
				if player.has_method("try_phase_evade") and player.movement.is_phase_evading():
					player.try_phase_evade()
					return
				if player.has_method("receive_enemy_hit"):
					player.receive_enemy_hit(1, _aim_dir * 220.0 + Vector2(0, -120.0))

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

	var col = Color(0.75, 0.25, 0.95) if is_ranged else (Color(1.0, 0.48, 0.16) if is_heavy else Color(0.95, 0.22, 0.42))
	if health.hp_ratio() <= 0.4:
		col = col.darkened(0.28)
	if _stun_timer > 0.0:
		col = Color(0.75, 0.72, 0.35)
	if health.is_flashing():
		col = Color(1.0, 1.0, 1.0)

	draw_rect(Rect2(top_left, sz), col)

	# 攻击前摇红金闪光警告（给玩家极清晰的弹反时机提示）
	if _windup_timer > 0.0:
		var prog = 1.0 - (_windup_timer / _windup_duration)
		var warn_col = Color(1.0, 0.95, 0.3, 0.95) if prog > 0.65 else Color(1.0, 0.2, 0.25, 0.85)
		draw_circle(Vector2(0, top_left.y - 8.0), 3.0 + prog * 3.5, warn_col)
		draw_line(Vector2.ZERO, _aim_dir * (10.0 + prog * 12.0), warn_col, 2.0)

	# 眩晕金星标记
	if _stun_timer > 0.0:
		var t = Time.get_ticks_msec() * 0.008
		for i in range(3):
			var a = t + i * (TAU / 3.0)
			draw_circle(Vector2(cos(a) * 10.0, top_left.y - 7.0 + sin(a) * 2.5), 2.0, Color(1.0, 0.92, 0.25))

	# 眼睛
	var eye_x = 2.5 * _patrol_dir
	var eye_col = Color(1.0, 0.2, 0.2) if health.is_flashing() else Color(0.08, 0.08, 0.12)
	draw_rect(Rect2(Vector2(eye_x - 2.0, top_left.y + 6.0), Vector2(4.0, 3.0)), eye_col)

	# 仅 Boss 开启 show_hp_bar 时绘制血条
	if health.show_hp_bar:
		var bar_w = sz.x + 8.0
		draw_rect(Rect2(-bar_w * 0.5, top_left.y - 8.0, bar_w, 3.0), Color(0.15, 0.15, 0.2))
		draw_rect(Rect2(-bar_w * 0.5, top_left.y - 8.0, bar_w * health.hp_ratio(), 3.0), Color(1.0, 0.3, 0.35))
