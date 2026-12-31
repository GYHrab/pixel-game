extends Control
class_name PauseMenuUI

# =============================================================================
# 《脊城》（SPINE CITY）1280×720 局内 ESC 暂停菜单
# -----------------------------------------------------------------------------
# - 安全屋 / 关卡 / 练功沙盒共用，严格对齐 SpineUITheme 视觉规范
# - 选项：继续游戏 / 按键与设置 / 返回主标题 / 退出到桌面
# - 内嵌 SettingsUI 子面板，关闭设置后平滑返回暂停菜单且保持暂停态
# - 关卡中 confirm_on_leave = true，离开/退出需二次确认防误触
# =============================================================================

const SettingsUIScript = preload("res://ui/SettingsUI.gd")

var confirm_on_leave: bool = false
var scene_subtitle: String = ""
var can_open_callback: Callable = Callable()
var on_before_leave: Callable = Callable()

var _is_open: bool = false
var _cursor: int = 0
var _confirm_idx: int = -1
var _confirm_timer: float = 0.0
var _settings_ui: SettingsUI = null

const PANEL_RECT := Rect2(440, 140, 400, 440)
const BTN_X: float = 480.0
const BTN_W: float = 320.0
const BTN_H: float = 54.0
const BTN_GAP: float = 14.0
const BTN_START_Y: float = 232.0

const MENU_ITEMS: Array[Dictionary] = [
	{"label": "继续游戏", "sub": "返回当前画面"},
	{"label": "按键与设置", "sub": "自定义键位 · 全屏 · 主音量"},
	{"label": "返回主标题", "sub": "切换存档或重新进入"},
	{"label": "退出到桌面", "sub": "关闭游戏程序"},
]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SpineUITheme.setup_hd_control(self, true)
	visible = false

	_settings_ui = SettingsUIScript.new()
	add_child(_settings_ui)
	# 父节点已应用 0.5 缩放至 1280×720 逻辑坐标，子节点保持 1:1 避免二次缩放
	_settings_ui.scale = Vector2.ONE
	_settings_ui.settings_closed.connect(_on_settings_closed)

func is_open() -> bool:
	return _is_open

func open_menu() -> void:
	if _is_open:
		return
	_is_open = true
	_cursor = 0
	_confirm_idx = -1
	_confirm_timer = 0.0
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_tree().paused = true
	JuiceManager.play_swing_sfx(1)
	queue_redraw()

func close_menu() -> void:
	if not _is_open:
		return
	if _settings_ui != null and _settings_ui.is_open():
		_settings_ui.close_settings()
	_is_open = false
	_confirm_idx = -1
	_confirm_timer = 0.0
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	JuiceManager.play_swing_sfx(1)
	queue_redraw()

func _on_settings_closed() -> void:
	if _is_open:
		mouse_filter = Control.MOUSE_FILTER_STOP
		queue_redraw()

func _get_btn_rect(idx: int) -> Rect2:
	return Rect2(BTN_X, BTN_START_Y + float(idx) * (BTN_H + BTN_GAP), BTN_W, BTN_H)

func _process(delta: float) -> void:
	if not _is_open:
		return
	if _confirm_timer > 0.0:
		_confirm_timer = maxf(0.0, _confirm_timer - delta)
		if _confirm_timer <= 0.0:
			_confirm_idx = -1
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if _settings_ui != null and _settings_ui.is_open():
		return

	if event is InputEventMouseMotion:
		var mp: Vector2 = event.position
		for i in range(MENU_ITEMS.size()):
			if _get_btn_rect(i).has_point(mp):
				if _cursor != i:
					_cursor = i
					if _confirm_idx != i:
						_confirm_idx = -1
						_confirm_timer = 0.0
					queue_redraw()
				return
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp: Vector2 = event.position
		for i in range(MENU_ITEMS.size()):
			if _get_btn_rect(i).has_point(mp):
				_cursor = i
				accept_event()
				_activate_selected()
				return

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var phys: int = int(event.physical_keycode)

	if not _is_open:
		if phys != KEY_ESCAPE:
			return
		if get_tree().paused:
			return
		if can_open_callback.is_valid() and not bool(can_open_callback.call()):
			return
		get_viewport().set_input_as_handled()
		open_menu()
		return

	if _settings_ui != null and _settings_ui.is_open():
		return

	# 暂停态下消费所有键盘输入，避免穿透到场景热键
	get_viewport().set_input_as_handled()

	if phys == KEY_ESCAPE:
		close_menu()
		return
	if phys == KEY_W or phys == KEY_UP:
		_move_cursor(-1)
		return
	if phys == KEY_S or phys == KEY_DOWN:
		_move_cursor(1)
		return
	if phys == KEY_ENTER or phys == KEY_KP_ENTER or phys == KEY_SPACE or phys == KEY_J:
		_activate_selected()
		return

func _move_cursor(step: int) -> void:
	var n = MENU_ITEMS.size()
	_cursor = (_cursor + step + n) % n
	if _confirm_idx != _cursor:
		_confirm_idx = -1
		_confirm_timer = 0.0
	JuiceManager.play_swing_sfx(1)
	queue_redraw()

func _activate_selected() -> void:
	match _cursor:
		0:
			close_menu()
		1:
			_confirm_idx = -1
			_confirm_timer = 0.0
			if _settings_ui != null:
				_settings_ui.open_settings(0)
				JuiceManager.play_swing_sfx(1)
				queue_redraw()
		2:
			if confirm_on_leave and _confirm_idx != 2:
				_confirm_idx = 2
				_confirm_timer = 3.2
				JuiceManager.play_parry_sfx(false)
				queue_redraw()
				return
			_leave_to_title()
		3:
			if confirm_on_leave and _confirm_idx != 3:
				_confirm_idx = 3
				_confirm_timer = 3.2
				JuiceManager.play_parry_sfx(false)
				queue_redraw()
				return
			_quit_to_desktop()

func _leave_to_title() -> void:
	_is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	Engine.time_scale = 1.0
	if on_before_leave.is_valid():
		on_before_leave.call()
	get_viewport().set_input_as_handled()
	get_tree().change_scene_to_file("res://scenes/CharacterSelect.tscn")

func _quit_to_desktop() -> void:
	_is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	Engine.time_scale = 1.0
	if on_before_leave.is_valid():
		on_before_leave.call()
	get_viewport().set_input_as_handled()
	get_tree().quit()

func _draw() -> void:
	if not _is_open:
		return
	var font = ThemeDB.fallback_font

	# 全屏暗幕压暗底层战场
	draw_rect(Rect2(0.0, 0.0, SpineUITheme.HD_W, SpineUITheme.HD_H), Color(0.014, 0.020, 0.032, 0.72))

	# 居中暂停主面板
	SpineUITheme.draw_chamfer_panel(self, PANEL_RECT, SpineUITheme.BG_PANEL_DEEP, SpineUITheme.BORDER_LIGHT, 14.0, 1.8)
	SpineUITheme.draw_corner_brackets(self, PANEL_RECT.grow(-6.0), SpineUITheme.INTERACT_CYAN, 14.0, 2.0)

	# 标题与当前区域副标
	draw_string(
		font,
		Vector2(PANEL_RECT.position.x, PANEL_RECT.position.y + 44.0),
		"暂 停",
		HORIZONTAL_ALIGNMENT_CENTER,
		PANEL_RECT.size.x,
		26,
		SpineUITheme.TEXT_PRIMARY
	)
	if scene_subtitle != "":
		draw_string(
			font,
			Vector2(PANEL_RECT.position.x, PANEL_RECT.position.y + 68.0),
			scene_subtitle,
			HORIZONTAL_ALIGNMENT_CENTER,
			PANEL_RECT.size.x,
			13,
			SpineUITheme.TEXT_SECONDARY
		)
	draw_line(
		Vector2(PANEL_RECT.position.x + 32.0, PANEL_RECT.position.y + 80.0),
		Vector2(PANEL_RECT.end.x - 32.0, PANEL_RECT.position.y + 80.0),
		SpineUITheme.LINE_SUBTLE,
		1.0
	)

	# 4 个主操作按钮
	for i in range(MENU_ITEMS.size()):
		var base_r = _get_btn_rect(i)
		var is_sel = (_cursor == i)
		var is_confirm = (_confirm_idx == i and _confirm_timer > 0.0)
		var draw_r = base_r.grow(3.5) if is_sel else base_r

		if is_confirm:
			SpineUITheme.draw_chamfer_panel(
				self,
				draw_r,
				Color(0.22, 0.06, 0.09, 0.98),
				SpineUITheme.DANGER_RED,
				10.0,
				2.4,
				SpineUITheme.DANGER_RED
			)
		else:
			draw_r = SpineUITheme.draw_selectable_card(self, base_r, is_sel, 10.0)

		var title_txt = str(MENU_ITEMS[i]["label"])
		var sub_txt = str(MENU_ITEMS[i]["sub"])
		var title_col = SpineUITheme.SELECT_GOLD if is_sel else SpineUITheme.TEXT_PRIMARY
		var sub_col = SpineUITheme.TEXT_SECONDARY if is_sel else SpineUITheme.TEXT_MUTED

		if is_confirm:
			title_txt = "再按一次确认放弃本局" if i == 2 else "再按一次确认退出桌面"
			sub_txt = "本局未结算装备与拾取武器将清空" if i == 2 else "未结算的本局进度不会保留"
			title_col = SpineUITheme.DANGER_RED
			sub_col = SpineUITheme.TEXT_PRIMARY

		draw_string(
			font,
			Vector2(draw_r.position.x, draw_r.position.y + 25.0),
			title_txt,
			HORIZONTAL_ALIGNMENT_CENTER,
			draw_r.size.x,
			17,
			title_col
		)
		draw_string(
			font,
			Vector2(draw_r.position.x, draw_r.position.y + 44.0),
			sub_txt,
			HORIZONTAL_ALIGNMENT_CENTER,
			draw_r.size.x,
			12,
			sub_col
		)

	# 底部操作提示
	var hint_y = PANEL_RECT.end.y - 24.0
	if _confirm_idx != -1 and _confirm_timer > 0.0:
		draw_string(
			font,
			Vector2(PANEL_RECT.position.x, hint_y),
			"▲ 危险操作：再按一次确认，或移动光标取消",
			HORIZONTAL_ALIGNMENT_CENTER,
			PANEL_RECT.size.x,
			12,
			SpineUITheme.DANGER_RED
		)
	else:
		draw_string(
			font,
			Vector2(PANEL_RECT.position.x, hint_y),
			"[W/S] 移动   [Enter/J] 确认   [Esc] 继续",
			HORIZONTAL_ALIGNMENT_CENTER,
			PANEL_RECT.size.x,
			12,
			SpineUITheme.TEXT_MUTED
		)
