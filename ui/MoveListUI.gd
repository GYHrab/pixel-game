extends Control
class_name MoveListUI

# =============================================================================
# 《脊城》（SPINE CITY）1280×720 单键动态「技能与出招表」卡片（默认 [H] 呼出）
# -----------------------------------------------------------------------------
# - 实时读取当前主/副手武器、已装配 K 键进化技、U 键过载大招、已解锁被动节点
# - 所有按键帽实时联动 SettingsManager.get_key_label()，随改键动态更新
# - 呼出时自动暂停战斗，与暂停菜单/背包/进化树/结算页严格互斥
# =============================================================================

signal movelist_opened()

var _player: Node = null
var _is_open: bool = false
var can_open_callback: Callable = Callable()

const WIN_RECT := Rect2(210, 86, 860, 548)
const CLOSE_RECT := Rect2(926, 102, 118, 34)
const LEFT_COL_X: float = 238.0
const RIGHT_COL_X: float = 650.0
const COL_W: float = 392.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SpineUITheme.setup_hd_control(self, true)
	visible = false

func setup(player_node: Node) -> void:
	_player = player_node

func is_open() -> bool:
	return _is_open

func _get_toggle_key() -> int:
	return SettingsManager.get_movelist_keycode()

func get_toggle_key_label() -> String:
	return SettingsManager.get_movelist_key_label()

func open_movelist() -> void:
	if _is_open:
		return
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_tree().paused = true
	emit_signal("movelist_opened")
	JuiceManager.play_swing_sfx(1)
	queue_redraw()

func close_movelist() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	JuiceManager.play_swing_sfx(1)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp: Vector2 = event.position
		if CLOSE_RECT.has_point(mp) or not WIN_RECT.has_point(mp):
			accept_event()
			close_movelist()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var phys: int = int(event.physical_keycode)
	var toggle_key: int = _get_toggle_key()

	if not _is_open:
		if phys != toggle_key:
			return
		if get_tree().paused:
			return
		if can_open_callback.is_valid() and not bool(can_open_callback.call()):
			return
		get_viewport().set_input_as_handled()
		open_movelist()
		return

	# 打开态消费全部键盘输入；按切换键或 Esc 关闭
	get_viewport().set_input_as_handled()
	if phys == KEY_ESCAPE or phys == toggle_key:
		close_movelist()

func _get_weapon_moves(wid: String) -> Array[Dictionary]:
	var k_atk = SettingsManager.get_key_label("attack")
	var k_skl = SettingsManager.get_key_label("skill")
	var k_down = SettingsManager.get_key_label("aim_down")
	match wid:
		"hammer":
			return [
				{"key": k_atk, "title": "三段重砸连击", "desc": "高削韧大范围挥砸 + 砸地波（伤害 2/3/5，强击退）"},
				{"key": "长按 " + k_atk, "title": "8方向震荡重锤", "desc": "蓄力砸出超大震荡波（4/6/8/10 伤，100% 破盾）"},
				{"key": k_skl, "title": "地裂重锤震荡", "desc": "猛踏砸地炸出双股熔岩波（4 伤 + 破盾 + 挑飞眩晕）"},
				{"key": "空中 %s+%s" % [k_down, k_atk], "title": "空中下劈弹跳", "desc": "命中敌人或障碍向上弹跳并重置空中机动"},
			]
		"spear":
			return [
				{"key": k_atk, "title": "三段穿刺连击", "desc": "长距直刺 + 二段连戳，远端枪尖触发暴击（1/2/3 伤）"},
				{"key": "长按 " + k_atk, "title": "8方向贯穿龙枪", "desc": "210px 直线贯穿突刺（3/5/7/8 伤 + 枪尖暴击）"},
				{"key": k_skl, "title": "疾风连环穿刺", "desc": "8 方向高速刺出 4 道音爆穿透枪芒（破盾 + 收招稳距）"},
				{"key": "空中 %s+%s" % [k_down, k_atk], "title": "空中下劈弹跳", "desc": "命中敌人或障碍向上弹跳并重置空中机动"},
			]
		_:
			return [
				{"key": k_atk, "title": "三段极速连斩", "desc": "0.14s 高频快斩，命中返技能 CD（伤害 1/1/2）"},
				{"key": "长按 " + k_atk, "title": "8方向拔刀居合", "desc": "蓄力突进居合斩穿敌阵（2/4/5/6 伤，满蓄破盾）"},
				{"key": k_skl, "title": "本能瞬移斩", "desc": "8 方向瞬移斩穿路径敌人（3 伤，击杀/弹反减 CD）"},
				{"key": "空中 %s+%s" % [k_down, k_atk], "title": "空中下劈弹跳", "desc": "命中敌人或障碍向上弹跳并重置空中机动"},
			]

func _get_weapon_ult_info(wid: String) -> Dictionary:
	var k_left = SettingsManager.get_key_label("move_left")
	var k_right = SettingsManager.get_key_label("move_right")
	match wid:
		"hammer":
			return {
				"name": "赤巢震岳 · 巨神三连崩山",
				"desc": "巨神战锤三连跳劈砸地（跃起按 [%s/%s] 控落点），喷发熔岩火柱并最高回 4 血" % [k_left, k_right],
				"col": SpineUITheme.DANGER_RED,
				"faction": "flesh",
			}
		"spear":
			return {
				"name": "曜石天罚 · 苍穹万枪齐射",
				"desc": "18 把战矛全屏洗地破盾，主矛贯天连锁引爆并清零 I/K/冲刺 CD + 1s 子弹时间",
				"col": SpineUITheme.INTERACT_CYAN,
				"faction": "cyber",
			}
		_:
			return {
				"name": "零号裁决 · 时停千刃界",
				"desc": "时停锁定全屏破盾定身，高速 12 连斩后收刀同帧引爆空间裂痕（20+ 总伤）",
				"col": SpineUITheme.SELECT_GOLD,
				"faction": "",
			}

func _draw() -> void:
	if not _is_open:
		return
	var font = ThemeDB.fallback_font
	if font == null:
		return

	draw_rect(Rect2(0.0, 0.0, SpineUITheme.HD_W, SpineUITheme.HD_H), Color(0.012, 0.016, 0.028, 0.80))
	SpineUITheme.draw_chamfer_panel(self, WIN_RECT, SpineUITheme.BG_PANEL_DEEP, SpineUITheme.BORDER_LIGHT, 16.0, 1.8)
	SpineUITheme.draw_corner_brackets(self, WIN_RECT.grow(-6.0), SpineUITheme.INTERACT_CYAN, 14.0, 2.0)

	# 顶栏
	draw_string(font, Vector2(WIN_RECT.position.x + 28.0, WIN_RECT.position.y + 42.0), "技能与出招表", HORIZONTAL_ALIGNMENT_LEFT, 260.0, 22, SpineUITheme.TEXT_PRIMARY)

	var toggle_lbl = get_toggle_key_label()
	SpineUITheme.draw_chamfer_panel(self, CLOSE_RECT, SpineUITheme.BG_CARD, SpineUITheme.BORDER_DIM, 8.0, 1.3)
	draw_string(font, Vector2(CLOSE_RECT.position.x, CLOSE_RECT.position.y + 23.0), "[%s/Esc] 关闭" % toggle_lbl, HORIZONTAL_ALIGNMENT_CENTER, CLOSE_RECT.size.x, 13, SpineUITheme.TEXT_SECONDARY)

	draw_line(
		Vector2(WIN_RECT.position.x + 28.0, WIN_RECT.position.y + 60.0),
		Vector2(WIN_RECT.end.x - 28.0, WIN_RECT.position.y + 60.0),
		SpineUITheme.LINE_SUBTLE,
		1.2
	)

	# 读取当前武器状态
	var active_wid = "katana"
	var has_offhand = false
	var offhand_wid = ""
	if is_instance_valid(_player) and "combat" in _player and _player.combat != null:
		active_wid = _player.combat.get_active_weapon_id()
		has_offhand = _player.combat.has_second_weapon()
		if has_offhand:
			offhand_wid = _player.combat.get_offhand_weapon_id()
	var w_data = WeaponDB.get_weapon(active_wid)
	var w_name = str(w_data.get("name", "输液架断刃"))

	# ===== 左列：当前武器出招 =====
	var hdr_y = WIN_RECT.position.y + 74.0
	var whdr_r = Rect2(LEFT_COL_X, hdr_y, COL_W, 52.0)
	SpineUITheme.draw_chamfer_panel(self, whdr_r, SpineUITheme.BG_CARD_ACTIVE, SpineUITheme.INTERACT_CYAN, 10.0, 1.6, SpineUITheme.INTERACT_CYAN)
	SpineUITheme.draw_weapon_icon(self, Vector2(whdr_r.position.x + 30.0, whdr_r.get_center().y), 1.05, active_wid, SpineUITheme.TEXT_PRIMARY)
	draw_string(font, Vector2(whdr_r.position.x + 58.0, whdr_r.position.y + 24.0), "当前主手：%s" % w_name, HORIZONTAL_ALIGNMENT_LEFT, 320.0, 16, SpineUITheme.TEXT_PRIMARY)
	if has_offhand:
		var off_name = str(WeaponDB.get_weapon(offhand_wid).get("short_name", offhand_wid))
		var k_sw = SettingsManager.get_key_label("switch_weapon")
		draw_string(font, Vector2(whdr_r.position.x + 58.0, whdr_r.position.y + 43.0), "副手：%s（按 [%s] 切换）" % [off_name, k_sw], HORIZONTAL_ALIGNMENT_LEFT, 320.0, 12, SpineUITheme.INTERACT_CYAN)
	else:
		draw_string(font, Vector2(whdr_r.position.x + 58.0, whdr_r.position.y + 43.0), "暂未携带副手武器（关卡武器架拾取）", HORIZONTAL_ALIGNMENT_LEFT, 320.0, 12, SpineUITheme.TEXT_MUTED)

	var moves = _get_weapon_moves(active_wid)
	var row_y = hdr_y + 64.0
	for mv in moves:
		var card_r = Rect2(LEFT_COL_X, row_y, COL_W, 74.0)
		_draw_move_card(font, card_r, str(mv["key"]), str(mv["title"]), str(mv["desc"]), SpineUITheme.INTERACT_CYAN, "")
		row_y += 84.0

	# ===== 右列：通用防御 + K 进化技 + U 大招 + 已激活被动 =====
	var k_parry = SettingsManager.get_key_label("parry")
	var k_atk = SettingsManager.get_key_label("attack")
	var k_dash = SettingsManager.get_key_label("dash")
	var k_evo = SettingsManager.get_key_label("evo_skill")
	var k_ult = SettingsManager.get_key_label("ultimate")

	var r_y = hdr_y
	_draw_move_card(
		font,
		Rect2(RIGHT_COL_X, r_y, COL_W, 72.0),
		k_parry,
		"精准弹反 · 满蓄反击",
		"受击瞬间按 [%s] 格挡近战/反弹子弹，随后按 [%s] 触发高伤破盾反击" % [k_parry, k_atk],
		SpineUITheme.SELECT_GOLD,
		""
	)
	r_y += 82.0

	_draw_move_card(
		font,
		Rect2(RIGHT_COL_X, r_y, COL_W, 64.0),
		k_dash,
		"神经冲刺闪避",
		"瞬时无敌位移并穿透敌人，用于规避红闪重击与调整站位",
		SpineUITheme.INTERACT_CYAN,
		""
	)
	r_y += 74.0

	# K 键进化主动技
	var k_id = SaveManager.equipped_k_skill
	if k_id != "":
		var kd = SkillTreeDB.get_k_skill_data(k_id)
		var knode = SkillTreeDB.get_node_data(str(kd.get("node_req", "")))
		var k_branch = str(kd.get("branch", "cyber"))
		var k_col = SpineUITheme.faction_color(k_branch)
		_draw_move_card(
			font,
			Rect2(RIGHT_COL_X, r_y, COL_W, 78.0),
			k_evo,
			"进化技 · %s" % str(kd.get("name", k_id)),
			str(knode.get("desc", "已装配进化主动技")),
			k_col,
			k_branch
		)
	else:
		_draw_move_card(
			font,
			Rect2(RIGHT_COL_X, r_y, COL_W, 78.0),
			k_evo,
			"进化主动技（未装配）",
			"在安全屋进化柱点亮 T2 节点并装配「磁轨贯穿炮」或「血肉骨刺爆发」",
			SpineUITheme.TEXT_MUTED,
			""
		)
	r_y += 88.0

	# U 键专属过载大招（随当前手持武器实时切换！）
	var u_info = _get_weapon_ult_info(active_wid)
	_draw_move_card(
		font,
		Rect2(RIGHT_COL_X, r_y, COL_W, 76.0),
		k_ult,
		"武器大招 · %s" % str(u_info["name"]),
		str(u_info["desc"]),
		u_info["col"],
		str(u_info["faction"])
	)
	r_y += 86.0

	# 已激活永久进化节点汇总条
	var pass_r = Rect2(RIGHT_COL_X, r_y, COL_W, 64.0)
	SpineUITheme.draw_chamfer_panel(self, pass_r, SpineUITheme.BG_CARD, SpineUITheme.BORDER_DIM, 8.0, 1.2)
	draw_string(font, Vector2(pass_r.position.x + 14.0, pass_r.position.y + 22.0), "已激活永久进化节点（%d）" % SaveManager.unlocked_nodes.size(), HORIZONTAL_ALIGNMENT_LEFT, pass_r.size.x - 28.0, 13, SpineUITheme.NATIVE_SILVER)
	if SaveManager.unlocked_nodes.is_empty():
		draw_string(font, Vector2(pass_r.position.x + 14.0, pass_r.position.y + 44.0), "暂未点亮节点（安全屋进化柱消耗 EP 解锁）", HORIZONTAL_ALIGNMENT_LEFT, pass_r.size.x - 28.0, 12, SpineUITheme.TEXT_MUTED)
	else:
		var names: PackedStringArray = []
		for nid in SaveManager.unlocked_nodes:
			var nd = SkillTreeDB.get_node_data(str(nid))
			if not nd.is_empty():
				names.append(str(nd.get("name", nid)))
		SpineUITheme.draw_wrapped_text(self, font, Vector2(pass_r.position.x + 14.0, pass_r.position.y + 42.0), " · ".join(names), pass_r.size.x - 28.0, 12, 16.0, SpineUITheme.TEXT_SECONDARY)

	# 底部提示栏
	var k_loadout = SettingsManager.get_key_label("toggle_loadout")
	draw_string(
		font,
		Vector2(WIN_RECT.position.x + 28.0, WIN_RECT.end.y - 20.0),
		"[%s / Esc] 关闭出招表     [%s] 随身整备     [Esc] 暂停与改键（以上键位已实时同步）" % [toggle_lbl, k_loadout],
		HORIZONTAL_ALIGNMENT_CENTER,
		WIN_RECT.size.x - 56.0,
		12,
		SpineUITheme.TEXT_MUTED
	)

func _draw_move_card(font: Font, r: Rect2, key_txt: String, title: String, desc: String, accent: Color, faction: String) -> void:
	SpineUITheme.draw_chamfer_panel(self, r, SpineUITheme.BG_CARD, SpineUITheme.BORDER_DIM, 8.0, 1.3, accent)
	var kw = SpineUITheme.draw_keycap(self, font, Vector2(r.position.x + 14.0, r.position.y + 10.0), key_txt, accent, 12, false)
	var title_x = r.position.x + 22.0 + kw
	if faction == "cyber" or faction == "flesh":
		SpineUITheme.draw_faction_shape(self, Vector2(title_x + 5.0, r.position.y + 20.0), 5.0, faction)
		title_x += 15.0
	draw_string(font, Vector2(title_x, r.position.y + 25.0), title, HORIZONTAL_ALIGNMENT_LEFT, r.end.x - title_x - 10.0, 14, SpineUITheme.TEXT_PRIMARY)
	SpineUITheme.draw_wrapped_text(self, font, Vector2(r.position.x + 14.0, r.position.y + 47.0), desc, r.size.x - 28.0, 12, 16.0, SpineUITheme.TEXT_SECONDARY)
