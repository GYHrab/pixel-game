extends Node2D
class_name ExplosiveBarrel

@export var blast_radius: float = 115.0
@export var blast_damage: int = 4

var is_exploded: bool = false
var barrel_size: Vector2 = Vector2(14, 22)

func _ready() -> void:
	add_to_group("barrels")
	z_index = 3
	queue_redraw()

func detonate() -> void:
	if is_exploded:
		return
	is_exploded = true
	visible = false

	var world = get_parent()
	JuiceManager.spawn_shockwave(world, global_position, blast_radius, 7.5, Color(1.0, 0.55, 0.15), 0.30)
	JuiceManager.spawn_shockwave(world, global_position, blast_radius * 0.65, 5.0, Color(1.0, 0.95, 0.4), 0.22)
	JuiceManager.spawn_burst(world, global_position, Vector2.UP, Color(1.0, 0.45, 0.12), 26, 0.42, 1.65)
	JuiceManager.spawn_burst(world, global_position, Vector2.UP, Color(1.0, 0.92, 0.35), 14, 0.32, 1.3)
	JuiceManager.hitstop(0.11)
	JuiceManager.shake(12.0)
	JuiceManager.play_door_break_sfx()

	# 1. 炸伤并击飞眩晕范围内所有敌人
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var to_e = enemy.global_position - global_position
		if to_e.length() <= blast_radius:
			var dir = to_e.normalized() if to_e.length() > 2.0 else Vector2.UP
			var killed = h.take_damage(blast_damage, dir * 380.0 + Vector2(0, -180.0), true)
			if not killed and enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.6, dir)
			if killed:
				for p in get_tree().get_nodes_in_group("player"):
					if is_instance_valid(p) and p.has_method("notify_enemy_killed"):
						p.notify_enemy_killed()

	# 2. 顺带炸爆附近的门
	for door in get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash"):
			var to_d = door.global_position - global_position
			if to_d.length() <= blast_radius:
				door.smash(sign(to_d.x) if abs(to_d.x) > 1.0 else 1.0)

	# 3. 链式引爆附近其他高爆罐！
	for other in get_tree().get_nodes_in_group("barrels"):
		if other != self and is_instance_valid(other) and other.has_method("detonate") and not other.is_exploded:
			if other.global_position.distance_to(global_position) <= blast_radius * 1.05:
				other.call_deferred("detonate")

	for p in get_tree().get_nodes_in_group("player"):
		if is_instance_valid(p) and p.has_signal("tech_triggered"):
			p.emit_signal("tech_triggered", "高爆清场 BOOM!")

	queue_free()

func _draw() -> void:
	if is_exploded:
		return
	var r = Rect2(-barrel_size * 0.5, barrel_size)
	# 医疗高爆氧气瓶/危险罐（醒目红+黄警示带）
	draw_rect(r, Color(0.75, 0.16, 0.18))
	draw_rect(Rect2(r.position.x, -3.0, r.size.x, 6.0), Color(1.0, 0.85, 0.2))
	draw_rect(Rect2(-3, r.position.y - 3, 6, 3), Color(0.7, 0.78, 0.85))
	draw_rect(r, Color(1.0, 0.45, 0.3), false, 1.2)
