extends PanelContainer
class_name DevPanel

var _target: MovementComponent = null
var _defaults: Dictionary = {}
var _sliders: Dictionary = {}
var _vbox: VBoxContainer = null

const PARAMS = [
	{"key": "max_run_speed", "label": "最大跑速", "min": 120.0, "max": 420.0, "step": 10.0},
	{"key": "gravity", "label": "基础重力", "min": 600.0, "max": 1800.0, "step": 50.0},
	{"key": "fall_gravity_mult", "label": "下落重力倍", "min": 1.0, "max": 2.4, "step": 0.05},
	{"key": "jump_velocity", "label": "跳跃初速", "min": -550.0, "max": -220.0, "step": 10.0},
	{"key": "double_jump_velocity", "label": "二段跳初速", "min": -500.0, "max": -200.0, "step": 10.0},
	{"key": "wall_jump_x", "label": "蹬墙横推", "min": 180.0, "max": 480.0, "step": 10.0},
	{"key": "wall_jump_y", "label": "蹬墙纵推", "min": -500.0, "max": -220.0, "step": 10.0},
	{"key": "dash_speed", "label": "冲刺速度", "min": 320.0, "max": 900.0, "step": 20.0},
	{"key": "dash_cooldown", "label": "冲刺冷却", "min": 0.10, "max": 1.00, "step": 0.04},
	{"key": "dash_jump_keep_ratio", "label": "冲刺跳保速", "min": 0.50, "max": 1.20, "step": 0.04},
	{"key": "air_drag_over_max", "label": "超速空阻", "min": 20.0, "max": 400.0, "step": 10.0},
]

func setup(movement: MovementComponent) -> void:
	_target = movement
	visible = false
	_build_ui()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_dev_panel"):
		visible = not visible

func _build_ui() -> void:
	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 2)
	add_child(_vbox)

	var title = Label.new()
	title.text = "开发者调参面板 (F1 关闭)"
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(0.25, 0.95, 1.0))
	_vbox.add_child(title)

	for p in PARAMS:
		var key = p["key"]
		var init_val = _target.get(key)
		_defaults[key] = init_val

		var row = HBoxContainer.new()
		var lbl = Label.new()
		lbl.custom_minimum_size = Vector2(96, 0)
		lbl.add_theme_font_size_override("font_size", 9)
		lbl.text = "%s: %.2f" % [p["label"], init_val]

		var slider = HSlider.new()
		slider.custom_minimum_size = Vector2(115, 0)
		slider.focus_mode = Control.FOCUS_NONE  # 防止点滑块后按空格误触发
		slider.min_value = p["min"]
		slider.max_value = p["max"]
		slider.step = p["step"]
		slider.value = init_val
		slider.value_changed.connect(func(v: float):
			_target.set(key, v)
			lbl.text = "%s: %.2f" % [p["label"], v]
		)

		row.add_child(lbl)
		row.add_child(slider)
		_vbox.add_child(row)
		_sliders[key] = slider

	var reset_btn = Button.new()
	reset_btn.text = "恢复默认参数"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.add_theme_font_size_override("font_size", 9)
	reset_btn.pressed.connect(_reset_defaults)
	_vbox.add_child(reset_btn)

func _reset_defaults() -> void:
	for key in _defaults.keys():
		_target.set(key, _defaults[key])
		if _sliders.has(key):
			_sliders[key].value = _defaults[key]
