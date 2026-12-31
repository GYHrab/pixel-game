extends Control
class_name OnboardingHUD

# =============================================================================
# 《脊城》（SPINE CITY）1280×720 轻量非阻塞新手引导卡
# -----------------------------------------------------------------------------
# - mode == "safehouse"：刚进游戏在安全屋展示交互式基础教学（WASD / 跳跃 / 冲刺 / 攻击 / H出招表 / 出击）
#   每完成一项实时点亮绿勾 ✓，全部完成后自动淡出
# - mode == "ward"：第一关前两房（废料排口 / 黑市封锁前巷）展示实战提示（含 H 招式表 / L 弹反 / I 武器技 / U 大招）
#   离开前两房后自动隐藏，绝不遮挡后续战斗
# - 所有按键提示实时联动 SettingsManager.get_key_label()
# =============================================================================

var mode: String = "safehouse"  # "safehouse" | "ward"
var _player: Node = null
var _dismissed: bool = false
var _suppressed: bool = false
var _ward_room_index: int = 0   # 0 = 第1房, 1 = 第2房, >=2 隐藏

# 安全屋交互式完成进度
var _done_move: bool = false
var _done_jump: bool = false
var _done_dash: bool = false
var _done_attack: bool = false
var _done_movelist: bool = false
var _all_done_timer: float = 0.0

# 第一关前两房实战进度
var _done_parry: bool = false
var _done_skill: bool = false
var _done_ward_h: bool = false

const CARD_X: float = 918.0
const CARD_Y: float = 78.0
const CARD_W: float = 342.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SpineUITheme.setup_hd_control(self, true)
	if not SettingsManager.settings_changed.is_connected(queue_redraw):
		SettingsManager.settings_changed.connect(queue_redraw)

func setup(player_node: Node, guide_mode: String) -> void:
	_player = player_node
	mode = guide_mode
	_dismissed = false
	_all_done_timer = 0.0
	set_process(true)
	queue_redraw()

func set_suppressed(flag: bool) -> void:
	if _suppressed != flag:
		_suppressed = flag
		queue_redraw()

func set_ward_room_index(room_idx: int) -> void:
	if _ward_room_index != room_idx:
		_ward_room_index = room_idx
		queue_redraw()

func mark_movelist_opened() -> void:
	_done_movelist = true
	_done_ward_h = true
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if _dismissed or _suppressed:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if int(event.physical_keycode) == KEY_F4:
			_dismissed = true
			queue_redraw()

func _process(delta: float) -> void:
	if _dismissed or _suppressed or get_tree().paused:
		return

	var changed: bool = false
	if mode == "safehouse":
		if not _done_move and (Input.is_action_pressed("move_left") or Input.is_action_pressed("move_right")):
			_done_move = true
			changed = true
		if not _done_jump and Input.is_action_just_pressed("jump"):
			_done_jump = true
			changed = true
		if not _done_dash and Input.is_action_just_pressed("dash"):
			_done_dash = true
			changed = true
		if not _done_attack and Input.is_action_just_pressed("attack"):
			_done_attack = true
			changed = true
		if _done_move and _done_jump and _done_dash and _done_attack and _done_movelist:
			_all_done_timer += delta
			if _all_done_timer > 3.5:
				_dismissed = true
				set_process(false)
				changed = true
	elif mode == "ward":
		if _ward_room_index <= 1:
			if not _done_parry and Input.is_action_just_pressed("parry"):
				_done_parry = true
				changed = true
			if not _done_skill and Input.is_action_just_pressed("skill"):
				_done_skill = true
				changed = true

	if changed:
		queue_redraw()

func _draw() -> void:
	if _dismissed or _suppressed or get_tree().paused:
		return
	if mode == "ward" and _ward_room_index > 1:
		return
	if mode == "safehouse" and _all_done_timer > 3.5:
		return

	var font = ThemeDB.fallback_font
	if font == null:
		return

	var k_l = SettingsManager.get_key_label("move_left")
	var k_r = SettingsManager.get_key_label("move_right")
	var k_u = SettingsManager.get_key_label("aim_up")
	var k_d = SettingsManager.get_key_label("aim_down")
	var k_jmp = SettingsManager.get_key_label("jump")
	var k_dsh = SettingsManager.get_key_label("dash")
	var k_atk = SettingsManager.get_key_label("attack")
	var k_par = SettingsManager.get_key_label("parry")
	var k_skl = SettingsManager.get_key_label("skill")
	var k_ult = SettingsManager.get_key_label("ultimate")
	var k_int = SettingsManager.get_key_label("interact")
	var k_bag = SettingsManager.get_key_label("toggle_loadout")
	var k_h = SettingsManager.get_movelist_key_label()

	var title = ""
	var rows: Array[Dictionary] = []

	if mode == "safehouse":
		title = "新手操作教学（安全屋）"
		rows = [
			{"key": "%s/%s/%s/%s" % [k_u, k_l, k_d, k_r], "text": "移动与上下瞄准", "done": _done_move},
			{"key": k_jmp, "text": "跳跃 / 空中二段跳", "done": _done_jump},
			{"key": k_dsh, "text": "冲刺闪避（无敌穿怪）", "done": _done_dash},
			{"key": k_atk, "text": "连斩 / 长按蓄力破盾", "done": _done_attack},
			{"key": k_h, "text": "打开技能与出招表（查 I / U 招式）", "done": _done_movelist},
			{"key": k_int, "text": "前往右侧闸门出击进入第一关", "done": false},
		]
	elif _ward_room_index == 0:
		title = "前哨提示（1/2 · 废料排口）"
		rows = [
			{"key": "%s/%s" % [k_l, k_r], "text": "移动  [%s] 跳  [%s] 冲刺" % [k_jmp, k_dsh], "done": false},
			{"key": k_h, "text": "随时打开出招表（随手持武器切换）", "done": _done_ward_h},
			{"key": k_bag, "text": "随身整备页   [Esc] 暂停与改键", "done": false},
		]
	else:
		title = "实战提示（2/2 · 首次接敌）"
		rows = [
			{"key": k_atk, "text": "连击 / 长按蓄力破盾", "done": false},
			{"key": k_par, "text": "红闪瞬间弹反，接 [%s] 满蓄反击" % k_atk, "done": _done_parry},
			{"key": k_skl, "text": "释放当前武器主动技", "done": _done_skill},
			{"key": k_ult, "text": "过载 100%% 放武器大招（[%s] 查详情）" % k_h, "done": _done_ward_h},
		]

	var row_h = 28.0
	var card_h = 46.0 + float(rows.size()) * row_h + 20.0
	var card_y: float = 180.0 if mode == "ward" else CARD_Y
	var r = Rect2(CARD_X, card_y, CARD_W, card_h)

	SpineUITheme.draw_chamfer_panel(self, r, Color(0.028, 0.038, 0.060, 0.88), SpineUITheme.INTERACT_CYAN, 10.0, 1.4, SpineUITheme.INTERACT_CYAN)
	draw_string(font, Vector2(r.position.x + 14.0, r.position.y + 24.0), title, HORIZONTAL_ALIGNMENT_LEFT, 240.0, 14, SpineUITheme.TEXT_PRIMARY)
	draw_string(font, Vector2(r.end.x - 86.0, r.position.y + 23.0), "[F4] 隐藏", HORIZONTAL_ALIGNMENT_RIGHT, 74.0, 11, SpineUITheme.TEXT_MUTED)
	draw_line(
		Vector2(r.position.x + 12.0, r.position.y + 34.0),
		Vector2(r.end.x - 12.0, r.position.y + 34.0),
		SpineUITheme.LINE_SUBTLE,
		1.0
	)

	var y = r.position.y + 42.0
	for item in rows:
		var is_done = bool(item["done"])
		var k_txt = str(item["key"])
		var accent = SpineUITheme.CLEAR_GREEN if is_done else SpineUITheme.INTERACT_CYAN
		var kw = SpineUITheme.draw_keycap(self, font, Vector2(r.position.x + 14.0, y), k_txt, accent, 11, is_done)
		var txt_x = r.position.x + 22.0 + kw
		var txt_col = SpineUITheme.CLEAR_GREEN if is_done else SpineUITheme.TEXT_SECONDARY
		var suffix = " ✓" if is_done else ""
		draw_string(font, Vector2(txt_x, y + 14.5), str(item["text"]) + suffix, HORIZONTAL_ALIGNMENT_LEFT, r.end.x - txt_x - 10.0, 12, txt_col)
		y += row_h
