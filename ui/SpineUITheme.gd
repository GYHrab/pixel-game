extends RefCounted
class_name SpineUITheme

# =============================================================================
# 《脊城》（SPINE CITY）1280×720 高清 UI 语义规范（严格无内鬼四色 + 形状双编码）
# -----------------------------------------------------------------------------
# 色彩铁律：
# - SELECT_GOLD (黄)：【仅限】当前光标选中焦点 & 满蓄/大招就绪脉冲（绝不给 EP、原生心脏或普通标题用！）
# - DANGER_RED  (红)：【仅限】生命条 / 危险受伤 / 血肉派系（血肉必配 ▲ 三角形角标区分）
# - INTERACT_CYAN(青)：【仅限】可交互按键提示 / 赛博派系（赛博必配 ◆ 菱形角标区分）
# - CLEAR_GREEN (绿)：【仅限】通关 / 治疗 / 正向属性增益 (+HP, +加速)
# - EP 与原生躯体统一使用高可读纯白 / 冷银色，未选中卡片保持清晰可读，靠【选中提亮+外扩放大】做层级。
# =============================================================================

const HD_W: float = 1280.0
const HD_H: float = 720.0

# ===== 底板层级（未选中绝不压死黑，保证暗场清晰可见） =====
const BG_VOID := Color(0.022, 0.028, 0.044, 1.0)
const BG_GLASS := Color(0.048, 0.064, 0.096, 0.88)
const BG_PANEL := Color(0.042, 0.055, 0.084, 0.95)
const BG_PANEL_DEEP := Color(0.028, 0.036, 0.056, 0.97)
const BG_CARD := Color(0.072, 0.094, 0.138, 0.94)
const BG_CARD_ACTIVE := Color(0.125, 0.162, 0.232, 0.99)

const LINE_SUBTLE := Color(0.22, 0.30, 0.42, 0.48)
const BORDER_DIM := Color(0.30, 0.40, 0.54, 0.68)
const BORDER_LIGHT := Color(0.46, 0.62, 0.80, 0.86)

# ===== 严格定死的 4 色语义 + 中立银白 =====
const SELECT_GOLD := Color(1.0, 0.85, 0.24, 1.0)    # 唯一选中色 & 技能满蓄就绪色
const DANGER_RED := Color(0.98, 0.20, 0.34, 1.0)    # 血条 / 危险 / 血肉(配▲)
const INTERACT_CYAN := Color(0.18, 0.92, 1.0, 1.0)  # 交互提示 / 赛博(配◆)
const CLEAR_GREEN := Color(0.22, 0.94, 0.62, 1.0)   # 通关 / 回血 / 属性提升
const NATIVE_SILVER := Color(0.78, 0.85, 0.94, 1.0) # 原生心脏 / EP 数字（不抢黄色焦点）

# 兼容别名（已全部对齐到严格语义色）
const CYBER_CYAN := INTERACT_CYAN
const FLESH_CRIMSON := DANGER_RED
const NATIVE_GOLD := SELECT_GOLD
const EMERALD_OK := CLEAR_GREEN
const WARN_AMBER := DANGER_RED

# 文字色阶
const TEXT_PRIMARY := Color(0.96, 0.98, 1.0, 1.0)
const TEXT_SECONDARY := Color(0.74, 0.82, 0.91, 0.95)
const TEXT_MUTED := Color(0.52, 0.61, 0.72, 0.88)

static var _cached_pixel_font: Font = null

static func get_pixel_font() -> Font:
	if _cached_pixel_font != null:
		return _cached_pixel_font
	var f = load("res://assets/fonts/pixel_font.ttf")
	if f is FontFile:
		f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		_cached_pixel_font = f
		return _cached_pixel_font
	return ThemeDB.fallback_font

static func setup_hd_control(ctrl: Control, ignore_mouse: bool = true) -> void:
	ctrl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ctrl.position = Vector2.ZERO
	ctrl.size = Vector2(HD_W, HD_H)
	ctrl.custom_minimum_size = Vector2(HD_W, HD_H)
	ctrl.scale = Vector2(0.5, 0.5)
	ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE if ignore_mouse else Control.MOUSE_FILTER_STOP

static func faction_color(faction: String) -> Color:
	match faction:
		"cyber":
			return INTERACT_CYAN
		"flesh":
			return DANGER_RED
		"native":
			return NATIVE_SILVER
		_:
			return TEXT_SECONDARY

static func faction_label(faction: String) -> String:
	match faction:
		"cyber":
			return "赛博"
		"flesh":
			return "血肉"
		"native":
			return "原生"
		_:
			return "通用"

# ===== 派系【形状 + 颜色】双编码徽标（赛博=青菱形◆，血肉=红正三角▲，原生=银圆●） =====
static func draw_faction_shape(canvas: CanvasItem, center: Vector2, r: float, faction: String) -> void:
	var c = faction_color(faction)
	match faction:
		"cyber":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -r),
				center + Vector2(r * 0.88, 0),
				center + Vector2(0, r),
				center + Vector2(-r * 0.88, 0),
			]), c)
		"flesh":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -r),
				center + Vector2(r * 0.96, r * 0.78),
				center + Vector2(-r * 0.96, r * 0.78),
			]), c)
		_:
			canvas.draw_circle(center, r * 0.75, c)

# ===== 切角面板与选中放大卡片（选中态自动外扩 +3.5px + 亮金框，未选中保持稳重可读灰蓝框！） =====
static func make_chamfer_poly(r: Rect2, cut: float = 10.0, all_corners: bool = false) -> PackedVector2Array:
	var c = min(cut, min(r.size.x, r.size.y) * 0.42)
	var x0 = r.position.x
	var y0 = r.position.y
	var x1 = r.end.x
	var y1 = r.end.y
	if all_corners:
		return PackedVector2Array([
			Vector2(x0 + c, y0), Vector2(x1 - c, y0),
			Vector2(x1, y0 + c), Vector2(x1, y1 - c),
			Vector2(x1 - c, y1), Vector2(x0 + c, y1),
			Vector2(x0, y1 - c), Vector2(x0, y0 + c),
		])
	return PackedVector2Array([
		Vector2(x0, y0),
		Vector2(x1 - c, y0),
		Vector2(x1, y0 + c),
		Vector2(x1, y1),
		Vector2(x0 + c, y1),
		Vector2(x0, y1 - c),
	])

static func draw_chamfer_panel(
	canvas: CanvasItem,
	r: Rect2,
	fill_col: Color = BG_PANEL,
	border_col: Color = BORDER_DIM,
	cut: float = 10.0,
	border_w: float = 1.5,
	accent_col: Color = Color(0, 0, 0, 0),
	all_corners: bool = false
) -> void:
	var pts = make_chamfer_poly(r, cut, all_corners)
	canvas.draw_colored_polygon(pts, fill_col)
	var closed = pts.duplicate()
	closed.append(pts[0])
	canvas.draw_polyline(closed, border_col, border_w, true)

	var top_l = r.position.x + (cut if all_corners else 2.0)
	canvas.draw_line(
		Vector2(top_l, r.position.y + 1.5),
		Vector2(r.end.x - cut - 1.0, r.position.y + 1.5),
		Color(1.0, 1.0, 1.0, 0.08 * fill_col.a), 1.0
	)
	if accent_col.a > 0.01:
		var y_start = r.position.y + (cut + 2.0 if all_corners else 3.0)
		var y_end = r.end.y - cut - 2.0
		if y_end > y_start:
			canvas.draw_line(Vector2(r.position.x + 2.0, y_start), Vector2(r.position.x + 2.0, y_end), accent_col, 3.2)

static func draw_selectable_card(
	canvas: CanvasItem,
	base_rect: Rect2,
	selected: bool,
	cut: float = 10.0
) -> Rect2:
	var draw_r = base_rect.grow(3.5) if selected else base_rect
	var fill = BG_CARD_ACTIVE if selected else BG_CARD
	var bdr = SELECT_GOLD if selected else BORDER_DIM
	var bw = 2.4 if selected else 1.3
	if selected:
		var glow = make_chamfer_poly(draw_r.grow(3.0), cut + 2.0)
		canvas.draw_colored_polygon(glow, Color(1.0, 0.85, 0.24, 0.10))
	draw_chamfer_panel(canvas, draw_r, fill, bdr, cut, bw)
	return draw_r

static func draw_corner_brackets(
	canvas: CanvasItem,
	r: Rect2,
	col: Color = SELECT_GOLD,
	arm: float = 11.0,
	width: float = 2.0
) -> void:
	var x0 = r.position.x
	var y0 = r.position.y
	var x1 = r.end.x
	var y1 = r.end.y
	canvas.draw_line(Vector2(x0, y0), Vector2(x0 + arm, y0), col, width)
	canvas.draw_line(Vector2(x0, y0), Vector2(x0, y0 + arm), col, width)
	canvas.draw_line(Vector2(x1, y0), Vector2(x1 - arm, y0), col, width)
	canvas.draw_line(Vector2(x1, y0), Vector2(x1, y0 + arm), col, width)
	canvas.draw_line(Vector2(x0, y1), Vector2(x0 + arm, y1), col, width)
	canvas.draw_line(Vector2(x0, y1), Vector2(x0, y1 - arm), col, width)
	canvas.draw_line(Vector2(x1, y1), Vector2(x1 - arm, y1), col, width)
	canvas.draw_line(Vector2(x1, y1), Vector2(x1, y1 - arm), col, width)

static func draw_scanlines(canvas: CanvasItem, r: Rect2, spacing: int = 6, alpha: float = 0.12) -> void:
	var col = Color(0.0, 0.0, 0.0, alpha)
	var y = int(r.position.y)
	var y_end = int(r.end.y)
	while y < y_end:
		canvas.draw_line(Vector2(r.position.x, float(y)), Vector2(r.end.x, float(y)), col, 1.0)
		y += spacing

static func draw_hazard_stripes(canvas: CanvasItem, r: Rect2, col: Color, step: float = 14.0) -> void:
	var x = r.position.x
	while x < r.end.x:
		var p0 = Vector2(x, r.end.y)
		var p1 = Vector2(min(r.end.x, x + r.size.y * 0.7), max(r.position.y, r.end.y - (r.end.x - x) / 0.7))
		canvas.draw_line(p0, p1, col, 2.0)
		x += step

static func draw_skew_rect(canvas: CanvasItem, r: Rect2, skew: float, fill: Color, border: Color = Color(0, 0, 0, 0), bw: float = 1.0) -> void:
	var pts = PackedVector2Array([
		Vector2(r.position.x + skew, r.position.y),
		Vector2(r.end.x + skew, r.position.y),
		Vector2(r.end.x, r.end.y),
		Vector2(r.position.x, r.end.y),
	])
	canvas.draw_colored_polygon(pts, fill)
	if border.a > 0.01:
		var cl = pts.duplicate()
		cl.append(pts[0])
		canvas.draw_polyline(cl, border, bw, true)

static func draw_keycap(
	canvas: CanvasItem,
	font: Font,
	pos: Vector2,
	label: String,
	accent: Color = INTERACT_CYAN,
	font_size: int = 13,
	bright_fill: bool = false
) -> float:
	var text_w = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var kw = max(24.0, text_w + 14.0)
	var kh = float(font_size) + 9.0
	canvas.draw_rect(Rect2(pos.x, pos.y + 2.0, kw, kh), Color(0.015, 0.02, 0.035, 0.96))
	var top_r = Rect2(pos.x, pos.y, kw, kh)
	var bg = Color(accent.r * 0.28, accent.g * 0.30, accent.b * 0.36, 0.98) if bright_fill else Color(0.075, 0.10, 0.15, 0.96)
	canvas.draw_rect(top_r, bg)
	canvas.draw_rect(top_r, Color(accent.r, accent.g, accent.b, 0.88), false, 1.5)
	canvas.draw_string(
		font,
		Vector2(pos.x, pos.y + float(font_size) + 2.5),
		label,
		HORIZONTAL_ALIGNMENT_CENTER,
		kw,
		font_size,
		TEXT_PRIMARY if bright_fill else Color(accent.r, accent.g, accent.b, 0.98)
	)
	return kw

static func draw_wrapped_text(
	canvas: CanvasItem,
	font: Font,
	pos: Vector2,
	txt: String,
	max_w: float,
	fsize: int = 15,
	line_h: float = 22.0,
	col: Color = TEXT_SECONDARY
) -> float:
	var cur_line = ""
	var y_off = 0.0
	for i in range(txt.length()):
		var ch = txt.substr(i, 1)
		if ch == "\n":
			canvas.draw_string(font, pos + Vector2(0, y_off), cur_line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
			cur_line = ""
			y_off += line_h
			continue
		var candidate = cur_line + ch
		if font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x > max_w and cur_line != "":
			canvas.draw_string(font, pos + Vector2(0, y_off), cur_line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
			cur_line = ch
			y_off += line_h
		else:
			cur_line = candidate
	if cur_line != "":
		canvas.draw_string(font, pos + Vector2(0, y_off), cur_line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
		y_off += line_h
	return y_off

static func draw_lock_icon(canvas: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var body_r = Rect2(c.x - r * 0.65, c.y - r * 0.10, r * 1.30, r * 1.0)
	canvas.draw_rect(body_r, Color(0.06, 0.08, 0.12, 0.96))
	canvas.draw_rect(body_r, col, false, 1.8)
	canvas.draw_arc(c + Vector2(0, -r * 0.14), r * 0.42, PI, TAU, 12, col, 2.0, true)
	canvas.draw_circle(c + Vector2(0, r * 0.38), r * 0.16, col)

# =============================================================================
# 高区分度三大武器剪影（弯弧太刀 vs 横置巨型T字铁锤 vs 竖立三叉长枪，彻底告别三个都像剑！）
# =============================================================================
static func draw_weapon_icon(canvas: CanvasItem, c: Vector2, s: float, weapon_id: String, accent: Color) -> void:
	match weapon_id:
		"hammer":
			# 横置巨型 T 字重锤（下方粗竖柄 + 顶部宽厚工业方锤头 + 两侧冲击钢垫）
			canvas.draw_rect(Rect2(c.x - 2.5 * s, c.y - 2.0 * s, 5.0 * s, 19.0 * s), Color(0.66, 0.74, 0.84, accent.a))
			var head_r = Rect2(c.x - 16.0 * s, c.y - 15.0 * s, 32.0 * s, 14.0 * s)
			canvas.draw_rect(head_r, accent)
			canvas.draw_rect(Rect2(c.x - 18.0 * s, c.y - 13.5 * s, 3.0 * s, 11.0 * s), TEXT_PRIMARY)
			canvas.draw_rect(Rect2(c.x + 15.0 * s, c.y - 13.5 * s, 3.0 * s, 11.0 * s), TEXT_PRIMARY)
			canvas.draw_rect(Rect2(c.x - 5.0 * s, c.y - 11.0 * s, 10.0 * s, 6.0 * s), Color(0.10, 0.12, 0.18, 0.65))
		"spear":
			# 竖立三叉贯穿长矛（正竖向修长矛杆 + 左右外张副翼 + 锐利主矛尖）
			canvas.draw_line(c + Vector2(0, 18) * s, c + Vector2(0, -4) * s, Color(0.70, 0.80, 0.90, accent.a), 2.8 * s)
			canvas.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -19) * s,
				c + Vector2(5.5, -4) * s,
				c + Vector2(0, -7) * s,
				c + Vector2(-5.5, -4) * s,
			]), accent)
			# 左右三叉横翼
			canvas.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-12, -9) * s, c + Vector2(-4, -3) * s, c + Vector2(-4, 1) * s
			]), accent)
			canvas.draw_colored_polygon(PackedVector2Array([
				c + Vector2(12, -9) * s, c + Vector2(4, -3) * s, c + Vector2(4, 1) * s
			]), accent)
		_:
			# 弯弧太刀（明显弯曲的新月弧刃 + 横向刀镡 + 刀柄）
			canvas.draw_arc(c + Vector2(-13, -10) * s, 23.0 * s, 0.08, 1.18, 16, accent, 3.6 * s, true)
			canvas.draw_line(c + Vector2(-12, 6) * s, c + Vector2(-4, 12) * s, TEXT_PRIMARY, 2.8 * s)
			canvas.draw_line(c + Vector2(-15, 16) * s, c + Vector2(-8, 9) * s, Color(0.58, 0.66, 0.78, accent.a), 3.2 * s)

# =============================================================================
# 纯动作意象技能图标（只画动作效果，绝不画武器外形！）
# =============================================================================
static func draw_skill_icon(canvas: CanvasItem, c: Vector2, r: float, skill_tag: String, col: Color) -> void:
	match skill_tag:
		"hammer", "quake":
			# 地面崩裂震波（底部地平线 + 三座冲天爆裂岩刺）
			canvas.draw_line(c + Vector2(-r * 0.80, r * 0.55), c + Vector2(r * 0.80, r * 0.55), col, 2.4)
			for sp in [
				[Vector2(-r * 0.58, r * 0.55), Vector2(-r * 0.42, -r * 0.25), Vector2(-r * 0.20, r * 0.55)],
				[Vector2(-r * 0.26, r * 0.55), Vector2(0.0, -r * 0.75), Vector2(r * 0.26, r * 0.55)],
				[Vector2(r * 0.20, r * 0.55), Vector2(r * 0.42, -r * 0.25), Vector2(r * 0.58, r * 0.55)],
			]:
				canvas.draw_colored_polygon(PackedVector2Array(sp), col)
		"spear", "flurry":
			# 三重音爆突进箭头 (>>>)
			for ox in [-0.46, 0.0, 0.46]:
				var bx = c.x + ox * r
				var pts = PackedVector2Array([
					Vector2(bx - r * 0.22, c.y - r * 0.52),
					Vector2(bx + r * 0.26, c.y),
					Vector2(bx - r * 0.22, c.y + r * 0.52),
				])
				canvas.draw_polyline(pts, col, 2.6, true)
		"railgun":
			# 准星十字环 + 贯穿高能横束
			canvas.draw_arc(c, r * 0.54, 0.0, TAU, 20, Color(col.r, col.g, col.b, 0.75), 1.8, true)
			canvas.draw_line(c + Vector2(-r * 0.90, 0), c + Vector2(r * 0.90, 0), col, 3.6)
			canvas.draw_line(c + Vector2(0, -r * 0.76), c + Vector2(0, -r * 0.28), col, 1.8)
			canvas.draw_line(c + Vector2(0, r * 0.28), c + Vector2(0, r * 0.76), col, 1.8)
		"bonestorm":
			# 8 向不对称尖锐骨刺炸裂
			for i in range(8):
				var a = float(i) * TAU / 8.0
				var tip_r = r * (0.86 if i % 2 == 0 else 0.54)
				var perp = Vector2(-sin(a), cos(a)) * (r * 0.14)
				canvas.draw_colored_polygon(PackedVector2Array([
					c + perp,
					c - perp,
					c + Vector2(cos(a), sin(a)) * tip_r,
				]), col)
		_:
			# 瞬移残影闪击（左虚影 + 横向折线闪电 + 右实影）
			canvas.draw_rect(Rect2(c.x - r * 0.76, c.y - r * 0.42, r * 0.30, r * 0.84), Color(col.r, col.g, col.b, 0.35))
			canvas.draw_rect(Rect2(c.x + r * 0.46, c.y - r * 0.42, r * 0.32, r * 0.84), col)
			var bolt = PackedVector2Array([
				c + Vector2(-r * 0.42, r * 0.08),
				c + Vector2(-r * 0.05, -r * 0.32),
				c + Vector2(0.0, r * 0.16),
				c + Vector2(r * 0.42, -r * 0.18),
			])
			canvas.draw_polyline(bolt, TEXT_PRIMARY, 2.4, true)

static func draw_item_icon(canvas: CanvasItem, c: Vector2, r: float, item_id: String, col: Color) -> void:
	match item_id:
		"native_heart":
			canvas.draw_circle(c + Vector2(-r * 0.25, -r * 0.15), r * 0.36, col)
			canvas.draw_circle(c + Vector2(r * 0.25, -r * 0.15), r * 0.36, col)
			canvas.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-r * 0.58, -r * 0.02),
				c + Vector2(r * 0.58, -r * 0.02),
				c + Vector2(0, r * 0.72),
			]), col)
		"cyber_chest":
			var pts = PackedVector2Array([
				c + Vector2(0, -r * 0.75), c + Vector2(r * 0.68, -r * 0.35),
				c + Vector2(r * 0.52, r * 0.45), c + Vector2(0, r * 0.80),
				c + Vector2(-r * 0.52, r * 0.45), c + Vector2(-r * 0.68, -r * 0.35)
			])
			var cl = pts.duplicate()
			cl.append(pts[0])
			canvas.draw_polyline(cl, col, 2.2, true)
			canvas.draw_circle(c, r * 0.26, col)
		"flesh_gland":
			canvas.draw_circle(c + Vector2(0, r * 0.1), r * 0.46, col)
			for a in [-0.6, 0.0, 0.6]:
				canvas.draw_line(c + Vector2(0, -r * 0.3), c + Vector2(sin(a) * r * 0.65, -r * 0.78), col, 2.0)
		"cyber_eye":
			canvas.draw_arc(c, r * 0.68, 0.2, PI - 0.2, 14, col, 2.0, true)
			canvas.draw_arc(c, r * 0.68, PI + 0.2, TAU - 0.2, 14, col, 2.0, true)
			canvas.draw_circle(c, r * 0.28, col)
		"flesh_spring":
			var zig = PackedVector2Array([
				c + Vector2(-r * 0.45, -r * 0.65), c + Vector2(r * 0.45, -r * 0.32),
				c + Vector2(-r * 0.45, 0.0), c + Vector2(r * 0.45, r * 0.32),
				c + Vector2(-r * 0.45, r * 0.65)
			])
			canvas.draw_polyline(zig, col, 2.4, true)
		"cyber_blade":
			canvas.draw_line(c + Vector2(-r * 0.6, r * 0.6), c + Vector2(r * 0.6, -r * 0.6), col, 2.6)
			canvas.draw_arc(c, r * 0.65, -PI * 0.45, PI * 0.15, 12, Color(col.r, col.g, col.b, 0.7), 1.6, true)
		"cyber_coil":
			canvas.draw_arc(c, r * 0.64, 0.0, TAU * 0.82, 20, col, 2.2, true)
			var bolt = PackedVector2Array([
				c + Vector2(r * 0.1, -r * 0.42), c + Vector2(-r * 0.22, r * 0.04),
				c + Vector2(r * 0.08, r * 0.04), c + Vector2(-r * 0.12, r * 0.46)
			])
			canvas.draw_polyline(bolt, TEXT_PRIMARY, 2.0, true)
		"cyber_lens":
			canvas.draw_arc(c, r * 0.56, 0.0, TAU, 20, col, 1.8, true)
			canvas.draw_line(c + Vector2(-r * 0.8, 0), c + Vector2(-r * 0.28, 0), col, 1.8)
			canvas.draw_line(c + Vector2(r * 0.28, 0), c + Vector2(r * 0.8, 0), col, 1.8)
			canvas.draw_line(c + Vector2(0, -r * 0.8), c + Vector2(0, -r * 0.28), col, 1.8)
			canvas.draw_line(c + Vector2(0, r * 0.28), c + Vector2(0, r * 0.8), col, 1.8)
		"flesh_tendon":
			for dx in [-0.45, 0.0, 0.45]:
				var bx = c.x + dx * r
				canvas.draw_colored_polygon(PackedVector2Array([
					Vector2(bx, c.y - r * 0.65),
					Vector2(bx + r * 0.18, c.y + r * 0.55),
					Vector2(bx - r * 0.18, c.y + r * 0.55),
				]), col)
		"flesh_fang":
			for sx in [-1.0, 1.0]:
				canvas.draw_colored_polygon(PackedVector2Array([
					c + Vector2(sx * r * 0.52, -r * 0.58),
					c + Vector2(sx * r * 0.16, -r * 0.58),
					c + Vector2(sx * r * 0.28, r * 0.68),
				]), col)
		_:
			canvas.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -r * 0.72), c + Vector2(r * 0.58, 0),
				c + Vector2(0, r * 0.72), c + Vector2(-r * 0.58, 0)
			]), col)
			canvas.draw_circle(c, r * 0.22, BG_VOID)

static func draw_world_label(
	canvas: CanvasItem,
	font: Font,
	world_pos: Vector2,
	txt: String,
	world_fsize: int = 8,
	col: Color = TEXT_PRIMARY,
	centered: bool = true
) -> void:
	if font == null or txt == "":
		return
	var hi_size = world_fsize * 2
	var tw = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, hi_size).x
	var draw_p = world_pos - Vector2(tw * 0.25 if centered else 0.0, 0.0)
	canvas.draw_set_transform(draw_p, 0.0, Vector2(0.5, 0.5))
	canvas.draw_string(font, Vector2.ZERO, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, hi_size, col)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func make_panel_style(border_col: Color = INTERACT_CYAN, bg_alpha: float = 0.94, left_accent: float = 3.0) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(BG_PANEL_DEEP.r, BG_PANEL_DEEP.g, BG_PANEL_DEEP.b, bg_alpha)
	sb.border_color = border_col
	sb.border_width_left = int(left_accent)
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb
