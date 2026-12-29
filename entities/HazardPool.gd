extends Node2D
class_name HazardPool

# 地下废料毒酸池：踩中扣血并高高弹起刷新空中冲刺，逼迫玩家靠钢索、铁网与空中下劈凌空作战！
@export var pool_size: Vector2 = Vector2(360, 18)
var _hurt_cd: float = 0.0

func _ready() -> void:
	z_index = 4
	queue_redraw()

func _physics_process(delta: float) -> void:
	_hurt_cd = max(0.0, _hurt_cd - delta)
	queue_redraw()
	if _hurt_cd > 0.0:
		return
	var r = Rect2(global_position, pool_size)
	for p in get_tree().get_nodes_in_group("player"):
		if not is_instance_valid(p):
			continue
		var foot = p.global_position + Vector2(0, 10)
		if r.has_point(foot):
			_hurt_cd = 0.65
			if p.has_method("receive_enemy_hit"):
				p.receive_enemy_hit(1, Vector2(p.velocity.x * 0.4, -390.0))
			if p.movement:
				p.movement.refresh_air_mobility()
			JuiceManager.spawn_burst(get_parent(), foot, Vector2.UP, Color(0.35, 1.0, 0.3), 12, 0.26, 1.1)

func _draw() -> void:
	var t = Time.get_ticks_msec() * 0.005
	draw_rect(Rect2(Vector2.ZERO, pool_size), Color(0.14, 0.68, 0.22, 0.82))
	draw_rect(Rect2(Vector2.ZERO, Vector2(pool_size.x, 3.0)), Color(0.45, 1.0, 0.35, 0.95))
	# 冒泡毒液高光点
	var bx = 18.0
	var idx = 0
	while bx < pool_size.x - 12.0:
		var bob = sin(t + float(idx) * 1.3) * 3.0
		draw_circle(Vector2(bx, 5.0 + bob), 2.2, Color(0.75, 1.0, 0.55, 0.75))
		bx += 34.0
		idx += 1
