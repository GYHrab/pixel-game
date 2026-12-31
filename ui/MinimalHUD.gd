extends Control
class_name MinimalHUD

# =============================================================================
# 《脊城》（SPINE CITY）1280×720 极简高可读实战 HUD（第 3 步重排定稿）
# -----------------------------------------------------------------------------
# 布局与四色语义铁律：
# 1) 左上角：加厚连续数值/百分比血条（掉血先纯白定格 0.18s 再回缩；<=25% 边框红闪 + 四角呼吸暗红晕）；
#    过载条紧贴血条下方，满 100% 转亮金并亮出动态 [U] 键帽。
# 2) 底部居中：并排 3 格武器槽（1/2/3 角标实时读 SettingsManager，当前手持亮金高亮，空槽暗灰）
#    + 旁侧 I / K 技能冷却格，扁平贴底不挡脚底平台。
# 3) 右上角：房间名胶囊 + 无框小地图（去穿墙绿线、防文字越界）+ 极小一行 [H]招式 [Esc]设置；
#    右下角彻底留空。
# =============================================================================

var _player: Node = null
var _zone_name: String = ""
var _kill_text: String = ""
var _toast_text: String = ""
var _toast_timer: float = 0.0
var _toast_max_timer: float = 1.5
var _toast_color: Color = SpineUITheme.INTERACT_CYAN
var _prompt_text: String = ""
var _dialogue_speaker: String = ""
var _dialogue_text: String = ""
var _dialogue_timer: float = 0.0
var _minimap_rooms: Array = []
var _minimap_exit: Vector2 = Vector2.ZERO
var _minimap_station: Vector2 = Vector2.ZERO
var _suppressed: bool = false

# 主角左上血条白条定格延迟状态
var _hp_last: int = -1
var _hp_trail: float = -1.0
var _hp_trail_hold: float = 0.0
var _hp_hurt_flash: float = 0.0

const PLAYER_HP_HOLD: float = 0.18

# 4F 守关精英顶部居中细长切角大血条（含白条定格延迟与致死白闪淡出）
var _elite_active: bool = false
var _elite_title: String = ""
var _elite_hp: int = 0
var _elite_max_hp: int = 0
var _elite_trail_hp: float = 0.0
var _elite_trail_hold: float = 0.0
var _elite_death_flash: float = 0.0
var _elite_fade: float = 0.0
var _elite_death_ratio: float = 0.0

const ELITE_TRAIL_HOLD: float = 0.20
const ELITE_DEATH_FLASH: float = 0.15
const ELITE_DEATH_FADE: float = 0.24

func _ready() -> void:
	SpineUITheme.setup_hd_control(self, true)

func setup(player: Node) -> void:
	_player = player
	_suppressed = false
	SpineUITheme.setup_hd_control(self, true)
	if _player and "health" in _player and _player.health:
		_hp_last = _player.health.hp
		_hp_trail = float(_player.health.hp)
		_hp_trail_hold = 0.0
		_hp_hurt_flash = 0.0

func set_suppressed(val: bool) -> void:
	_suppressed = val
	visible = not val

func set_minimap_data(rooms: Array, exit_pos: Vector2, station_pos: Vector2) -> void:
	_minimap_rooms = rooms
	_minimap_exit = exit_pos
	_minimap_station = station_pos

func set_zone_info(zone_name: String, kill_text: String = "") -> void:
	_zone_name = zone_name
	_kill_text = kill_text

func set_prompt(text: String) -> void:
	_prompt_text = text

func show_dialogue(speaker: String, text: String, duration: float = 6.5) -> void:
	_dialogue_speaker = speaker
	_dialogue_text = text
	_dialogue_timer = duration

func clear_dialogue() -> void:
	_dialogue_text = ""
	_dialogue_timer = 0.0

func show_toast(text: String, color: Color = SpineUITheme.INTERACT_CYAN, duration: float = 1.5) -> void:
	_toast_text = text
	_toast_color = color
	_toast_timer = duration
	_toast_max_timer = max(0.2, duration)

func update_elite_bar(engaged: bool, title: String, cur_hp: int, max_hp: int) -> void:
	if not engaged or max_hp <= 0:
		if not engaged:
			_elite_active = false
		return
	var safe_max: int = maxi(1, max_hp)
	var safe_cur: int = clampi(cur_hp, 0, safe_max)
	_elite_title = title
	if not _elite_active:
		if safe_cur <= 0:
			return
		_elite_active = true
		_elite_max_hp = safe_max
		_elite_hp = safe_cur
		_elite_trail_hp = float(safe_max)
		_elite_trail_hold = ELITE_TRAIL_HOLD if safe_cur < safe_max else 0.0
		_elite_death_flash = 0.0
		_elite_fade = 0.0
		_elite_death_ratio = 0.0
		return
	_elite_max_hp = safe_max
	if safe_cur < _elite_hp:
		_elite_trail_hp = maxf(_elite_trail_hp, float(_elite_hp))
		_elite_hp = safe_cur
		_elite_trail_hold = ELITE_TRAIL_HOLD
		if _elite_hp <= 0:
			_elite_death_ratio = clampf(_elite_trail_hp / float(safe_max), 0.10, 1.0)
			_elite_death_flash = ELITE_DEATH_FLASH
			_elite_fade = ELITE_DEATH_FADE
	elif safe_cur > _elite_hp:
		_elite_hp = safe_cur
		_elite_trail_hp = maxf(_elite_trail_hp, float(safe_cur))

func _process(delta: float) -> void:
	if _suppressed:
		return
	if _toast_timer > 0.0:
		_toast_timer = max(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			_toast_text = ""
	if _dialogue_timer > 0.0:
		_dialogue_timer = max(0.0, _dialogue_timer - delta)
		if _dialogue_timer <= 0.0 or Input.is_action_just_pressed("ui_cancel"):
			_dialogue_text = ""
			_dialogue_timer = 0.0
	if _player != null and is_instance_valid(_player) and "health" in _player and _player.health:
		var cur_hp_i: int = maxi(0, _player.health.hp)
		var max_hp_i: int = maxi(1, _player.health.max_hp)
		if _hp_last < 0:
			_hp_last = cur_hp_i
			_hp_trail = float(cur_hp_i)
		elif cur_hp_i < _hp_last:
			_hp_trail = maxf(_hp_trail, float(_hp_last))
			_hp_trail_hold = PLAYER_HP_HOLD
			_hp_hurt_flash = 0.22
			_hp_last = cur_hp_i
		elif cur_hp_i > _hp_last:
			_hp_last = cur_hp_i
			_hp_trail = maxf(_hp_trail, float(cur_hp_i))
		if _hp_hurt_flash > 0.0:
			_hp_hurt_flash = maxf(0.0, _hp_hurt_flash - delta)
		if _hp_trail_hold > 0.0:
			_hp_trail_hold = maxf(0.0, _hp_trail_hold - delta)
		elif _hp_trail > float(cur_hp_i):
			_hp_trail = move_toward(_hp_trail, float(cur_hp_i), float(max_hp_i) * 3.8 * delta)
	if _elite_active:
		if _elite_hp <= 0:
			if _elite_death_flash > 0.0:
				_elite_death_flash = maxf(0.0, _elite_death_flash - delta)
			elif _elite_fade > 0.0:
				_elite_fade = maxf(0.0, _elite_fade - delta)
				if _elite_fade <= 0.0:
					_elite_active = false
		else:
			if _elite_trail_hold > 0.0:
				_elite_trail_hold = maxf(0.0, _elite_trail_hold - delta)
			elif _elite_trail_hp > float(_elite_hp):
				_elite_trail_hp = move_toward(_elite_trail_hp, float(_elite_hp), float(maxi(1, _elite_max_hp)) * 3.8 * delta)
	queue_redraw()

func _draw() -> void:
	if _suppressed or _player == null or not is_instance_valid(_player):
		return
	var font = ThemeDB.fallback_font
	if font == null:
		return

	var ms = Time.get_ticks_msec()
	var hp: int = maxi(0, _player.health.hp)
	var max_hp: int = maxi(1, _player.health.max_hp)
	var low_hp: bool = (hp > 0) and (float(hp) / float(max_hp) <= 0.25)

	# <= 25% 危急生命：四角呼吸暗红晕
	if low_hp:
		_draw_low_hp_corner_vignette(ms)

	_draw_top_left_vital_cluster(font, ms, low_hp)
	_draw_top_right_cluster(font, ms)
	_draw_top_center_elite_bar(font)
	_draw_bottom_center_action_dock(font, ms)
	_draw_toast_banner(font)
	_draw_dialogue_plate(font)
	_draw_bottom_prompt(font)

func _draw_low_hp_corner_vignette(ms: int) -> void:
	var breath: float = 0.42 + 0.58 * (0.5 + 0.5 * sin(ms * 0.007))
	var w: float = SpineUITheme.HD_W
	var h: float = SpineUITheme.HD_H
	# 四角多层暗红渐变角晕 + 极细屏幕边脉冲红线
	for step in range(4):
		var k: float = float(step + 1) / 4.0
		var rx: float = 250.0 * k
		var ry: float = 175.0 * k
		var a: float = (0.115 * (1.15 - k * 0.72)) * breath
		var vc := Color(0.56, 0.02, 0.08, a)
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(rx, 0), Vector2(0, ry)]), vc)
		draw_colored_polygon(PackedVector2Array([Vector2(w, 0), Vector2(w - rx, 0), Vector2(w, ry)]), vc)
		draw_colored_polygon(PackedVector2Array([Vector2(0, h), Vector2(rx, h), Vector2(0, h - ry)]), vc)
		draw_colored_polygon(PackedVector2Array([Vector2(w, h), Vector2(w - rx, h), Vector2(w, h - ry)]), vc)
	var edge_col := Color(0.96, 0.10, 0.20, 0.22 * breath)
	draw_rect(Rect2(0, 0, w, 4), edge_col)
	draw_rect(Rect2(0, h - 4, w, 4), edge_col)
	draw_rect(Rect2(0, 0, 4, h), edge_col)
	draw_rect(Rect2(w - 4, 0, 4, h), edge_col)

# ===== 1. 左上角：加厚连续百分比/数值血条（纯白定格 0.18s 回缩 + 低血红闪）+ 紧贴下方过载条 =====
func _draw_top_left_vital_cluster(font: Font, ms: int, low_hp: bool) -> void:
	var x0: float = 22.0
	var y0: float = 16.0
	var pulse: float = 0.5 + 0.5 * sin(ms * 0.016)
	var hp: int = maxi(0, _player.health.hp)
	var max_hp: int = maxi(1, _player.health.max_hp)
	var max_f: float = float(max_hp)
	var hp_ratio: float = clampf(float(hp) / max_f, 0.0, 1.0)
	var trail_ratio: float = clampf(_hp_trail / max_f, hp_ratio, 1.0)
	var hp_pct: int = clampi(int(round(hp_ratio * 100.0)), 0, 100)

	# --- 1A. 加厚连续血条 (264 x 24) ---
	var bar_w: float = 264.0
	var bar_h: float = 24.0
	var hp_r := Rect2(x0, y0, bar_w, bar_h)
	var bdr_col := Color(0.56, 0.26, 0.34, 0.85)
	var bdr_w: float = 1.5
	if low_hp:
		var red_flash: float = 0.5 + 0.5 * sin(ms * 0.022)
		bdr_col = Color(1.0, 0.14, 0.24, 0.52 + 0.48 * red_flash)
		bdr_w = 2.4
	elif _hp_hurt_flash > 0.0:
		bdr_col = SpineUITheme.DANGER_RED
		bdr_w = 2.2

	SpineUITheme.draw_chamfer_panel(self, hp_r, Color(0.024, 0.030, 0.048, 0.92), bdr_col, 6.0, bdr_w)
	var inner_hp := Rect2(x0 + 3.0, y0 + 3.0, bar_w - 6.0, bar_h - 6.0)
	draw_rect(inner_hp, Color(0.12, 0.14, 0.20, 0.92))

	if trail_ratio > hp_ratio:
		_draw_chamfer_bar_strip(inner_hp, inner_hp.size.x * trail_ratio, Color(1.0, 1.0, 1.0, 0.98))
	if hp_ratio > 0.0:
		var fill_w: float = inner_hp.size.x * hp_ratio
		_draw_chamfer_bar_strip(inner_hp, fill_w, SpineUITheme.DANGER_RED)
		if fill_w > 8.0:
			draw_line(
				Vector2(inner_hp.position.x + 3.0, inner_hp.position.y + 1.5),
				Vector2(inner_hp.position.x + fill_w - 3.0, inner_hp.position.y + 1.5),
				Color(1.0, 0.76, 0.80, 0.62),
				1.6
			)

	# 连续血条内居中数值 + 百分比（带 1px 纯黑描边阴影，保证跨白条/红条绝对清晰）
	var hp_txt: String = "%d / %d  (%d%%)" % [hp, max_hp, hp_pct]
	draw_string(font, Vector2(x0 + 1.0, y0 + 18.0), hp_txt, HORIZONTAL_ALIGNMENT_CENTER, bar_w, 13, Color(0.0, 0.0, 0.0, 0.92))
	draw_string(font, Vector2(x0, y0 + 17.0), hp_txt, HORIZONTAL_ALIGNMENT_CENTER, bar_w, 13, SpineUITheme.TEXT_PRIMARY)

	# 血条右侧紧跟临时护盾青菱形 + 五槽脊柱微标
	var side_x: float = x0 + bar_w + 12.0
	if _player.loadout:
		for s in range(_player.loadout.shield_charges):
			SpineUITheme.draw_faction_shape(self, Vector2(side_x + float(s) * 14.0, y0 + 12.0), 5.6, "cyber")
		if _player.loadout.shield_charges > 0:
			side_x += float(_player.loadout.shield_charges) * 14.0 + 6.0
		for i in range(LoadoutComponent.MAX_SLOTS):
			var iid: String = _player.loadout.slots[i]
			var gx: float = side_x + float(i) * 12.0
			var gy: float = y0 + 12.0
			if iid == "":
				draw_circle(Vector2(gx, gy), 2.5, Color(0.28, 0.36, 0.48, 0.50))
			else:
				var fac: String = str(EquipmentDB.get_item(iid).get("faction", ""))
				SpineUITheme.draw_faction_shape(self, Vector2(gx, gy), 4.4 if i == 0 else 3.8, fac)

	# --- 1B. 过载条紧贴血条正下方（满 100% 转亮金并点亮动态 [U] 键帽） ---
	if "ultimate" in _player and _player.ultimate:
		var uy: float = y0 + bar_h + 5.0
		var uw: float = 216.0
		var uh: float = 12.0
		var ur: float = clampf(_player.ultimate.get_ratio(), 0.0, 1.0)
		var u_rdy: bool = _player.ultimate.is_ready()
		var ult_rect := Rect2(x0, uy, uw, uh)
		var u_bdr := Color(1.0, 0.86, 0.24, 0.65 + 0.35 * pulse) if u_rdy else SpineUITheme.BORDER_DIM
		var u_bg := Color(0.14, 0.11, 0.03, 0.92) if u_rdy else Color(0.025, 0.034, 0.054, 0.88)
		SpineUITheme.draw_chamfer_panel(self, ult_rect, u_bg, u_bdr, 4.0, 1.8 if u_rdy else 1.1)
		var u_inner := Rect2(x0 + 2.5, uy + 2.0, uw - 5.0, uh - 4.0)
		draw_rect(u_inner, Color(0.10, 0.13, 0.19, 0.88))
		if ur > 0.005:
			var u_col := SpineUITheme.SELECT_GOLD if u_rdy else SpineUITheme.INTERACT_CYAN
			_draw_chamfer_bar_strip(u_inner, u_inner.size.x * ur, u_col)
		if u_rdy:
			var k_ult: String = SettingsManager.get_key_label("ultimate")
			SpineUITheme.draw_keycap(self, font, Vector2(x0 + uw + 8.0, uy - 5.0), k_ult, SpineUITheme.SELECT_GOLD, 12, true)
		else:
			var u_pct: int = clampi(int(_player.ultimate.energy), 0, 99)
			draw_string(font, Vector2(x0 + uw + 8.0, uy + 10.5), "%d%%" % u_pct, HORIZONTAL_ALIGNMENT_LEFT, 46.0, 12, SpineUITheme.TEXT_MUTED)

	# 冲刺冷却极细底线（2px 贴在过载条下沿，不占纵向视野）
	var dash_y: float = y0 + bar_h + 20.0
	var dash_ratio: float = 1.0 - clampf(_player.movement.get_dash_cd() / maxf(0.01, _player.movement.dash_cooldown), 0.0, 1.0)
	draw_rect(Rect2(x0, dash_y, 216.0, 2.5), Color(0.08, 0.11, 0.16, 0.78))
	draw_rect(Rect2(x0, dash_y, 216.0 * dash_ratio, 2.5), SpineUITheme.INTERACT_CYAN if dash_ratio >= 0.99 else Color(0.32, 0.54, 0.70, 0.55))

# ===== 2. 右上角：房间名胶囊 + 小地图（去穿墙绿线、防文字越界）+ 极小一行 [H]招式 [Esc]设置 =====
func _draw_top_right_cluster(font: Font, ms: int) -> void:
	var right_x: float = SpineUITheme.HD_W - 20.0
	var parts: Array[String] = []
	if _zone_name != "":
		parts.append(_zone_name)
	if _kill_text != "":
		parts.append(_kill_text)
	var left_str: String = " · ".join(parts)
	var ep_txt: String = "✦ %d EP" % SaveManager.evo_points

	var lw: float = font.get_string_size(left_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x if left_str != "" else 0.0
	var ew: float = maxf(68.0, font.get_string_size(ep_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 8.0)
	var pw: float = (lw + ew + 42.0) if left_str != "" else (ew + 26.0)
	var pill_r := Rect2(right_x - pw, 14.0, pw, 28.0)

	SpineUITheme.draw_chamfer_panel(self, pill_r, Color(0.032, 0.042, 0.066, 0.80), SpineUITheme.BORDER_DIM, 7.0, 1.1)
	if left_str != "":
		draw_string(font, Vector2(pill_r.position.x + 12.0, pill_r.position.y + 19.0), left_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, SpineUITheme.TEXT_SECONDARY)
		var sx: float = pill_r.end.x - ew - 12.0
		draw_line(Vector2(sx, pill_r.position.y + 6.0), Vector2(sx, pill_r.end.y - 6.0), SpineUITheme.LINE_SUBTLE, 1.0)
	draw_string(font, Vector2(pill_r.end.x - ew - 9.0, pill_r.position.y + 19.5), ep_txt, HORIZONTAL_ALIGNMENT_RIGHT, ew, 14, SpineUITheme.TEXT_PRIMARY)

	var hint_y: float = pill_r.end.y + 16.0
	if not _minimap_rooms.is_empty():
		var map_bottom: float = _draw_top_right_minimap(font, ms, right_x, pill_r.end.y + 6.0)
		hint_y = map_bottom + 15.0

	var h_lbl: String = SettingsManager.get_movelist_key_label()
	var micro_hint: String = "[%s]招式  [Esc]设置" % h_lbl
	draw_string(font, Vector2(right_x - 210.0, hint_y), micro_hint, HORIZONTAL_ALIGNMENT_RIGHT, 210.0, 11, SpineUITheme.TEXT_MUTED)

func _draw_top_right_minimap(font: Font, ms: int, right_x: float, top_y: float) -> float:
	var mw: float = 212.0
	var mh: float = 98.0
	var mx: float = right_x - mw
	var my: float = top_y

	# 14% 极淡半透明底衬防暗场融黑，无黑硬框与英文标题
	draw_rect(Rect2(mx, my, mw, mh), Color(0.036, 0.054, 0.092, 0.16))

	var min_x: float = 1e9
	var min_y: float = 1e9
	var max_x: float = -1e9
	var max_y: float = -1e9
	for r in _minimap_rooms:
		var rect: Rect2 = r["rect"]
		min_x = minf(min_x, rect.position.x)
		min_y = minf(min_y, rect.position.y)
		max_x = maxf(max_x, rect.end.x)
		max_y = maxf(max_y, rect.end.y)
	var span_x: float = maxf(1.0, max_x - min_x)
	var span_y: float = maxf(1.0, max_y - min_y)
	var pad: float = 11.0
	var inner_w: float = mw - pad * 2.0
	var inner_h: float = mh - pad * 2.0
	var sc: float = minf(inner_w / span_x, inner_h / span_y)
	var ox: float = mx + pad + (inner_w - span_x * sc) * 0.5
	var oy: float = my + pad + (inner_h - span_y * sc) * 0.5

	var p_pos: Vector2 = _player.global_position
	for r in _minimap_rooms:
		if not bool(r.get("revealed", false)):
			continue
		var rect: Rect2 = r["rect"]
		var rr := Rect2(
			ox + (rect.position.x - min_x) * sc,
			oy + (rect.position.y - min_y) * sc,
			maxf(5.0, rect.size.x * sc),
			maxf(5.0, rect.size.y * sc)
		)
		var is_cur: bool = rect.grow(16.0).has_point(p_pos)
		draw_rect(rr, Color(0.18, 0.44, 0.66, 0.80) if is_cur else Color(0.10, 0.20, 0.32, 0.56))
		draw_rect(rr, SpineUITheme.INTERACT_CYAN if is_cur else Color(0.28, 0.44, 0.60, 0.50), false, 1.5 if is_cur else 1.0)

	# 2F 手术台青菱形标
	for r in _minimap_rooms:
		if bool(r.get("revealed", false)) and r["rect"].has_point(_minimap_station):
			var sp := Vector2(ox + (_minimap_station.x - min_x) * sc, oy + (_minimap_station.y - min_y) * sc)
			SpineUITheme.draw_faction_shape(self, sp, 4.0, "cyber")
			break

	# 4F 终点撤离梯绿三角标（无穿墙绿线，且严格钳制文字不越出小地图四边）
	var pp := Vector2(
		clampf(ox + (p_pos.x - min_x) * sc, mx + 4.0, mx + mw - 4.0),
		clampf(oy + (p_pos.y - min_y) * sc, my + 4.0, my + mh - 4.0)
	)
	var ep := Vector2(
		clampf(ox + (_minimap_exit.x - min_x) * sc, mx + 6.0, mx + mw - 6.0),
		clampf(oy + (_minimap_exit.y - min_y) * sc, my + 6.0, my + mh - 6.0)
	)
	var ep_pulse: float = 0.5 + 0.5 * sin(ms * 0.008)
	draw_circle(ep, 4.8 + ep_pulse * 2.0, Color(0.22, 0.94, 0.62, 0.24 * ep_pulse))
	draw_colored_polygon(PackedVector2Array([
		ep + Vector2(0, -4.8), ep + Vector2(4.6, 3.8), ep + Vector2(-4.6, 3.8)
	]), SpineUITheme.CLEAR_GREEN)
	var lbl_w: float = 28.0
	var lbl_x: float = clampf(ep.x - lbl_w * 0.5, mx + 3.0, mx + mw - lbl_w - 3.0)
	var lbl_y: float = (ep.y + 14.0) if (ep.y - my < 20.0) else (ep.y - 7.0)
	lbl_y = clampf(lbl_y, my + 11.0, my + mh - 3.0)
	draw_string(font, Vector2(lbl_x, lbl_y), "终点", HORIZONTAL_ALIGNMENT_CENTER, lbl_w, 10, SpineUITheme.CLEAR_GREEN)

	draw_circle(pp, 3.8, SpineUITheme.SELECT_GOLD)
	return my + mh

# ===== 3. 底部居中：扁平并排 3 格武器槽（1/2/3 动态键标）+ 旁侧 I / K 技能冷却格 =====
func _draw_bottom_center_action_dock(font: Font, ms: int) -> void:
	var pulse: float = 0.5 + 0.5 * sin(ms * 0.015)
	var slot_w: float = 64.0
	var slot_h: float = 38.0
	var slot_gap: float = 6.0
	var skill_w: float = 50.0
	var div_gap: float = 14.0
	var total_w: float = slot_w * 3.0 + slot_gap * 2.0 + div_gap + skill_w * 2.0 + slot_gap
	var start_x: float = (SpineUITheme.HD_W - total_w) * 0.5
	var dock_y: float = SpineUITheme.HD_H - slot_h - 10.0

	var active_wid: String = _player.combat.get_active_weapon_id()
	var counter_rdy: bool = _player.combat.is_counter_ready()
	var cur_x: float = start_x

	# --- 3A. 并排 3 格武器槽（当前手持亮金高亮，已装备副槽清晰可读，空槽暗灰） ---
	for i in range(3):
		var base_r := Rect2(cur_x, dock_y, slot_w, slot_h)
		var has_w: bool = (i < _player.combat.weapons.size()) and (_player.combat.weapons[i] != "")
		var is_active: bool = has_w and (i == _player.combat.active_idx)
		var is_counter_slot: bool = is_active and counter_rdy
		var sr: Rect2 = base_r.grow(2.2 * pulse) if is_counter_slot else base_r
		var slot_key: String = SettingsManager.get_key_label("weapon_slot_%d" % (i + 1))

		if is_active:
			var fill_c := Color(0.18, 0.14, 0.04, 0.95) if is_counter_slot else Color(0.13, 0.10, 0.035, 0.92)
			var bdr_w: float = 2.6 if is_counter_slot else 2.1
			SpineUITheme.draw_chamfer_panel(self, sr, fill_c, SpineUITheme.SELECT_GOLD, 6.0, bdr_w)
			SpineUITheme.draw_weapon_icon(self, sr.get_center() + Vector2(-3.0, 0.0), 0.92, _player.combat.weapons[i], SpineUITheme.SELECT_GOLD)
			if is_counter_slot:
				var k_atk: String = SettingsManager.get_key_label("attack")
				draw_string(font, Vector2(sr.position.x + 3.0, sr.position.y + 12.0), "反击%s" % k_atk, HORIZONTAL_ALIGNMENT_LEFT, sr.size.x - 6.0, 10, SpineUITheme.SELECT_GOLD)
			_draw_mini_corner_key(font, Vector2(sr.end.x - 1.0, sr.end.y - 16.0), slot_key, SpineUITheme.SELECT_GOLD)
		elif has_w:
			SpineUITheme.draw_chamfer_panel(self, sr, Color(0.038, 0.050, 0.078, 0.86), SpineUITheme.BORDER_LIGHT, 6.0, 1.2)
			SpineUITheme.draw_weapon_icon(self, sr.get_center() + Vector2(-3.0, 0.0), 0.82, _player.combat.weapons[i], SpineUITheme.TEXT_SECONDARY)
			_draw_mini_corner_key(font, Vector2(sr.end.x - 1.0, sr.end.y - 16.0), slot_key, SpineUITheme.TEXT_SECONDARY)
		else:
			SpineUITheme.draw_chamfer_panel(self, sr, Color(0.025, 0.030, 0.042, 0.56), Color(0.18, 0.22, 0.28, 0.52), 6.0, 1.0)
			draw_line(sr.get_center() + Vector2(-7.0, 0.0), sr.get_center() + Vector2(3.0, 0.0), Color(0.26, 0.30, 0.38, 0.50), 1.4)
			_draw_mini_corner_key(font, Vector2(sr.end.x - 1.0, sr.end.y - 16.0), slot_key, Color(0.36, 0.42, 0.50, 0.62))

		cur_x += slot_w + slot_gap

	# 武器区与技能区细分隔竖线
	var div_x: float = cur_x - slot_gap + div_gap * 0.5
	draw_line(Vector2(div_x, dock_y + 6.0), Vector2(div_x, dock_y + slot_h - 6.0), SpineUITheme.LINE_SUBTLE, 1.0)
	cur_x = cur_x - slot_gap + div_gap

	# --- 3B. 旁侧 I / K 扁平技能冷却格 ---
	var i_rect := Rect2(cur_x, dock_y, skill_w, slot_h)
	if _player.innate_skill:
		_draw_skill_card(
			font,
			i_rect,
			active_wid,
			SettingsManager.get_key_label("skill"),
			_player.innate_skill.get_cd_ratio(),
			_player.innate_skill.get_cd_remaining(),
			pulse,
			true
		)
	else:
		_draw_skill_card(font, i_rect, "", SettingsManager.get_key_label("skill"), 1.0, 0.0, pulse, false)
	cur_x += skill_w + slot_gap

	var k_rect := Rect2(cur_x, dock_y, skill_w, slot_h)
	var has_k: bool = ("evo_skill" in _player) and is_instance_valid(_player.evo_skill) and (SaveManager.equipped_k_skill != "")
	if has_k:
		_draw_skill_card(
			font,
			k_rect,
			SaveManager.equipped_k_skill,
			SettingsManager.get_key_label("evo_skill"),
			_player.evo_skill.get_cd_ratio(),
			_player.evo_skill.get_cd_remaining(),
			pulse,
			true
		)
	else:
		_draw_skill_card(font, k_rect, "", SettingsManager.get_key_label("evo_skill"), 1.0, 0.0, pulse, false)

func _draw_skill_card(font: Font, r: Rect2, icon_tag: String, key_lbl: String, cd_ratio: float, cd_rem: float, pulse: float, unlocked: bool) -> void:
	if not unlocked:
		SpineUITheme.draw_chamfer_panel(self, r, Color(0.025, 0.030, 0.042, 0.56), Color(0.18, 0.22, 0.28, 0.52), 6.0, 1.0)
		draw_circle(r.get_center() + Vector2(-2.0, 0.0), 2.4, Color(0.28, 0.34, 0.42, 0.50))
		_draw_mini_corner_key(font, Vector2(r.end.x - 1.0, r.end.y - 16.0), key_lbl, Color(0.36, 0.42, 0.50, 0.62))
		return

	var skill_rdy: bool = (cd_ratio <= 0.01)
	var bdr := Color(1.0, 0.85, 0.24, 0.55 + 0.35 * pulse) if skill_rdy else SpineUITheme.BORDER_DIM
	SpineUITheme.draw_chamfer_panel(self, r, SpineUITheme.BG_PANEL, bdr, 6.0, 1.7 if skill_rdy else 1.1)
	var ic_col := SpineUITheme.TEXT_PRIMARY if skill_rdy else Color(0.45, 0.54, 0.66, 0.36)
	SpineUITheme.draw_skill_icon(self, r.get_center() + Vector2(-2.0, 0.0), 12.5, icon_tag, ic_col)

	if not skill_rdy:
		var h_mask: float = (r.size.y - 4.0) * clampf(cd_ratio, 0.0, 1.0)
		draw_rect(Rect2(r.position.x + 2.0, r.end.y - 2.0 - h_mask, r.size.x - 4.0, h_mask), Color(0.01, 0.015, 0.025, 0.76))
		var sec_txt: String = "%.1f" % cd_rem if cd_rem < 9.9 else "%ds" % int(ceil(cd_rem))
		draw_string(font, Vector2(r.position.x, r.get_center().y + 5.0), sec_txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, SpineUITheme.TEXT_PRIMARY)

	_draw_mini_corner_key(font, Vector2(r.end.x - 1.0, r.end.y - 16.0), key_lbl, SpineUITheme.SELECT_GOLD if skill_rdy else SpineUITheme.TEXT_MUTED)

func _draw_mini_corner_key(font: Font, right_top: Vector2, txt: String, col: Color) -> void:
	var fsize: int = 10 if txt.length() <= 2 else 8
	var tw: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var kw: float = maxf(16.0, tw + 6.0)
	var kr := Rect2(right_top.x - kw, right_top.y, kw, 15.0)
	draw_rect(kr, Color(0.035, 0.048, 0.076, 0.96))
	draw_rect(kr, Color(col.r, col.g, col.b, 0.78), false, 1.1)
	draw_string(font, Vector2(kr.position.x, kr.position.y + 11.5), txt, HORIZONTAL_ALIGNMENT_CENTER, kw, fsize, col)

# ===== 4. 顶部居中 4F 守关精英细长切角大血条 / 短促气泡 / 对话栏 / 底部交互键帽 =====
func _draw_top_center_elite_bar(font: Font) -> void:
	if not _elite_active or _elite_max_hp <= 0:
		return
	var alpha: float = 1.0
	if _elite_hp <= 0 and _elite_death_flash <= 0.0:
		alpha = clampf(_elite_fade / ELITE_DEATH_FADE, 0.0, 1.0)
	if alpha <= 0.01:
		return

	var bw: float = 420.0
	var bh: float = 12.0
	var bx: float = (SpineUITheme.HD_W - bw) * 0.5
	var by: float = 36.0
	var bar_r := Rect2(bx, by, bw, bh)

	# 精英名称 + 血肉/危险三角标 ▲（居中置于细长切角血条正上方）
	var title_w: float = font.get_string_size(_elite_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var title_x: float = (SpineUITheme.HD_W - title_w) * 0.5 + 8.0
	var tri_c := Vector2(title_x - 13.0, by - 12.0)
	var tri_col := Color(SpineUITheme.DANGER_RED.r, SpineUITheme.DANGER_RED.g, SpineUITheme.DANGER_RED.b, alpha)
	draw_colored_polygon(PackedVector2Array([
		tri_c + Vector2(0.0, -5.2),
		tri_c + Vector2(5.0, 4.0),
		tri_c + Vector2(-5.0, 4.0)
	]), tri_col)
	draw_string(font, Vector2(title_x, by - 7.0), _elite_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(SpineUITheme.TEXT_PRIMARY.r, SpineUITheme.TEXT_PRIMARY.g, SpineUITheme.TEXT_PRIMARY.b, alpha))

	# SpineUITheme 细长切角大血条外框与暗灰底衬
	var bdr_col := Color(SpineUITheme.DANGER_RED.r, SpineUITheme.DANGER_RED.g, SpineUITheme.DANGER_RED.b, 0.78 * alpha)
	SpineUITheme.draw_chamfer_panel(self, bar_r, Color(0.025, 0.032, 0.048, 0.92 * alpha), bdr_col, 5.0, 1.4)
	var inner_r := Rect2(bx + 3.0, by + 2.5, bw - 6.0, bh - 5.0)
	draw_rect(inner_r, Color(0.14, 0.16, 0.20, 0.90 * alpha))

	if _elite_hp <= 0:
		var flash_w: float = inner_r.size.x * _elite_death_ratio
		if _elite_death_flash <= 0.0:
			flash_w *= (0.4 + 0.6 * alpha)
		if flash_w > 0.5:
			_draw_chamfer_bar_strip(inner_r, flash_w, Color(1.0, 1.0, 1.0, alpha))
		return

	var max_f: float = float(maxi(1, _elite_max_hp))
	var hp_ratio: float = clampf(float(_elite_hp) / max_f, 0.0, 1.0)
	var trail_ratio: float = clampf(_elite_trail_hp / max_f, hp_ratio, 1.0)
	if trail_ratio > hp_ratio:
		_draw_chamfer_bar_strip(inner_r, inner_r.size.x * trail_ratio, Color(1.0, 1.0, 1.0, alpha))
	if hp_ratio > 0.0:
		_draw_chamfer_bar_strip(inner_r, inner_r.size.x * hp_ratio, Color(0.98, 0.12, 0.22, alpha))
		if inner_r.size.x * hp_ratio > 6.0:
			draw_line(Vector2(inner_r.position.x + 2.5, inner_r.position.y + 1.0), Vector2(inner_r.position.x + inner_r.size.x * hp_ratio - 2.5, inner_r.position.y + 1.0), Color(1.0, 0.72, 0.76, 0.55 * alpha), 1.2)

func _draw_chamfer_bar_strip(track: Rect2, fill_w: float, col: Color) -> void:
	var w: float = clampf(fill_w, 0.0, track.size.x)
	if w <= 0.2:
		return
	var c: float = minf(2.5, minf(w * 0.4, track.size.y * 0.4))
	if c < 0.8:
		draw_rect(Rect2(track.position.x, track.position.y, w, track.size.y), col)
		return
	var x0: float = track.position.x
	var y0: float = track.position.y
	var x1: float = x0 + w
	var y1: float = y0 + track.size.y
	draw_colored_polygon(PackedVector2Array([
		Vector2(x0 + c, y0), Vector2(x1 - c, y0), Vector2(x1, y0 + c),
		Vector2(x1, y1 - c), Vector2(x1 - c, y1), Vector2(x0 + c, y1),
		Vector2(x0, y1 - c), Vector2(x0, y0 + c)
	]), col)

func _draw_toast_banner(font: Font) -> void:
	if _toast_text == "" or _toast_timer <= 0.0:
		return
	var alpha = clamp(min(_toast_timer * 2.6, (_toast_max_timer - _toast_timer + 0.08) * 7.0), 0.0, 1.0)
	var tw = clamp(font.get_string_size(_toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 48.0, 220.0, 680.0)
	var toast_y: float = 60.0 if _elite_active else 56.0
	var r = Rect2((SpineUITheme.HD_W - tw) * 0.5, toast_y, tw, 34.0)
	var c = Color(_toast_color.r, _toast_color.g, _toast_color.b, alpha)
	SpineUITheme.draw_chamfer_panel(self, r, Color(0.028, 0.038, 0.060, 0.86 * alpha), Color(c.r, c.g, c.b, 0.62 * alpha), 8.0, 1.3, c)
	draw_string(font, Vector2(r.position.x, r.position.y + 23.0), _toast_text, HORIZONTAL_ALIGNMENT_CENTER, tw, 16, c)

func _draw_dialogue_plate(font: Font) -> void:
	if _dialogue_text == "" or _dialogue_timer <= 0.0:
		return
	var alpha = clamp(_dialogue_timer * 2.2, 0.0, 1.0)
	var dw = 720.0
	var dh = 96.0
	var dx = (SpineUITheme.HD_W - dw) * 0.5
	# 放在人物头顶偏上区域，视线不用在屏幕顶底之间折返跑，也不挡人物与脚下交互条！
	var dy = 216.0
	var dr = Rect2(dx, dy, dw, dh)
	SpineUITheme.draw_chamfer_panel(self, dr, Color(0.028, 0.038, 0.058, 0.94 * alpha), Color(0.46, 0.62, 0.80, 0.72 * alpha), 10.0, 1.5, Color(SpineUITheme.INTERACT_CYAN.r, SpineUITheme.INTERACT_CYAN.g, SpineUITheme.INTERACT_CYAN.b, alpha))

	var pr = Rect2(dx + 14.0, dy + 14.0, 68.0, 68.0)
	draw_rect(pr, Color(0.05, 0.065, 0.10, 0.95 * alpha))
	draw_rect(pr, Color(0.35, 0.48, 0.64, 0.55 * alpha), false, 1.2)
	var pc = pr.get_center()
	draw_rect(Rect2(pc.x - 13, pc.y + 4, 26, 20), Color(0.40, 0.30, 0.22, alpha))
	draw_circle(pc + Vector2(0, -6), 11.0, Color(0.75, 0.62, 0.52, alpha))
	draw_rect(Rect2(pc.x - 10, pc.y - 10, 20, 5), Color(1.0, 0.82, 0.30, alpha))

	draw_string(font, Vector2(dx + 98.0, dy + 30.0), _dialogue_speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(SpineUITheme.TEXT_PRIMARY.r, SpineUITheme.TEXT_PRIMARY.g, SpineUITheme.TEXT_PRIMARY.b, alpha))
	SpineUITheme.draw_wrapped_text(self, font, Vector2(dx + 98.0, dy + 54.0), _dialogue_text, dw - 116.0, 15, 21.0, Color(SpineUITheme.TEXT_SECONDARY.r, SpineUITheme.TEXT_SECONDARY.g, SpineUITheme.TEXT_SECONDARY.b, alpha))

func _draw_bottom_prompt(font: Font) -> void:
	if _prompt_text == "":
		return
	var clean_txt = _prompt_text
	var has_e = clean_txt.begins_with("[E] ")
	if has_e:
		clean_txt = clean_txt.substr(4)
	var interact_lbl = SettingsManager.get_key_label("interact")
	var key_est = maxf(24.0, font.get_string_size(interact_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 14.0)
	var txt_w = font.get_string_size(clean_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var pw = clamp(txt_w + ((key_est + 58.0) if has_e else 44.0), 220.0, 720.0)
	var px = (SpineUITheme.HD_W - pw) * 0.5
	# 置于底部居中武器/技能排正上方，互不遮挡
	var py = SpineUITheme.HD_H - 98.0
	var r = Rect2(px, py, pw, 38.0)

	SpineUITheme.draw_chamfer_panel(self, r, Color(0.032, 0.046, 0.074, 0.94), SpineUITheme.INTERACT_CYAN, 8.0, 1.5)
	if has_e:
		var kw = SpineUITheme.draw_keycap(self, font, Vector2(px + 14.0, py + 5.0), interact_lbl, SpineUITheme.INTERACT_CYAN, 14, true)
		draw_string(font, Vector2(px + 24.0 + kw, py + 24.5), clean_txt, HORIZONTAL_ALIGNMENT_LEFT, pw - kw - 32.0, 15, SpineUITheme.TEXT_PRIMARY)
	else:
		draw_string(font, Vector2(px, py + 24.5), clean_txt, HORIZONTAL_ALIGNMENT_CENTER, pw, 15, SpineUITheme.DANGER_RED)
