extends Control
class_name SkillTreeUI

# 《脊城》脊柱神经星图进化界面（黑神话：悟空星图布局 × 九日/赛博2077 暗黑遥测美学）
# 彻底摒弃廉价矩形按钮堆砌，采用全自定义矢量绘制：
# 1) 左侧：人体脊椎中轴解剖剪影 + 赛博(左青)/血肉(右绯)对称星图 + 流动神经脉冲 + 专属矢量图标节点
# 2) 右上：切角遥测详情解析舱（Inspector Panel）
# 3) 右下：常驻专属【K 键主动技装配槽】（支持按 K 一键轮换、按 1/2 直装、WASD 选卡或鼠标直点！）

signal tree_closed()

var sandbox_mode: bool = false
var _is_open: bool = false

# 键盘光标：col 0=左(赛博), 1=右(血肉)；row 0=1阶, 1=2阶, 2=3阶, 3=右下角 K 键装配槽！
var _kb_col: int = 0
var _kb_row: int = 0
var _anim_t: float = 0.0
var _cursor_pos: Vector2 = Vector2(120, 220)

const COL_CYBER: Color = Color(0.22, 0.95, 1.0)
const COL_FLESH: Color = Color(1.0, 0.24, 0.44)
const COL_GOLD: Color = Color(1.0, 0.90, 0.36)
const COL_BG: Color = Color(0.028, 0.033, 0.050, 0.97)

# 面板与三大分区局部坐标（基于 640x360 视口居中：22, 16, 596x328）
const PANEL_RECT: Rect2 = Rect2(22, 16, 596, 328)
const MAP_RECT: Rect2 = Rect2(34, 54, 332, 278)
const INSP_RECT: Rect2 = Rect2(376, 54, 230, 154)
const KDOCK_RECT: Rect2 = Rect2(376, 216, 230, 116)

# 顶栏交互热区与右下按钮热区
var _btn_test_ep_rect: Rect2 = Rect2(364, 23, 74, 22)
var _btn_refund_rect: Rect2 = Rect2(444, 23, 76, 22)
var _btn_close_rect: Rect2 = Rect2(526, 23, 80, 22)
var _btn_unlock_rect: Rect2 = Rect2(388, 176, 206, 24)
var _k_card_rects: Array[Rect2] = [
	Rect2(386, 244, 101, 78),
	Rect2(495, 244, 101, 78),
]

# 6 个星图节点在屏幕上的精确几何坐标（左翼赛博弧线 vs 右翼血肉弧线，围绕脊椎中轴 x=200 展开）
const SPINE_X: float = 200.0
const NODE_LAYOUT: Dictionary = {
	"cyber_1": {"pos": Vector2(132, 268), "col": 0, "row": 0, "major": false},
	"cyber_2": {"pos": Vector2(88, 184),  "col": 0, "row": 1, "major": true},
	"cyber_3": {"pos": Vector2(126, 102), "col": 0, "row": 2, "major": false},
	"flesh_1": {"pos": Vector2(268, 268), "col": 1, "row": 0, "major": false},
	"flesh_2": {"pos": Vector2(312, 184), "col": 1, "row": 1, "major": true},
	"flesh_3": {"pos": Vector2(274, 102), "col": 1, "row": 2, "major": false},
}
const SPINE_ROOTS: Dictionary = {
	"cyber_1": Vector2(SPINE_X - 10, 286),
	"flesh_1": Vector2(SPINE_X + 10, 286),
	"cyber_2": Vector2(SPINE_X - 12, 198),
	"flesh_2": Vector2(SPINE_X + 12, 198),
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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
			if mp.distance_to(d["pos"]) <= (26.0 if d["major"] else 21.0):
				if _kb_col != d["col"] or _kb_row != d["row"]:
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
			if mp.distance_to(d["pos"]) <= (26.0 if d["major"] else 21.0):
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
			# 星图上方是 3阶(row=2)，下方是 1阶(row=0)，再往下是 K 装配槽(row=3)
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
		elif event.physical_keycode == KEY_F3 and (sandbox_mode or SaveManager.DEBUG_ALLOW_EP_CHEAT):
			SaveManager.evo_points += 10
			SaveManager.emit_signal("save_changed")
			JuiceManager.play_charge_ready_sfx(2)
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
		# 贴心引导：如果还没解锁，把光标跳到对应的 2 阶节点上提醒玩家点亮！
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

# =========================================================================
# 几何切角框与多边形绘制工具
# =========================================================================
func _draw_chamfer_box(r: Rect2, cut: float, fill: Color, border: Color, border_w: float = 1.4) -> void:
	var x0 = r.position.x
	var y0 = r.position.y
	var x1 = r.end.x
	var y1 = r.end.y
	var pts = PackedVector2Array([
		Vector2(x0 + cut, y0),
		Vector2(x1 - cut, y0),
		Vector2(x1, y0 + cut),
		Vector2(x1, y1 - cut),
		Vector2(x1 - cut, y1),
		Vector2(x0 + cut, y1),
		Vector2(x0, y1 - cut),
		Vector2(x0, y0 + cut),
	])
	draw_colored_polygon(pts, fill)
	var closed = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, border, border_w)

func _draw_reg_poly(center: Vector2, radius: float, sides: int, rot: float, fill: Color, border: Color, bw: float = 1.6) -> void:
	var pts = PackedVector2Array()
	for i in range(sides):
		var a = rot + float(i) * (TAU / float(sides))
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	draw_colored_polygon(pts, fill)
	var closed = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, border, bw)

func _draw() -> void:
	if not _is_open:
		return
	var font = ThemeDB.fallback_font
	if font == null:
		return

	# 全屏深暗背景压暗遮罩
	draw_rect(Rect2(0, 0, 640, 360), Color(0.01, 0.012, 0.020, 0.78))

	# 主切角终端框
	_draw_chamfer_box(PANEL_RECT, 10.0, COL_BG, Color(0.24, 0.72, 0.78, 0.72), 1.6)

	# 顶部标题栏 + 醒目 EP 徽章 + 操作按钮
	draw_string(font, Vector2(36, 36), "SPINE NEURAL ATLAS // 脊柱进化星图", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.38, 0.98, 0.88))
	var ep_box = Rect2(256, 22, 98, 23)
	_draw_chamfer_box(ep_box, 5.0, Color(0.06, 0.14, 0.14, 0.95), COL_GOLD, 1.4)
	draw_string(font, Vector2(262, 37), "✦ %d EP [档%d]" % [SaveManager.evo_points, SaveManager.active_slot], HORIZONTAL_ALIGNMENT_CENTER, 86, 9, COL_GOLD)

	if sandbox_mode:
		_draw_chamfer_box(_btn_test_ep_rect, 4.0, Color(0.06, 0.16, 0.14, 0.95), Color(0.35, 1.0, 0.75, 0.85), 1.2)
		draw_string(font, _btn_test_ep_rect.position + Vector2(4, 15), "+10测试EP", HORIZONTAL_ALIGNMENT_CENTER, _btn_test_ep_rect.size.x - 8, 8, Color(0.45, 1.0, 0.80))

	_draw_chamfer_box(_btn_refund_rect, 4.0, Color(0.11, 0.09, 0.05, 0.95), Color(1.0, 0.78, 0.28, 0.75), 1.2)
	draw_string(font, _btn_refund_rect.position + Vector2(4, 15), "[R] 免费洗点", HORIZONTAL_ALIGNMENT_CENTER, _btn_refund_rect.size.x - 8, 8, Color(1.0, 0.86, 0.42))

	_draw_chamfer_box(_btn_close_rect, 4.0, Color(0.07, 0.08, 0.12, 0.95), Color(0.55, 0.65, 0.78, 0.75), 1.2)
	draw_string(font, _btn_close_rect.position + Vector2(4, 15), "[E/Esc] 关闭", HORIZONTAL_ALIGNMENT_CENTER, _btn_close_rect.size.x - 8, 8, Color(0.82, 0.88, 0.96))

	draw_line(Vector2(34, 49), Vector2(606, 49), Color(0.25, 0.75, 0.82, 0.28), 1.0)

	# 1. 左侧：脊柱神经星图画布
	_draw_constellation_canvas(font)
	# 2. 右上：选中节点遥测详情舱
	_draw_inspector_panel(font)
	# 3. 右下：常驻专属【K 键主动技装配槽】
	_draw_k_loadout_dock(font)

func _draw_constellation_canvas(font: Font) -> void:
	_draw_chamfer_box(MAP_RECT, 8.0, Color(0.018, 0.022, 0.036, 0.96), Color(0.20, 0.36, 0.48, 0.55), 1.2)

	# 底层战术坐标暗格线
	var gx = MAP_RECT.position.x + 28.0
	while gx < MAP_RECT.end.x - 8.0:
		draw_line(Vector2(gx, MAP_RECT.position.y + 4), Vector2(gx, MAP_RECT.end.y - 4), Color(0.25, 0.55, 0.70, 0.05), 1.0)
		gx += 28.0
	var gy = MAP_RECT.position.y + 28.0
	while gy < MAP_RECT.end.y - 8.0:
		draw_line(Vector2(MAP_RECT.position.x + 4, gy), Vector2(MAP_RECT.end.x - 4, gy), Color(0.25, 0.55, 0.70, 0.05), 1.0)
		gy += 28.0

	# 左右分支顶部派系烙印标题
	draw_string(font, Vector2(46, 72), "◆ 曜石 · 赛博神经束", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COL_CYBER)
	draw_string(font, Vector2(246, 72), "赤巢 · 血肉畸变束 ◆", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COL_FLESH)

	# 中轴：人体机械脊椎骨解剖剪影（9 节发光椎骨 + 中央脊髓脉冲束！）
	var spine_top = 84.0
	var spine_bot = 312.0
	draw_line(Vector2(SPINE_X, spine_top), Vector2(SPINE_X, spine_bot), Color(0.22, 0.52, 0.58, 0.42), 4.0)
	draw_line(Vector2(SPINE_X, spine_top), Vector2(SPINE_X, spine_bot), Color(0.55, 0.96, 0.92, 0.65), 1.4)
	for v in range(9):
		var vy = lerpf(spine_top + 10.0, spine_bot - 10.0, float(v) / 8.0)
		var vw = 18.0 - abs(float(v) - 4.0) * 1.1
		var pulse_v = 0.5 + 0.5 * sin(_anim_t * 3.5 - float(v) * 0.55)
		var v_pts = PackedVector2Array([
			Vector2(SPINE_X - vw, vy - 2.0),
			Vector2(SPINE_X - vw * 0.45, vy - 5.2),
			Vector2(SPINE_X + vw * 0.45, vy - 5.2),
			Vector2(SPINE_X + vw, vy - 2.0),
			Vector2(SPINE_X + vw * 0.55, vy + 4.2),
			Vector2(SPINE_X - vw * 0.55, vy + 4.2),
		])
		draw_colored_polygon(v_pts, Color(0.08, 0.16, 0.22, 0.92))
		var v_closed = v_pts.duplicate()
		v_closed.append(v_pts[0])
		draw_polyline(v_closed, Color(0.30, 0.78, 0.82, 0.35 + pulse_v * 0.35), 1.1)
		draw_circle(Vector2(SPINE_X, vy - 0.5), 2.2, Color(0.45, 1.0, 0.90, 0.55 + pulse_v * 0.45))

	# 神经光纤连线（脊椎根部 -> 1阶 -> 2阶 -> 3阶，已解锁路径有流动脉冲光子！）
	_draw_neural_link(SPINE_ROOTS["cyber_1"], NODE_LAYOUT["cyber_1"]["pos"], SaveManager.has_evo_node("cyber_1"), COL_CYBER)
	_draw_neural_link(SPINE_ROOTS["cyber_2"], NODE_LAYOUT["cyber_2"]["pos"], SaveManager.has_evo_node("cyber_2"), COL_CYBER, true)
	_draw_neural_link(NODE_LAYOUT["cyber_1"]["pos"], NODE_LAYOUT["cyber_2"]["pos"], SaveManager.has_evo_node("cyber_2"), COL_CYBER)
	_draw_neural_link(NODE_LAYOUT["cyber_2"]["pos"], NODE_LAYOUT["cyber_3"]["pos"], SaveManager.has_evo_node("cyber_3"), COL_CYBER)

	_draw_neural_link(SPINE_ROOTS["flesh_1"], NODE_LAYOUT["flesh_1"]["pos"], SaveManager.has_evo_node("flesh_1"), COL_FLESH)
	_draw_neural_link(SPINE_ROOTS["flesh_2"], NODE_LAYOUT["flesh_2"]["pos"], SaveManager.has_evo_node("flesh_2"), COL_FLESH, true)
	_draw_neural_link(NODE_LAYOUT["flesh_1"]["pos"], NODE_LAYOUT["flesh_2"]["pos"], SaveManager.has_evo_node("flesh_2"), COL_FLESH)
	_draw_neural_link(NODE_LAYOUT["flesh_2"]["pos"], NODE_LAYOUT["flesh_3"]["pos"], SaveManager.has_evo_node("flesh_3"), COL_FLESH)

	# 绘制 6 个星图几何节点
	for nid in NODE_LAYOUT.keys():
		_draw_star_node(font, nid)

	# 绘制战术锁定十字游标（当光标在星图上时围绕节点旋转呼吸！）
	if _kb_row <= 2:
		var sel_id = _get_selected_node_id()
		var is_maj = bool(NODE_LAYOUT[sel_id]["major"])
		_draw_tactical_brackets(_cursor_pos, 29.0 if is_maj else 23.0, COL_GOLD)

	draw_string(font, Vector2(44, 324), "[W/A/S/D] 游走星图与 K 槽   [J/空格] 点亮   [K] 一键换 K 技能", HORIZONTAL_ALIGNMENT_LEFT, 316, 7, Color(0.54, 0.66, 0.76))

func _draw_neural_link(a: Vector2, b: Vector2, active: bool, accent: Color, thin_rib: bool = false) -> void:
	var base_c = Color(accent.r, accent.g, accent.b, 0.78 if active else 0.18)
	if thin_rib:
		base_c.a *= 0.45
	draw_line(a, b, base_c, (2.4 if active else 1.2) * (0.7 if thin_rib else 1.0))
	if active:
		draw_line(a, b, Color(1.0, 1.0, 1.0, 0.45 if not thin_rib else 0.2), 1.0)
		var prog = fmod(_anim_t * 0.85, 1.0)
		var spark_p = a.lerp(b, prog)
		draw_circle(spark_p, 2.6 if not thin_rib else 1.8, Color(1.0, 0.96, 0.72, 0.95))

func _draw_star_node(font: Font, nid: String) -> void:
	var layout = NODE_LAYOUT[nid]
	var nd = SkillTreeDB.get_node_data(nid)
	var pos: Vector2 = layout["pos"]
	var is_cyber = (nd["branch"] == "cyber")
	var accent = COL_CYBER if is_cyber else COL_FLESH
	var is_major = bool(layout["major"])
	var unlocked = SaveManager.has_evo_node(nid)
	var can_buy = SaveManager.can_unlock_node(nid)
	var uk: String = str(nd.get("unlocks_k", ""))
	var is_k_equipped = (uk != "" and SaveManager.equipped_k_skill == uk)

	var r_outer = 23.0 if is_major else 17.5
	var sides = 8 if is_major else (4 if int(nd["tier"]) == 3 else 6)
	var rot = PI / 8.0 if is_major else (0.0 if sides == 4 else PI / 6.0)

	# 外发光晕
	if unlocked:
		var halo_p = 0.75 + 0.25 * sin(_anim_t * 4.0)
		draw_circle(pos, r_outer + 7.0, Color(accent.r, accent.g, accent.b, 0.16 * halo_p))
	elif can_buy:
		var buy_p = 0.5 + 0.5 * sin(_anim_t * 5.5)
		draw_arc(pos, r_outer + 4.5, 0.0, TAU, 24, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.35 + 0.45 * buy_p), 1.4)

	var fill_c = Color(accent.r * 0.24, accent.g * 0.24, accent.b * 0.28, 0.96) if unlocked else (Color(0.06, 0.08, 0.12, 0.96) if can_buy else Color(0.03, 0.035, 0.05, 0.92))
	var border_c = (COL_GOLD if is_k_equipped else accent) if unlocked else (Color(accent.r, accent.g, accent.b, 0.78) if can_buy else Color(0.26, 0.30, 0.38, 0.55))
	_draw_reg_poly(pos, r_outer, sides, rot, fill_c, border_c, 2.2 if unlocked else 1.4)
	if is_major:
		_draw_reg_poly(pos, r_outer - 4.2, 8, rot, Color(0, 0, 0, 0), Color(border_c.r, border_c.g, border_c.b, 0.45), 1.0)

	# 绘制节点内部专属几何矢量图腾（6 个节点各不相同！）
	var glyph_c = Color(0.96, 0.98, 1.0, 0.96) if unlocked else (Color(accent.r, accent.g, accent.b, 0.90) if can_buy else Color(0.38, 0.44, 0.52, 0.65))
	_draw_node_glyph(nid, pos, glyph_c)

	# 节点下方简短标签 + 状态角标
	var short_titles = {
		"cyber_1": "Ⅰ·超频预判",
		"cyber_2": "Ⅱ·磁轨贯穿炮",
		"cyber_3": "Ⅲ·延迟次元斩",
		"flesh_1": "Ⅰ·狂暴骨甲",
		"flesh_2": "Ⅱ·血肉骨刺",
		"flesh_3": "Ⅲ·全垒打轰飞",
	}
	var lbl_col = accent if unlocked else (Color(0.88, 0.92, 0.98) if can_buy else Color(0.45, 0.50, 0.58))
	draw_string(font, pos + Vector2(-46, r_outer + 13), short_titles.get(nid, nd["name"]), HORIZONTAL_ALIGNMENT_CENTER, 92, 8, lbl_col)

	if is_major:
		var badge_p = pos + Vector2(r_outer - 2, -r_outer + 2)
		draw_circle(badge_p, 7.2, COL_GOLD if is_k_equipped else (accent if unlocked else Color(0.14, 0.17, 0.24)))
		draw_string(font, badge_p + Vector2(-4, 3), "K", HORIZONTAL_ALIGNMENT_CENTER, 8, 8, Color(0.04, 0.05, 0.08) if (unlocked or is_k_equipped) else Color(0.75, 0.82, 0.9))
	elif not unlocked:
		draw_string(font, pos + Vector2(-18, -r_outer - 4), "%dEP" % int(nd["cost"]), HORIZONTAL_ALIGNMENT_CENTER, 36, 7, COL_GOLD if can_buy else Color(0.42, 0.46, 0.54))

func _draw_node_glyph(nid: String, p: Vector2, c: Color) -> void:
	match nid:
		"cyber_1":
			# 弹反准星弧盾
			draw_arc(p, 7.5, -PI * 0.75, PI * 0.75, 14, c, 1.8)
			draw_line(p + Vector2(-5, 0), p + Vector2(5, 0), c, 1.4)
			draw_line(p + Vector2(0, -5), p + Vector2(0, 5), c, 1.4)
		"cyber_2":
			# 磁轨双平行贯穿电束
			draw_line(p + Vector2(-10, 4), p + Vector2(10, -6), c, 2.2)
			draw_line(p + Vector2(-8, 8), p + Vector2(12, -2), c, 1.4)
			draw_circle(p + Vector2(9, -5), 2.5, c)
		"cyber_3":
			# 十字次元裂星
			draw_line(p + Vector2(-8, -8), p + Vector2(8, 8), c, 2.0)
			draw_line(p + Vector2(-8, 8), p + Vector2(8, -8), c, 2.0)
			draw_circle(p, 2.4, c)
		"flesh_1":
			# 骨甲护盾重铠
			var shield_pts = PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, -3), p + Vector2(5, 6), p + Vector2(0, 9), p + Vector2(-5, 6), p + Vector2(-7, -3)])
			draw_polyline(shield_pts, c, 1.8)
			draw_line(shield_pts[5], shield_pts[0], c, 1.8)
		"flesh_2":
			# 8 向放射骨刺星暴
			for i in range(8):
				var a = float(i) * (TAU / 8.0)
				draw_line(p + Vector2(cos(a), sin(a)) * 3.0, p + Vector2(cos(a), sin(a)) * (10.5 if i % 2 == 0 else 7.5), c, 1.8)
		"flesh_3":
			# 全垒打重锤冲击彗星
			draw_circle(p + Vector2(3, -2), 4.5, c)
			draw_line(p + Vector2(-9, 6), p + Vector2(1, -1), c, 2.4)
			draw_arc(p + Vector2(3, -2), 8.0, -0.8, 1.4, 10, c, 1.4)

func _draw_tactical_brackets(c: Vector2, r: float, col: Color) -> void:
	var b = r + sin(_anim_t * 7.0) * 1.8
	var l = 6.5
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner = c + Vector2(sx * b, sy * b)
			draw_line(corner, corner - Vector2(sx * l, 0), col, 2.0)
			draw_line(corner, corner - Vector2(0, sy * l), col, 2.0)

func _draw_inspector_panel(font: Font) -> void:
	var nid = _get_selected_node_id()
	var nd = SkillTreeDB.get_node_data(nid)
	var is_cyber = (nd["branch"] == "cyber")
	var accent = COL_CYBER if is_cyber else COL_FLESH
	var unlocked = SaveManager.has_evo_node(nid)
	var can_buy = SaveManager.can_unlock_node(nid)
	var uk: String = str(nd.get("unlocks_k", ""))

	_draw_chamfer_box(INSP_RECT, 7.0, Color(0.022, 0.028, 0.044, 0.96), Color(accent.r, accent.g, accent.b, 0.65), 1.4)

	var branch_tag = "OBSIDIAN // 曜石赛博 · %d阶" % int(nd["tier"]) if is_cyber else "RED NEST // 赤巢血肉 · %d阶" % int(nd["tier"])
	draw_string(font, INSP_RECT.position + Vector2(12, 18), branch_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(accent.r, accent.g, accent.b, 0.85))

	var status_txt = "★ 已永久激活" if unlocked else ("可编译 · %d EP" % int(nd["cost"]) if can_buy else "🔒 需 %d EP" % int(nd["cost"]))
	var status_col = accent if unlocked else (COL_GOLD if can_buy else Color(0.55, 0.42, 0.46))
	draw_string(font, INSP_RECT.position + Vector2(122, 18), status_txt, HORIZONTAL_ALIGNMENT_RIGHT, 96, 8, status_col)

	draw_string(font, INSP_RECT.position + Vector2(12, 38), str(nd["name"]), HORIZONTAL_ALIGNMENT_LEFT, 206, 11, Color(0.96, 0.98, 1.0))
	draw_line(INSP_RECT.position + Vector2(12, 45), INSP_RECT.position + Vector2(218, 45), Color(accent.r, accent.g, accent.b, 0.28), 1.0)

	# 自动折行绘制清晰中文+数值效果说明
	_draw_wrapped_text(font, INSP_RECT.position + Vector2(12, 62), str(nd["desc"]), 204.0, 9, 14.5, Color(0.80, 0.86, 0.94))

	# 底部交互动作按钮条
	var act_txt = ""
	var act_col = accent
	if unlocked:
		if uk != "":
			var eq = (SaveManager.equipped_k_skill == uk)
			act_txt = "★ 当前已装在 [K] 键" if eq else "[J / 点击] 将此技能装入 K 键"
			act_col = COL_GOLD if not eq else accent
		else:
			act_txt = "✓ 被动效果已常驻生效"
			act_col = Color(0.45, 0.88, 0.72)
	elif can_buy:
		act_txt = "[J / 点击] 消耗 %d EP 点亮节点" % int(nd["cost"])
		act_col = COL_GOLD
	else:
		var req: String = str(nd.get("req", ""))
		if req != "" and not SaveManager.has_evo_node(req):
			act_txt = "需先点亮上一阶前置节点"
		else:
			act_txt = "进化点不足 (需 %d EP)" % int(nd["cost"])
		act_col = Color(0.46, 0.50, 0.58)

	_draw_chamfer_box(_btn_unlock_rect, 4.0, Color(act_col.r * 0.16, act_col.g * 0.16, act_col.b * 0.20, 0.95), Color(act_col.r, act_col.g, act_col.b, 0.80), 1.2)
	draw_string(font, _btn_unlock_rect.position + Vector2(4, 16), act_txt, HORIZONTAL_ALIGNMENT_CENTER, _btn_unlock_rect.size.x - 8, 8, act_col)

func _draw_wrapped_text(font: Font, pos: Vector2, txt: String, max_w: float, fsize: int, line_h: float, col: Color) -> void:
	var cur_line = ""
	var y_off = 0.0
	for i in range(txt.length()):
		var ch = txt.substr(i, 1)
		if ch == "\n":
			draw_string(font, pos + Vector2(0, y_off), cur_line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
			cur_line = ""
			y_off += line_h
			continue
		var candidate = cur_line + ch
		if font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x > max_w and cur_line != "":
			draw_string(font, pos + Vector2(0, y_off), cur_line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
			cur_line = ch
			y_off += line_h
		else:
			cur_line = candidate
	if cur_line != "":
		draw_string(font, pos + Vector2(0, y_off), cur_line, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)

func _draw_k_loadout_dock(font: Font) -> void:
	# 右下常驻专属【K 键主动技装配槽】—— 一眼看清并随时按 K / 1 / 2 / 点击切换 K 技能！
	_draw_chamfer_box(KDOCK_RECT, 7.0, Color(0.024, 0.030, 0.046, 0.97), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.58), 1.4)
	draw_string(font, KDOCK_RECT.position + Vector2(10, 18), "◆ K 键主动技装配槽", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COL_GOLD)
	draw_string(font, KDOCK_RECT.position + Vector2(118, 18), "按[K]或[1/2]秒换", HORIZONTAL_ALIGNMENT_RIGHT, 102, 7, Color(0.68, 0.78, 0.88))

	var k_entries = [
		{"id": "railgun", "title": "[1] 磁轨贯穿炮", "cd": "11s CD · 穿排破盾", "col": COL_CYBER, "glyph": "cyber_2"},
		{"id": "bonestorm", "title": "[2] 血肉骨刺", "cd": "12s CD · 震晕回血", "col": COL_FLESH, "glyph": "flesh_2"},
	]
	for i in range(2):
		var ke = k_entries[i]
		var kid: String = ke["id"]
		var rect: Rect2 = _k_card_rects[i]
		var accent: Color = ke["col"]
		var is_unl = SaveManager.is_k_skill_unlocked(kid)
		var is_eq = (SaveManager.equipped_k_skill == kid)
		var is_kb_focus = (_kb_row == 3 and _kb_col == i)

		var fill = Color(accent.r * 0.24, accent.g * 0.24, accent.b * 0.28, 0.96) if is_eq else Color(0.045, 0.055, 0.080, 0.95)
		var border = COL_GOLD if (is_eq or is_kb_focus) else (Color(accent.r, accent.g, accent.b, 0.65) if is_unl else Color(0.24, 0.28, 0.36, 0.55))
		_draw_chamfer_box(rect, 5.0, fill, border, 2.0 if (is_eq or is_kb_focus) else 1.2)

		var icon_c = accent if is_unl else Color(0.36, 0.40, 0.48)
		_draw_node_glyph(ke["glyph"], rect.position + Vector2(rect.size.x * 0.5, 22), icon_c)

		draw_string(font, rect.position + Vector2(4, 46), ke["title"], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 8, 8, Color(0.96, 0.98, 1.0) if is_unl else Color(0.46, 0.52, 0.60))
		draw_string(font, rect.position + Vector2(4, 58), ke["cd"], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 8, 7, Color(0.70, 0.78, 0.88) if is_unl else Color(0.38, 0.42, 0.50))

		var foot_txt = "★ 当前已装备" if is_eq else ("点击 / 按%d装备" % (i + 1) if is_unl else "🔒 未解锁(2阶)")
		var foot_col = COL_GOLD if is_eq else (accent if is_unl else Color(0.45, 0.46, 0.54))
		draw_string(font, rect.position + Vector2(4, 72), foot_txt, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 8, 7, foot_col)

		if is_kb_focus:
			_draw_tactical_brackets(rect.get_center(), 38.0, COL_GOLD)
