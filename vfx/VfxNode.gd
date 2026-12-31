extends Node2D
class_name VfxNode

var kind: String = "afterimage"
var pooled: bool = false
var life: float = 0.16
var max_life: float = 0.16
var color: Color = Color(0.2, 0.95, 1.0, 1.0)
var core_color: Color = Color(1.0, 1.0, 1.0, 1.0)
var rect_size: Vector2 = Vector2(14, 22)
var sparks: Array = []

# 斩击弧参数
var arc_angle: float = 0.0
var arc_radius: float = 38.0
var arc_span: float = 1.05
var arc_width: float = 8.0
var arc_flip: float = 1.0

# 冲击波环参数
var ring_max_radius: float = 34.0
var ring_width: float = 4.0

# 跳字参数
var float_text: String = ""
var float_vel: Vector2 = Vector2(0, -55)
var float_size: int = 12

# 瞬移斩击线参数
var line_start: Vector2 = Vector2.ZERO
var line_end: Vector2 = Vector2.ZERO

func setup_afterimage(pos: Vector2, size: Vector2, col: Color, duration: float = 0.16) -> void:
	kind = "afterimage"
	global_position = pos
	rect_size = size
	color = col
	life = duration
	max_life = duration

func setup_burst(pos: Vector2, dir: Vector2, col: Color, count: int = 8, duration: float = 0.22, speed_mult: float = 1.0) -> void:
	kind = "burst"
	global_position = pos
	color = col
	life = duration
	max_life = duration
	sparks.clear()
	for i in range(count):
		var spread = randf_range(-1.15, 1.15)
		var spd = randf_range(70.0, 210.0) * speed_mult
		var base_dir = dir.normalized() if dir.length() > 0.01 else Vector2.UP
		sparks.append({
			"pos": Vector2.ZERO,
			"vel": base_dir.rotated(spread) * spd,
			"size": randf_range(2.0, 4.2)
		})

func setup_slash_arc(pos: Vector2, angle: float, radius: float, span: float, width: float, col: Color, flip: float = 1.0, duration: float = 0.14) -> void:
	kind = "slash_arc"
	global_position = pos
	arc_angle = angle
	arc_radius = radius
	arc_span = span
	arc_width = width
	color = col
	arc_flip = flip
	life = duration
	max_life = duration
	z_index = 5

func setup_shockwave(pos: Vector2, max_r: float, width: float, col: Color, duration: float = 0.18) -> void:
	kind = "shockwave"
	global_position = pos
	ring_max_radius = max_r
	ring_width = width
	color = col
	life = duration
	max_life = duration
	z_index = 4

func setup_blink_line(from_pos: Vector2, to_pos: Vector2, col: Color, duration: float = 0.32) -> void:
	kind = "blink_line"
	global_position = Vector2.ZERO
	line_start = from_pos
	line_end = to_pos
	color = col
	life = duration
	max_life = duration
	z_index = 8

func setup_floating_text(pos: Vector2, text_str: String, col: Color, size_px: int = 12, duration: float = 0.45) -> void:
	kind = "text"
	global_position = pos + Vector2(randf_range(-8.0, 8.0), -10.0)
	float_text = text_str
	color = col
	float_size = size_px
	float_vel = Vector2(randf_range(-24.0, 24.0), -72.0)
	life = duration
	max_life = duration
	z_index = 10

func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		if pooled:
			JuiceManager.recycle_vfx(self)
		else:
			queue_free()
		return
	if kind == "burst":
		for s in sparks:
			s["pos"] += s["vel"] * delta
			s["vel"] *= 0.87
			s["vel"].y += 280.0 * delta
	elif kind == "text":
		global_position += float_vel * delta
		float_vel.y += 170.0 * delta
	queue_redraw()

func _draw() -> void:
	var t = clamp(life / max_life, 0.0, 1.0)
	var inv_t = 1.0 - t
	if kind == "afterimage":
		var c = color
		c.a = t * 0.55
		draw_rect(Rect2(-rect_size * 0.5, rect_size), c)
	elif kind == "burst":
		var c = color
		c.a = t
		for s in sparks:
			var sz = s["size"] * t
			draw_rect(Rect2(s["pos"] - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), c)
	elif kind == "slash_arc":
		# 扫过动画：前端快速展开、尾端迅速消散
		var c = color
		c.a = t * 0.95
		var start_a = arc_angle - arc_span * arc_flip * (0.85 - inv_t * 0.55)
		var end_a = arc_angle + arc_span * arc_flip
		var a0 = min(start_a, end_a)
		var a1 = max(start_a, end_a)
		var w = arc_width * t + 1.5
		draw_arc(Vector2.ZERO, arc_radius, a0, a1, 16, c, w, false)
		var core = core_color
		core.a = t
		draw_arc(Vector2.ZERO, arc_radius - w * 0.25, a0, a1, 14, core, max(1.5, w * 0.42), false)
	elif kind == "shockwave":
		var c = color
		c.a = t * 0.85
		var r = lerpf(6.0, ring_max_radius, 1.0 - pow(t, 2.0))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, c, max(1.0, ring_width * t), false)
	elif kind == "blink_line":
		var c = color
		c.a = t
		draw_line(line_start, line_end, c, 12.0 * t + 1.5)
		draw_line(line_start, line_end, Color(1.0, 1.0, 1.0, t), 4.5 * t + 1.0)
	elif kind == "text":
		var font = ThemeDB.fallback_font
		if font:
			var c = color
			c.a = clamp(t * 1.4, 0.0, 1.0)
			SpineUITheme.draw_world_label(self, font, Vector2(0.8, 0.8), float_text, float_size, Color(0.0, 0.0, 0.0, c.a * 0.78), true)
			SpineUITheme.draw_world_label(self, font, Vector2.ZERO, float_text, float_size, c, true)
