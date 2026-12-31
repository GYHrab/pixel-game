extends Node2D
class_name VfxNode

# =============================================================================
# 《脊城》Dead Cells × Katana ZERO 级锐利像素多边形特效节点 (VfxNode)
# -----------------------------------------------------------------------------
# 彻底淘汰粗糙等宽圆弧与方块残影：
# - slash_arc      : 三层剃刀渐缩月牙多边形（外层色散拖尾 + 霓虹主刃 + 纯白内锋 + 飞散像素火星）
# - blink_line     : 纺锤剃刀穿刺光矛多边形 + 尖端十字星芒 + 逸散像素流光
# - shockwave      : 双层锐利能量扩散环 + 8 枚放射菱形碎晶
# - ground_eruption: 地表撕裂熔岩/骨刺锯齿喷发柱多边形 + 重力抛射碎渣（重锤/地裂技专属！）
# - mach_cone      : 垂直于突刺方向的透视椭圆音爆破风环（长枪/磁轨炮专属！）
# - hit_cross      : 致命命中/暴击不对称十字刀芒星闪
# =============================================================================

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

# 地表喷发参数 (ground_eruption)
var erupt_dir_x: float = 1.0
var erupt_max_w: float = 48.0
var erupt_max_h: float = 52.0
var erupt_spikes: Array = []

# 音爆环 / 命中十字斩芒参数 (mach_cone / hit_cross)
var cone_aim: Vector2 = Vector2.RIGHT
var cone_radius: float = 24.0
var cross_angle: float = 0.0
var cross_radius: float = 26.0

# 飙血 & 地面持久血渍参数 (blood_spray / blood_splat)
var blood_dir: Vector2 = Vector2.RIGHT
var blood_intensity: int = 1
var splat_blobs: Array = []

func setup_afterimage(pos: Vector2, size: Vector2, col: Color, duration: float = 0.16) -> void:
	kind = "afterimage"
	global_position = pos
	rect_size = size
	color = col
	life = duration
	max_life = duration
	z_index = 1

func setup_burst(pos: Vector2, dir: Vector2, col: Color, count: int = 8, duration: float = 0.22, speed_mult: float = 1.0) -> void:
	kind = "burst"
	global_position = pos
	color = col
	life = duration
	max_life = duration
	z_index = 6
	sparks.clear()
	var base_dir := dir.normalized() if dir.length() > 0.01 else Vector2.UP
	for i in range(count):
		var spread := randf_range(-1.18, 1.18)
		var spd := randf_range(75.0, 230.0) * speed_mult
		sparks.append({
			"pos": Vector2.ZERO,
			"vel": base_dir.rotated(spread) * spd,
			"size": randf_range(2.0, 4.4),
			"hot": (i % 3 == 0)
		})

func setup_slash_arc(pos: Vector2, angle: float, radius: float, span: float, width: float, col: Color, flip: float = 1.0, duration: float = 0.14) -> void:
	kind = "slash_arc"
	global_position = pos
	arc_angle = angle
	arc_radius = radius
	arc_span = span
	arc_width = width
	color = col
	arc_flip = 1.0 if flip >= 0.0 else -1.0
	life = duration
	max_life = duration
	z_index = 6
	sparks.clear()
	for i in range(6):
		var a := angle + randf_range(-span * 0.75, span * 0.95) * arc_flip
		var dir := Vector2(cos(a), sin(a))
		var tang := Vector2(-dir.y, dir.x) * arc_flip
		sparks.append({
			"pos": dir * (radius + randf_range(-width * 0.25, width * 0.45)),
			"vel": (dir * randf_range(35.0, 95.0) + tang * randf_range(40.0, 110.0)),
			"size": randf_range(1.6, 3.0),
			"hot": (i % 2 == 0)
		})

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
	sparks.clear()
	var seg := to_pos - from_pos
	var dir := seg.normalized() if seg.length() > 0.1 else Vector2.RIGHT
	var perp := Vector2(-dir.y, dir.x)
	for i in range(7):
		var frac := randf_range(0.15, 0.98)
		sparks.append({
			"pos": from_pos.lerp(to_pos, frac) + perp * randf_range(-4.0, 4.0),
			"vel": dir * randf_range(30.0, 95.0) + perp * randf_range(-48.0, 48.0),
			"size": randf_range(1.6, 3.0),
			"hot": (i % 2 == 0)
		})

func setup_ground_eruption(pos: Vector2, dir_x: float, max_w: float, max_h: float, col: Color, duration: float = 0.28) -> void:
	kind = "ground_eruption"
	global_position = pos
	erupt_dir_x = 1.0 if dir_x >= 0.0 else -1.0
	erupt_max_w = max_w
	erupt_max_h = max_h
	color = col
	life = duration
	max_life = duration
	z_index = 5
	erupt_spikes.clear()
	var count := 5
	for i in range(count):
		var frac := (float(i) / float(count - 1)) * 2.0 - 1.0
		var lean := frac * 0.24 + erupt_dir_x * 0.16
		var h_scale := (1.0 - absf(frac) * 0.36) * randf_range(0.82, 1.12)
		erupt_spikes.append({
			"x": frac * max_w * 0.45,
			"w": randf_range(6.5, 11.5) * (1.1 - absf(frac) * 0.25),
			"h": max_h * h_scale,
			"lean": lean
		})
	sparks.clear()
	for j in range(9):
		sparks.append({
			"pos": Vector2(randf_range(-max_w * 0.4, max_w * 0.4), -2.0),
			"vel": Vector2(randf_range(-95.0, 95.0) + erupt_dir_x * 45.0, randf_range(-210.0, -95.0)),
			"size": randf_range(2.2, 4.2),
			"hot": (j % 2 == 0)
		})

func setup_mach_cone(pos: Vector2, aim: Vector2, radius: float, col: Color, duration: float = 0.20) -> void:
	kind = "mach_cone"
	global_position = pos
	cone_aim = aim.normalized() if aim.length() > 0.01 else Vector2.RIGHT
	cone_radius = radius
	color = col
	life = duration
	max_life = duration
	z_index = 7

func setup_hit_cross(pos: Vector2, angle: float, radius: float, col: Color, duration: float = 0.16) -> void:
	kind = "hit_cross"
	global_position = pos
	cross_angle = angle
	cross_radius = radius
	color = col
	life = duration
	max_life = duration
	z_index = 9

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

func setup_blood_spray(pos: Vector2, hit_dir: Vector2, intensity: int = 1, is_kill: bool = false) -> void:
	kind = "blood_spray"
	global_position = pos
	blood_dir = hit_dir.normalized() if hit_dir.length() > 0.01 else Vector2.RIGHT
	blood_intensity = clampi(intensity, 1, 3)
	max_life = 0.46 if is_kill else (0.34 if intensity >= 2 else 0.26)
	life = max_life
	z_index = 8
	sparks.clear()
	var count := 28 if is_kill else (18 if intensity >= 2 else 11)
	for i in range(count):
		# 前 75% 紧贴受击穿出方向高速喷射（血箭！），后 25% 向四周溅射碎肉块
		var spread := randf_range(-0.42, 0.42) if i < int(count * 0.75) else randf_range(-PI, PI)
		var spd := randf_range(120.0, 340.0) * (1.25 if is_kill else (1.05 if intensity >= 2 else 0.85))
		var col_pick := Color(0.92, 0.06, 0.14, 1.0) if (i % 3 != 0) else Color(0.52, 0.02, 0.08, 1.0)
		sparks.append({
			"pos": Vector2(randf_range(-3.0, 3.0), randf_range(-5.0, 5.0)),
			"vel": blood_dir.rotated(spread) * spd + Vector2(0.0, randf_range(-85.0, -20.0)),
			"size": randf_range(2.0, 4.8 if is_kill else 3.8),
			"col": col_pick,
			"chunk": (i % 4 == 0)
		})

func setup_blood_splat(pos: Vector2, width_px: float, is_wall: bool = false, duration: float = 6.5) -> void:
	kind = "blood_splat"
	global_position = pos
	max_life = duration
	life = duration
	z_index = -2
	splat_blobs.clear()
	var n := randi_range(4, 7)
	for i in range(n):
		var spread := randf_range(-width_px * 0.5, width_px * 0.5)
		var bw := randf_range(2.0, 6.5)
		var bh := randf_range(1.5, 3.5)
		splat_blobs.append({
			"pos": Vector2(0.0, spread) if is_wall else Vector2(spread, 0.0),
			"sz": Vector2(bh, bw) if is_wall else Vector2(bw, bh),
			"dark": (i % 2 == 0)
		})

func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		if pooled:
			JuiceManager.recycle_vfx(self)
		else:
			queue_free()
		return
	if kind == "burst" or kind == "ground_eruption":
		for s in sparks:
			s["pos"] += s["vel"] * delta
			s["vel"] *= 0.88
			s["vel"].y += 320.0 * delta
	elif kind == "blood_spray":
		for s in sparks:
			s["pos"] += s["vel"] * delta
			s["vel"] *= 0.91
			s["vel"].y += 540.0 * delta
	elif kind == "slash_arc" or kind == "blink_line":
		for s in sparks:
			s["pos"] += s["vel"] * delta
			s["vel"] *= 0.86
	elif kind == "text":
		global_position += float_vel * delta
		float_vel.y += 170.0 * delta
	queue_redraw()

func _build_crescent_poly(a_tail: float, a_head: float, r_base: float, max_w: float, outer_bias: float) -> PackedVector2Array:
	var steps: int = 18
	var outer_pts := PackedVector2Array()
	var inner_pts := PackedVector2Array()
	for i in range(steps + 1):
		var frac: float = float(i) / float(steps)
		var taper: float = sin(pow(frac, 0.60) * PI)
		var w: float = max_w * taper
		var ang: float = lerpf(a_tail, a_head, frac)
		var dir := Vector2(cos(ang), sin(ang))
		outer_pts.append(dir * (r_base + w * outer_bias))
		inner_pts.append(dir * (r_base - w * (1.0 - outer_bias)))
	var poly := PackedVector2Array()
	for p in outer_pts:
		poly.append(p)
	for j in range(inner_pts.size() - 1, -1, -1):
		poly.append(inner_pts[j])
	return poly

func _draw_star_blade(center: Vector2, dir: Vector2, half_len: float, half_w: float, col: Color) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var poly := PackedVector2Array([
		center - dir * half_len,
		center + perp * half_w,
		center + dir * half_len,
		center - perp * half_w,
	])
	draw_colored_polygon(poly, col)

func _draw() -> void:
	var t: float = clampf(life / maxf(0.001, max_life), 0.0, 1.0)
	var inv_t: float = 1.0 - t

	if kind == "afterimage":
		# 非玩家兜底流线型剪影（玩家本体已由 JuiceManager 路由至 Hero000Sprite2D 真实像素残影！）
		var c := color
		c.a = t * 0.55
		var hw := rect_size.x * 0.45
		var hh := rect_size.y * 0.5
		var sil := PackedVector2Array([
			Vector2(0.0, -hh),
			Vector2(hw, -hh * 0.45),
			Vector2(hw * 0.78, hh),
			Vector2(-hw * 0.78, hh),
			Vector2(-hw, -hh * 0.45),
		])
		draw_colored_polygon(sil, c)

	elif kind == "burst":
		for s in sparks:
			var vel: Vector2 = s["vel"]
			var pos: Vector2 = s["pos"]
			var sz: float = maxf(1.0, float(s["size"]) * t)
			var c := Color(1.0, 0.98, 0.90, t) if (bool(s["hot"]) and t > 0.55) else Color(color.r, color.g, color.b, t)
			if vel.length_squared() > 900.0:
				var d := vel.normalized()
				_draw_star_blade(pos, d, sz * 1.65, sz * 0.52, c)
			else:
				draw_rect(Rect2((pos - Vector2(sz, sz) * 0.5).round(), Vector2(sz, sz)), c)

	elif kind == "slash_arc":
		# 三层剃刀渐缩月牙多边形：尾端随时间疾速收束，前端保持锐利刀尖！
		var tail_a: float = arc_angle - arc_span * arc_flip * (1.0 - inv_t * 0.62)
		var head_a: float = arc_angle + arc_span * arc_flip * (0.92 + inv_t * 0.14)
		var w_now: float = arc_width * (0.35 + 0.75 * pow(t, 0.75))

		var wake_col := color.darkened(0.32)
		wake_col.a = t * 0.76
		draw_colored_polygon(_build_crescent_poly(tail_a, head_a, arc_radius, w_now * 1.18, 0.46), wake_col)

		var main_col := color
		main_col.a = clampf(t * 1.05, 0.0, 1.0)
		var mid_tail := lerpf(tail_a, head_a, 0.14)
		draw_colored_polygon(_build_crescent_poly(mid_tail, head_a, arc_radius + w_now * 0.08, w_now * 0.76, 0.54), main_col)

		var hot_col := Color(1.0, 1.0, 1.0, clampf(t * 1.15, 0.0, 1.0))
		var core_tail := lerpf(tail_a, head_a, 0.34)
		draw_colored_polygon(_build_crescent_poly(core_tail, head_a, arc_radius + w_now * 0.22, maxf(1.8, w_now * 0.34), 0.62), hot_col)

		# 脱离刀锋飞散的像素火星流
		for s in sparks:
			var sp: Vector2 = s["pos"]
			var sc := hot_col if bool(s["hot"]) else main_col
			var ssz: float = maxf(1.0, float(s["size"]) * t)
			draw_rect(Rect2(sp.round(), Vector2(ssz + 1.0, ssz)), sc)

	elif kind == "shockwave":
		var ease_out: float = 1.0 - pow(t, 2.2)
		var r: float = lerpf(5.0, ring_max_radius, ease_out)
		var c := color
		c.a = t * 0.88
		var w := maxf(1.2, ring_width * t)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, c, w, false)
		var inner_c := Color(1.0, 1.0, 1.0, t * 0.72)
		draw_arc(Vector2.ZERO, r * 0.84, 0.0, TAU, 24, inner_c, maxf(1.0, w * 0.42), false)
		# 8 枚放射像素菱形碎晶
		for i in range(8):
			var ang := float(i) * (TAU / 8.0) + ease_out * 0.25
			var d := Vector2(cos(ang), sin(ang))
			_draw_star_blade(d * (r + 2.0), d, 3.5 * t + 1.0, 1.2 * t + 0.5, inner_c if i % 2 == 0 else c)

	elif kind == "blink_line":
		var seg := line_end - line_start
		var seg_len := seg.length()
		if seg_len > 1.0:
			var dir := seg / seg_len
			var perp := Vector2(-dir.y, dir.x)
			var hw: float = (6.8 * pow(t, 0.8) + 0.8)
			var p1 := line_start.lerp(line_end, 0.22)
			var mid := line_start.lerp(line_end, 0.62)
			var p2 := line_start.lerp(line_end, 0.88)

			var outer_c := color
			outer_c.a = clampf(t * 1.05, 0.0, 1.0)
			var outer_poly := PackedVector2Array([
				line_start,
				p1 + perp * (hw * 0.55),
				mid + perp * hw,
				p2 + perp * (hw * 0.72),
				line_end + dir * 4.0,
				p2 - perp * (hw * 0.72),
				mid - perp * hw,
				p1 - perp * (hw * 0.55),
			])
			draw_colored_polygon(outer_poly, outer_c)

			var cw := maxf(0.9, hw * 0.38)
			var core_c := Color(1.0, 1.0, 1.0, clampf(t * 1.15, 0.0, 1.0))
			var core_poly := PackedVector2Array([
				line_start.lerp(line_end, 0.06),
				mid + perp * cw,
				line_end + dir * 2.0,
				mid - perp * cw,
			])
			draw_colored_polygon(core_poly, core_c)

			# 枪尖/落点锐利十字星芒
			var star_r := 11.0 * t + 3.0
			_draw_star_blade(line_end, dir, star_r * 1.25, 1.6 * t + 0.6, core_c)
			_draw_star_blade(line_end, perp, star_r * 0.78, 1.4 * t + 0.5, outer_c)

		for s in sparks:
			var sp: Vector2 = s["pos"]
			var sc := Color(1.0, 1.0, 1.0, t) if bool(s["hot"]) else Color(color.r, color.g, color.b, t * 0.9)
			draw_rect(Rect2(sp.round(), Vector2(2.0, 2.0)), sc)

	elif kind == "ground_eruption":
		var grow: float = sin(minf(1.0, inv_t * 3.4) * PI * 0.5)
		var base_c := color
		base_c.a = clampf(t * 1.1, 0.0, 1.0)
		var hot_c := Color(1.0, 0.97, 0.78, clampf(t * 1.15, 0.0, 1.0))

		# 地表灼热裂隙底光
		var gw := erupt_max_w * (0.55 + 0.45 * grow)
		draw_line(Vector2(-gw * 0.55, 0.0), Vector2(gw * 0.55, 0.0), base_c, 4.0 * t + 1.5)
		draw_line(Vector2(-gw * 0.40, 0.0), Vector2(gw * 0.40, 0.0), hot_c, 2.0 * t + 0.8)

		# 5 根不对称锯齿冲天熔岩/能量尖刺多边形
		for sk in erupt_spikes:
			var bx: float = float(sk["x"])
			var hw: float = float(sk["w"]) * 0.5 * (0.35 + 0.65 * t)
			var hh: float = float(sk["h"]) * grow
			var tip_x: float = bx + float(sk["lean"]) * hh
			var outer_sp := PackedVector2Array([
				Vector2(bx - hw * 1.2, 1.0),
				Vector2(bx - hw * 0.55 + float(sk["lean"]) * hh * 0.45, -hh * 0.55),
				Vector2(tip_x, -hh),
				Vector2(bx + hw * 0.55 + float(sk["lean"]) * hh * 0.45, -hh * 0.50),
				Vector2(bx + hw * 1.2, 1.0),
			])
			draw_colored_polygon(outer_sp, base_c)
			var inner_sp := PackedVector2Array([
				Vector2(bx - hw * 0.48, 1.0),
				Vector2(bx + (tip_x - bx) * 0.82, -hh * 0.82),
				Vector2(bx + hw * 0.48, 1.0),
			])
			draw_colored_polygon(inner_sp, hot_c)

		# 重力飞溅熔渣像素块
		for s in sparks:
			var sp: Vector2 = s["pos"]
			var ssz: float = maxf(1.5, float(s["size"]) * t)
			draw_rect(Rect2(sp.round(), Vector2(ssz, ssz)), hot_c if bool(s["hot"]) else base_c)

	elif kind == "mach_cone":
		var ease_out: float = 1.0 - pow(t, 2.0)
		var r: float = lerpf(4.0, cone_radius, ease_out)
		var ang: float = cone_aim.angle()
		var drift := -cone_aim * (ease_out * 10.0)
		draw_set_transform(drift, ang, Vector2(0.34, 1.0))
		var c := color
		c.a = t * 0.92
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, c, maxf(1.4, 4.2 * t), false)
		draw_arc(Vector2(2.0, 0.0), r * 0.86, -PI * 0.55, PI * 0.55, 14, Color(1.0, 1.0, 1.0, t), maxf(1.0, 2.4 * t), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	elif kind == "hit_cross":
		var scale_k: float = sin(minf(1.0, inv_t * 3.8) * PI * 0.5)
		var r1: float = cross_radius * (0.45 + 0.55 * scale_k)
		var r2: float = r1 * 0.68
		var d1 := Vector2(cos(cross_angle), sin(cross_angle))
		var d2 := Vector2(cos(cross_angle + 1.18), sin(cross_angle + 1.18))
		var outer_c := Color(color.r, color.g, color.b, t * 0.95)
		var core_c := Color(1.0, 1.0, 1.0, clampf(t * 1.15, 0.0, 1.0))
		_draw_star_blade(Vector2.ZERO, d1, r1, 3.4 * t + 0.8, outer_c)
		_draw_star_blade(Vector2.ZERO, d2, r2, 2.6 * t + 0.6, outer_c)
		_draw_star_blade(Vector2.ZERO, d1, r1 * 0.78, 1.5 * t + 0.4, core_c)
		_draw_star_blade(Vector2.ZERO, d2, r2 * 0.75, 1.2 * t + 0.4, core_c)

	elif kind == "blood_spray":
		# 命中瞬间 2 帧纯白爆闪圆核 + 穿肉裂口线（确立强烈命中接触点！）
		if inv_t < 0.22:
			var flash_t := 1.0 - (inv_t / 0.22)
			var r_fl := (7.5 + float(blood_intensity) * 3.2) * flash_t
			draw_circle(Vector2.ZERO, r_fl, Color(1.0, 1.0, 1.0, flash_t * 0.95))
			_draw_star_blade(Vector2.ZERO, blood_dir, r_fl * 2.4, 2.2 * flash_t + 0.6, Color(1.0, 0.96, 0.86, flash_t))
		# 高速飙血血箭与暗红碎肉块
		for s in sparks:
			var pos: Vector2 = s["pos"]
			var vel: Vector2 = s["vel"]
			var c: Color = s["col"]
			c.a = clampf(t * 1.45, 0.0, 1.0)
			var sz: float = maxf(1.2, float(s["size"]) * (0.45 + 0.55 * t))
			if not bool(s["chunk"]) and vel.length_squared() > 2500.0:
				var d := vel.normalized()
				_draw_star_blade(pos, d, sz * 1.9, sz * 0.48, c)
			else:
				draw_rect(Rect2((pos - Vector2(sz, sz) * 0.5).round(), Vector2(sz, sz)), c)

	elif kind == "blood_splat":
		var a := clampf(t * 3.0, 0.0, 0.86)
		for b in splat_blobs:
			var col_b := Color(0.42, 0.02, 0.07, a) if bool(b["dark"]) else Color(0.72, 0.05, 0.12, a)
			var p: Vector2 = b["pos"]
			var sz: Vector2 = b["sz"]
			draw_rect(Rect2((p - sz * 0.5).round(), sz.round()), col_b)

	elif kind == "text":
		var font: Font = SpineUITheme.get_pixel_font()
		if font == null:
			font = ThemeDB.fallback_font
		if font:
			var c := color
			c.a = clampf(t * 1.4, 0.0, 1.0)
			SpineUITheme.draw_world_label(self, font, Vector2(1.0, 1.0), float_text, float_size, Color(0.0, 0.0, 0.0, c.a * 0.82), true)
			SpineUITheme.draw_world_label(self, font, Vector2.ZERO, float_text, float_size, c, true)
