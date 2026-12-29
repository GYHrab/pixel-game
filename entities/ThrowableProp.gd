extends Node2D
class_name ThrowableProp

# 《武士零》标志性可拾取投掷物（手术刀/玻璃瓶/钢管）：E 拾取 -> E 高速投掷砸晕敌人或引爆油桶！
@export var prop_label: String = "药瓶"
var is_thrown: bool = false
var is_held: bool = false
var velocity: Vector2 = Vector2.ZERO
var spin: float = 0.0
var life: float = 2.4

func _ready() -> void:
	add_to_group("throwables")
	z_index = 4
	queue_redraw()

func pickup() -> void:
	is_held = true
	visible = false

func throw_from(pos: Vector2, dir: Vector2) -> void:
	is_held = false
	is_thrown = true
	visible = true
	global_position = pos
	velocity = dir.normalized() * 470.0
	life = 2.0
	z_index = 7
	JuiceManager.play_swing_sfx(1)
	queue_redraw()

func _physics_process(delta: float) -> void:
	if not is_thrown:
		return
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	spin += 24.0 * delta
	var next_pos = global_position + velocity * delta

	# 1. 砸爆可破门
	for door in get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			if global_position.distance_to(door.global_position) <= 28.0:
				door.smash(sign(velocity.x))
				_shatter(-velocity.normalized())
				return

	# 2. 远程砸爆高爆罐！
	for barrel in get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			if global_position.distance_to(barrel.global_position) <= 22.0:
				barrel.detonate()
				_shatter(-velocity.normalized())
				return

	# 3. 砸中敌人：2 伤 + 1.6s 砸晕冒金星！
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		if global_position.distance_to(enemy.global_position) <= 22.0:
			var dir = velocity.normalized()
			var killed = h.take_damage(2, dir * 280.0 + Vector2(0, -130.0), true)
			if not killed and enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.6, dir)
			JuiceManager.hitstop(0.08)
			JuiceManager.shake(6.5)
			JuiceManager.play_hit_sfx(2, killed)
			if killed:
				for p in get_tree().get_nodes_in_group("player"):
					if is_instance_valid(p) and p.has_method("notify_enemy_killed"):
						p.notify_enemy_killed()
			_shatter(dir)
			return

	# 4. 撞实墙碎裂
	var space = get_world_2d().direct_space_state
	var ray = PhysicsRayQueryParameters2D.create(global_position, next_pos, 1)
	var hit = space.intersect_ray(ray)
	if hit:
		_shatter(hit.normal)
		return

	global_position = next_pos
	queue_redraw()

func _shatter(dir: Vector2) -> void:
	JuiceManager.spawn_burst(get_parent(), global_position, dir, Color(0.85, 0.98, 1.0), 12, 0.25, 1.15)
	JuiceManager.play_parry_sfx(false)
	queue_free()

func _draw() -> void:
	if is_held:
		return
	draw_set_transform(Vector2.ZERO, spin if is_thrown else 0.0, Vector2.ONE)
	# 醒目荧光投掷瓶/飞刃
	draw_rect(Rect2(-4, -6, 8, 12), Color(0.88, 0.98, 1.0))
	draw_rect(Rect2(-3, -2, 6, 5), Color(0.25, 0.95, 0.85))
	draw_rect(Rect2(-4, -6, 8, 12), Color(0.35, 1.0, 0.95), false, 1.2)
