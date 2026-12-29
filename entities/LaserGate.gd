extends Node2D
class_name LaserGate

# 高压激光闸门 + 可砍爆/E键关闭的断电终端（高手也可用 Shift+S 瞬身直接无敌穿激光触发慢放！）
@export var gate_height: float = 96.0
@export var switch_offset: Vector2 = Vector2(-120, -64)

var is_active: bool = true
var _hit_cooldown: float = 0.0

func _ready() -> void:
	add_to_group("lasers")
	z_index = 4
	queue_redraw()

func get_switch_pos() -> Vector2:
	return global_position + switch_offset

func disable_gate() -> void:
	if not is_active:
		return
	is_active = false
	var sw_pos = get_switch_pos()
	JuiceManager.spawn_burst(get_parent(), sw_pos, Vector2.UP, Color(0.25, 0.95, 1.0), 14, 0.28, 1.2)
	JuiceManager.spawn_shockwave(get_parent(), sw_pos, 34.0, 3.5, Color(0.25, 0.95, 1.0), 0.18)
	JuiceManager.play_door_break_sfx()
	for p in get_tree().get_nodes_in_group("player"):
		if is_instance_valid(p) and p.has_signal("tech_triggered"):
			p.emit_signal("tech_triggered", "激光闸门已断电关闭!")
	queue_redraw()

func _physics_process(delta: float) -> void:
	if not is_active:
		return
	_hit_cooldown = max(0.0, _hit_cooldown - delta)
	queue_redraw()

	for p in get_tree().get_nodes_in_group("player"):
		if not is_instance_valid(p):
			continue
		# 靠近断电终端按 E 也可直接关闭
		if p.global_position.distance_to(get_switch_pos()) <= 34.0 and Input.is_action_just_pressed("interact"):
			disable_gate()
			return
		# 检测玩家穿过激光束
		var rel = p.global_position - global_position
		if abs(rel.x) <= 10.0 and rel.y >= -gate_height * 0.5 and rel.y <= gate_height * 0.5:
			if p.has_method("try_phase_evade") and p.movement.is_phase_evading():
				if _hit_cooldown <= 0.0:
					_hit_cooldown = 0.45
					p.try_phase_evade()
				return
			if _hit_cooldown <= 0.0 and p.has_method("receive_enemy_hit"):
				_hit_cooldown = 0.55
				var push_x = -sign(p.velocity.x) if abs(p.velocity.x) > 10.0 else (-1.0 if rel.x < 0.0 else 1.0)
				p.receive_enemy_hit(2, Vector2(push_x * 260.0, -140.0))

func _draw() -> void:
	# 顶部与底部发射器
	draw_rect(Rect2(-6, -gate_height * 0.5 - 4, 12, 6), Color(0.3, 0.35, 0.42))
	draw_rect(Rect2(-6, gate_height * 0.5 - 2, 12, 6), Color(0.3, 0.35, 0.42))
	# 连接线指向断电开关
	draw_line(Vector2(0, -gate_height * 0.5), switch_offset, Color(0.25, 0.8, 0.9, 0.25 if is_active else 0.1), 1.0)
	# 断电终端盒子（青色亮灯=可砍爆或按E关闭，暗灰=已破坏）
	var sw_col = Color(0.2, 0.95, 1.0) if is_active else Color(0.25, 0.28, 0.32)
	draw_rect(Rect2(switch_offset - Vector2(7, 7), Vector2(14, 14)), Color(0.12, 0.16, 0.22))
	draw_rect(Rect2(switch_offset - Vector2(7, 7), Vector2(14, 14)), sw_col, false, 1.8)
	draw_circle(switch_offset, 3.0, sw_col)
	# 激光束本体
	if is_active:
		var pulse = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.03)
		draw_line(Vector2(0, -gate_height * 0.5), Vector2(0, gate_height * 0.5), Color(1.0, 0.15, 0.28, 0.75 * pulse), 6.0)
		draw_line(Vector2(0, -gate_height * 0.5), Vector2(0, gate_height * 0.5), Color(1.0, 0.9, 0.92, 0.95), 2.0)
