extends CanvasLayer
class_name UltimateVfx

const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

# 终极大招独立视觉表现层（《鬼泣》次元斩·绝 × 《武士零》冷峻黑红刀裂风）
# 全部用锐利菱形刀锋多边形、空间裂痕定格、四角星芒与镜头缩放实现，告别廉价辐射线条！

var _canvas: Control = null
var _dim_alpha: float = 0.0
var _target_dim: float = 0.0
var _bar_ratio: float = 0.0
var _target_bar: float = 0.0

var _impact_timer: float = 0.0
var _impact_max: float = 0.10
var _impact_invert: bool = false
var _focus_screen_pos: Vector2 = Vector2(320, 180)

var _sheathe_glint_timer: float = 0.0
var _detonate_flash: float = 0.0
var _shatter_timer: float = 0.0

# 空间裂痕刀网：[{a: Vector2, b: Vector2, width: float, col: Color, age: float, shattered: bool}]
var _rifts: Array = []
var _rift_tex: Texture2D = null
var _star_tex: Texture2D = null

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rift_tex = PixelVfxScript.get_texture("katana_blink_rift")
	_star_tex = PixelVfxScript.get_texture("star_glint")
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)

func start_domain(focus_screen: Vector2) -> void:
	_focus_screen_pos = focus_screen
	_target_dim = 0.74
	_target_bar = 1.0
	_rifts.clear()
	_shatter_timer = 0.0

func end_domain() -> void:
	_target_dim = 0.0
	_target_bar = 0.0

func set_focus_screen(pos: Vector2) -> void:
	_focus_screen_pos = pos

func trigger_impact_frame(duration: float = 0.10, invert: bool = false) -> void:
	_impact_timer = max(_impact_timer, duration)
	_impact_max = max(0.04, duration)
	_impact_invert = invert

func trigger_sheathe_glint(screen_pos: Vector2) -> void:
	_focus_screen_pos = screen_pos
	_sheathe_glint_timer = 0.24

func add_frozen_rift(screen_center: Vector2, angle: float, half_len: float, width: float, col: Color) -> void:
	var dir = Vector2(cos(angle), sin(angle))
	_rifts.append({
		"a": screen_center - dir * half_len,
		"b": screen_center + dir * half_len,
		"width": width,
		"col": col,
		"age": 0.0,
		"shattered": false
	})

func trigger_shatter_detonate() -> void:
	_detonate_flash = 0.85
	_shatter_timer = 0.36
	for r in _rifts:
		r["shattered"] = true

func _process(delta: float) -> void:
	_dim_alpha = lerpf(_dim_alpha, _target_dim, min(1.0, delta * 15.0))
	_bar_ratio = lerpf(_bar_ratio, _target_bar, min(1.0, delta * 14.0))

	if _impact_timer > 0.0:
		_impact_timer = max(0.0, _impact_timer - delta)
	if _sheathe_glint_timer > 0.0:
		_sheathe_glint_timer = max(0.0, _sheathe_glint_timer - delta)
	if _detonate_flash > 0.0:
		_detonate_flash = max(0.0, _detonate_flash - delta * 4.2)

	if _shatter_timer > 0.0:
		_shatter_timer = max(0.0, _shatter_timer - delta)
		if _shatter_timer <= 0.0:
			_rifts.clear()
	else:
		for r in _rifts:
			r["age"] += delta

	if _canvas:
		_canvas.queue_redraw()

# 绘制两端尖锐如剃刀的纺锤形斩击裂痕（核心高光 + 外层霓虹辉光，彻底告别粗笨矩形线！）
func _draw_tapered_rift(a: Vector2, b: Vector2, half_w: float, outer_col: Color, core_col: Color) -> void:
	var dir = (b - a)
	if dir.length_squared() < 1.0:
		return
	var perp = Vector2(-dir.y, dir.x).normalized()
	var mid = (a + b) * 0.5
	var p1 = a.lerp(b, 0.28)
	var p2 = a.lerp(b, 0.72)

	# 外层辉光锐利六边形刀裂
	var outer = PackedVector2Array([
		a,
		p1 + perp * (half_w * 0.75),
		mid + perp * half_w,
		p2 + perp * (half_w * 0.75),
		b,
		p2 - perp * (half_w * 0.75),
		mid - perp * half_w,
		p1 - perp * (half_w * 0.75),
	])
	_canvas.draw_colored_polygon(outer, outer_col)

	# 内层纯白高亮刀芯
	var cw = max(0.8, half_w * 0.38)
	var inner = PackedVector2Array([
		a.lerp(b, 0.08),
		mid + perp * cw,
		b.lerp(a, 0.08),
		mid - perp * cw,
	])
	_canvas.draw_colored_polygon(inner, core_col)

# 绘制极细锐利四角星芒（用于拔刀眼闪与收刀刀锷金闪！）
func _draw_star_glint(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var h_poly = PackedVector2Array([
		center + Vector2(-rx, 0),
		center + Vector2(0, -max(1.5, ry * 0.16)),
		center + Vector2(rx, 0),
		center + Vector2(0, max(1.5, ry * 0.16)),
	])
	var v_poly = PackedVector2Array([
		center + Vector2(0, -ry),
		center + Vector2(max(1.5, rx * 0.12), 0),
		center + Vector2(0, ry),
		center + Vector2(-max(1.5, rx * 0.12), 0),
	])
	_canvas.draw_colored_polygon(h_poly, col)
	_canvas.draw_colored_polygon(v_poly, col)

func _draw_pixel_strip(tex: Texture2D, fw: int, fh: int, frame_idx: int, center: Vector2, rot: float, sx: float, sy: float, col: Color) -> void:
	if tex == null or _canvas == null:
		return
	_canvas.draw_set_transform(center, rot, Vector2(sx, sy))
	_canvas.draw_texture_rect_region(tex, Rect2(-fw * 0.5, -fh * 0.5, fw, fh), Rect2(frame_idx * fw, 0, fw, fh), col)
	_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _on_draw() -> void:
	var vp = _canvas.get_viewport_rect().size
	var w = vp.x
	var h = vp.y

	# 1. 午夜暗场 + 电影宽银幕
	if _dim_alpha > 0.01:
		_canvas.draw_rect(Rect2(0, 0, w, h), Color(0.012, 0.014, 0.028, _dim_alpha))
	if _bar_ratio > 0.01:
		var bh = 32.0 * _bar_ratio
		_canvas.draw_rect(Rect2(0, 0, w, bh), Color(0.0, 0.0, 0.0, 0.96))
		_canvas.draw_rect(Rect2(0, h - bh, w, bh), Color(0.0, 0.0, 0.0, 0.96))
		_canvas.draw_line(Vector2(0, bh), Vector2(w, bh), Color(0.95, 0.22, 0.36, 0.45 * _bar_ratio), 1.0)
		_canvas.draw_line(Vector2(0, h - bh), Vector2(w, h - bh), Color(0.95, 0.22, 0.36, 0.45 * _bar_ratio), 1.0)

	# 2. 像素空间裂痕刀网（katana_blink_rift 192x64 真实序列帧）
	var shatter_prog: float = clampf(1.0 - (_shatter_timer / 0.36), 0.0, 1.0) if _shatter_timer > 0.0 else 0.0
	for r in _rifts:
		var a: Vector2 = r["a"]
		var b: Vector2 = r["b"]
		var col: Color = r["col"]
		var seg: Vector2 = b - a
		var length: float = maxf(seg.length(), 12.0)
		var dir: Vector2 = seg / maxf(seg.length(), 0.001)
		var sx: float = length / 174.0
		var sy: float = clampf(float(r["width"]) / 8.0, 0.55, 2.6)
		var center: Vector2 = a + dir * (88.0 * sx)
		var fi: int = 3
		var tint := Color(1.0, 1.0, 1.0, 1.0)
		if bool(r["shattered"]):
			fi = clampi(5 + int(shatter_prog * 4.99), 5, 9)
			tint = Color(col.r * 0.5 + 0.5, col.g * 0.5 + 0.5, col.b * 0.5 + 0.5, clampf(1.0 - shatter_prog * 0.15, 0.0, 1.0))
		else:
			var age: float = float(r["age"])
			fi = 2 + int(age * 16.0) % 3
			tint = Color(1.0, 1.0, 1.0, 0.92 + 0.08 * sin(age * 42.0))
		_draw_pixel_strip(_rift_tex, 192, 64, fi, center, dir.angle(), sx, sy, tint)

	# 3. 极简高对比冲击帧（像素刀裂 + 像素星芒）
	if _impact_timer > 0.0:
		var prog = _impact_timer / _impact_max
		var bg = Color(0.96, 0.97, 1.0, 0.88) if _impact_invert else Color(0.015, 0.015, 0.025, 0.90)
		var fg = Color(0.02, 0.02, 0.04, 0.98) if _impact_invert else Color(1.0, 1.0, 1.0, 0.98)
		var accent = Color(0.95, 0.16, 0.30, 0.92)
		_canvas.draw_rect(Rect2(0, 0, w, h), bg)
		var p = _focus_screen_pos
		var d = Vector2(1.0, -0.26).normalized()
		_canvas.draw_set_transform(p, d.angle(), Vector2(1.0, 1.0))
		_canvas.draw_line(Vector2(-w, 0), Vector2(w, 0), Color(accent.r, accent.g, accent.b, 0.9), 3.0 * prog + 1.0)
		_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_draw_pixel_strip(_rift_tex, 192, 64, 2, p, d.angle(), 4.8, 1.4 + 0.6 * prog, fg)
		_draw_pixel_strip(_star_tex, 48, 48, 2, p, 0.0, 2.4 + prog * 1.2, 2.0 + prog * 1.0, fg)

	# 4. 收刀定格：像素刀锷金白星芒序列帧
	if _sheathe_glint_timer > 0.0:
		var prog2: float = 1.0 - clampf(_sheathe_glint_timer / 0.24, 0.0, 1.0)
		var fi2: int = clampi(int(prog2 * 7.99), 0, 7)
		var a2: float = clampf(_sheathe_glint_timer / 0.24 * 1.6, 0.0, 1.0)
		_draw_pixel_strip(_star_tex, 48, 48, fi2, _focus_screen_pos, 0.0, 2.6, 2.6, Color(1.0, 0.97, 0.80, a2))
		_draw_pixel_strip(_star_tex, 48, 48, fi2, _focus_screen_pos, PI * 0.25, 1.6, 1.6, Color(1.0, 1.0, 1.0, a2))

	# 5. 引爆瞬白闪
	if _detonate_flash > 0.01:
		_canvas.draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.94, 0.88, _detonate_flash * 0.42))
