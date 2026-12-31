extends PanelContainer
class_name DevPanel

var _movement: MovementComponent = null
var _combat: CombatComponent = null
var _parry: ParryComponent = null
var _skill: SkillBase = null
var _defaults: Array = []
var _move_box: VBoxContainer = null
var _combat_box: VBoxContainer = null
var _parry_box: VBoxContainer = null
var _skill_box: VBoxContainer = null

const MOVE_PARAMS = [
	{"key": "max_run_speed", "label": "最大跑速", "min": 120.0, "max": 420.0, "step": 10.0},
	{"key": "gravity", "label": "基础重力", "min": 600.0, "max": 1800.0, "step": 50.0},
	{"key": "fall_gravity_mult", "label": "下落重力倍", "min": 1.0, "max": 2.4, "step": 0.05},
	{"key": "jump_velocity", "label": "跳跃初速", "min": -550.0, "max": -220.0, "step": 10.0},
	{"key": "wall_jump_x", "label": "蹬墙横推", "min": 180.0, "max": 480.0, "step": 10.0},
	{"key": "dash_speed", "label": "冲刺速度", "min": 320.0, "max": 900.0, "step": 20.0},
	{"key": "dash_cooldown", "label": "冲刺冷却", "min": 0.15, "max": 2.00, "step": 0.05},
	{"key": "double_jump_cooldown", "label": "二段跳冷却", "min": 0.00, "max": 2.00, "step": 0.05},
	{"key": "dash_jump_keep_ratio", "label": "冲刺跳保速", "min": 0.50, "max": 1.20, "step": 0.04},
	{"key": "fast_fall_speed", "label": "快速下降速", "min": 560.0, "max": 1100.0, "step": 20.0},
	{"key": "charge_air_fall_speed", "label": "空中蓄力降速", "min": 40.0, "max": 260.0, "step": 10.0},
]

const COMBAT_PARAMS = [
	{"key": "light_range", "label": "轻斩范围", "min": 32.0, "max": 90.0, "step": 2.0},
	{"key": "heavy_range", "label": "重斩范围", "min": 44.0, "max": 110.0, "step": 2.0},
	{"key": "knockback_mult", "label": "击退倍率", "min": 0.2, "max": 2.5, "step": 0.1},
	{"key": "lunge_speed", "label": "挥刀前冲", "min": 0.0, "max": 260.0, "step": 10.0},
	{"key": "heavy_magnet_step", "label": "重斩吸附距", "min": 0.0, "max": 60.0, "step": 4.0},
	{"key": "combo_reset_time", "label": "连击保留(s)", "min": 0.4, "max": 4.0, "step": 0.2},
	{"key": "charge_full_time", "label": "J满3段时长", "min": 0.50, "max": 3.00, "step": 0.05},
]

const JUICE_PARAMS = [
	{"key": "camera_zoom", "label": "镜头缩放", "min": 1.0, "max": 2.0, "step": 0.05},
	{"key": "hitstop_mult", "label": "顿帧倍率", "min": 0.0, "max": 2.5, "step": 0.1},
	{"key": "shake_mult", "label": "震屏倍率", "min": 0.0, "max": 2.5, "step": 0.1},
]

const PARRY_PARAMS = [
	{"key": "perfect_window", "label": "精准窗口(s)", "min": 0.06, "max": 0.30, "step": 0.01},
	{"key": "normal_window", "label": "普通窗口(s)", "min": 0.15, "max": 0.50, "step": 0.02},
	{"key": "whiff_cooldown", "label": "弹空冷却(s)", "min": 0.10, "max": 1.00, "step": 0.04},
	{"key": "parry_radius", "label": "弹反半径", "min": 24.0, "max": 72.0, "step": 2.0},
]

const SKILL_PARAMS = [
	{"key": "base_cooldown", "label": "I技能冷却(s)", "min": 1.0, "max": 12.0, "step": 0.5},
	{"key": "kill_cd_refund", "label": "击杀减CD(s)", "min": 0.0, "max": 5.0, "step": 0.25},
	{"key": "parry_cd_refund", "label": "弹反减CD(s)", "min": 0.0, "max": 5.0, "step": 0.25},
	{"key": "blink_distance", "label": "瞬移斩距离", "min": 80.0, "max": 320.0, "step": 10.0},
	{"key": "exit_speed", "label": "出刀保留速", "min": 80.0, "max": 420.0, "step": 20.0},
]

func setup(movement: MovementComponent, combat: CombatComponent, parry: ParryComponent, skill: SkillBase) -> void:
	_movement = movement
	_combat = combat
	_parry = parry
	_skill = skill
	visible = false
	_build_ui()

func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event.is_action_pressed("toggle_dev_panel"):
		visible = not visible

func _build_ui() -> void:
	add_theme_stylebox_override("panel", SpineUITheme.make_panel_style(SpineUITheme.CYBER_CYAN, 0.94, 3.0))
	var root = VBoxContainer.new()
	root.add_theme_constant_override("separation", 4)
	add_child(root)

	var header = HBoxContainer.new()
	var title = Label.new()
	title.text = "F1"
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(0.25, 0.95, 1.0))
	header.add_child(title)

	var btn_move = _make_tab_btn("身法")
	var btn_combat = _make_tab_btn("打击感")
	var btn_parry = _make_tab_btn("弹反")
	var btn_skill = _make_tab_btn("技能")
	header.add_child(btn_move)
	header.add_child(btn_combat)
	header.add_child(btn_parry)
	header.add_child(btn_skill)
	root.add_child(header)

	_move_box = _make_box(root, false)
	_combat_box = _make_box(root, false)
	_parry_box = _make_box(root, false)
	_skill_box = _make_box(root, true)

	btn_move.pressed.connect(func(): _show_tab(_move_box))
	btn_combat.pressed.connect(func(): _show_tab(_combat_box))
	btn_parry.pressed.connect(func(): _show_tab(_parry_box))
	btn_skill.pressed.connect(func(): _show_tab(_skill_box))

	for p in MOVE_PARAMS:
		_add_slider(_move_box, _movement, p)
	for p in JUICE_PARAMS:
		_add_slider(_combat_box, JuiceManager, p)
	for p in COMBAT_PARAMS:
		_add_slider(_combat_box, _combat, p)
	_add_toggle(_combat_box, _combat, "allow_air_combo_charge", "空挥轻击可存重斩")
	_add_toggle(_combat_box, _combat, "show_hitboxes", "显示武器真实判定框")
	_add_toggle(_combat_box, JuiceManager, "show_damage_numbers", "显示伤害跳字")
	_add_toggle(_combat_box, JuiceManager, "sfx_enabled", "开启分层音效")

	for p in PARRY_PARAMS:
		_add_slider(_parry_box, _parry, p)

	if _skill != null:
		for p in SKILL_PARAMS:
			if p["key"] in _skill:
				_add_slider(_skill_box, _skill, p)

	var reset_btn = Button.new()
	reset_btn.text = "恢复全部默认参数"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.add_theme_font_size_override("font_size", 9)
	reset_btn.pressed.connect(_reset_defaults)
	root.add_child(reset_btn)

func _make_box(parent_node: Node, vis: bool) -> VBoxContainer:
	var b = VBoxContainer.new()
	b.add_theme_constant_override("separation", 2)
	b.visible = vis
	parent_node.add_child(b)
	return b

func _make_tab_btn(txt: String) -> Button:
	var b = Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 9)
	return b

func _show_tab(box: VBoxContainer) -> void:
	_move_box.visible = (box == _move_box)
	_combat_box.visible = (box == _combat_box)
	_parry_box.visible = (box == _parry_box)
	_skill_box.visible = (box == _skill_box)

func _add_slider(parent_box: VBoxContainer, target: Object, p: Dictionary) -> void:
	var key = p["key"]
	var init_val = target.get(key)
	var row = HBoxContainer.new()
	var lbl = Label.new()
	lbl.custom_minimum_size = Vector2(92, 0)
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.text = "%s: %.2f" % [p["label"], init_val]

	var slider = HSlider.new()
	slider.custom_minimum_size = Vector2(115, 0)
	slider.focus_mode = Control.FOCUS_NONE
	slider.min_value = p["min"]
	slider.max_value = p["max"]
	slider.step = p["step"]
	slider.value = init_val
	slider.value_changed.connect(func(v: float):
		target.set(key, v)
		if target == _combat:
			_combat.dev_overrides[key] = v
		lbl.text = "%s: %.2f" % [p["label"], v]
	)
	row.add_child(lbl)
	row.add_child(slider)
	parent_box.add_child(row)
	_defaults.append({"target": target, "key": key, "val": init_val, "control": slider})

func _add_toggle(parent_box: VBoxContainer, target: Object, key: String, label_text: String) -> void:
	var init_val = bool(target.get(key))
	var chk = CheckButton.new()
	chk.text = label_text
	chk.focus_mode = Control.FOCUS_NONE
	chk.add_theme_font_size_override("font_size", 9)
	chk.button_pressed = init_val
	chk.toggled.connect(func(on: bool):
		target.set(key, on)
	)
	parent_box.add_child(chk)
	_defaults.append({"target": target, "key": key, "val": init_val, "control": chk})

func _reset_defaults() -> void:
	if _combat != null:
		_combat.dev_overrides.clear()
	for item in _defaults:
		item["target"].set(item["key"], item["val"])
		var ctrl = item["control"]
		if ctrl is HSlider:
			ctrl.value = item["val"]
		elif ctrl is CheckButton:
			ctrl.button_pressed = item["val"]
