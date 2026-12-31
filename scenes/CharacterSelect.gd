extends Node2D

# =============================================================================
# 《脊城》（SPINE CITY）— 像素封面动态首页（左实右虚构图 + 极简竖排像素菜单）
# -----------------------------------------------------------------------------
# 1) 左侧巨型机械脊柱与赤红血肉贫民窟 + 左下悬崖 3D转2D 法线受光 000号。
# 2) 右侧夜空留白：锐利像素风「脊城」主标 + 极简竖排像素菜单（未选中纯字，选中硬边高亮条）。
# 3) 完整保留四项主菜单、右上 [1/2/3] 三存档槽切换、清空确认与内嵌 SettingsUI。
# =============================================================================

const SettingsUIScript = preload("res://ui/SettingsUI.gd")
const CHAR_IDS: Array[String] = ["000"]

var _menu_idx: int = 0
var _anim_t: float = 0.0
var _rain: Array = []
var _sparks: Array = []
var _settings_ui: SettingsUI = null
var _pending_delete_slot: int = 0
var _pending_delete_timer: float = 0.0
var _toast_msg: String = ""
var _toast_timer: float = 0.0

# 动态像素封面层
var _bg_root: Node2D = null
var _bg_shader_mat: ShaderMaterial = null
var _cyan_glow_sprite: Sprite2D = null
var _red_glow_sprite: Sprite2D = null
var _parallax_offset: Vector2 = Vector2.ZERO
var _flesh_pulse: float = 0.0

# 右侧极简竖排主菜单（与封面构图严丝合缝）
var _menu_rects: Array[Rect2] = [
	Rect2(770, 382, 412, 46),  # 0: 开始/继续潜入
	Rect2(770, 442, 412, 44),  # 1: 按键与设置
	Rect2(770, 500, 412, 44),  # 2: 实战练功舱 [F2]
	Rect2(770, 558, 412, 44),  # 3: 退出游戏
]
var _slot_rects: Array[Rect2] = [
	Rect2(922, 22, 106, 34),
	Rect2(1036, 22, 106, 34),
	Rect2(1150, 22, 106, 34),
]

func _ready() -> void:
	Engine.time_scale = 1.0
	scale = Vector2(0.5, 0.5)
	var ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	_settings_ui = SettingsUIScript.new()
	ui_layer.add_child(_settings_ui)

	_rain.clear()
	for i in range(36):
		_rain.append({
			"x": randf_range(0.0, 1340.0),
			"y": randf_range(0.0, 720.0),
			"spd": randf_range(220.0, 420.0),
			"len": randf_range(14.0, 30.0),
			"a": randf_range(0.05, 0.14)
		})
	_sparks.clear()
	for i in range(20):
		_sparks.append({
			"x": randf_range(40.0, 880.0),
			"y": randf_range(340.0, 700.0),
			"vy": randf_range(-26.0, -9.0),
			"vx": randf_range(4.0, 18.0),
			"phase": randf_range(0.0, TAU),
			"cyan": (i % 3 == 0),
		})

	_setup_dynamic_title_visuals()
	queue_redraw()


func _setup_dynamic_title_visuals() -> void:
	var bg_tex = load("res://assets/title/title_bg_spine.png")
	if bg_tex:
		_bg_root = Node2D.new()
		_bg_root.position = Vector2(640.0, 360.0)
		_bg_root.z_index = -20
		add_child(_bg_root)

		var bg_sp = Sprite2D.new()
		bg_sp.texture = bg_tex
		bg_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bg_sp.scale = Vector2(2.03, 2.03)
		var sh = load("res://assets/title/title_bg_anim.gdshader")
		if sh:
			_bg_shader_mat = ShaderMaterial.new()
			_bg_shader_mat.shader = sh
			bg_sp.material = _bg_shader_mat
		_bg_root.add_child(bg_sp)

		var cyan_tex = load("res://assets/title/title_glow_cyan_spine.png")
		if cyan_tex:
			_cyan_glow_sprite = Sprite2D.new()
			_cyan_glow_sprite.texture = cyan_tex
			_cyan_glow_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_cyan_glow_sprite.scale = Vector2(2.03, 2.03)
			var add_m = CanvasItemMaterial.new()
			add_m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_cyan_glow_sprite.material = add_m
			_bg_root.add_child(_cyan_glow_sprite)

		var red_tex = load("res://assets/title/title_glow_red_spine.png")
		if red_tex:
			_red_glow_sprite = Sprite2D.new()
			_red_glow_sprite.texture = red_tex
			_red_glow_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_red_glow_sprite.scale = Vector2(2.03, 2.03)
			var add_r = CanvasItemMaterial.new()
			add_r.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_red_glow_sprite.material = add_r
			_bg_root.add_child(_red_glow_sprite)


func _unhandled_input(event: InputEvent) -> void:
	if _settings_ui != null and _settings_ui.is_open():
		return
	if event is InputEventMouseMotion:
		var mp = get_local_mouse_position()
		for i in range(_menu_rects.size()):
			if _menu_rects[i].has_point(mp):
				if _menu_idx != i:
					_menu_idx = i
					JuiceManager.play_swing_sfx(1)
				return
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp = get_local_mouse_position()
		for s in range(3):
			if _slot_rects[s].has_point(mp):
				_pending_delete_slot = 0
				SaveManager.load_slot(s + 1)
				JuiceManager.play_swing_sfx(1)
				get_viewport().set_input_as_handled()
				return
		for i in range(_menu_rects.size()):
			if _menu_rects[i].has_point(mp):
				_menu_idx = i
				get_viewport().set_input_as_handled()
				_activate_menu_item(i)
				return
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_1:
			_pending_delete_slot = 0
			SaveManager.load_slot(1)
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_2:
			_pending_delete_slot = 0
			SaveManager.load_slot(2)
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_3:
			_pending_delete_slot = 0
			SaveManager.load_slot(3)
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_DELETE or event.physical_keycode == KEY_BACKSPACE:
			if _pending_delete_slot == SaveManager.active_slot and _pending_delete_timer > 0.0:
				_pending_delete_slot = 0
				_pending_delete_timer = 0.0
				SaveManager.reset_slot(SaveManager.active_slot)
				_toast_msg = "已清空【存档 %d】进度" % SaveManager.active_slot
				_toast_timer = 2.0
				JuiceManager.play_parry_sfx(false)
			else:
				_pending_delete_slot = SaveManager.active_slot
				_pending_delete_timer = 3.0
				_toast_msg = "3 秒内再次按 [Backspace / Del] 确认清空【存档 %d】" % SaveManager.active_slot
				_toast_timer = 3.0
				JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("aim_up") or event.is_action_pressed("move_left"):
			_menu_idx = (_menu_idx + 3) % 4
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("aim_down") or event.is_action_pressed("move_right"):
			_menu_idx = (_menu_idx + 1) % 4
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("switch_scene"):
			get_viewport().set_input_as_handled()
			_enter_sandbox()
		elif event.is_action_pressed("jump") or event.is_action_pressed("interact") or event.is_action_pressed("attack") or event.is_action_pressed("ui_accept"):
			get_viewport().set_input_as_handled()
			_activate_menu_item(_menu_idx)


func _activate_menu_item(idx: int) -> void:
	match idx:
		0:
			_confirm_start()
		1:
			if _settings_ui != null:
				JuiceManager.play_swing_sfx(1)
				_settings_ui.open_settings(0)
		2:
			_enter_sandbox()
		3:
			get_tree().quit()


func _process(delta: float) -> void:
	_anim_t += delta
	if _pending_delete_timer > 0.0:
		_pending_delete_timer = maxf(0.0, _pending_delete_timer - delta)
		if _pending_delete_timer <= 0.0:
			_pending_delete_slot = 0
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer <= 0.0:
			_toast_msg = ""

	for r in _rain:
		r["y"] += r["spd"] * delta
		r["x"] -= r["spd"] * 0.14 * delta
		if r["y"] > 740.0:
			r["y"] = -30.0
			r["x"] = randf_range(40.0, 1340.0)
	for sp in _sparks:
		sp["x"] += sp["vx"] * delta
		sp["y"] += sp["vy"] * delta
		if sp["y"] < 240.0 or sp["x"] > 1280.0:
			sp["y"] = randf_range(480.0, 710.0)
			sp["x"] = randf_range(40.0, 760.0)

	# 有机血肉双拍脉动
	var beat_phase = fmod(_anim_t * 0.95, 1.0)
	var p1 = exp(-pow((beat_phase - 0.18) * 12.0, 2.0))
	var p2 = exp(-pow((beat_phase - 0.36) * 14.0, 2.0)) * 0.55
	_flesh_pulse = clampf(p1 + p2, 0.0, 1.0)

	# 柔和 2.5D 鼠标微视差 + 极轻微呼吸镜头
	var mp = get_local_mouse_position()
	var target_px = Vector2(
		clampf((mp.x - 640.0) / 640.0, -1.0, 1.0) * -8.0,
		clampf((mp.y - 360.0) / 360.0, -1.0, 1.0) * -5.0
	)
	_parallax_offset = _parallax_offset.lerp(target_px, minf(1.0, delta * 3.0))
	if _bg_root:
		_bg_root.position = Vector2(640.0, 360.0) + _parallax_offset
		var breathe = 1.0 + sin(_anim_t * 0.55) * 0.006
		_bg_root.scale = Vector2(breathe, breathe)
	if _bg_shader_mat:
		_bg_shader_mat.set_shader_parameter("time_sec", _anim_t)
		_bg_shader_mat.set_shader_parameter("flesh_pulse", _flesh_pulse)
	if _cyan_glow_sprite:
		var flicker = 0.40 + 0.25 * sin(_anim_t * 2.8) + 0.08 * sin(_anim_t * 13.0)
		_cyan_glow_sprite.modulate = Color(0.65, 0.95, 1.0, clampf(flicker, 0.18, 0.78))
	if _red_glow_sprite:
		_red_glow_sprite.modulate = Color(1.0, 0.18, 0.28, 0.22 + 0.52 * _flesh_pulse)
	queue_redraw()


func _confirm_start() -> void:
	var cid = CHAR_IDS[0]
	var skip_intro = SaveManager.intro_played
	if not skip_intro:
		RunState.reset_for_new_character(cid)
	JuiceManager.play_charge_ready_sfx(2)
	if skip_intro:
		get_tree().change_scene_to_file("res://scenes/Safehouse.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/IntroCutscene.tscn")


func _enter_sandbox() -> void:
	JuiceManager.play_swing_sfx(2)
	get_tree().change_scene_to_file("res://scenes/Sandbox.tscn")


func _draw_pixel_text(font: Font, pos: Vector2, text: String, align: HorizontalAlignment, width: float, fsize: int, col: Color, shadow_col: Color = Color(0.03, 0.03, 0.08, 0.92), shadow_off: Vector2 = Vector2(2, 2)) -> void:
	draw_string(font, pos + shadow_off, text, align, width, fsize, shadow_col)
	draw_string(font, pos, text, align, width, fsize, col)


func _draw() -> void:
	var font = SpineUITheme.get_pixel_font()
	if font == null:
		return

	if _bg_root == null:
		draw_rect(Rect2(0, 0, 1280, 720), SpineUITheme.BG_VOID)

	# 1. 飘散的火星/赛博微尘 + 轻雨
	for sp in _sparks:
		var sa = 0.30 + 0.55 * abs(sin(_anim_t * 5.0 + sp["phase"]))
		var scol = Color(0.32, 0.94, 1.0, sa) if sp["cyan"] else Color(1.0, 0.24, 0.36, sa)
		draw_rect(Rect2(sp["x"], sp["y"], 3.0, 3.0), scol)
	for r in _rain:
		var p0 = Vector2(r["x"], r["y"])
		draw_line(p0, p0 + Vector2(-r["len"] * 0.14, r["len"]), Color(0.55, 0.85, 1.0, r["a"]), 1.2)

	# 2. 右上极简像素存档槽 [1/2/3]
	for s in range(1, 4):
		var sum = SaveManager.peek_slot_summary(s)
		var active_s = (s == SaveManager.active_slot)
		var sr = _slot_rects[s - 1]
		var fill_c = Color(0.04, 0.07, 0.15, 0.88) if active_s else Color(0.03, 0.04, 0.10, 0.58)
		var bdr_c = Color(0.95, 0.98, 1.0, 0.95) if active_s else Color(0.35, 0.52, 0.76, 0.45)
		draw_rect(sr, fill_c)
		draw_rect(sr, bdr_c, false, 2.0 if active_s else 1.0)
		var ep_n = SaveManager.evo_points if active_s else int(sum["ep"])
		_draw_pixel_text(font, Vector2(sr.position.x + 6, sr.position.y + 23), "[%d] %dEP" % [s, ep_n], HORIZONTAL_ALIGNMENT_CENTER, sr.size.x - 12, 14, Color(0.98, 0.99, 1.0) if active_s else Color(0.68, 0.76, 0.88, 0.85))

	# 3. 右上夜空像素大标题「脊 城」+ SPINE CITY // CYCLE-47（色差像素阴影，极高辨识度）
	var logo_x = 740.0
	var logo_w = 472.0
	var hover_y = sin(_anim_t * 1.4) * 3.0
	# 双色赛博/血肉色差投影
	draw_string(font, Vector2(logo_x - 4, 212 + hover_y), "脊  城", HORIZONTAL_ALIGNMENT_CENTER, logo_w, 84, Color(0.98, 0.14, 0.34, 0.85))
	draw_string(font, Vector2(logo_x + 4, 208 + hover_y), "脊  城", HORIZONTAL_ALIGNMENT_CENTER, logo_w, 84, Color(0.14, 0.88, 1.0, 0.80))
	draw_string(font, Vector2(logo_x, 214 + hover_y), "脊  城", HORIZONTAL_ALIGNMENT_CENTER, logo_w, 84, Color(0.03, 0.03, 0.08, 0.95))
	draw_string(font, Vector2(logo_x, 210 + hover_y), "脊  城", HORIZONTAL_ALIGNMENT_CENTER, logo_w, 84, Color(0.98, 0.99, 1.0, 1.0))

	# 副标题与装饰像素横线
	draw_rect(Rect2(812, 232 + hover_y, 328, 2), Color(0.18, 0.92, 1.0, 0.75))
	draw_rect(Rect2(936, 232 + hover_y, 80, 2), Color(1.0, 0.22, 0.38, 0.95))
	_draw_pixel_text(font, Vector2(logo_x, 266 + hover_y), "THE SPINE  ·  CYCLE-47", HORIZONTAL_ALIGNMENT_CENTER, logo_w, 20, Color(0.24, 0.94, 1.0, 1.0))
	_draw_pixel_text(font, Vector2(logo_x, 298 + hover_y), "从赤巢废料井杀上曜石塔顶", HORIZONTAL_ALIGNMENT_CENTER, logo_w, 15, Color(0.86, 0.88, 0.96, 0.88))

	# 4. 右侧极简竖排像素主菜单（参考封面样式：未选中纯字，选中硬边深蓝底框 + 2px 纯白像素边框）
	var start_lbl = "继续潜入" if SaveManager.intro_played else "开始潜入"
	var items = [
		{"txt": start_lbl, "sub": ""},
		{"txt": "按键与设置", "sub": ""},
		{"txt": "实战练功舱", "sub": "[F2]"},
		{"txt": "退出游戏", "sub": ""},
	]
	for i in range(4):
		var sel = (_menu_idx == i)
		var r = _menu_rects[i]
		if sel:
			# 锋利硬边深色选中条 + 2px 像素白框 + 左侧猩红竖条点缀
			draw_rect(r, Color(0.055, 0.082, 0.145, 0.92))
			draw_rect(r, Color(0.96, 0.98, 1.0, 0.98), false, 2.0)
			draw_rect(Rect2(r.position.x + 4, r.position.y + 6, 4, r.size.y - 12), Color(1.0, 0.22, 0.38, 1.0))
			draw_rect(Rect2(r.end.x - 8, r.position.y + 6, 4, r.size.y - 12), Color(0.18, 0.92, 1.0, 1.0))

		var label = items[i]["txt"]
		if items[i]["sub"] != "":
			label += "  " + items[i]["sub"]
		var ty = r.position.y + r.size.y * 0.5 + 8.0
		var col = Color(1.0, 1.0, 1.0, 1.0) if sel else Color(0.84, 0.88, 0.96, 0.86)
		_draw_pixel_text(font, Vector2(r.position.x, ty), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 22 if sel else 20, col)

	# 5. 左下版本标 + 右下操作小字 / 删档提示
	_draw_pixel_text(font, Vector2(24, 696), "V0.1  ·  000号原型体", HORIZONTAL_ALIGNMENT_LEFT, 320, 15, Color(0.82, 0.88, 0.96, 0.85))
	if _toast_msg != "":
		var tw = clampf(font.get_string_size(_toast_msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 40.0, 320.0, 620.0)
		var toast_r = Rect2(770.0 + (412.0 - tw) * 0.5, 624.0, tw, 36.0)
		draw_rect(toast_r, Color(0.08, 0.03, 0.06, 0.94))
		draw_rect(toast_r, Color(1.0, 0.22, 0.36, 0.95), false, 2.0)
		_draw_pixel_text(font, Vector2(toast_r.position.x, toast_r.position.y + 24.0), _toast_msg, HORIZONTAL_ALIGNMENT_CENTER, tw, 15, Color(1.0, 0.38, 0.46))
	else:
		_draw_pixel_text(font, Vector2(730, 696), "[1/2/3] 切档   [Del] 清档   [W/S] 选择", HORIZONTAL_ALIGNMENT_CENTER, 492, 13, Color(0.76, 0.82, 0.94, 0.72))
