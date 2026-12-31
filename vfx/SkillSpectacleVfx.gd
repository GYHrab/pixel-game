extends Node2D
class_name SkillSpectacleVfx

# =============================================================================
# 《脊城》I/K 主动技能 & U 终极大招 专属高辨识度像素多边形大特效 (SkillSpectacleVfx)
# -----------------------------------------------------------------------------
# 让每一个 I 技 / K 技 / U 大招一按出来就拥有《死亡细胞》×《武士零》级的满屏辨识度：
# 1. blink_corridor : I 断刃·本能瞬移斩 — 180px 锯齿次元撕裂光廊 + 霓虹电流 + 十字裂痕
# 2. hammer_quake   : I 重锤·地裂震荡 — 巨型震荡半穹 + 0.9s 沸腾地裂熔岩缝 + 8 根递进岩浆石柱 + 飞石
# 3. spear_flurry   : I 长枪·疾风连刺 — 9 道幻影翠金枪阵扇面 + 螺旋音爆风洞 + 金色闪电弧
# 4. bone_nova      : K 血肉·骨刺爆发 — 16 根弯曲绯红白骨巨牙 360° 刺穿 + 血雾冲击环
# 5. railgun_cannon : K 赛博·磁轨贯穿炮 — 宽厚等离子主炮 + 双螺旋高压电弧 + 6 圈电磁加速环 + 墙面焦爆
# 6. spawn_ult_banner: U 大招专属斜切全屏像素标题闪入条（零号裁决 / 赤巢震岳 / 曜石天罚！）
# =============================================================================

var kind: String = ""
var life: float = 0.5
var max_life: float = 0.5
var p_start: Vector2 = Vector2.ZERO
var p_end: Vector2 = Vector2.ZERO
var dir_vec: Vector2 = Vector2.RIGHT
var radius: float = 160.0
var accent_col: Color = Color(0.25, 0.95, 1.0)
var sub_col: Color = Color(1.0, 0.22, 0.68)
var _items: Array = []
var _debris: Array = []

func _ready() -> void:
	z_index = 11

func setup_blink_corridor(from_pos: Vector2, to_pos: Vector2) -> void:
	kind = "blink_corridor"
	global_position = Vector2.ZERO
	p_start = from_pos
	p_end = to_pos
	var seg := to_pos - from_pos
	dir_vec = seg.normalized() if seg.length() > 1.0 else Vector2.RIGHT
	max_life = 0.48
	life = max_life
	accent_col = Color(0.24, 0.96, 1.0)
	sub_col = Color(1.0, 0.18, 0.62)
	_items.clear()
	var perp := Vector2(-dir_vec.y, dir_vec.x)
	# 预生成 2 条高压锯齿电流折线
	for b_i in range(2):
		var pts := PackedVector2Array()
		var steps := 14
		for s in range(steps + 1):
			var frac := float(s) / float(steps)
			var jitter := 0.0 if (s == 0 or s == steps) else randf_range(-16.0, 16.0)
			pts.append(from_pos.lerp(to_pos, frac) + perp * jitter)
		_items.append(pts)

func setup_hammer_quake(origin: Vector2, quake_range: float) -> void:
	kind = "hammer_quake"
	global_position = origin + Vector2(0.0, 11.0)
	radius = quake_range
	max_life = 0.88
	life = max_life
	accent_col = Color(1.0, 0.36, 0.10)
	sub_col = Color(1.0, 0.92, 0.38)
	_items.clear()
	_debris.clear()
	# 左右两侧各 4 根递进错峰喷发的巨型锯齿熔岩石柱（覆盖整整 165px！）
	for side_val in [-1.0, 1.0]:
		var side: float = float(side_val)
		for i in range(4):
			var x_pos: float = side * (24.0 + float(i) * (quake_range * 0.24))
			_items.append({
				"x": x_pos,
				"w": 22.0 - float(i) * 2.2,
				"h": 76.0 - float(i) * 8.0,
				"delay": float(i) * 0.045,
				"lean": side * (0.14 + float(i) * 0.05)
			})
	for d_i in range(18):
		var sx := randf_range(-quake_range * 0.75, quake_range * 0.75)
		_debris.append({
			"pos": Vector2(sx, -2.0),
			"vel": Vector2(signf(sx) * randf_range(40.0, 150.0), randf_range(-280.0, -130.0)),
			"sz": randf_range(3.0, 6.5),
			"hot": (d_i % 2 == 0)
		})

func setup_spear_flurry(origin: Vector2, aim: Vector2, pierce_range: float) -> void:
	kind = "spear_flurry"
	global_position = origin
	dir_vec = aim.normalized() if aim.length() > 0.01 else Vector2.RIGHT
	radius = pierce_range
	max_life = 0.42
	life = max_life
	accent_col = Color(0.24, 1.0, 0.80)
	sub_col = Color(1.0, 0.95, 0.42)
	_items.clear()
	for i in range(9):
		var frac := (float(i) / 8.0) * 2.0 - 1.0
		_items.append({
			"off": frac * 17.0,
			"ang": frac * 0.09,
			"len": pierce_range * randf_range(0.78, 1.08),
			"delay": (i % 3) * 0.025,
			"gold": (i == 4 or i == 1 or i == 7)
		})

func setup_bone_nova(origin: Vector2, burst_radius: float) -> void:
	kind = "bone_nova"
	global_position = origin
	radius = burst_radius
	max_life = 0.56
	life = max_life
	accent_col = Color(0.96, 0.14, 0.30)
	sub_col = Color(0.96, 0.92, 0.84)
	_items.clear()
	for i in range(16):
		var ang := float(i) * (TAU / 16.0) + randf_range(-0.07, 0.07)
		_items.append({
			"ang": ang,
			"len": burst_radius * randf_range(0.75, 1.06),
			"w": randf_range(8.5, 14.5),
			"curve": randf_range(-0.18, 0.18),
			"ivory": (i % 2 == 0)
		})

func setup_railgun_cannon(from_pos: Vector2, to_pos: Vector2) -> void:
	kind = "railgun_cannon"
	global_position = Vector2.ZERO
	p_start = from_pos
	p_end = to_pos
	var seg := to_pos - from_pos
	dir_vec = seg.normalized() if seg.length() > 1.0 else Vector2.RIGHT
	max_life = 0.52
	life = max_life
	accent_col = Color(0.18, 0.92, 1.0)
	sub_col = Color(0.95, 1.0, 1.0)
	_items.clear()
	var perp := Vector2(-dir_vec.y, dir_vec.x)
	var steps := 22
	for h_i in range(2):
		var pts := PackedVector2Array()
		var sign_h := 1.0 if h_i == 0 else -1.0
		for s in range(steps + 1):
			var frac := float(s) / float(steps)
			var wave := sin(frac * TAU * 3.5) * 14.0 * sign_h * sin(frac * PI)
			pts.append(from_pos.lerp(to_pos, frac) + perp * wave)
		_items.append(pts)

func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	life -= real_dt
	if life <= 0.0:
		queue_free()
		return
	for d in _debris:
		d["pos"] += d["vel"] * real_dt
		d["vel"].y += 620.0 * real_dt
	queue_redraw()

func _draw_diamond(c: Vector2, d: Vector2, half_l: float, half_w: float, col: Color) -> void:
	var p := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([
		c - d * half_l,
		c + p * half_w,
		c + d * half_l,
		c - p * half_w,
	]), col)

func _draw() -> void:
	var t := clampf(life / maxf(0.01, max_life), 0.0, 1.0)
	var inv_t := 1.0 - t

	if kind == "blink_corridor":
		var perp := Vector2(-dir_vec.y, dir_vec.x)
		var mid := p_start.lerp(p_end, 0.5)
		var hw := 22.0 * pow(t, 0.72) + 2.0
		# 巨型洋红+青蓝次元撕裂光廊
		var outer := PackedVector2Array([
			p_start - dir_vec * 8.0,
			p_start.lerp(p_end, 0.25) + perp * (hw * 0.85),
			mid + perp * hw,
			p_start.lerp(p_end, 0.78) + perp * (hw * 0.75),
			p_end + dir_vec * 14.0,
			p_start.lerp(p_end, 0.78) - perp * (hw * 0.75),
			mid - perp * hw,
			p_start.lerp(p_end, 0.25) - perp * (hw * 0.85),
		])
		draw_colored_polygon(outer, Color(sub_col.r, sub_col.g, sub_col.b, t * 0.78))
		var inner_w := hw * 0.45
		var inner := PackedVector2Array([
			p_start,
			mid + perp * inner_w,
			p_end + dir_vec * 10.0,
			mid - perp * inner_w,
		])
		draw_colored_polygon(inner, Color(1.0, 1.0, 1.0, clampf(t * 1.2, 0.0, 1.0)))
		# 2 道跳跃电浆裂弧
		for b_i in range(_items.size()):
			var pts: PackedVector2Array = _items[b_i]
			var bc := accent_col if b_i == 0 else Color(1.0, 0.96, 0.65)
			bc.a = t * 0.92
			draw_polyline(pts, bc, 2.2 * t + 0.8, false)
		# 起止点十字刀锋星芒
		_draw_diamond(p_end, dir_vec, 46.0 * t + 8.0, 4.0 * t + 1.0, Color(1.0, 1.0, 1.0, t))
		_draw_diamond(p_end, perp, 32.0 * t + 6.0, 3.2 * t + 0.8, Color(sub_col.r, sub_col.g, sub_col.b, t))

	elif kind == "hammer_quake":
		# 1. 中心震荡熔岩半穹（前 0.35s 剧烈膨胀）
		if inv_t < 0.45:
			var dp := inv_t / 0.45
			var dr := lerpf(16.0, 96.0, sin(dp * PI * 0.5))
			draw_arc(Vector2.ZERO, dr, PI, TAU, 24, Color(accent_col.r, accent_col.g, accent_col.b, (1.0 - dp) * 0.88), 8.0 * (1.0 - dp) + 2.0, false)
			draw_arc(Vector2.ZERO, dr * 0.72, PI, TAU, 20, Color(sub_col.r, sub_col.g, sub_col.b, (1.0 - dp) * 0.95), 4.0 * (1.0 - dp) + 1.0, false)
		# 2. 地面 330px 沸腾熔岩裂隙（持久灼烧余辉！）
		var crack_w := radius * minf(1.0, inv_t * 5.0)
		draw_line(Vector2(-crack_w, 0.0), Vector2(crack_w, 0.0), Color(accent_col.r, accent_col.g, accent_col.b, t * 0.92), 7.0 * t + 2.0)
		draw_line(Vector2(-crack_w * 0.86, 0.0), Vector2(crack_w * 0.86, 0.0), Color(sub_col.r, sub_col.g, sub_col.b, t), 3.0 * t + 1.0)
		# 3. 8 根递进错峰冲天锯齿岩浆石柱！
		var elapsed := max_life - life
		for pl in _items:
			var age := elapsed - float(pl["delay"])
			if age <= 0.0:
				continue
			var pt := clampf(1.0 - age / (max_life - float(pl["delay"])), 0.0, 1.0)
			var grow := sin(minf(1.0, age / 0.14) * PI * 0.5)
			var bx := float(pl["x"])
			var hw := float(pl["w"]) * 0.5 * (0.35 + 0.65 * pt)
			var hh := float(pl["h"]) * grow
			var tip_x := bx + float(pl["lean"]) * hh
			var poly := PackedVector2Array([
				Vector2(bx - hw * 1.25, 1.0),
				Vector2(bx - hw * 0.5 + float(pl["lean"]) * hh * 0.45, -hh * 0.55),
				Vector2(tip_x, -hh),
				Vector2(bx + hw * 0.5 + float(pl["lean"]) * hh * 0.45, -hh * 0.50),
				Vector2(bx + hw * 1.25, 1.0),
			])
			draw_colored_polygon(poly, Color(accent_col.r, accent_col.g, accent_col.b, pt * 0.92))
			var core := PackedVector2Array([
				Vector2(bx - hw * 0.48, 1.0),
				Vector2(bx + (tip_x - bx) * 0.84, -hh * 0.84),
				Vector2(bx + hw * 0.48, 1.0),
			])
			draw_colored_polygon(core, Color(sub_col.r, sub_col.g, sub_col.b, pt))
		# 4. 飞溅焦黑岩石与炽热熔渣块
		for d in _debris:
			var dp2: Vector2 = d["pos"]
			var sz := maxf(2.0, float(d["sz"]) * t)
			var dc := Color(1.0, 0.92, 0.45, t) if bool(d["hot"]) else Color(0.28, 0.22, 0.22, t)
			draw_rect(Rect2(dp2.round(), Vector2(sz, sz)), dc)

	elif kind == "spear_flurry":
		var perp := Vector2(-dir_vec.y, dir_vec.x)
		var elapsed := max_life - life
		# 9 道高密度幻影枪芒扇阵
		for sp in _items:
			var age := elapsed - float(sp["delay"])
			if age <= 0.0:
				continue
			var lt := clampf(1.0 - age / (max_life - float(sp["delay"])), 0.0, 1.0)
			var d := dir_vec.rotated(float(sp["ang"]))
			var p0 := perp * float(sp["off"]) + d * 8.0
			var p1 := p0 + d * float(sp["len"])
			var mid := p0.lerp(p1, 0.60)
			var hw := (5.8 if bool(sp["gold"]) else 4.2) * lt + 0.6
			var c_out := sub_col if bool(sp["gold"]) else accent_col
			c_out.a = lt * 0.90
			var dp := Vector2(-d.y, d.x)
			draw_colored_polygon(PackedVector2Array([p0, mid + dp * hw, p1, mid - dp * hw]), c_out)
			draw_colored_polygon(PackedVector2Array([p0, mid + dp * (hw * 0.36), p1, mid - dp * (hw * 0.36)]), Color(1.0, 1.0, 1.0, lt))
		# 远端枪尖超级星芒爆闪
		var tip := dir_vec * radius
		_draw_diamond(tip, dir_vec, 52.0 * t + 8.0, 4.5 * t + 1.0, Color(1.0, 1.0, 1.0, t))
		_draw_diamond(tip, perp, 38.0 * t + 6.0, 3.6 * t + 0.8, Color(sub_col.r, sub_col.g, sub_col.b, t))

	elif kind == "bone_nova":
		var grow := sin(minf(1.0, inv_t * 4.2) * PI * 0.5)
		# 16 根弯曲绯红白骨巨牙 360° 刺穿！
		for bk in _items:
			var ang := float(bk["ang"])
			var d := Vector2(cos(ang), sin(ang))
			var p := Vector2(-d.y, d.x)
			var len_now := float(bk["len"]) * grow
			var hw := float(bk["w"]) * 0.5 * (0.3 + 0.7 * t)
			var mid := d * (len_now * 0.52) + p * (float(bk["curve"]) * len_now)
			var tip := d * len_now + p * (float(bk["curve"]) * len_now * 1.4)
			var col_b := sub_col if bool(bk["ivory"]) else accent_col
			col_b.a = clampf(t * 1.15, 0.0, 1.0)
			draw_colored_polygon(PackedVector2Array([
				p * hw,
				mid + p * (hw * 0.55),
				tip,
				mid - p * (hw * 0.55),
				-p * hw,
			]), col_b)
			draw_colored_polygon(PackedVector2Array([
				p * (hw * 0.35),
				tip,
				-p * (hw * 0.35),
			]), Color(1.0, 0.96, 0.94, t * 0.9))
		draw_arc(Vector2.ZERO, radius * grow, 0.0, TAU, 32, Color(0.96, 0.12, 0.28, t * 0.75), 6.0 * t + 1.5, false)

	elif kind == "railgun_cannon":
		var perp := Vector2(-dir_vec.y, dir_vec.x)
		var hw := 18.0 * pow(t, 0.75) + 2.0
		# 超宽青蓝外晕 + 纯白等离子炮芯
		draw_colored_polygon(PackedVector2Array([
			p_start + perp * hw,
			p_end + perp * (hw * 0.85),
			p_end - perp * (hw * 0.85),
			p_start - perp * hw,
		]), Color(accent_col.r, accent_col.g, accent_col.b, t * 0.78))
		var cw := hw * 0.44
		draw_colored_polygon(PackedVector2Array([
			p_start + perp * cw,
			p_end + perp * (cw * 0.82),
			p_end - perp * (cw * 0.82),
			p_start - perp * cw,
		]), Color(1.0, 1.0, 1.0, clampf(t * 1.25, 0.0, 1.0)))
		# 双螺旋高压电弧
		for pts in _items:
			draw_polyline(pts, Color(0.82, 0.98, 1.0, t * 0.95), 2.4 * t + 0.8, false)
		# 炮口星闪 + 终点墙爆星闪
		_draw_diamond(p_start, perp, 36.0 * t + 6.0, 4.5 * t + 1.0, Color(1.0, 1.0, 1.0, t))
		_draw_diamond(p_end, perp, 48.0 * t + 8.0, 5.5 * t + 1.2, Color(accent_col.r, accent_col.g, accent_col.b, t))
		_draw_diamond(p_end, dir_vec, 44.0 * t + 8.0, 4.2 * t + 1.0, Color(1.0, 1.0, 1.0, t))


# ===== U 键大招专属全屏斜切标题闪入层（《武士零》×《死亡细胞》高燃仪式感！） =====
class _UltBannerLayer extends CanvasLayer:
	var title_txt: String = ""
	var sub_txt: String = ""
	var accent: Color = Color(0.25, 0.96, 1.0)
	var life: float = 0.62
	var max_life: float = 0.62
	var _ctrl: Control = null

	func _ready() -> void:
		layer = 12
		process_mode = Node.PROCESS_MODE_ALWAYS
		_ctrl = Control.new()
		_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
		_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ctrl.draw.connect(_on_draw)
		add_child(_ctrl)

	func _process(delta: float) -> void:
		var real_dt := delta / maxf(Engine.time_scale, 0.01)
		life -= real_dt
		if life <= 0.0:
			queue_free()
			return
		if _ctrl:
			_ctrl.queue_redraw()

	func _on_draw() -> void:
		var vp := _ctrl.get_viewport_rect().size
		var t := clampf(life / maxf(0.01, max_life), 0.0, 1.0)
		var inv_t := 1.0 - t
		var enter := minf(1.0, inv_t / 0.14)
		var exit_a := clampf(t / 0.25, 0.0, 1.0)
		var bar_h := 34.0 * sin(enter * PI * 0.5) * exit_a
		var cy := vp.y * 0.22

		# 斜切黑红/黑青高对比条带 + 霓虹边界线
		var slant := 24.0
		var poly := PackedVector2Array([
			Vector2(0.0, cy - bar_h * 0.5),
			Vector2(vp.x, cy - bar_h * 0.5 - slant * 0.35),
			Vector2(vp.x, cy + bar_h * 0.5 - slant * 0.35),
			Vector2(0.0, cy + bar_h * 0.5),
		])
		_ctrl.draw_colored_polygon(poly, Color(0.02, 0.02, 0.05, 0.84 * exit_a))
		_ctrl.draw_line(poly[0], poly[1], Color(accent.r, accent.g, accent.b, 0.95 * exit_a), 2.0)
		_ctrl.draw_line(poly[3], poly[2], Color(accent.r, accent.g, accent.b, 0.95 * exit_a), 2.0)

		var font: Font = SpineUITheme.get_pixel_font()
		if font == null:
			font = ThemeDB.fallback_font
		if font:
			var slide_x := lerpf(-45.0, 0.0, enter)
			var tx := vp.x * 0.5 + slide_x
			SpineUITheme.draw_world_label(_ctrl, font, Vector2(tx + 1.5, cy + 5.5), title_txt, 16, Color(accent.r, accent.g, accent.b, 0.95 * exit_a), true)
			SpineUITheme.draw_world_label(_ctrl, font, Vector2(tx, cy + 4.0), title_txt, 16, Color(1.0, 1.0, 1.0, exit_a), true)
			if sub_txt != "":
				SpineUITheme.draw_world_label(_ctrl, font, Vector2(tx, cy + 16.0), sub_txt, 8, Color(accent.r, accent.g, accent.b, 0.90 * exit_a), true)

static func spawn_ult_banner(world: Node, title_str: String, sub_str: String, accent: Color) -> void:
	if not is_instance_valid(world):
		return
	var b := _UltBannerLayer.new()
	b.title_txt = title_str
	b.sub_txt = sub_str
	b.accent = accent
	world.add_child(b)
