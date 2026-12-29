extends Node2D
class_name ClimbableRope

@export var rope_length: float = 190.0
var sway_angle: float = 0.0   # 正值向右摆，负值向左摆（弧度）
var sway_vel: float = 0.0

const MAX_SWAY: float = 0.58  # 最大摆角约 33 度

func _ready() -> void:
	add_to_group("ropes")
	z_index = 2
	queue_redraw()

func get_point_at_dist(dist: float) -> Vector2:
	var d = clamp(dist, 0.0, rope_length)
	return global_position + Vector2(sin(sway_angle) * d, cos(sway_angle) * d)

func get_swing_velocity_x(dist: float) -> float:
	var d = clamp(dist, 0.0, rope_length)
	return cos(sway_angle) * sway_vel * d

func is_point_near(p: Vector2) -> bool:
	var rel = p - global_position
	var d = rel.length()
	if d > rope_length + 12.0 or rel.y < -6.0:
		return false
	var on_rope = get_point_at_dist(d)
	return p.distance_to(on_rope) <= 24.0

func bump_sway(impulse: float) -> void:
	sway_vel = clamp(sway_vel + impulse, -4.5, 4.5)

func _physics_process(delta: float) -> void:
	# 真实单摆回复力 + 轻微空气阻尼
	sway_vel += -sin(sway_angle) * 18.0 * delta
	sway_vel *= pow(0.32, delta)
	sway_angle = clamp(sway_angle + sway_vel * delta, -MAX_SWAY, MAX_SWAY)
	if abs(sway_angle) >= MAX_SWAY:
		sway_vel *= -0.35
	if abs(sway_angle) > 0.001 or abs(sway_vel) > 0.001:
		queue_redraw()

func _draw() -> void:
	# 顶部固定锚点
	draw_rect(Rect2(-5, -3, 10, 5), Color(0.45, 0.55, 0.65))
	var tip = Vector2(sin(sway_angle) * rope_length, cos(sway_angle) * rope_length)
	# 钢索主体 + 节段高光（与 get_point_at_dist 像素完全一致）
	draw_line(Vector2.ZERO, tip, Color(0.55, 0.68, 0.78, 0.92), 2.2)
	var steps = int(rope_length / 18.0)
	for i in range(1, steps + 1):
		var pt = Vector2.ZERO.lerp(tip, float(i) / float(max(steps, 1)))
		draw_circle(pt, 1.8, Color(0.85, 0.95, 1.0, 0.68))
