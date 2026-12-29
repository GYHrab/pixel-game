extends Node2D

# 《脊城》（SPINE CITY）— 主脑监控终端选人界面 + 5 秒黑屏终端开场演出
# 严格还原剧本第 3 节 3 行硬核档案与红/白/黄终端日志。

const CHAR_IDS: Array[String] = ["000", "liquidator", "boxer"]

var _selected_idx: int = 0
var _in_intro: bool = false
var _intro_timer: float = 0.0
var _intro_duration: float = 4.6
var _shake_hint: float = 0.0
var _locked_msg: String = ""
var _locked_timer: float = 0.0

func _ready() -> void:
	Engine.time_scale = 1.0
	queue_redraw()

func _process(delta: float) -> void:
	if _locked_timer > 0.0:
		_locked_timer = max(0.0, _locked_timer - delta)
		if _locked_timer <= 0.0:
			_locked_msg = ""
	if _shake_hint > 0.0:
		_shake_hint = max(0.0, _shake_hint - delta)

	if _in_intro:
		_intro_timer += delta
		if _intro_timer >= _intro_duration or (_intro_timer >= 0.45 and _any_confirm_just_pressed()):
			RunState.intro_played = true
			get_tree().change_scene_to_file("res://scenes/Safehouse.tscn")
			return
		queue_redraw()
		return

	if Input.is_action_just_pressed("switch_scene"):
		get_tree().change_scene_to_file("res://scenes/Sandbox.tscn")
		return

	if Input.is_action_just_pressed("move_left"):
		_selected_idx = (_selected_idx - 1 + CHAR_IDS.size()) % CHAR_IDS.size()
		JuiceManager.play_swing_sfx(false)
	elif Input.is_action_just_pressed("move_right"):
		_selected_idx = (_selected_idx + 1) % CHAR_IDS.size()
		JuiceManager.play_swing_sfx(false)
	elif _any_confirm_just_pressed():
		_try_confirm_character()

	queue_redraw()

func _any_confirm_just_pressed() -> bool:
	return (
		Input.is_action_just_pressed("jump")
		or Input.is_action_just_pressed("interact")
		or Input.is_action_just_pressed("attack")
		or Input.is_action_just_pressed("ui_accept")
	)

func _try_confirm_character() -> void:
	var cid = CHAR_IDS[_selected_idx]
	var meta = RunState.get_character_meta(cid)
	if not meta.get("playable", false):
		_locked_msg = "目标 [%s] 神经信号离线 — 当前仅 000号 可接入" % meta["name"]
		_locked_timer = 2.0
		_shake_hint = 0.22
		JuiceManager.play_parry_sfx(false)
		return
	RunState.reset_for_new_character(cid)
	JuiceManager.play_charge_ready_sfx(2)
	get_tree().change_scene_to_file("res://scenes/IntroCutscene.tscn")

func _draw() -> void:
	var vp = get_viewport_rect().size
	var w = vp.x
	var h = vp.y
	var font = ThemeDB.fallback_font

	# 纯黑底层 + 极淡扫描线
	draw_rect(Rect2(0, 0, w, h), Color(0.018, 0.022, 0.032, 1.0))
	for y in range(0, int(h), 4):
		draw_line(Vector2(0, y), Vector2(w, y), Color(0.0, 0.0, 0.0, 0.22), 1.0)

	if font == null:
		return

	if _in_intro:
		_draw_intro_sequence(w, h, font)
		return

	var pulse = 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.005)

	# 顶部主脑监控终端栏（去剧透，仅冷峻编号）
	draw_rect(Rect2(0, 0, w, 46), Color(0.03, 0.04, 0.06, 0.95))
	draw_line(Vector2(0, 46), Vector2(w, 46), Color(0.88, 0.18, 0.28, 0.75), 1.2)
	draw_string(font, Vector2(22, 22), "SPINE CITY // 脊城接入终端", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.25, 0.35, 0.95))
	draw_string(font, Vector2(22, 37), "SELECT SUBJECT  —  选择接入目标", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.55, 0.65, 0.75, 0.85))
	draw_string(font, Vector2(w - 190, 28), "SIGNAL ● ACTIVE", HORIZONTAL_ALIGNMENT_RIGHT, 168, 9, Color(1.0, 0.25, 0.32, pulse))

	# 三张角色档案卡
	var card_w = 186.0
	var card_h = 210.0
	var gap = 16.0
	var total_w = card_w * 3.0 + gap * 2.0
	var start_x = (w - total_w) * 0.5
	var start_y = 70.0

	for i in range(CHAR_IDS.size()):
		var cid = CHAR_IDS[i]
		var meta = RunState.get_character_meta(cid)
		var selected = (i == _selected_idx)
		var playable = meta.get("playable", false)
		var cx = start_x + float(i) * (card_w + gap)
		var cy = start_y + (-4.0 if selected else 0.0)
		if selected and _shake_hint > 0.0:
			cx += sin(Time.get_ticks_msec() * 0.08) * 4.0

		var accent = Color(0.96, 0.24, 0.36) if cid == "000" else (Color(0.32, 0.88, 1.0) if cid == "liquidator" else Color(1.0, 0.76, 0.24))
		if not playable:
			accent = Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55)

		var bg = Color(0.055, 0.068, 0.095, 0.96) if selected else Color(0.032, 0.038, 0.052, 0.88)
		draw_rect(Rect2(cx, cy, card_w, card_h), bg)
		draw_rect(Rect2(cx, cy, card_w, card_h), accent if selected else Color(0.22, 0.26, 0.34, 0.7), false, 2.0 if selected else 1.0)
		# 顶部色条
		draw_rect(Rect2(cx, cy, card_w, 4), accent if selected else Color(0.22, 0.26, 0.34, 0.6))

		# 角色剪影小框（极简工业风）
		var box_r = Rect2(cx + 12, cy + 16, card_w - 24, 52)
		draw_rect(box_r, Color(0.02, 0.025, 0.038, 0.95))
		draw_rect(box_r, Color(accent.r, accent.g, accent.b, 0.35), false, 1.0)
		_draw_subject_silhouette(box_r.get_center() + Vector2(0, 12), cid, accent)

		# 编号与名字
		var badge = "[可接入]" if playable else "[未解锁]"
		draw_string(font, Vector2(cx + 12, cy + 86), meta["name"], HORIZONTAL_ALIGNMENT_LEFT, card_w - 24, 12, Color(0.96, 0.98, 1.0) if selected else Color(0.68, 0.74, 0.82))
		draw_string(font, Vector2(cx + 12, cy + 100), meta["sub"] + "  " + badge, HORIZONTAL_ALIGNMENT_LEFT, card_w - 24, 8, accent)

		# 3 行硬核状态栏（严格剧本原稿）
		draw_line(Vector2(cx + 12, cy + 108), Vector2(cx + card_w - 12, cy + 108), Color(0.25, 0.30, 0.38, 0.6), 1.0)
		draw_string(font, Vector2(cx + 12, cy + 124), meta["archive"], HORIZONTAL_ALIGNMENT_LEFT, card_w - 24, 8, Color(0.75, 0.82, 0.90))
		draw_string(font, Vector2(cx + 12, cy + 140), meta["slot_tag"], HORIZONTAL_ALIGNMENT_LEFT, card_w - 24, 8, Color(0.95, 0.84, 0.42) if playable else Color(0.55, 0.60, 0.68))

		# 底部一句话标签（自动换行简易拆分）
		_draw_wrapped_text(font, Vector2(cx + 12, cy + 162), meta["quote"], card_w - 24, 8, Color(0.64, 0.72, 0.80, 0.92))

	# 底部提示与操作指引
	if _locked_msg != "":
		draw_string(font, Vector2(0, h - 54), _locked_msg, HORIZONTAL_ALIGNMENT_CENTER, w, 10, Color(1.0, 0.45, 0.42))

	draw_string(font, Vector2(0, h - 26), "[A / D] 切换档案     [Enter / Space / E] 确认接入     [F2] 直接进入练功沙盒", HORIZONTAL_ALIGNMENT_CENTER, w, 9, Color(0.58, 0.68, 0.78, 0.85))

func _draw_subject_silhouette(base: Vector2, cid: String, accent: Color) -> void:
	# 极简剪影锚点，仅传达三人体态与设定，不做繁琐像素画
	if cid == "000":
		# 瘦削病号服 + 炸毛黑发 + 手中断刃
		draw_rect(Rect2(base.x - 6, base.y - 22, 12, 18), Color(0.75, 0.84, 0.92))
		draw_line(Vector2(base.x - 2, base.y - 22), Vector2(base.x - 2, base.y - 4), Color(0.28, 0.48, 0.75), 1.5)
		draw_line(Vector2(base.x + 2, base.y - 22), Vector2(base.x + 2, base.y - 4), Color(0.28, 0.48, 0.75), 1.5)
		draw_circle(Vector2(base.x, base.y - 27), 5.0, Color(0.12, 0.14, 0.18))
		draw_line(Vector2(base.x + 6, base.y - 14), Vector2(base.x + 20, base.y - 22), Color(0.85, 0.96, 1.0), 1.8)
	elif cid == "liquidator":
		# 挺拔黑西装 + 窄墨镜 + 甩棍
		draw_rect(Rect2(base.x - 7, base.y - 24, 14, 20), Color(0.16, 0.18, 0.24))
		draw_rect(Rect2(base.x - 2, base.y - 24, 4, 9), Color(0.88, 0.92, 0.96))
		draw_circle(Vector2(base.x, base.y - 29), 4.5, Color(0.22, 0.24, 0.30))
		draw_line(Vector2(base.x - 3, base.y - 29), Vector2(base.x + 4, base.y - 29), accent, 1.5)
	else:
		# 壮硕暗红短夹克 + 缠手双拳
		draw_rect(Rect2(base.x - 9, base.y - 24, 18, 18), Color(0.55, 0.16, 0.20))
		draw_rect(Rect2(base.x - 12, base.y - 14, 5, 5), Color(0.85, 0.82, 0.76))
		draw_rect(Rect2(base.x + 7, base.y - 14, 5, 5), Color(0.85, 0.82, 0.76))
		draw_circle(Vector2(base.x, base.y - 29), 5.0, Color(0.22, 0.20, 0.22))

func _draw_wrapped_text(font: Font, pos: Vector2, text: String, max_w: float, font_size: int, col: Color) -> void:
	var line = ""
	var y = pos.y
	for i in range(text.length()):
		var ch = text.substr(i, 1)
		if font.get_string_size(line + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > max_w:
			draw_string(font, Vector2(pos.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, max_w, font_size, col)
			line = ch
			y += float(font_size + 5)
		else:
			line += ch
	if line != "":
		draw_string(font, Vector2(pos.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, max_w, font_size, col)

func _draw_intro_sequence(w: float, h: float, font: Font) -> void:
	var meta = RunState.get_character_meta()
	var log_text: String = meta["intro_log"]
	var log_col: Color = meta["intro_color"]

	# 打字机逐字推进
	var chars = int(clamp(_intro_timer / 1.15, 0.0, 1.0) * float(log_text.length()))
	var shown = log_text.substr(0, chars)
	var cursor = "_" if int(_intro_timer * 6.0) % 2 == 0 else " "

	draw_string(font, Vector2(0, h * 0.44), shown + cursor, HORIZONTAL_ALIGNMENT_CENTER, w, 15, log_col)

	if _intro_timer > 1.45:
		var a1 = clamp((_intro_timer - 1.45) / 0.5, 0.0, 1.0)
		draw_string(font, Vector2(0, h * 0.54), "> 生命体征恢复 // 定位信标已离线", HORIZONTAL_ALIGNMENT_CENTER, w, 9, Color(0.58, 0.64, 0.72, a1))

	# 末段平滑淡黑切场
	if _intro_timer > _intro_duration - 0.6:
		var fade = clamp((_intro_timer - (_intro_duration - 0.6)) / 0.6, 0.0, 1.0)
		draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, fade))

	draw_string(font, Vector2(0, h - 22), "[Space / Enter] 跳过", HORIZONTAL_ALIGNMENT_CENTER, w, 8, Color(0.45, 0.50, 0.58, 0.7))
