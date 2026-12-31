extends Node2D

# 《脊城》（SPINE CITY）— 角色专属开场分镜过场动画
# 架构按角色 ID 分发（000号已实装 3 镜电影感剪影演出；2号清算员 / 3号黑拳手接口已预留）。
# 流程：选人终端 -> 本分镜动画（怎么醒来 -> 怎么杀出来 -> 抵达安全屋） -> 安全屋「老扳手」

var _t: float = 0.0
var _total_duration: float = 8.4
var _sfx_flags: Dictionary = {}
var _shards: Array = []   # 镜头 2 破门飞溅钢片粒子
var _shake: float = 0.0

func _ready() -> void:
	Engine.time_scale = 1.0
	_init_shards()
	queue_redraw()

func _init_shards() -> void:
	_shards.clear()
	for i in range(18):
		var ang = randf_range(-0.85, 0.85)
		var spd = randf_range(120.0, 340.0)
		_shards.append({
			"vel": Vector2(cos(ang) * spd, sin(ang) * spd - 40.0),
			"size": Vector2(randf_range(4, 12), randf_range(3, 7)),
			"rot": randf_range(0.0, TAU),
			"rspd": randf_range(-9.0, 9.0),
			"col": Color(0.55, 0.62, 0.72) if i % 3 != 0 else Color(1.0, 0.35, 0.42)
		})

func _trigger_sfx_once(key: String, fn: Callable) -> void:
	if not _sfx_flags.has(key):
		_sfx_flags[key] = true
		fn.call()

func _process(delta: float) -> void:
	_t += delta
	_shake = max(0.0, _shake - delta * 18.0)

	# 音效与震屏时间轴（000号）
	if _t >= 0.25:
		_trigger_sfx_once("alarm", func(): JuiceManager.play_charge_ready_sfx(1))
	if _t >= 1.45:
		_trigger_sfx_once("snap_iv", func():
			JuiceManager.play_parry_sfx(false)
			_shake = 4.5
		)
	if _t >= 3.55:
		_trigger_sfx_once("slash_door", func():
			JuiceManager.play_door_break_sfx()
			JuiceManager.play_hit_sfx(3, false)
			_shake = 9.0
		)
	if _t >= 6.45:
		_trigger_sfx_once("arrive_door", func():
			JuiceManager.play_swing_sfx(1)
		)

	var skip = _t >= 0.45 and (
		Input.is_action_just_pressed("jump")
		or Input.is_action_just_pressed("interact")
		or Input.is_action_just_pressed("attack")
		or Input.is_action_just_pressed("ui_accept")
	)
	if _t >= _total_duration or skip:
		RunState.intro_played = true
		SaveManager.intro_played = true
		SaveManager.save_current()
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://scenes/Safehouse.tscn")
		return

	queue_redraw()

func _draw() -> void:
	var vp = get_viewport_rect().size
	var w = vp.x
	var h = vp.y
	var font = ThemeDB.fallback_font
	var offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake)) if _shake > 0.1 else Vector2.ZERO

	# 底黑
	draw_rect(Rect2(0, 0, w, h), Color(0.015, 0.018, 0.026, 1.0))

	# 按时间切 3 个电影分镜
	var caption = ""
	if _t < 2.8:
		_draw_shot1_awakening(w, h, _t, offset, font)
		caption = "赤巢最底端 · 废弃 B-000 重度隔离病房"
	elif _t < 5.6:
		_draw_shot2_breakout(w, h, _t - 2.8, offset, font)
		caption = "门禁瘫痪的瞬间，他凭着刻在骨子里的本能劈开钢门"
	else:
		_draw_shot3_arrive_safehouse(w, h, _t - 5.6, offset, font)
		caption = "顺着赤巢底层唯一的暖光，他踉跄推开了「老扳手」的铁门……"

	# 极细 CRT 扫描线
	for y in range(36, int(h) - 36, 4):
		draw_line(Vector2(0, y), Vector2(w, y), Color(0, 0, 0, 0.16), 1.0)

	# 电影上下黑边（Letterbox）
	draw_rect(Rect2(0, 0, w, 38), Color(0.01, 0.01, 0.015, 1.0))
	draw_rect(Rect2(0, h - 42, w, 42), Color(0.01, 0.01, 0.015, 1.0))
	draw_line(Vector2(0, 38), Vector2(w, 38), Color(0.22, 0.26, 0.34, 0.5), 1.0)
	draw_line(Vector2(0, h - 42), Vector2(w, h - 42), Color(0.22, 0.26, 0.34, 0.5), 1.0)

	# 镜头切场瞬黑闪
	for cut_t in [2.8, 5.6]:
		var d = abs(_t - cut_t)
		if d < 0.18:
			draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 1.0 - d / 0.18))

	# 结尾平滑淡黑进入安全屋
	if _t > _total_duration - 0.7:
		var fade = clamp((_t - (_total_duration - 0.7)) / 0.7, 0.0, 1.0)
		draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, fade))

	if font:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(0.5, 0.5))
		draw_string(font, Vector2(48, h * 2.0 - 34), caption, HORIZONTAL_ALIGNMENT_LEFT, w * 2.0 - 280, 20, SpineUITheme.TEXT_PRIMARY)
		var kw = SpineUITheme.draw_keycap(self, font, Vector2(w * 2.0 - 188, h * 2.0 - 54), "SPACE", SpineUITheme.TEXT_SECONDARY, 13, false)
		draw_string(font, Vector2(w * 2.0 - 178 + kw, h * 2.0 - 36), "跳过", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, SpineUITheme.TEXT_MUTED)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 底部极细时间进度条
	var prog = clamp(_t / _total_duration, 0.0, 1.0)
	draw_rect(Rect2(0, h - 2, w * prog, 2), Color(0.95, 0.24, 0.36, 0.85))

# ===== 镜头 1：B-000 隔离病房惊醒 + 掰断输液架 =====
func _draw_shot1_awakening(w: float, h: float, lt: float, off: Vector2, font: Font) -> void:
	var alarm = 0.25 + 0.75 * (0.5 + 0.5 * sin(lt * 10.5))
	# 病房暗壁 + 闪烁红警灯光锥
	draw_rect(Rect2(0, 38, w, h - 80), Color(0.045, 0.055, 0.068))
	var cone = PackedVector2Array([
		Vector2(w * 0.5 - 24, 42) + off,
		Vector2(w * 0.5 + 24, 42) + off,
		Vector2(w * 0.5 + 155, h - 42) + off,
		Vector2(w * 0.5 - 155, h - 42) + off
	])
	draw_colored_polygon(cone, Color(0.95, 0.14, 0.22, 0.14 * alarm))
	draw_rect(Rect2(w * 0.5 - 20 + off.x, 40 + off.y, 40, 5), Color(1.0, 0.18, 0.24, 0.65 + 0.35 * alarm))

	# 地面与墙面编号
	var floor_y = h - 76.0
	draw_line(Vector2(0, floor_y) + off, Vector2(w, floor_y) + off, Color(0.26, 0.30, 0.36), 2.0)
	if font:
		draw_string(font, Vector2(54 + off.x, 125 + off.y), "B-000", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.55, 0.22, 0.26, 0.32))

	# 心电监护仪绿线 -> 骤停 -> 剧烈飙升
	var mon = Rect2(140 + off.x, 150 + off.y, 82, 40)
	draw_rect(mon, Color(0.02, 0.06, 0.05))
	draw_rect(mon, Color(0.25, 0.45, 0.40), false, 1.2)
	var ecg_pts = PackedVector2Array()
	for i in range(18):
		var px = mon.position.x + 4.0 + float(i) * 4.2
		var py = mon.position.y + 22.0
		if lt > 1.35 and i in [5, 11, 14]:
			py -= 13.0 * sin(lt * 24.0 + float(i))
		ecg_pts.append(Vector2(px, py))
	draw_polyline(ecg_pts, Color(0.25, 0.95, 0.55) if lt < 1.35 else Color(1.0, 0.25, 0.32), 1.4)

	# 铁病床剪影
	var bed_x = w * 0.5 - 64.0 + off.x
	var bed_y = floor_y - 24.0 + off.y
	draw_rect(Rect2(bed_x, bed_y, 128, 10), Color(0.22, 0.26, 0.30))
	draw_rect(Rect2(bed_x + 6, bed_y + 10, 6, 14), Color(0.18, 0.20, 0.24))
	draw_rect(Rect2(bed_x + 116, bed_y + 10, 6, 14), Color(0.18, 0.20, 0.24))

	# 输液架（1.45s 被徒手掰断！）
	var iv_x = bed_x + 142.0
	var iv_snapped = lt >= 1.45
	if not iv_snapped:
		draw_line(Vector2(iv_x, floor_y + off.y), Vector2(iv_x, floor_y - 96.0 + off.y), Color(0.68, 0.76, 0.84), 2.5)
		draw_rect(Rect2(iv_x - 8, floor_y - 92.0 + off.y, 10, 16), Color(0.35, 0.85, 0.95, 0.55))
	else:
		# 底座歪倒，上半截已被 000 号抓在手里成了断刃！
		draw_line(Vector2(iv_x, floor_y + off.y), Vector2(iv_x + 16, floor_y - 36.0 + off.y), Color(0.45, 0.52, 0.60), 2.5)
		if lt < 1.72:
			var spark_a = 1.0 - (lt - 1.45) / 0.27
			draw_circle(Vector2(iv_x + 12, floor_y - 38.0 + off.y), 14.0 * spark_a, Color(1.0, 0.95, 0.75, spark_a))

	# 000 号身影：0..1.1s 躺平 -> 1.1..1.45s 猛坐起 -> 1.45s 后持断刃站起！
	if lt < 1.15:
		draw_rect(Rect2(bed_x + 16, bed_y - 9, 86, 9), Color(0.70, 0.80, 0.88))
		draw_circle(Vector2(bed_x + 22, bed_y - 9), 7.5, Color(0.10, 0.12, 0.16))
	elif lt < 1.45:
		var rise = clamp((lt - 1.15) / 0.30, 0.0, 1.0)
		var tx = bed_x + 48.0
		var ty = bed_y - 8.0 - rise * 26.0
		draw_rect(Rect2(tx - 8, ty, 16, 26), Color(0.72, 0.82, 0.90))
		draw_circle(Vector2(tx, ty - 8), 8.0, Color(0.10, 0.12, 0.16))
	else:
		var px = bed_x + 92.0 + clamp((lt - 1.45) * 32.0, 0.0, 32.0)
		var py = floor_y - 38.0 + off.y
		draw_rect(Rect2(px - 8, py, 16, 26), Color(0.75, 0.85, 0.92))
		# 病号服蓝白竖条纹
		draw_line(Vector2(px - 3, py), Vector2(px - 3, py + 26), Color(0.28, 0.48, 0.74), 2.0)
		draw_line(Vector2(px + 3, py), Vector2(px + 3, py + 26), Color(0.28, 0.48, 0.74), 2.0)
		draw_circle(Vector2(px, py - 9), 8.0, Color(0.10, 0.12, 0.16))
		# 沾红光的断刃冷锋
		draw_line(Vector2(px + 8, py + 12), Vector2(px + 38, py + 20), Color(0.92, 0.98, 1.0), 2.6)

	# 剧本原版红字终端警告（2x 高清采样）
	if font and lt > 0.25:
		var txt = "[警告：B-000 镇静剂输液中断]"
		var shown = txt.substr(0, int(clamp((lt - 0.25) / 0.85, 0.0, 1.0) * float(txt.length())))
		SpineUITheme.draw_world_label(self, font, Vector2(w * 0.5, 74 + off.y), shown, 13, Color(1.0, 0.22, 0.30, 0.96), true)

# ===== 镜头 2：一刀劈穿厚重隔离钢门，冲入暗道 =====
func _draw_shot2_breakout(w: float, h: float, lt: float, off: Vector2, font: Font) -> void:
	var floor_y = h - 76.0
	draw_rect(Rect2(0, 38, w, h - 80), Color(0.038, 0.042, 0.062))
	draw_line(Vector2(0, floor_y) + off, Vector2(w, floor_y) + off, Color(0.28, 0.32, 0.40), 2.0)

	# 背景警报红条
	var pulse = 0.4 + 0.6 * (0.5 + 0.5 * sin(lt * 14.0))
	draw_rect(Rect2(0, 82 + off.y, w, 10), Color(0.95, 0.15, 0.25, 0.14 * pulse))

	var door_x = w * 0.58 + off.x
	var broken = lt >= 0.75

	if not broken:
		# 封死百年的厚重钢门
		draw_rect(Rect2(door_x - 14, floor_y - 122 + off.y, 28, 122), Color(0.18, 0.22, 0.28))
		draw_rect(Rect2(door_x - 14, floor_y - 122 + off.y, 28, 122), Color(0.95, 0.28, 0.35), false, 2.0)
		if font:
			draw_string(font, Vector2(door_x - 42, floor_y - 130 + off.y), "隔离封锁 · B-000", HORIZONTAL_ALIGNMENT_CENTER, 84, 8, Color(1.0, 0.30, 0.38, pulse))
	else:
		# 门已被劈开，只剩门框 + 飞散碎钢片！
		var bt = lt - 0.75
		draw_rect(Rect2(door_x - 14, floor_y - 122 + off.y, 28, 18), Color(0.18, 0.22, 0.28))
		for s in _shards:
			var sp = Vector2(door_x, floor_y - 58 + off.y) + s["vel"] * bt + Vector2(0, 260.0 * bt * bt)
			if sp.y < floor_y + 10:
				draw_rect(Rect2(sp, s["size"]), s["col"])

	# 000 号冲刺拔刀轨迹
	var px = lerpf(110.0, door_x - 36.0, clamp(lt / 0.72, 0.0, 1.0)) if not broken else lerpf(door_x + 28.0, w + 40.0, clamp((lt - 0.85) / 1.45, 0.0, 1.0))
	var py = floor_y - 38.0 + off.y
	# 高速残影
	for i in range(4):
		var gx = px - float(i + 1) * 18.0
		draw_rect(Rect2(gx - 7, py + 4, 14, 24), Color(0.28, 0.92, 1.0, 0.22 - float(i) * 0.05))
	# 主体前倾冲刺姿态
	draw_rect(Rect2(px - 8, py + 4, 16, 24), Color(0.75, 0.85, 0.92))
	draw_circle(Vector2(px + 3, py - 5), 7.5, Color(0.10, 0.12, 0.16))
	draw_line(Vector2(px + 6, py + 12), Vector2(px + 34, py + 4), Color(0.95, 1.0, 1.0), 2.5)

	# 0.75s 劈门冲击帧 + 巨型青白斜斩光！
	if lt >= 0.75 and lt < 1.05:
		var sa = 1.0 - (lt - 0.75) / 0.30
		if lt < 0.82:
			draw_rect(Rect2(0, 38, w, h - 80), Color(1.0, 1.0, 1.0, 0.45))
		draw_line(Vector2(door_x - 130, floor_y - 10 + off.y), Vector2(door_x + 150, floor_y - 118 + off.y), Color(0.32, 0.98, 1.0, sa), 10.0 * sa)
		draw_line(Vector2(door_x - 130, floor_y - 10 + off.y), Vector2(door_x + 150, floor_y - 118 + off.y), Color(1.0, 1.0, 1.0, sa), 4.0 * sa)

# ===== 镜头 3：雨夜赤巢暗道 -> 抵达温暖微光的安全屋「老扳手」门口 =====
func _draw_shot3_arrive_safehouse(w: float, h: float, lt: float, _off: Vector2, font: Font) -> void:
	var floor_y = h - 76.0
	draw_rect(Rect2(0, 38, w, h - 80), Color(0.028, 0.032, 0.048))

	# 远景赤巢管道剪影 + 斜雨
	for x in range(40, int(w) - 160, 88):
		draw_rect(Rect2(x, 38, 14, h - 114), Color(0.045, 0.052, 0.072))
	var rain_off = fmod(lt * 220.0, 220.0)
	for i in range(26):
		var rx = fmod(float(i) * 41.0 + rain_off * 0.2, w)
		var ry = 38.0 + fmod(float(i) * 29.0 + rain_off, h - 114.0)
		draw_line(Vector2(rx, ry), Vector2(rx - 4, ry + 13), Color(0.45, 0.72, 0.92, 0.25), 1.0)

	# 右侧安全屋铁门 + 暖黄灯光溢出地面
	var door_x = w * 0.74
	var open_amt = clamp((lt - 1.55) / 0.55, 0.0, 1.0)
	draw_circle(Vector2(door_x, floor_y - 46), 95.0 + open_amt * 55.0, Color(1.0, 0.68, 0.28, 0.09 + open_amt * 0.10))
	draw_rect(Rect2(door_x - 22, floor_y - 92, 44, 92), Color(0.16, 0.13, 0.12))
	draw_rect(Rect2(door_x - 22, floor_y - 92, 44, 92), Color(1.0, 0.74, 0.30, 0.7), false, 1.8)
	# 门缝透出的暖光
	var slit_w = 4.0 + open_amt * 34.0
	draw_rect(Rect2(door_x - slit_w * 0.5, floor_y - 88, slit_w, 86), Color(1.0, 0.78, 0.38, 0.65 + open_amt * 0.30))
	if font:
		draw_string(font, Vector2(door_x - 42, floor_y - 102), "老扳手 · 安全屋", HORIZONTAL_ALIGNMENT_CENTER, 84, 9, Color(1.0, 0.80, 0.38, 0.9))

	# 地面水洼倒影
	draw_line(Vector2(0, floor_y), Vector2(w, floor_y), Color(0.28, 0.34, 0.42), 2.0)
	draw_rect(Rect2(door_x - 95, floor_y + 2, 130, 8), Color(1.0, 0.72, 0.32, 0.16 + open_amt * 0.14))

	# 000 号赤脚缓步走近推门
	var walk_p = clamp(lt / 1.55, 0.0, 1.0)
	var px = lerpf(130.0, door_x - 26.0, walk_p)
	var bob = abs(sin(lt * 7.5)) * 2.5 if walk_p < 1.0 else 0.0
	var py = floor_y - 38.0 - bob
	draw_rect(Rect2(px - 7, py, 14, 26), Color(0.72, 0.82, 0.90))
	draw_line(Vector2(px - 2, py), Vector2(px - 2, py + 26), Color(0.28, 0.48, 0.74), 1.8)
	draw_line(Vector2(px + 2, py), Vector2(px + 2, py + 26), Color(0.28, 0.48, 0.74), 1.8)
	draw_circle(Vector2(px, py - 8), 7.5, Color(0.10, 0.12, 0.16))
	draw_line(Vector2(px + 7, py + 15), Vector2(px + 26, py + 26), Color(0.88, 0.96, 1.0), 2.0)
