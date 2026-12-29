extends Node2D
class_name ModStation

# 地图专属【神经插槽改装台 / 手术台】
# 全图只有特定位置（安全屋老扳手工作台 / 2F废弃黑诊所手术室）才可装卸六槽插件，绝不随便弹三选一！
@export var station_title: String = "神经改装手术台"
@export var accent_color: Color = Color(0.25, 0.92, 1.0)

var station_size: Vector2 = Vector2(54, 34)

func _ready() -> void:
	add_to_group("mod_stations")
	z_index = 2
	queue_redraw()

func can_interact(player_pos: Vector2) -> bool:
	return global_position.distance_to(player_pos) <= 52.0

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var t = Time.get_ticks_msec() * 0.004
	var pulse = 0.65 + 0.35 * sin(t)

	# 手术台底座与机械臂骨架
	draw_rect(Rect2(-27, 4, 54, 12), Color(0.14, 0.17, 0.22, 0.96))
	draw_rect(Rect2(-27, 4, 54, 12), Color(0.35, 0.45, 0.55, 0.8), false, 1.2)
	# 脊柱校准台面
	draw_rect(Rect2(-24, -2, 48, 6), Color(0.20, 0.24, 0.30, 0.98))
	draw_line(Vector2(-20, -2), Vector2(20, -2), Color(accent_color.r, accent_color.g, accent_color.b, pulse), 2.0)

	# 顶部无影灯 / 机械悬臂
	draw_line(Vector2(-22, 4), Vector2(-22, -26), Color(0.32, 0.38, 0.46), 2.5)
	draw_line(Vector2(-22, -26), Vector2(6, -26), Color(0.32, 0.38, 0.46), 2.2)
	draw_rect(Rect2(-6, -29, 20, 5), Color(0.22, 0.26, 0.32))
	draw_line(Vector2(-4, -24), Vector2(12, -24), Color(accent_color.r, accent_color.g, accent_color.b, 0.9), 2.0)

	# 柔和扫描光锥
	var cone = PackedVector2Array([
		Vector2(-4, -24), Vector2(12, -24),
		Vector2(20, -2), Vector2(-14, -2)
	])
	draw_colored_polygon(cone, Color(accent_color.r, accent_color.g, accent_color.b, 0.08 + 0.05 * pulse))

	# 6 个微型脊柱光点指示灯
	for i in range(6):
		var px = -15.0 + float(i) * 6.0
		draw_rect(Rect2(px, 8, 3, 3), Color(accent_color.r, accent_color.g, accent_color.b, 0.45 + 0.4 * pulse))

	var font = ThemeDB.fallback_font
	if font:
		draw_string(font, Vector2(-38, -33), station_title, HORIZONTAL_ALIGNMENT_CENTER, 76, 8, Color(accent_color.r, accent_color.g, accent_color.b, 0.92))
