extends Control
class_name SkillTreeUI

# =============================================================================
# 《脊城》1280×720 脊柱进化树（清晰单向箭头 + 锁头形状三态区分 + 严格四色语义）
# -----------------------------------------------------------------------------
# 1) 删除交叉杂线：左右两束均自下而上（Ⅰ ──▶ Ⅱ ──▶ Ⅲ）带方向箭头清晰递进，不留大面积死黑。
# 2) 三态靠形状+图标区分（绝不仅靠颜色）：
#    - 已点亮：实心亮底 + 白色大图标
#    - 可点亮：双层呼吸外圈 + 黄色【可点亮】标记
#    - 未解锁：暗灰细框 + 居中矢量【锁头】图标
# 3) EP 统一纯白数字；黄色仅用于当前光标选中框与已装备的 K 技能标记。
# =============================================================================

signal tree_closed()

var sandbox_mode: bool = false
var _is_open: bool = false

var _kb_col: int = 0
var _kb_row: int = 0
var _anim_t: float = 0.0
var _cursor_pos: Vector2 = Vector2(264, 520)

const PANEL_RECT: Rect2 = Rect2(96, 52, 1088, 616)
const MAP_RECT: Rect2 = Rect2(124, 122, 572, 518)
const INSP_RECT: Rect2 = Rect2(716, 122, 440, 286)
const KDOCK_RECT: Rect2 = Rect2(716, 424, 440, 216)

var _btn_test_ep_rect: Rect2 = Rect2(698, 66, 138, 36)
var _btn_refund_rect: Rect2 = Rect2(848, 66, 142, 36)
var _btn_close_rect: Rect2 = Rect2(1002, 66, 154, 36)
var _btn_unlock_rect: Rect2 = Rect2(740, 348, 392, 42)
var _k_card_rects: Array[Rect2] = [
	Rect2(736, 478, 192, 144),
	Rect2(944, 478, 192, 144),
]

const SPINE_X: float = 410.0
const NODE_LAYOUT: Dictionary = {
	"cyber_1": {"pos": Vector2(266, 518), "col": 0, "row": 0, "major": false},
	"cyber_2": {"pos": Vector2(226, 368), "col": 0, "row": 1, "major": true},
	"cyber_3": {"pos": Vector2(266, 218), "col": 0, "row": 2, "major": false},
	"flesh_1": {"pos": Vector2(554, 518), "col": 1, "row": 0, "major": false},
	"flesh_2": {"pos": Vector2(594, 368), "col": 1, "row": 1, "major": true},
	"flesh_3": {"pos": Vector2(554, 218), "col": 1, "row": 2, "major": false},
}
const SPINE_ROOT_L := Vector2(SPINE_X - 24, 558)
const SPINE_ROOT_R := Vector2(SPINE_X + 24, 558)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SpineUITheme.setup_hd_control(self, true)
	visible = false
	if not SaveManager.save_changed.is_connected(_on_save_changed):
		SaveManager.save_changed.connect(_on_save_changed)

func _on_save_changed() -> void:
	if _is_open:
		queue_redraw()

func is_open() -> bool:
	return _is_open

func open_tree(is_sandbox: bool = false) -> void:
	sandbox_mode = is_sandbox
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_tree().paused = true
	_cursor_pos = _get_target_cursor_pos()
	queue_redraw()

func close_tree() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	emit_signal("tree_closed")

func _process(delta: float) -> void:
	if not _is_open:
		return
	_anim_t += delta
	_cursor_pos = _cursor_pos.lerp(_get_target_cursor_pos(), min(1.0, delta * 18.0))
	queue_redraw()

func _get_selected_node_id() -> String:
	var row_clamped = clampi(_kb_row, 0, 2)
	var arr = SkillTreeDB.ORDERED_CYBER if _kb_col == 0 else SkillTreeDB.ORDERED_FLESH
	return arr[row_clamped]

func _get_target_cursor_pos() -> Vector2:
	if _kb_row == 3:
		return _k_card_rects[_kb_col].get_center()
	var nid = _get_selected_node_id()
	return NODE_LAYOUT[nid]["pos"]

func _gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseMotion:
		var mp: Vector2 = event.position
		for nid in NODE_LAYOUT.keys():
			var d = NODE_LAYOUT[nid]
			if mp.distance_to(d["pos"]) <= (52.0 if d["major"] else 42.0):
				_kb_col = d["col"]
				_kb_row = d["row"]
				return
		for ki in range(2):
			if _k_card_rects[ki].has_point(mp):
				_kb_col = ki
				_kb_row = 3
				return
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp: Vector2 = event.position
		if _btn_close_rect.has_point(mp):
			close_tree()
			accept_event()
			return
		if _btn_refund_rect.has_point(mp):
			SaveManager.refund_all_nodes()
			JuiceManager.play_swing_sfx(1)
			accept_event()
			return
		if sandbox_mode and _btn_test_ep_rect.has_point(mp):
			SaveManager.evo_points += 10
			SaveManager.emit_signal("save_changed")
			JuiceManager.play_charge_ready_sfx(2)
			accept_event()
			return
		for ki in range(2):
			if _k_card_rects[ki].has_point(mp):
				_kb_col = ki
				_kb_row = 3
				_try_equip_k_by_index(ki)
				accept_event()
				return
		if _btn_unlock_rect.has_point(mp):
			_activate_selected_node()
			accept_event()
			return
		for nid in NODE_LAYOUT.keys():
			var d = NODE_LAYOUT[nid]
			if mp.distance_to(d["pos"]) <= (52.0 if d["major"] else 42.0):
				_kb_col = d["col"]
				_kb_row = d["row"]
				_activate_selected_node()
				accept_event()
				return

func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE or event.is_action_pressed("interact"):
			close_tree()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("move_left"):
			_kb_col = 0
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("move_right"):
			_kb_col = 1
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("aim_up"):
			if _kb_row == 3:
				_kb_row = 0
			else:
				_kb_row = min(2, _kb_row + 1)
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("aim_down"):
			if _kb_row > 0 and _kb_row <= 2:
				_kb_row -= 1
			else:
				_kb_row = 3
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_1:
			_try_equip_k_by_index(0)
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_2:
			_try_equip_k_by_index(1)
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_K:
			_cycle_unlocked_k_skill()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("jump") or event.is_action_pressed("attack") or event.is_action_pressed("ui_accept"):
			if _kb_row == 3:
				_try_equip_k_by_index(_kb_col)
			else:
				_activate_selected_node()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("restart"):
			SaveManager.refund_all_nodes()
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()

func _activate_selected_node() -> void:
	var nid = _get_selected_node_id()
	var nd = SkillTreeDB.get_node_data(nid)
	var uk: String = str(nd.get("unlocks_k", ""))
	if SaveManager.has_evo_node(nid):
		if uk != "":
			SaveManager.equip_k_skill(uk)
			JuiceManager.play_charge_ready_sfx(2)
		else:
			JuiceManager.play_swing_sfx(1)
	elif SaveManager.can_unlock_node(nid):
		if SaveManager.unlock_node(nid):
			JuiceManager.play_parry_sfx(true)
	else:
		JuiceManager.play_parry_sfx(false)

func _try_equip_k_by_index(idx: int) -> void:
	var kid = "railgun" if idx == 0 else "bonestorm"
	if SaveManager.is_k_skill_unlocked(kid):
		SaveManager.equip_k_skill(kid)
		JuiceManager.play_charge_ready_sfx(2)
	else:
		_kb_col = idx
		_kb_row = 1
		JuiceManager.play_parry_sfx(false)

func _cycle_unlocked_k_skill() -> void:
	var unlocked_ks: Array[String] = []
	for kid in ["railgun", "bonestorm"]:
		if SaveManager.is_k_skill_unlocked(kid):
			unlocked_ks.append(kid)
	if unlocked_ks.is_empty():
		JuiceManager.play_parry_sfx(false)
		return
	var cur = SaveManager.equipped_k_skill
	var next_id = unlocked_ks[0]
	if unlocked_ks.size() >= 2 and cur == unlocked_ks[0]:
		next_id = unlocked_ks[1]
	SaveManager.equip_k_skill(next_id)
	JuiceManager.play_charge_ready_sfx(2)

func _draw_reg_poly(center: Vector2, radius: float, sides: int, rot: float, fill: Color, border: Color, bw: float = 2.2) -> void:
	var pts = PackedVector2Array()
	for i in range(sides):
		var a = rot + float(i) * (TAU / float(sides))
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	draw_colored_polygon(pts, fill)
	var closed = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, border, bw, true)

func _draw() -> void:
	if not _is_open:
		return
	var font = ThemeDB.fallback_font
	if font == null:
		return

	draw_rect(Rect2(0, 0, SpineUITheme.HD_W, SpineUITheme.HD_H), Color(0.012, 0.016, 0.028, 0.86))
	SpineUITheme.draw_chamfer_panel(self, PANEL_RECT, SpineUITheme.BG_PANEL_DEEP, SpineUITheme.BORDER_LIGHT, 16.0, 1.8)

	# 干净中文标题 + 纯白 EP 徽章（严守颜色语义：EP 不用黄色！）
	draw_string(font, Vector2(126, 92), "脊柱永久进化", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, SpineUITheme.TEXT_PRIMARY)
	var ep_box = Rect2(310, 66, 152, 36)
	SpineUITheme.draw_chamfer_panel(self, ep_box, SpineUITheme.BG_CARD, SpineUITheme.BORDER_LIGHT, 8.0, 1.3)
	draw_string(font, Vector2(ep_box.position.x, ep_box.position.y + 24), "✦ %d EP" % SaveManager.evo_points, HORIZONTAL_ALIGNMENT_CENTER, ep_box.size.x, 16, SpineUITheme.TEXT_PRIMARY)

	if sandbox_mode:
		SpineUITheme.draw_chamfer_panel(self, _btn_test_ep_rect, SpineUITheme.BG_CARD, SpineUITheme.CLEAR_GREEN, 8.0, 1.3)
		draw_string(font, Vector2(_btn_test_ep_rect.position.x, _btn_test_ep_rect.position.y + 23), "+10 测试EP", HORIZONTAL_ALIGNMENT_CENTER, _btn_test_ep_rect.size.x, 14, SpineUITheme.CLEAR_GREEN)

	SpineUITheme.draw_chamfer_panel(self, _btn_refund_rect, SpineUITheme.BG_CARD, SpineUITheme.BORDER_DIM, 8.0, 1.3)
	draw_string(font, Vector2(_btn_refund_rect.position.x, _btn_refund_rect.position.y + 23), "[R] 免费洗点", HORIZONTAL_ALIGNMENT_CENTER, _btn_refund_rect.size.x, 14, SpineUITheme.TEXT_SECONDARY)

	SpineUITheme.draw_chamfer_panel(self, _btn_close_rect, SpineUITheme.BG_CARD, SpineUITheme.BORDER_DIM, 8.0, 1.3)
	draw_string(font, Vector2(_btn_close_rect.position.x, _btn_close_rect.position.y + 23), "[E / Esc] 关闭", HORIZONTAL_ALIGNMENT_CENTER, _btn_close_rect.size.x, 14, SpineUITheme.TEXT_SECONDARY)

	draw_line(Vector2(124, 110), Vector2(1156, 110), SpineUITheme.LINE_SUBTLE, 1.2)

	_draw_constellation_canvas(font)
	_draw_inspector_panel(font)
	_draw_k_loadout_dock(font)

func _draw_constellation_canvas(font: Font) -> void:
	SpineUITheme.draw_chamfer_panel(self, MAP_RECT, Color(0.024, 0.032, 0.048, 0.96), SpineUITheme.BORDER_DIM, 12.0, 1.3)

	# 左右分支派系标题（配菱形◆ / 三角▲形状双编码）
	SpineUITheme.draw_faction_shape(self, Vector2(158, 150), 6.0, "cyber")
	draw_string(font, Vector2(172, 156), "赛博路线 (自下而上解锁)", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SpineUITheme.INTERACT_CYAN)

	SpineUITheme.draw_faction_shape(self, Vector2(490, 150), 6.0, "flesh")
	draw_string(font, Vector2(504, 156), "血肉路线 (自下而上解锁)", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SpineUITheme.DANGER_RED)

	# 中央脊椎主轴（紧凑有力，无交叉斜线！）
	var spine_top = 186.0
	var spine_bot = 590.0
	draw_line(Vector2(SPINE_X, spine_top), Vector2(SPINE_X, spine_bot), Color(0.24, 0.48, 0.62, 0.40), 7.0)
	draw_line(Vector2(SPINE_X, spine_top), Vector2(SPINE_X, spine_bot), Color(0.55, 0.88, 0.96, 0.65), 2.0)
	for v in range(8):
		var vy = lerpf(spine_top + 16.0, spine_bot - 16.0, float(v) / 7.0)
		var vw = 28.0 - abs(float(v) - 3.5) * 1.8
		var v_pts = PackedVector2Array([
			Vector2(SPINE_X - vw, vy - 3.5), Vector2(SPINE_X - vw * 0.45, vy - 8.5),
			Vector2(SPINE_X + vw * 0.45, vy - 8.5), Vector2(SPINE_X + vw, vy - 3.5),
			Vector2(SPINE_X + vw * 0.55, vy + 7.0), Vector2(SPINE_X - vw * 0.55, vy + 7.0),
		])
		draw_colored_polygon(v_pts, Color(0.08, 0.14, 0.22, 0.94))
		var vc = v_pts.duplicate()
		vc.append(v_pts[0])
		draw_polyline(vc, Color(0.32, 0.62, 0.78, 0.55), 1.4, true)

	# 单向无交叉递进箭头连线（根部 -> 1阶 -> 2阶 -> 3阶）
	_draw_directed_link(SPINE_ROOT_L, NODE_LAYOUT["cyber_1"]["pos"], SaveManager.has_evo_node("cyber_1"), SpineUITheme.INTERACT_CYAN, false)
	_draw_directed_link(NODE_LAYOUT["cyber_1"]["pos"], NODE_LAYOUT["cyber_2"]["pos"], SaveManager.has_evo_node("cyber_2"), SpineUITheme.INTERACT_CYAN, true)
	_draw_directed_link(NODE_LAYOUT["cyber_2"]["pos"], NODE_LAYOUT["cyber_3"]["pos"], SaveManager.has_evo_node("cyber_3"), SpineUITheme.INTERACT_CYAN, true)

	_draw_directed_link(SPINE_ROOT_R, NODE_LAYOUT["flesh_1"]["pos"], SaveManager.has_evo_node("flesh_1"), SpineUITheme.DANGER_RED, false)
	_draw_directed_link(NODE_LAYOUT["flesh_1"]["pos"], NODE_LAYOUT["flesh_2"]["pos"], SaveManager.has_evo_node("flesh_2"), SpineUITheme.DANGER_RED, true)
	_draw_directed_link(NODE_LAYOUT["flesh_2"]["pos"], NODE_LAYOUT["flesh_3"]["pos"], SaveManager.has_evo_node("flesh_3"), SpineUITheme.DANGER_RED, true)

	for nid in NODE_LAYOUT.keys():
		_draw_star_node(font, nid)

	if _kb_row <= 2:
		var sel_id = _get_selected_node_id()
		var is_maj = bool(NODE_LAYOUT[sel_id]["major"])
		_draw_tactical_brackets(_cursor_pos, 52.0 if is_maj else 42.0, SpineUITheme.SELECT_GOLD)

	draw_string(font, Vector2(146, 622), "[WASD] 选择    [J / 空格] 点亮    [K] 切换主动技", HORIZONTAL_ALIGNMENT_LEFT, 520.0, 13, SpineUITheme.TEXT_MUTED)

func _draw_directed_link(a: Vector2, b: Vector2, active: bool, accent: Color, show_arrow: bool) -> void:
	var dir = (b - a).normalized()
	var p_start = a + dir * (40.0 if show_arrow else 4.0)
	var p_end = b - dir * 44.0
	var col = Color(accent.r, accent.g, accent.b, 0.85 if active else 0.32)
	draw_line(p_start, p_end, col, 3.6 if active else 2.0)

	if show_arrow:
		# 中点醒目单向递进箭头 ▶，一眼看懂自下往上解锁顺序！
		var mid = (p_start + p_end) * 0.5 + dir * 5.0
		var perp = Vector2(-dir.y, dir.x)
		var arr_col = SpineUITheme.TEXT_PRIMARY if active else Color(0.55, 0.65, 0.78, 0.72)
		draw_colored_polygon(PackedVector2Array([
			mid + dir * 7.0,
			mid - dir * 6.0 + perp * 6.5,
			mid - dir * 6.0 - perp * 6.5,
		]), arr_col)

func _draw_star_node(font: Font, nid: String) -> void:
	var layout = NODE_LAYOUT[nid]
	var nd = SkillTreeDB.get_node_data(nid)
	var pos: Vector2 = layout["pos"]
	var is_cyber = (nd["branch"] == "cyber")
	var accent = SpineUITheme.INTERACT_CYAN if is_cyber else SpineUITheme.DANGER_RED
	var is_major = bool(layout["major"])
	var unlocked = SaveManager.has_evo_node(nid)
	var can_buy = SaveManager.can_unlock_node(nid)
	var uk: String = str(nd.get("unlocks_k", ""))
	var is_k_equipped = (uk != "" and SaveManager.equipped_k_skill == uk)
	var is_selected = (_kb_row <= 2 and _get_selected_node_id() == nid)

	var r_outer = (46.0 if is_major else 36.0) + (3.0 if is_selected else 0.0)
	var sides = 8 if is_major else 6
	var rot = PI / 8.0 if is_major else PI / 6.0

	# 三态完全不同的形状与边框结构（已点亮=实心发光 | 可点亮=双环呼吸 | 未解锁=暗底+锁头）
	if unlocked:
		draw_circle(pos, r_outer + 11.0, Color(accent.r, accent.g, accent.b, 0.15))
		var fill_u = Color(accent.r * 0.30, accent.g * 0.30, accent.b * 0.36, 0.98)
		var bdr_u = SpineUITheme.SELECT_GOLD if (is_k_equipped or is_selected) else accent
		_draw_reg_poly(pos, r_outer, sides, rot, fill_u, bdr_u, 3.2)
		_draw_node_glyph(nid, pos, SpineUITheme.TEXT_PRIMARY)
	elif can_buy:
		var buy_p = 0.5 + 0.5 * sin(_anim_t * 5.0)
		draw_arc(pos, r_outer + 7.0, 0.0, TAU, 28, Color(1.0, 0.85, 0.24, 0.30 + 0.45 * buy_p), 2.2, true)
		_draw_reg_poly(pos, r_outer, sides, rot, SpineUITheme.BG_CARD_ACTIVE, SpineUITheme.SELECT_GOLD if is_selected else SpineUITheme.BORDER_LIGHT, 2.4)
		_draw_node_glyph(nid, pos, accent)
	else:
		_draw_reg_poly(pos, r_outer, sides, rot, SpineUITheme.BG_CARD, SpineUITheme.SELECT_GOLD if is_selected else SpineUITheme.BORDER_DIM, 1.6)
		# 未解锁节点正中央直接画清晰矢量锁头，零歧义！
		SpineUITheme.draw_lock_icon(self, pos, 14.0, SpineUITheme.TEXT_MUTED)

	var short_titles = {
		"cyber_1": "Ⅰ · 超频预判",
		"cyber_2": "Ⅱ · 磁轨贯穿炮",
		"cyber_3": "Ⅲ · 延迟次元斩",
		"flesh_1": "Ⅰ · 狂暴骨甲",
		"flesh_2": "Ⅱ · 血肉骨刺",
		"flesh_3": "Ⅲ · 全垒打轰飞",
	}
	var lbl_col = SpineUITheme.TEXT_PRIMARY if (unlocked or can_buy) else SpineUITheme.TEXT_MUTED
	draw_string(font, pos + Vector2(-88, r_outer + 26), short_titles.get(nid, nd["name"]), HORIZONTAL_ALIGNMENT_CENTER, 176, 14, lbl_col)

	if is_major:
		var badge_p = pos + Vector2(r_outer - 4, -r_outer + 4)
		draw_circle(badge_p, 13.0, SpineUITheme.SELECT_GOLD if is_k_equipped else (accent if unlocked else SpineUITheme.BG_PANEL))
		draw_string(font, badge_p + Vector2(-12, 5), "K", HORIZONTAL_ALIGNMENT_CENTER, 24, 14, Color(0.03, 0.04, 0.07) if (unlocked or is_k_equipped) else SpineUITheme.TEXT_MUTED)
	elif not unlocked:
		draw_string(font, pos + Vector2(-36, -r_outer - 8), "%d EP" % int(nd["cost"]), HORIZONTAL_ALIGNMENT_CENTER, 72, 13, SpineUITheme.TEXT_PRIMARY if can_buy else SpineUITheme.TEXT_MUTED)

func _draw_node_glyph(nid: String, p: Vector2, c: Color) -> void:
	match nid:
		"cyber_1":
			draw_arc(p, 14.0, -PI * 0.75, PI * 0.75, 16, c, 2.8, true)
			draw_line(p + Vector2(-9, 0), p + Vector2(9, 0), c, 2.2)
			draw_line(p + Vector2(0, -9), p + Vector2(0, 9), c, 2.2)
		"cyber_2":
			SpineUITheme.draw_skill_icon(self, p, 19.0, "railgun", c)
		"cyber_3":
			draw_line(p + Vector2(-13, -13), p + Vector2(13, 13), c, 3.0)
			draw_line(p + Vector2(-13, 13), p + Vector2(13, -13), c, 3.0)
			draw_circle(p, 4.0, c)
		"flesh_1":
			var s_pts = PackedVector2Array([p + Vector2(0, -14), p + Vector2(12, -5), p + Vector2(8, 10), p + Vector2(0, 15), p + Vector2(-8, 10), p + Vector2(-12, -5), p + Vector2(0, -14)])
			draw_polyline(s_pts, c, 2.8, true)
		"flesh_2":
			SpineUITheme.draw_skill_icon(self, p, 19.0, "bonestorm", c)
		"flesh_3":
			draw_circle(p + Vector2(5, -4), 8.0, c)
			draw_line(p + Vector2(-15, 11), p + Vector2(2, -2), c, 3.8)

func _draw_tactical_brackets(c: Vector2, r: float, col: Color) -> void:
	var b = r + sin(_anim_t * 7.0) * 2.5
	var l = 11.0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner = c + Vector2(sx * b, sy * b)
			draw_line(corner, corner - Vector2(sx * l, 0), col, 2.8)
			draw_line(corner, corner - Vector2(0, sy * l), col, 2.8)

func _draw_inspector_panel(font: Font) -> void:
	var nid = _get_selected_node_id()
	var nd = SkillTreeDB.get_node_data(nid)
	var is_cyber = (nd["branch"] == "cyber")
	var accent = SpineUITheme.INTERACT_CYAN if is_cyber else SpineUITheme.DANGER_RED
	var unlocked = SaveManager.has_evo_node(nid)
	var can_buy = SaveManager.can_unlock_node(nid)
	var uk: String = str(nd.get("unlocks_k", ""))

	SpineUITheme.draw_chamfer_panel(self, INSP_RECT, SpineUITheme.BG_PANEL, SpineUITheme.BORDER_LIGHT, 12.0, 1.4)

	SpineUITheme.draw_faction_shape(self, INSP_RECT.position + Vector2(26, 28), 5.5, "cyber" if is_cyber else "flesh")
	var branch_tag = "赛博 · 第 %d 阶" % int(nd["tier"]) if is_cyber else "血肉 · 第 %d 阶" % int(nd["tier"])
	draw_string(font, INSP_RECT.position + Vector2(40, 34), branch_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, accent)

	var status_txt = "已激活" if unlocked else ("可点亮 · %d EP" % int(nd["cost"]) if can_buy else "需 %d EP" % int(nd["cost"]))
	var status_col = SpineUITheme.CLEAR_GREEN if unlocked else (SpineUITheme.SELECT_GOLD if can_buy else SpineUITheme.TEXT_MUTED)
	draw_string(font, INSP_RECT.position + Vector2(240, 34), status_txt, HORIZONTAL_ALIGNMENT_RIGHT, 178, 14, status_col)

	draw_string(font, INSP_RECT.position + Vector2(22, 68), str(nd["name"]), HORIZONTAL_ALIGNMENT_LEFT, 396, 20, SpineUITheme.TEXT_PRIMARY)
	draw_line(INSP_RECT.position + Vector2(22, 84), INSP_RECT.position + Vector2(418, 84), SpineUITheme.LINE_SUBTLE, 1.2)

	SpineUITheme.draw_wrapped_text(self, font, INSP_RECT.position + Vector2(22, 114), str(nd["desc"]), 396.0, 15, 24.0, SpineUITheme.TEXT_SECONDARY)

	var act_txt = ""
	var act_col = SpineUITheme.TEXT_MUTED
	if unlocked:
		if uk != "":
			var eq = (SaveManager.equipped_k_skill == uk)
			act_txt = "已装配在 [K] 键" if eq else "[J / 点击] 装入 K 键"
			act_col = SpineUITheme.CLEAR_GREEN if eq else SpineUITheme.SELECT_GOLD
		else:
			act_txt = "✓ 被动已常驻生效"
			act_col = SpineUITheme.CLEAR_GREEN
	elif can_buy:
		act_txt = "[J / 点击] 消耗 %d EP 点亮" % int(nd["cost"])
		act_col = SpineUITheme.SELECT_GOLD
	else:
		var req: String = str(nd.get("req", ""))
		act_txt = "需先点亮上一阶节点" if (req != "" and not SaveManager.has_evo_node(req)) else "进化点不足 (需 %d EP)" % int(nd["cost"])

	SpineUITheme.draw_chamfer_panel(self, _btn_unlock_rect, SpineUITheme.BG_CARD, act_col, 8.0, 1.6)
	draw_string(font, Vector2(_btn_unlock_rect.position.x, _btn_unlock_rect.position.y + 27), act_txt, HORIZONTAL_ALIGNMENT_CENTER, _btn_unlock_rect.size.x, 15, act_col)

func _draw_k_loadout_dock(font: Font) -> void:
	SpineUITheme.draw_chamfer_panel(self, KDOCK_RECT, SpineUITheme.BG_PANEL, SpineUITheme.BORDER_DIM, 12.0, 1.3)
	draw_string(font, KDOCK_RECT.position + Vector2(22, 34), "K 键主动技槽", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SpineUITheme.TEXT_SECONDARY)
	draw_string(font, KDOCK_RECT.position + Vector2(236, 34), "按 [K] 或 [1/2] 切换", HORIZONTAL_ALIGNMENT_RIGHT, 184, 13, SpineUITheme.TEXT_MUTED)

	var k_entries = [
		{"id": "railgun", "title": "[1] 磁轨贯穿炮", "cd": "11s · 穿排破盾", "fac": "cyber", "glyph": "cyber_2"},
		{"id": "bonestorm", "title": "[2] 血肉骨刺", "cd": "12s · 震晕回血", "fac": "flesh", "glyph": "flesh_2"},
	]
	for i in range(2):
		var ke = k_entries[i]
		var kid: String = ke["id"]
		var base_r: Rect2 = _k_card_rects[i]
		var is_unl = SaveManager.is_k_skill_unlocked(kid)
		var is_eq = (SaveManager.equipped_k_skill == kid)
		var is_focus = (_kb_row == 3 and _kb_col == i)

		var rect = SpineUITheme.draw_selectable_card(self, base_r, is_focus, 9.0)
		if is_eq and not is_focus:
			SpineUITheme.draw_chamfer_panel(self, rect, SpineUITheme.BG_CARD_ACTIVE, SpineUITheme.INTERACT_CYAN, 9.0, 1.8)

		if is_unl:
			_draw_node_glyph(ke["glyph"], rect.position + Vector2(rect.size.x * 0.5, 38), SpineUITheme.faction_color(ke["fac"]))
		else:
			SpineUITheme.draw_lock_icon(self, rect.position + Vector2(rect.size.x * 0.5, 38), 13.0, SpineUITheme.TEXT_MUTED)

		draw_string(font, rect.position + Vector2(8, 84), ke["title"], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 16, 15, SpineUITheme.TEXT_PRIMARY if is_unl else SpineUITheme.TEXT_MUTED)
		draw_string(font, rect.position + Vector2(8, 106), ke["cd"], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 16, 12, SpineUITheme.TEXT_SECONDARY if is_unl else SpineUITheme.TEXT_MUTED)

		var foot_txt = "已装备" if is_eq else ("按 %d 装备" % (i + 1) if is_unl else "2 阶解锁")
		var foot_col = SpineUITheme.CLEAR_GREEN if is_eq else (SpineUITheme.SELECT_GOLD if (is_focus and is_unl) else SpineUITheme.TEXT_MUTED)
		draw_string(font, rect.position + Vector2(8, 130), foot_txt, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 16, 13, foot_col)
