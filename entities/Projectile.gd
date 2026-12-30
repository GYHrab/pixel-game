extends Node2D
class_name Projectile

var velocity: Vector2 = Vector2.RIGHT * 260.0
var damage: int = 1
var is_reflected: bool = false
var is_perfect_reflected: bool = false
var _evaded_player: bool = false
var owner_enemy: Node2D = null
var life: float = 3.5
var radius: float = 5.0

func setup(pos: Vector2, dir: Vector2, speed: float, shooter: Node2D) -> void:
	global_position = pos
	velocity = dir.normalized() * speed
	owner_enemy = shooter
	z_index = 6

func reflect(from_pos: Vector2, is_perfect: bool) -> void:
	is_reflected = true
	is_perfect_reflected = is_perfect
	life = 2.5
	# 精准弹反自动瞄回发射者并 2.2 倍高速高伤反杀；普通弹反原路弹回
	var back_dir = -velocity.normalized()
	if is_perfect and is_instance_valid(owner_enemy):
		var to_shooter = owner_enemy.global_position - from_pos
		if to_shooter.length() > 4.0:
			back_dir = to_shooter.normalized()
	var spd = velocity.length() * (2.2 if is_perfect else 1.25)
	velocity = back_dir * spd
	damage = 4 if is_perfect else 1
	radius = 7.0 if is_perfect else 5.5
	queue_redraw()

func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return

	var next_pos = global_position + velocity * delta
	# 撞墙销毁
	var space = get_world_2d().direct_space_state
	var ray = PhysicsRayQueryParameters2D.create(global_position, next_pos, 1)
	var hit_wall = space.intersect_ray(ray)
	if hit_wall:
		JuiceManager.spawn_burst(get_parent(), hit_wall.position, hit_wall.normal, _get_color(), 6, 0.18)
		queue_free()
		return

	global_position = next_pos

	if not is_reflected:
		# 检测玩家（先判弹反，再判受击）
		for p in get_tree().get_nodes_in_group("player"):
			if not is_instance_valid(p):
				continue
			var dist = global_position.distance_to(p.global_position)
			if p.has_method("try_parry_incoming") and p.parry.is_active() and dist <= p.parry.parry_radius:
				var tier = p.try_parry_incoming("projectile", self)
				if tier != "none":
					reflect(p.global_position, tier == "perfect")
					return
			# 下蹲时玩家碰撞中心偏低且更矮，精确检测受击
			var player_offset = Vector2(0, 4.5) if p.movement.is_crouching else Vector2.ZERO
			var half_h = 6.5 if p.movement.is_crouching else 11.0
			var rel = global_position - (p.global_position + player_offset)
			if abs(rel.x) <= 9.0 + radius and abs(rel.y) <= half_h + radius:
				# Shift+S 下蹲瞬身无敌穿过子弹（不掉血，子弹继续飞过，触发极限闪避反馈）
				if p.has_method("try_phase_evade") and p.movement.is_phase_evading():
					if not _evaded_player:
						_evaded_player = true
						p.try_phase_evade()
					continue
				if p.has_method("receive_enemy_hit"):
					p.receive_enemy_hit(damage, velocity.normalized() * 180.0 + Vector2(0, -100.0), "狙击手")
				JuiceManager.spawn_burst(get_parent(), global_position, -velocity.normalized(), _get_color(), 8, 0.2)
				queue_free()
				return
	else:
		# 反射后的子弹也能直接引爆高爆罐！
		for barrel in get_tree().get_nodes_in_group("barrels"):
			if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
				if global_position.distance_to(barrel.global_position) <= 18.0 + radius:
					barrel.detonate()
					queue_free()
					return
		# 反射后的子弹击中敌人
		for e in get_tree().get_nodes_in_group("enemies"):
			if not is_instance_valid(e) or not e.has_method("get_health"):
				continue
			var h: HealthComponent = e.get_health()
			if h == null or h.is_dead:
				continue
			if global_position.distance_to(e.global_position) <= 18.0 + radius:
				var kb = velocity.normalized() * (340.0 if is_perfect_reflected else 180.0) + Vector2(0, -130.0)
				var killed = h.take_damage(damage, kb, is_perfect_reflected)
				JuiceManager.spawn_burst(get_parent(), e.global_position, velocity.normalized(), _get_color(), 16 if is_perfect_reflected else 10, 0.26, 1.25)
				if is_perfect_reflected or killed:
					JuiceManager.spawn_shockwave(get_parent(), e.global_position, 44.0, 5.0, _get_color(), 0.2)
					JuiceManager.hitstop(0.10 if killed else 0.07)
					JuiceManager.shake(8.5 if killed else 5.5)
				JuiceManager.play_hit_sfx(3 if is_perfect_reflected else 1, killed)
				if killed:
					for p in get_tree().get_nodes_in_group("player"):
						if is_instance_valid(p) and p.has_method("notify_enemy_killed"):
							p.notify_enemy_killed()
				queue_free()
				return

	queue_redraw()

func _get_color() -> Color:
	if is_perfect_reflected:
		return Color(1.0, 0.88, 0.2)
	if is_reflected:
		return Color(0.25, 0.95, 1.0)
	return Color(1.0, 0.22, 0.35)

func _draw() -> void:
	var col = _get_color()
	var dir = velocity.normalized()
	# 尾迹 + 发光弹芯
	draw_line(-dir * (14.0 if is_perfect_reflected else 9.0), Vector2.ZERO, Color(col.r, col.g, col.b, 0.55), radius * 1.1)
	draw_circle(Vector2.ZERO, radius, col)
	draw_circle(Vector2.ZERO, radius * 0.5, Color(1.0, 1.0, 1.0))
