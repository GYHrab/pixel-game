extends StaticBody2D
class_name BreakableDoor

var door_size: Vector2 = Vector2(12, 76)
var is_broken: bool = false

func _ready() -> void:
	add_to_group("doors")
	collision_layer = 1  # 门未破时视为实墙，挡住视线与敌人子弹
	collision_mask = 0
	var col = CollisionShape2D.new()
	col.name = "CollisionShape2D"
	var shape = RectangleShape2D.new()
	shape.size = door_size
	col.shape = shape
	add_child(col)
	queue_redraw()

func smash(dir_x: float) -> void:
	if is_broken:
		return
	is_broken = true
	var push_dir = Vector2(sign(dir_x) if abs(dir_x) > 0.1 else 1.0, 0.0)
	$CollisionShape2D.set_deferred("disabled", true)
	visible = false

	var world = get_parent()
	JuiceManager.spawn_burst(world, global_position, push_dir, Color(1.0, 0.55, 0.25), 18, 0.34, 1.45)
	JuiceManager.spawn_burst(world, global_position, push_dir, Color(0.85, 0.9, 1.0), 10, 0.26, 1.1)
	JuiceManager.spawn_shockwave(world, global_position + push_dir * 16.0, 42.0, 4.5, Color(1.0, 0.65, 0.25), 0.18)
	JuiceManager.hitstop(0.055)
	JuiceManager.shake(6.5)
	JuiceManager.play_door_break_sfx()

	# 门板飞出冲击：砸伤并眩晕门后 115px 范围内的所有敌人（《武士零》/《死亡细胞》经典踹门！）
	var stunned_any = false
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var rel = enemy.global_position - global_position
		if abs(rel.y) <= 58.0 and rel.x * push_dir.x > -10.0 and rel.x * push_dir.x <= 125.0:
			stunned_any = true
			var killed = h.take_damage(1, push_dir * 320.0 + Vector2(0, -130.0), true)
			if not killed and enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.9, push_dir)
			JuiceManager.spawn_burst(world, enemy.global_position, push_dir, Color(1.0, 0.9, 0.3), 12, 0.25, 1.2)
			if killed:
				for p in get_tree().get_nodes_in_group("player"):
					if is_instance_valid(p) and p.has_method("notify_enemy_killed"):
						p.notify_enemy_killed()

	if stunned_any:
		JuiceManager.hitstop(0.09)
		JuiceManager.shake(9.0)
		for p in get_tree().get_nodes_in_group("player"):
			if is_instance_valid(p) and p.has_signal("tech_triggered"):
				p.emit_signal("tech_triggered", "破门撞晕 DOOR BASH!")

	queue_free()

func _draw() -> void:
	if is_broken:
		return
	var r = Rect2(-door_size * 0.5, door_size)
	# 工业金属警示门（橙红发光条，一眼可辨可踹爆）
	draw_rect(r, Color(0.28, 0.16, 0.18))
	draw_rect(r, Color(1.0, 0.45, 0.22), false, 1.8)
	draw_rect(Rect2(-2, -door_size.y * 0.35, 4, door_size.y * 0.7), Color(1.0, 0.65, 0.25, 0.85))
