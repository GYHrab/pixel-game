extends Node2D
class_name VfxNode

var kind: String = "afterimage"
var life: float = 0.16
var max_life: float = 0.16
var color: Color = Color(0.2, 0.95, 1.0, 1.0)
var rect_size: Vector2 = Vector2(14, 22)
var sparks: Array = []

func setup_afterimage(pos: Vector2, size: Vector2, col: Color, duration: float = 0.16) -> void:
	kind = "afterimage"
	global_position = pos
	rect_size = size
	color = col
	life = duration
	max_life = duration

func setup_burst(pos: Vector2, dir: Vector2, col: Color, count: int = 8, duration: float = 0.22) -> void:
	kind = "burst"
	global_position = pos
	color = col
	life = duration
	max_life = duration
	sparks.clear()
	for i in range(count):
		var spread = randf_range(-1.1, 1.1)
		var spd = randf_range(50.0, 160.0)
		var base_dir = dir.normalized() if dir.length() > 0.01 else Vector2.UP
		sparks.append({
			"pos": Vector2.ZERO,
			"vel": base_dir.rotated(spread) * spd,
			"size": randf_range(2.0, 3.5)
		})

func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	if kind == "burst":
		for s in sparks:
			s["pos"] += s["vel"] * delta
			s["vel"] *= 0.88
			s["vel"].y += 240.0 * delta
	queue_redraw()

func _draw() -> void:
	var t = clamp(life / max_life, 0.0, 1.0)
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
