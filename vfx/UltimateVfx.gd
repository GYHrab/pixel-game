extends CanvasLayer
class_name UltimateVfx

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

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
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

func _on_draw() -> void:
	var vp = _canvas.get_viewport_rect().size
	var w = vp.x
	var h = vp.y

	# 1. 深邃午夜黑压暗层 + 电影宽银幕黑边
	if _dim_alpha > 0.01:
		_canvas.draw_rect(Rect2(0, 0, w, h), Color(0.012, 0.014, 0.028, _dim_alpha))
	if _bar_ratio > 0.01:
		var bh = 32.0 * _bar_ratio
		_canvas.draw_rect(Rect2(0, 0, w, bh), Color(0.0, 0.0, 0.0, 0.96))
		_canvas.draw_rect(Rect2(0, h - bh, w, bh), Color(0.0, 0.0, 0.0, 0.96))
		_canvas.draw_line(Vector2(0, bh), Vector2(w, bh), Color(0.95, 0.22, 0.36, 0.45 * _bar_ratio), 1.0)
		_canvas.draw_line(Vector2(0, h - bh), Vector2(w, h - bh), Color(0.95, 0.22, 0.36, 0.45 * _bar_ratio), 1.0)

	# 2. 定格在空中的空间裂痕刀网（收刀瞬间一齐撕开碎裂！）
	var shatter_prog = 1.0 - (_shatter_timer / 0.36) if _shatter_timer > 0.0 else 0.0
	for r in _rifts:
		var a: Vector2 = r["a"]
		var b: Vector2 = r["b"]
		var col: Color = r["col"]
		if r["shattered"]:
			# 引爆碎裂瞬间：裂痕瞬间撕宽爆红白，再锐利收细消散！
			var alpha = clamp(1.0 - shatter_prog, 0.0, 1.0)
			var widen = r["width"] * (1.0 + sin(shatter_prog * PI) * 2.2) * alpha
			var burst_col = col.lerp(Color(1.0, 0.24, 0.42), 0.65)
			_draw_tapered_rift(a, b, widen, Color(burst_col.r, burst_col.g, burst_col.b, alpha * 0.95), Color(1.0, 1.0, 1.0, alpha))
		else:
			# 冻结悬停态：刚劈出时锐利闪烁，随后化作极细高压发光空间裂纹悬停颤动
			var flash = clamp(1.0 - r["age"] * 5.0, 0.0, 1.0)
			var jitter = Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6))
			var hw = lerpf(r["width"] * 0.48, r["width"] * 1.15, flash)
			_draw_tapered_rift(a + jitter, b + jitter, hw, Color(col.r, col.g, col.b, 0.82), Color(1.0, 1.0, 1.0, 0.95))

	# 3. 极简高对比黑白冲击帧（一刀贯屏 + 角色锐利星芒，绝不画乱糟糟射线轮！）
	if _impact_timer > 0.0:
		var prog = _impact_timer / _impact_max
		var bg = Color(0.96, 0.97, 1.0, 0.88) if _impact_invert else Color(0.015, 0.015, 0.025, 0.90)
		var fg = Color(0.02, 0.02, 0.04, 0.98) if _impact_invert else Color(1.0, 1.0, 1.0, 0.98)
		var accent = Color(0.95, 0.16, 0.30, 0.92)
		_canvas.draw_rect(Rect2(0, 0, w, h), bg)
		# 一道斜切全屏的极锐利主斩痕穿过主角位置
		var p = _focus_screen_pos
		var d = Vector2(1.0, -0.26).normalized()
		_draw_tapered_rift(p - d * 480.0, p + d * 480.0, 14.0 * prog + 3.0, accent, fg)
		# 主角眼部/刀尖锐利星芒闪光
		_draw_star_glint(p, 58.0 * prog + 18.0, 18.0 * prog + 6.0, fg)

	# 4. 收刀定格刀锷金白星芒！
	if _sheathe_glint_timer > 0.0:
		var sp = _sheathe_glint_timer / 0.24
		var sc = sin(sp * PI)
		_draw_star_glint(_focus_screen_pos, 46.0 * sc + 8.0, 26.0 * sc + 4.0, Color(1.0, 0.96, 0.72, sp))
		_draw_star_glint(_focus_screen_pos, 22.0 * sc + 4.0, 12.0 * sc + 2.0, Color(1.0, 1.0, 1.0, sp))

	# 5. 引爆瞬白闪
	if _detonate_flash > 0.01:
		_canvas.draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.94, 0.88, _detonate_flash * 0.42))
