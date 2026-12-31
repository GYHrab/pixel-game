extends Node2D

# =============================================================================
# 《脊城》（SPINE CITY）— 1280×720 居中主角主标题与接入界面
# -----------------------------------------------------------------------------
# 1) 同步最新定稿剧本《脊城_剧本设定定稿(1).txt》：世界观钩子 + 000号无剧透硬核状态栏。
# 2) 000号放大立于画面正中央舞台（带贴地接触暗影，心电纹退居背景绝不穿身）。
# 3) 完整主菜单四项：开始潜入 / 按键与设置（内嵌 SettingsUI）/ 实战练功舱 [F2] / 退出游戏。
# 4) 右上保留 [1/2/3] 三存档槽切换入口。
# =============================================================================

const SettingsUIScript = preload("res://ui/SettingsUI.gd")
const CHAR_IDS: Array[String] = ["000"]

var _menu_idx: int = 0
var _anim_t: float = 0.0
var _rain: Array = []
var _sparks: Array = []
var _mist: Array = []
var _settings_ui: SettingsUI = null
var _pending_delete_slot: int = 0
var _pending_delete_timer: float = 0.0
var _toast_msg: String = ""
var _toast_timer: float = 0.0

# 动态像素首页与 3D转2D 法线受光主角节点
var _bg_root: Node2D = null
var _bg_shader_mat: ShaderMaterial = null
var _cyan_glow_sprite: Sprite2D = null
var _red_glow_sprite: Sprite2D = null
var _hero_sprite: AnimatedSprite2D = null
var _hero_light_cyan: PointLight2D = null
var _hero_light_red: PointLight2D = null
var _parallax_offset: Vector2 = Vector2.ZERO
var _brain_pulse: float = 0.0

var _menu_rects: Array[Rect2] = [
	Rect2(342, 520, 286, 56),  # 0: 开始潜入
	Rect2(652, 520, 286, 56),  # 1: 按键与设置
	Rect2(342, 590, 286, 48),  # 2: 实战练功舱 [F2]
	Rect2(652, 590, 286, 48),  # 3: 退出到桌面
]
var _slot_rects: Array[Rect2] = [
	Rect2(936, 22, 100, 38),
	Rect2(1044, 22, 100, 38),
	Rect2(1152, 22, 100, 38),
]

func _ready() -> void:
	Engine.time_scale = 1.0
	scale = Vector2(0.5, 0.5)
	var ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	_settings_ui = SettingsUIScript.new()
	ui_layer.add_child(_settings_ui)

	_rain.clear()
	for i in range(42):
		_rain.append({
			"x": randf_range(0.0, 1320.0),
			"y": randf_range(0.0, 720.0),
			"spd": randf_range(240.0, 460.0),
			"len": randf_range(16.0, 36.0),
			"a": randf_range(0.06, 0.18)
		})
	_sparks.clear()
	for i in range(18):
		_sparks.append({
			"x": randf_range(140.0, 1140.0),
			"y": randf_range(410.0, 680.0),
			"vy": randf_range(-28.0, -10.0),
			"vx": randf_range(-14.0, 14.0),
			"phase": randf_range(0.0, TAU),
			"cyan": (i % 3 != 0),
		})
	_mist.clear()
	for i in range(8):
		_mist.append({
			"x": randf_range(-120.0, 1300.0),
			"y": randf_range(420.0, 560.0),
			"w": randf_range(180.0, 340.0),
			"spd": randf_range(12.0, 26.0),
			"a": randf_range(0.035, 0.075),
		})

	_setup_dynamic_title_visuals()
	queue_redraw()


func _make_radial_light_tex(size: int = 128) -> GradientTexture2D:
	var grad = Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var tex = GradientTexture2D.new()
	tex.gradient = grad
	tex.width = size
	tex.height = size
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex


func _setup_dynamic_title_visuals() -> void:
	# 1) 动态像素首页背景层（640x360 放大 2x 对齐 1280x720 + 心跳/雾气 Shader + 双色霓虹叠加层）
	var bg_tex = load("res://assets/title/title_bg_pixel.png")
	if bg_tex:
		_bg_root = Node2D.new()
		_bg_root.position = Vector2(640.0, 360.0)
		_bg_root.z_index = -20
		add_child(_bg_root)

		var bg_sp = Sprite2D.new()
		bg_sp.texture = bg_tex
		bg_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bg_sp.scale = Vector2(2.04, 2.04)  # 留 2% 边缘供视差微移不露黑边
		var sh = load("res://assets/title/title_bg_anim.gdshader")
		if sh:
			_bg_shader_mat = ShaderMaterial.new()
			_bg_shader_mat.shader = sh
			bg_sp.material = _bg_shader_mat
		_bg_root.add_child(bg_sp)

		var cyan_tex = load("res://assets/title/title_glow_cyan.png")
		if cyan_tex:
			_cyan_glow_sprite = Sprite2D.new()
			_cyan_glow_sprite.texture = cyan_tex
			_cyan_glow_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_cyan_glow_sprite.scale = Vector2(2.04, 2.04)
			var add_m = CanvasItemMaterial.new()
			add_m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_cyan_glow_sprite.material = add_m
			_bg_root.add_child(_cyan_glow_sprite)

		var red_tex = load("res://assets/title/title_glow_red.png")
		if red_tex:
			_red_glow_sprite = Sprite2D.new()
			_red_glow_sprite.texture = red_tex
			_red_glow_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_red_glow_sprite.scale = Vector2(2.04, 2.04)
			var add_r = CanvasItemMaterial.new()
			add_r.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_red_glow_sprite.material = add_r
			_bg_root.add_child(_red_glow_sprite)

	# 2) 中央金属走道上的 3D转2D 法线受光 000号（独立 light_mask=2，绝不冲白 UI 和背景）
	var frames = load("res://assets/sprites/char000_title/char000_title_frames.tres")
	if frames:
		_hero_sprite = AnimatedSprite2D.new()
		_hero_sprite.sprite_frames = frames
		_hero_sprite.animation = &"idle"
		_hero_sprite.play()
		_hero_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_hero_sprite.position = Vector2(640.0, 326.0)
		_hero_sprite.scale = Vector2(2.35, 2.35)
		_hero_sprite.z_index = -5
		_hero_sprite.light_mask = 2
		add_child(_hero_sprite)

		var ltex = _make_radial_light_tex(128)
		_hero_light_cyan = PointLight2D.new()
		_hero_light_cyan.texture = ltex
		_hero_light_cyan.position = Vector2(535.0, 225.0)
		_hero_light_cyan.color = Color(0.42, 0.92, 1.0, 1.0)
		_hero_light_cyan.energy = 1.15
		_hero_light_cyan.texture_scale = 3.2
		_hero_light_cyan.range_item_cull_mask = 2
		add_child(_hero_light_cyan)

		_hero_light_red = PointLight2D.new()
		_hero_light_red.texture = ltex
		_hero_light_red.position = Vector2(790.0, 355.0)
		_hero_light_red.color = Color(1.0, 0.24, 0.30, 1.0)
		_hero_light_red.energy = 0.85
		_hero_light_red.texture_scale = 3.0
		_hero_light_red.range_item_cull_mask = 2
		add_child(_hero_light_red)

func _unhandled_input(event: InputEvent) -> void:
	if _settings_ui != null and _settings_ui.is_open():
		return
	if event is InputEventMouseMotion:
		var mp = get_local_mouse_position()
		for i in range(_menu_rects.size()):
			if _menu_rects[i].has_point(mp):
				_menu_idx = i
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
		elif event.is_action_pressed("move_left") or event.is_action_pressed("move_right"):
			_menu_idx = (_menu_idx ^ 1)
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("aim_up") or event.is_action_pressed("aim_down"):
			_menu_idx = (_menu_idx + 2) % 4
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
		r["x"] -= r["spd"] * 0.16 * delta
		if r["y"] > 740.0:
			r["y"] = -30.0
			r["x"] = randf_range(40.0, 1340.0)
	for sp in _sparks:
		sp["x"] += sp["vx"] * delta
		sp["y"] += sp["vy"] * delta
		if sp["y"] < 260.0:
			sp["y"] = randf_range(520.0, 700.0)
			sp["x"] = randf_range(120.0, 1160.0)
	for m in _mist:
		m["x"] += m["spd"] * delta
		if m["x"] > 1420.0:
			m["x"] = -m["w"] - 40.0

	# 双拍心率脉动（lub-dub，同步右侧巨脑 + 红核 + 顶部心电）
	var beat_phase = fmod(_anim_t * 1.15, 1.0)
	var p1 = exp(-pow((beat_phase - 0.16) * 14.0, 2.0))
	var p2 = exp(-pow((beat_phase - 0.32) * 16.0, 2.0)) * 0.65
	_brain_pulse = clampf(p1 + p2, 0.0, 1.0)

	# 2.5D 鼠标微视差 + 呼吸镜头缩放
	var mp = get_local_mouse_position()
	var target_px = Vector2(
		clampf((mp.x - 640.0) / 640.0, -1.0, 1.0) * -10.0,
		clampf((mp.y - 360.0) / 360.0, -1.0, 1.0) * -6.0
	)
	_parallax_offset = _parallax_offset.lerp(target_px, minf(1.0, delta * 3.5))
	if _bg_root:
		_bg_root.position = Vector2(640.0, 360.0) + _parallax_offset
		var breathe = 1.0 + sin(_anim_t * 0.65) * 0.008
		_bg_root.scale = Vector2(breathe, breathe)
	if _bg_shader_mat:
		_bg_shader_mat.set_shader_parameter("time_sec", _anim_t)
		_bg_shader_mat.set_shader_parameter("brain_pulse", _brain_pulse)
	if _cyan_glow_sprite:
		var flicker = 0.52 + 0.28 * sin(_anim_t * 3.4) + 0.14 * sin(_anim_t * 17.0)
		_cyan_glow_sprite.modulate = Color(0.75, 0.96, 1.0, clampf(flicker, 0.25, 0.95))
	if _red_glow_sprite:
		var r_alpha = 0.32 + 0.68 * _brain_pulse
		_red_glow_sprite.modulate = Color(1.0, 0.32, 0.38, r_alpha)
	if _hero_sprite:
		_hero_sprite.position = Vector2(640.0, 326.0) + _parallax_offset * -0.45
	if _hero_light_cyan:
		_hero_light_cyan.energy = 1.05 + 0.25 * sin(_anim_t * 2.6)
	if _hero_light_red:
		_hero_light_red.energy = 0.55 + 0.75 * _brain_pulse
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

func _draw() -> void:
	var font = ThemeDB.fallback_font
	if font == null:
		return

	# 1. 远景像素动态背景（未加载到图时自动回退到深渊灰盒）+ 流动薄雾 + 电火花 + 斜雨
	if _bg_root == null:
		draw_rect(Rect2(0, 0, 1280, 720), SpineUITheme.BG_VOID)
		for tw in [Rect2(120, 90, 140, 630), Rect2(320, 160, 110, 560), Rect2(860, 130, 130, 590), Rect2(1040, 70, 150, 650)]:
			draw_rect(tw, Color(0.032, 0.044, 0.072, 0.72))
	else:
		# 顶部与底部柔暗压边，确保主标题和按钮在丰富画面上依然一眼清晰
		draw_rect(Rect2(0, 0, 1280, 195), Color(0.02, 0.03, 0.05, 0.42))
		draw_rect(Rect2(0, 498, 1280, 222), Color(0.02, 0.03, 0.05, 0.52))
	for m in _mist:
		draw_rect(Rect2(m["x"], m["y"], m["w"], 26.0), Color(0.55, 0.76, 0.90, m["a"]))
	for sp in _sparks:
		var sa = 0.35 + 0.55 * abs(sin(_anim_t * 6.0 + sp["phase"]))
		var scol = Color(0.38, 0.92, 1.0, sa) if sp["cyan"] else Color(1.0, 0.30, 0.36, sa)
		draw_rect(Rect2(sp["x"], sp["y"], 3.0, 3.0), scol)
	for r in _rain:
		var p0 = Vector2(r["x"], r["y"])
		draw_line(p0, p0 + Vector2(-r["len"] * 0.16, r["len"]), Color(0.45, 0.78, 1.0, r["a"]), 1.2)

	# 右上保留紧凑三存档槽入口（[1/2/3]，纯白 EP 数字）
	for s in range(1, 4):
		var sum = SaveManager.peek_slot_summary(s)
		var active_s = (s == SaveManager.active_slot)
		var sr = _slot_rects[s - 1]
		SpineUITheme.draw_chamfer_panel(self, sr, SpineUITheme.BG_CARD_ACTIVE if active_s else SpineUITheme.BG_PANEL, SpineUITheme.SELECT_GOLD if active_s else SpineUITheme.BORDER_DIM, 6.0, 1.8 if active_s else 1.1)
		var ep_n = SaveManager.evo_points if active_s else int(sum["ep"])
		draw_string(font, Vector2(sr.position.x + 8, sr.position.y + 24), "[%d] 档%d · %dEP" % [s, s, ep_n], HORIZONTAL_ALIGNMENT_CENTER, sr.size.x - 16, 12, SpineUITheme.TEXT_PRIMARY if active_s else SpineUITheme.TEXT_MUTED)

	# 2. 顶部居中主标题 + 最新剧本世界观钩子
	draw_string(font, Vector2(0, 112), "脊   城", HORIZONTAL_ALIGNMENT_CENTER, 1280, 60, SpineUITheme.TEXT_PRIMARY)
	draw_string(font, Vector2(0, 142), "S P I N E   C I T Y", HORIZONTAL_ALIGNMENT_CENTER, 1280, 16, SpineUITheme.INTERACT_CYAN)
	draw_string(font, Vector2(0, 178), "断尾警报拉响，上城曜石启动第 47 轮底层清洗——从赤巢废料井杀上塔顶。", HORIZONTAL_ALIGNMENT_CENTER, 1280, 15, SpineUITheme.TEXT_SECONDARY)

	# 3. 画面正中心主角舞台：贴地接触阴影 + 顶光束（000号由 _hero_sprite 实时法线受光渲染）
	var stage_c = Vector2(640, 404) + _parallax_offset * -0.45
	var ecg = PackedVector2Array()
	for idx in range(44):
		var ex = 440.0 + float(idx) * (400.0 / 43.0)
		var phase = fmod(float(idx) * 0.34 - _anim_t * 3.8, 6.0)
		var ey = 212.0
		if abs(phase - 2.0) < 0.32:
			ey -= 18.0
		elif abs(phase - 2.4) < 0.28:
			ey += 9.0
		ecg.append(Vector2(ex, ey))
	draw_polyline(ecg, Color(0.18, 0.92, 1.0, 0.24), 1.5, true)

	draw_colored_polygon(PackedVector2Array([
		Vector2(600, 192), Vector2(680, 192),
		Vector2(790, 444), Vector2(490, 444)
	]), Color(0.20, 0.65, 0.88, 0.045))

	if _hero_sprite != null:
		draw_set_transform(Vector2(stage_c.x, 444.0), 0.0, Vector2(1.0, 0.22))
		draw_circle(Vector2.ZERO, 62.0, Color(0.0, 0.0, 0.0, 0.68))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		_draw_center_hero_000(stage_c)

	var meta = RunState.get_character_meta("000")
	draw_string(font, Vector2(0, 466), "%s（%s） · %s" % [meta["name"], meta["sub"], meta["archive"]], HORIZONTAL_ALIGNMENT_CENTER, 1280, 15, SpineUITheme.TEXT_PRIMARY)
	draw_string(font, Vector2(0, 490), "%s   |   %s" % [meta["slot_tag"], meta["quote"]], HORIZONTAL_ALIGNMENT_CENTER, 1280, 13, SpineUITheme.TEXT_MUTED)

	# 4. 居中 2x2 主菜单按钮（开始潜入 / 按键与设置 / 实战练功舱 / 退出到桌面）
	var start_lbl = "▶  继续潜入" if SaveManager.intro_played else "▶  开始潜入"
	var items = [
		{"txt": start_lbl, "key": SettingsManager.get_key_label("jump"), "fsize": 19},
		{"txt": "按键与设置", "key": "", "fsize": 17},
		{"txt": "实战练功舱", "key": "F2", "fsize": 15},
		{"txt": "退出到桌面", "key": "", "fsize": 15},
	]
	for i in range(4):
		var sel = (_menu_idx == i)
		var r = SpineUITheme.draw_selectable_card(self, _menu_rects[i], sel, 10.0)
		var ty = r.position.y + r.size.y * 0.5 + float(items[i]["fsize"]) * 0.36
		draw_string(font, Vector2(r.position.x + 22, ty), items[i]["txt"], HORIZONTAL_ALIGNMENT_LEFT, 196, int(items[i]["fsize"]), SpineUITheme.SELECT_GOLD if sel else SpineUITheme.TEXT_SECONDARY)
		if items[i]["key"] != "":
			var kw = max(28.0, font.get_string_size(items[i]["key"], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 16.0)
			SpineUITheme.draw_keycap(self, font, Vector2(r.end.x - kw - 14.0, r.position.y + (r.size.y - 22.0) * 0.5), items[i]["key"], SpineUITheme.SELECT_GOLD if sel else SpineUITheme.TEXT_MUTED, 12, sel)

	if _toast_msg != "":
		var tw = clampf(font.get_string_size(_toast_msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 44.0, 320.0, 680.0)
		var toast_r = Rect2((1280.0 - tw) * 0.5, 654.0, tw, 36.0)
		SpineUITheme.draw_chamfer_panel(self, toast_r, SpineUITheme.BG_PANEL, SpineUITheme.DANGER_RED, 8.0, 1.5)
		draw_string(font, Vector2(toast_r.position.x, toast_r.position.y + 23.0), _toast_msg, HORIZONTAL_ALIGNMENT_CENTER, tw, 14, SpineUITheme.DANGER_RED)
	else:
		draw_string(font, Vector2(0, 684), "[1/2/3] 切换存档    [Backspace / Del] 清空当前档", HORIZONTAL_ALIGNMENT_CENTER, 1280, 12, SpineUITheme.TEXT_MUTED)

func _draw_center_hero_000(base: Vector2) -> void:
	var sway = sin(_anim_t * 3.0) * 7.0
	draw_set_transform(Vector2(base.x, 428.0), 0.0, Vector2(1.0, 0.22))
	draw_circle(Vector2.ZERO, 60.0, Color(0.0, 0.0, 0.0, 0.62))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_rect(Rect2(base.x - 24, base.y + 8, 16, 16), Color(0.84, 0.72, 0.66))
	draw_rect(Rect2(base.x + 8, base.y + 8, 16, 16), Color(0.84, 0.72, 0.66))
	draw_rect(Rect2(base.x - 30, base.y - 96, 60, 104), Color(0.76, 0.85, 0.93))
	draw_line(Vector2(base.x - 12, base.y - 94), Vector2(base.x - 12, base.y + 8), Color(0.26, 0.46, 0.72), 5.5)
	draw_line(Vector2(base.x + 12, base.y - 94), Vector2(base.x + 12, base.y + 8), Color(0.26, 0.46, 0.72), 5.5)

	draw_line(Vector2(base.x - 28, base.y - 46), Vector2(base.x - 86 - sway, base.y - 30 + sway * 0.4), Color(0.92, 0.80, 0.36), 6.0)

	draw_circle(Vector2(base.x + 3, base.y - 122), 25.0, Color(0.85, 0.76, 0.72))
	draw_circle(Vector2(base.x, base.y - 128), 27.0, Color(0.09, 0.11, 0.16))
	draw_line(Vector2(base.x - 20, base.y - 145), Vector2(base.x - 38, base.y - 164), Color(0.09, 0.11, 0.16), 6.0)
	draw_line(Vector2(base.x + 10, base.y - 148), Vector2(base.x + 28, base.y - 168), Color(0.09, 0.11, 0.16), 6.0)
	draw_rect(Rect2(base.x + 10, base.y - 124, 13, 6), SpineUITheme.INTERACT_CYAN)

	draw_line(Vector2(base.x + 24, base.y - 38), Vector2(base.x + 132, base.y - 82), SpineUITheme.TEXT_PRIMARY, 6.5)
	draw_line(Vector2(base.x + 30, base.y - 30), Vector2(base.x + 38, base.y - 52), SpineUITheme.NATIVE_SILVER, 5.0)
