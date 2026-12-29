extends Control
class_name MinimalHUD

# 《脊城》冷峻极简赛博图形 HUD（彻底告别密密麻麻的 Debug 文字报表！）

var _player: Node = null
var _zone_name: String = ""
var _kill_text: String = ""
var _toast_text: String = ""
var _toast_timer: float = 0.0
var _toast_color: Color = Color(0.32, 0.98, 1.0)
var _prompt_text: String = ""

func setup(player: Node) -> void:
	_player = player
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_zone_info(zone_name: String, kill_text: String = "") -> void:
	_zone_name = zone_name
	_kill_text = kill_text

func set_prompt(text: String) -> void:
	_prompt_text = text

func show_toast(text: String, color: Color = Color(0.32, 0.98, 1.0), duration: float = 1.6) -> void:
	_toast_text = text
	_toast_color = color
	_toast_timer = duration

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = max(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			_toast_text = ""
	queue_redraw()

func _draw() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var font = ThemeDB.fallback_font
	if font == null:
		return

	# ===== 1. 左上角冷峻极简状态块 =====
	var x0 = 14.0
	var y0 = 12.0

	# 背景暗条（克制半透明，不挡画面）
	draw_rect(Rect2(x0 - 4, y0 - 4, 184, 52), Color(0.03, 0.04, 0.06, 0.72))
	draw_line(Vector2(x0 - 4, y0 - 4), Vector2(x0 - 4, y0 + 48), Color(0.95, 0.24, 0.36, 0.9), 2.0)

	# 1a) 分段式绯红血条
	var hp = _player.health.hp
	var max_hp = max(1, _player.health.max_hp)
	var bar_w = 132.0
	var gap = 2.0
	var seg_w = (bar_w - gap * float(max_hp - 1)) / float(max_hp)
	for i in range(max_hp):
		var sx = x0 + 2.0 + float(i) * (seg_w + gap)
		var filled = i < hp
		var seg_col = Color(0.96, 0.22, 0.34, 0.96) if filled else Color(0.18, 0.14, 0.18, 0.75)
		draw_rect(Rect2(sx, y0, max(3.0, seg_w), 7.0), seg_col)
		if filled:
			draw_rect(Rect2(sx, y0, max(3.0, seg_w), 1.5), Color(1.0, 0.65, 0.72, 0.8))

	# 临时护盾小格（若有）
	if _player.loadout and _player.loadout.shield_charges > 0:
		for s in range(_player.loadout.shield_charges):
			draw_rect(Rect2(x0 + 138.0 + float(s) * 9.0, y0, 7.0, 7.0), Color(0.28, 0.95, 1.0, 0.95))

	# 1b) 极细双冷却条：冲刺(白青) + I 键本能斩(青)
	var dash_ratio = 1.0 - clamp(_player.movement.get_dash_cd() / max(0.01, _player.movement.dash_cooldown), 0.0, 1.0)
	var skill_ratio = 1.0 - _player.innate_skill.get_cd_ratio()
	draw_rect(Rect2(x0 + 2.0, y0 + 11.0, 62.0, 3.0), Color(0.14, 0.16, 0.22, 0.85))
	draw_rect(Rect2(x0 + 2.0, y0 + 11.0, 62.0 * dash_ratio, 3.0), Color(0.85, 0.92, 1.0, 0.95 if dash_ratio >= 0.99 else 0.45))

	draw_rect(Rect2(x0 + 70.0, y0 + 11.0, 64.0, 3.0), Color(0.14, 0.16, 0.22, 0.85))
	draw_rect(Rect2(x0 + 70.0, y0 + 11.0, 64.0 * skill_ratio, 3.0), Color(0.25, 0.95, 1.0, 0.95 if skill_ratio >= 0.99 else 0.45))

	# 1b+) U 键 100% 过载终极大招能量细条（满额时金白脉冲提示 [U]！）
	if "ultimate" in _player and _player.ultimate:
		var ur = _player.ultimate.get_ratio()
		var u_ready = _player.ultimate.is_ready()
		var pulse_u = 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.012)
		draw_rect(Rect2(x0 + 2.0, y0 + 17.0, 132.0, 4.0), Color(0.12, 0.13, 0.18, 0.90))
		var u_col = Color(1.0, 0.92, 0.32, 0.85 + 0.15 * pulse_u) if u_ready else Color(0.95, 0.55, 0.22, 0.9)
		draw_rect(Rect2(x0 + 2.0, y0 + 17.0, 132.0 * ur, 4.0), u_col)
		var u_txt = "[U]就绪" if u_ready else "%d%%" % int(_player.ultimate.energy)
		draw_string(font, Vector2(x0 + 138.0, y0 + 22.0), u_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1.0, 0.94, 0.42, pulse_u) if u_ready else Color(0.70, 0.74, 0.82, 0.78))

	# 1c) 武器徽标 + 6 槽微型指示点
	var cur_w = _player.combat.get_active_weapon_data()["short_name"]
	var w_txt = cur_w
	if _player.combat.has_second_weapon():
		var off_w = WeaponDB.get_weapon(_player.combat.get_offhand_weapon_id())["short_name"]
		w_txt += " / Q:" + off_w
	draw_string(font, Vector2(x0 + 2.0, y0 + 38.0), w_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.92, 0.96, 1.0, 0.95))

	# 6 个极简脊柱插槽方点（空=暗框，赛博=青，血肉=红）
	if _player.loadout:
		for i in range(LoadoutComponent.MAX_SLOTS):
			var px = x0 + 118.0 + float(i) * 8.5
			var py = y0 + 30.0
			var id = _player.loadout.slots[i]
			if id == "":
				draw_rect(Rect2(px, py, 6, 6), Color(0.32, 0.36, 0.44, 0.7), false, 1.0)
			else:
				var d = EquipmentDB.get_item(id)
				var col = Color(0.28, 0.95, 1.0) if d.get("faction", "") == "cyber" else Color(1.0, 0.32, 0.48)
				draw_rect(Rect2(px, py, 6, 6), col)

	# 满蓄反击就绪微型提示（仅在触发时闪现）
	if _player.combat.is_counter_ready():
		draw_string(font, Vector2(x0 + 2.0, y0 + 58.0), "▲ 满蓄反击就绪 [J]", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.90, 0.30))

	# ===== 2. 右上角极简区域坐标与计数 =====
	var vw = size.x if size.x > 0 else 640.0
	if _zone_name != "":
		var right_txt = _zone_name + (("   " + _kill_text) if _kill_text != "" else "")
		draw_string(font, Vector2(vw - 260.0, 22.0), right_txt, HORIZONTAL_ALIGNMENT_RIGHT, 246.0, 9, Color(0.68, 0.76, 0.86, 0.85))
	draw_string(font, Vector2(vw - 260.0, 35.0), "[Tab]脊柱  [F1]调参  [F2]沙盒", HORIZONTAL_ALIGNMENT_RIGHT, 246.0, 8, Color(0.45, 0.52, 0.62, 0.65))

	# ===== 3. 中上极简战斗/剧情气泡提示（短暂浮现） =====
	if _toast_text != "" and _toast_timer > 0.0:
		var alpha = clamp(_toast_timer * 2.0, 0.0, 1.0)
		var tw = 380.0
		var tx = (vw - tw) * 0.5
		draw_rect(Rect2(tx, 52.0, tw, 20.0), Color(0.03, 0.04, 0.06, 0.72 * alpha))
		draw_string(font, Vector2(tx, 66.0), _toast_text, HORIZONTAL_ALIGNMENT_CENTER, tw, 10, Color(_toast_color.r, _toast_color.g, _toast_color.b, alpha))

	# ===== 4. 底部极简交互提示 =====
	if _prompt_text != "":
		var vh = size.y if size.y > 0 else 360.0
		var pw = 340.0
		var px = (vw - pw) * 0.5
		draw_rect(Rect2(px, vh - 40.0, pw, 22.0), Color(0.04, 0.05, 0.08, 0.82))
		draw_rect(Rect2(px, vh - 40.0, pw, 22.0), Color(0.28, 0.92, 1.0, 0.45), false, 1.0)
		draw_string(font, Vector2(px, vh - 25.0), _prompt_text, HORIZONTAL_ALIGNMENT_CENTER, pw, 10, Color(0.32, 0.98, 0.92, 0.96))
