extends Control
class_name SettingsUI

# =============================================================================
# 《脊城》（SPINE CITY）1280×720 系统设置弹窗（主页与局内 ESC 共用）
# -----------------------------------------------------------------------------
# - 标签 0：按键设置（14 个核心动作双列单键自由改绑，physical_keycode 监听，
#           锁死 Esc/F1/F2/F5，监听态屏蔽 [R] 恢复默认以允许自由绑定 R 键）
# - 标签 1：画面与音频（全屏模式切换 + 可拖拽主音量滑条）
# - 右下角固定「应用」按钮：点击统一生效并写入 saves/settings.json
# - 严格遵循 SpineUITheme 四色语义与选中放大亮金层级
# =============================================================================

signal settings_closed()

var _is_open: bool = false
var _tab: int = 0                 # 0 = 按键设置, 1 = 画面与音频
var _kb_idx: int = 0              # 按键页光标 0..13
var _basic_idx: int = 0           # 基础页光标 0=全屏, 1=主音量
var _listening_action: String = ""
var _dragging_volume: bool = false

# 暂存草稿态，点击右下角「应用」后统一生效并落盘
var _draft_keybinds: Dictionary = {}
var _draft_fullscreen: bool = false
var _draft_volume: float = 1.0
var _dirty: bool = false

var _status_msg: String = ""
var _status_col: Color = SpineUITheme.INTERACT_CYAN
var _status_timer: float = 0.0
var _confirm_reset_timer: float = 0.0
var _anim_t: float = 0.0

const WIN_RECT := Rect2(220, 68, 840, 584)
const TAB_RECTS: Array[Rect2] = [
	Rect2(252, 128, 152, 36),
	Rect2(416, 128, 152, 36),
]
const CLOSE_RECT := Rect2(920, 84, 114, 34)
const RESET_RECT := Rect2(688, 594, 188, 36)
const APPLY_RECT := Rect2(890, 594, 144, 36)
const FULLSCREEN_CARD := Rect2(260, 206, 760, 74)
const VOLUME_CARD := Rect2(260, 302, 760, 92)
const VOLUME_BAR := Rect2(440, 342, 460, 14)

var _action_rects: Array[Rect2] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SpineUITheme.setup_hd_control(self, true)
	visible = false

func is_open() -> bool:
	return _is_open

func open_settings(initial_tab: int = 0) -> void:
	_tab = clampi(initial_tab, 0, 1)
	_kb_idx = 0
	_basic_idx = 0
	_listening_action = ""
	_dragging_volume = false
	_draft_keybinds = SettingsManager.keybinds.duplicate()
	_draft_fullscreen = SettingsManager.fullscreen
	_draft_volume = SettingsManager.master_volume
	_dirty = false
	_status_msg = ""
	_status_timer = 0.0
	_confirm_reset_timer = 0.0
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func close_settings() -> void:
	if not _is_open:
		return
	if _dirty:
		# 未点击应用直接关闭，还原主音量预览
		SettingsManager.preview_master_volume(SettingsManager.master_volume)
	_listening_action = ""
	_dragging_volume = false
	_confirm_reset_timer = 0.0
	_dirty = false
	_is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()
	emit_signal("settings_closed")

func _apply_changes() -> void:
	SettingsManager.commit_settings(_draft_keybinds, _draft_fullscreen, _draft_volume)
	_dirty = false
	_confirm_reset_timer = 0.0
	JuiceManager.play_charge_ready_sfx(1)
	if _draft_fullscreen:
		call_deferred("_verify_fullscreen_applied")
	else:
		_set_status("设置已应用并保存", SpineUITheme.CLEAR_GREEN, 2.4)

func _verify_fullscreen_applied() -> void:
	if not _is_open:
		return
	if _draft_fullscreen and not SettingsManager.is_actually_fullscreen():
		_set_status("已保存全屏设置（编辑器内嵌窗口会屏蔽全屏，关闭「嵌入游戏」或导出后生效）", SpineUITheme.SELECT_GOLD, 4.2)
	else:
		_set_status("设置已应用并保存", SpineUITheme.CLEAR_GREEN, 2.4)

func _process(delta: float) -> void:
	if not _is_open:
		return
	_anim_t += delta
	if _status_timer > 0.0:
		_status_timer = maxf(0.0, _status_timer - delta)
		if _status_timer <= 0.0:
			_status_msg = ""
	if _confirm_reset_timer > 0.0:
		_confirm_reset_timer = maxf(0.0, _confirm_reset_timer - delta)
	queue_redraw()

func _set_status(msg: String, col: Color, dur: float = 2.6) -> void:
	_status_msg = msg
	_status_col = col
	_status_timer = dur

func _update_volume_from_x(mx: float) -> void:
	var ratio = clampf((mx - VOLUME_BAR.position.x) / VOLUME_BAR.size.x, 0.0, 1.0)
	_draft_volume = snappedf(ratio, 0.01)
	_dirty = true
	SettingsManager.preview_master_volume(_draft_volume)

func _gui_input(event: InputEvent) -> void:
	if not _is_open:
		return
	# 监听改键态下屏蔽鼠标点击改项，仅允许按键盘完成或按 Esc 取消
	if _listening_action != "":
		if event is InputEventMouseButton and event.pressed:
			accept_event()
		return

	if event is InputEventMouseMotion:
		var mp: Vector2 = event.position
		if _dragging_volume and _tab == 1:
			_update_volume_from_x(mp.x)
			accept_event()
			return
		if _tab == 0:
			for i in range(_action_rects.size()):
				if _action_rects[i].has_point(mp):
					_kb_idx = i
					return
		else:
			if FULLSCREEN_CARD.has_point(mp):
				_basic_idx = 0
			elif VOLUME_CARD.has_point(mp):
				_basic_idx = 1
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			if _dragging_volume:
				_dragging_volume = false
				JuiceManager.play_swing_sfx(1)
				accept_event()
			return

		var mp: Vector2 = event.position
		if CLOSE_RECT.has_point(mp):
			close_settings()
			accept_event()
			return
		if APPLY_RECT.has_point(mp):
			_apply_changes()
			accept_event()
			return
		for ti in range(TAB_RECTS.size()):
			if TAB_RECTS[ti].has_point(mp):
				_tab = ti
				_dragging_volume = false
				_confirm_reset_timer = 0.0
				JuiceManager.play_swing_sfx(1)
				accept_event()
				return
		if _tab == 0:
			if RESET_RECT.has_point(mp):
				_handle_reset_request()
				accept_event()
				return
			for i in range(_action_rects.size()):
				if _action_rects[i].has_point(mp):
					_kb_idx = i
					_begin_listening()
					accept_event()
					return
		else:
			if FULLSCREEN_CARD.has_point(mp):
				_basic_idx = 0
				_draft_fullscreen = not _draft_fullscreen
				_dirty = true
				JuiceManager.play_swing_sfx(1)
				accept_event()
				return
			if VOLUME_BAR.grow(16.0).has_point(mp):
				_basic_idx = 1
				_dragging_volume = true
				_update_volume_from_x(mp.x)
				accept_event()
				return

func _unhandled_input(event: InputEvent) -> void:
	if not _is_open:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return

	var phys: int = int(event.physical_keycode)

	# ===== 监听改键态：直接截获所有按键（含 R / WASD / Space），仅 Esc 取消 =====
	if _listening_action != "":
		get_viewport().set_input_as_handled()
		if phys == KEY_ESCAPE:
			_listening_action = ""
			_set_status("已取消改键", SpineUITheme.TEXT_SECONDARY, 1.6)
			JuiceManager.play_swing_sfx(1)
			return
		if SettingsManager.is_forbidden_key(phys):
			_set_status("Esc / F1 / F2 / F5 为系统保留键，不可绑定", SpineUITheme.DANGER_RED, 2.4)
			JuiceManager.play_parry_sfx(false)
			return
		var old_code: int = int(_draft_keybinds.get(_listening_action, KEY_NONE))
		var swapped_act: String = ""
		for other_act in _draft_keybinds.keys():
			if str(other_act) != _listening_action and int(_draft_keybinds[other_act]) == phys:
				swapped_act = str(other_act)
				break
		_draft_keybinds[_listening_action] = phys
		if swapped_act != "":
			_draft_keybinds[swapped_act] = old_code
		_dirty = true
		var act_lbl = SettingsManager.get_action_label(_listening_action)
		var key_lbl = SettingsManager.format_keycode(phys)
		if swapped_act != "":
			_set_status("【%s】→ %s（已与【%s】互换，点右下角「应用」生效）" % [act_lbl, key_lbl, SettingsManager.get_action_label(swapped_act)], SpineUITheme.INTERACT_CYAN, 2.8)
		else:
			_set_status("【%s】→ %s（点右下角「应用」生效）" % [act_lbl, key_lbl], SpineUITheme.CLEAR_GREEN, 2.2)
		_listening_action = ""
		JuiceManager.play_charge_ready_sfx(1)
		return

	# ===== 常规浏览态 =====
	if phys == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_settings()
		return

	if phys == KEY_Q or phys == KEY_E or phys == KEY_TAB:
		_tab = 1 - _tab
		_dragging_volume = false
		_confirm_reset_timer = 0.0
		JuiceManager.play_swing_sfx(1)
		get_viewport().set_input_as_handled()
		return

	if _tab == 0:
		var total = SettingsManager.REBINDABLE_ACTIONS.size()
		if phys == KEY_R:
			_handle_reset_request()
			get_viewport().set_input_as_handled()
		elif phys == KEY_W or phys == KEY_UP:
			if _kb_idx >= 2:
				_kb_idx -= 2
			else:
				var col = _kb_idx % 2
				var last_same_col = total - 1
				while last_same_col >= 0 and (last_same_col % 2) != col:
					last_same_col -= 1
				_kb_idx = maxi(0, last_same_col)
			_confirm_reset_timer = 0.0
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif phys == KEY_S or phys == KEY_DOWN:
			if _kb_idx + 2 < total:
				_kb_idx += 2
			else:
				_kb_idx = _kb_idx % 2
			_confirm_reset_timer = 0.0
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif phys == KEY_A or phys == KEY_LEFT:
			if _kb_idx % 2 == 1:
				_kb_idx -= 1
				JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif phys == KEY_D or phys == KEY_RIGHT:
			if _kb_idx % 2 == 0 and _kb_idx + 1 < total:
				_kb_idx += 1
				JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif phys == KEY_ENTER or phys == KEY_KP_ENTER or phys == KEY_SPACE or phys == KEY_J:
			_begin_listening()
			get_viewport().set_input_as_handled()
	else:
		if phys == KEY_W or phys == KEY_UP or phys == KEY_S or phys == KEY_DOWN:
			_basic_idx = 1 - _basic_idx
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif _basic_idx == 0 and (phys == KEY_A or phys == KEY_D or phys == KEY_LEFT or phys == KEY_RIGHT or phys == KEY_ENTER or phys == KEY_SPACE or phys == KEY_J):
			_draft_fullscreen = not _draft_fullscreen
			_dirty = true
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif _basic_idx == 1 and (phys == KEY_A or phys == KEY_LEFT):
			_draft_volume = clampf(_draft_volume - 0.1, 0.0, 1.0)
			_dirty = true
			SettingsManager.preview_master_volume(_draft_volume)
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()
		elif _basic_idx == 1 and (phys == KEY_D or phys == KEY_RIGHT):
			_draft_volume = clampf(_draft_volume + 0.1, 0.0, 1.0)
			_dirty = true
			SettingsManager.preview_master_volume(_draft_volume)
			JuiceManager.play_swing_sfx(1)
			get_viewport().set_input_as_handled()

func _begin_listening() -> void:
	var total = SettingsManager.REBINDABLE_ACTIONS.size()
	if total <= 0:
		return
	_kb_idx = clampi(_kb_idx, 0, total - 1)
	_listening_action = str(SettingsManager.REBINDABLE_ACTIONS[_kb_idx]["action"])
	_confirm_reset_timer = 0.0
	_set_status("请按下新按键（Esc 取消 · Esc/F1/F2/F5 不可绑定）", SpineUITheme.SELECT_GOLD, 99.0)
	JuiceManager.play_swing_sfx(1)

func _handle_reset_request() -> void:
	if _confirm_reset_timer > 0.0:
		for entry in SettingsManager.REBINDABLE_ACTIONS:
			_draft_keybinds[str(entry["action"])] = int(entry["default_key"])
		_dirty = true
		_confirm_reset_timer = 0.0
		_set_status("已还原默认键位（点右下角「应用」保存生效）", SpineUITheme.CLEAR_GREEN, 2.6)
		JuiceManager.play_charge_ready_sfx(1)
	else:
		_confirm_reset_timer = 3.0
		_set_status("再按一次 [R] 或点击按钮确认恢复默认按键", SpineUITheme.DANGER_RED, 3.0)
		JuiceManager.play_parry_sfx(false)

func _draw() -> void:
	if not _is_open:
		return
	var font = ThemeDB.fallback_font
	if font == null:
		return

	draw_rect(Rect2(0, 0, SpineUITheme.HD_W, SpineUITheme.HD_H), Color(0.010, 0.014, 0.024, 0.86))
	SpineUITheme.draw_chamfer_panel(self, WIN_RECT, SpineUITheme.BG_PANEL_DEEP, SpineUITheme.BORDER_LIGHT, 16.0, 1.8)

	# 顶栏
	draw_string(font, Vector2(WIN_RECT.position.x + 32, WIN_RECT.position.y + 42), "系统设置", HORIZONTAL_ALIGNMENT_LEFT, 240.0, 22, SpineUITheme.TEXT_PRIMARY)
	SpineUITheme.draw_chamfer_panel(self, CLOSE_RECT, SpineUITheme.BG_CARD, SpineUITheme.BORDER_DIM, 8.0, 1.3)
	draw_string(font, Vector2(CLOSE_RECT.position.x, CLOSE_RECT.position.y + 23), "[Esc] 返回", HORIZONTAL_ALIGNMENT_CENTER, CLOSE_RECT.size.x, 14, SpineUITheme.TEXT_SECONDARY)

	# 双标签栏
	var tab_names = ["按键设置", "画面与音频"]
	for ti in range(2):
		var tab_r = TAB_RECTS[ti]
		var active = (_tab == ti)
		SpineUITheme.draw_chamfer_panel(self, tab_r, SpineUITheme.BG_CARD_ACTIVE if active else SpineUITheme.BG_CARD, SpineUITheme.SELECT_GOLD if active else SpineUITheme.BORDER_DIM, 8.0, 1.8 if active else 1.2)
		draw_string(font, Vector2(tab_r.position.x, tab_r.position.y + 24), tab_names[ti], HORIZONTAL_ALIGNMENT_CENTER, tab_r.size.x, 15, SpineUITheme.TEXT_PRIMARY if active else SpineUITheme.TEXT_SECONDARY)

	draw_line(Vector2(WIN_RECT.position.x + 28, 176), Vector2(WIN_RECT.end.x - 28, 176), SpineUITheme.LINE_SUBTLE, 1.2)

	if _tab == 0:
		_draw_keybind_tab(font)
	else:
		_draw_basic_tab(font)

	# 状态反馈条
	if _status_msg != "":
		draw_string(font, Vector2(WIN_RECT.position.x + 32, WIN_RECT.end.y - 68), _status_msg, HORIZONTAL_ALIGNMENT_LEFT, WIN_RECT.size.x - 64.0, 14, _status_col)

	# 右下角固定「应用」按钮（双标签共用；有未保存改动时亮绿高亮）
	var app_fill = Color(0.08, 0.24, 0.18, 0.98) if _dirty else SpineUITheme.BG_CARD
	var app_bdr = SpineUITheme.CLEAR_GREEN if _dirty else SpineUITheme.BORDER_DIM
	var app_col = SpineUITheme.CLEAR_GREEN if _dirty else SpineUITheme.TEXT_SECONDARY
	SpineUITheme.draw_chamfer_panel(self, APPLY_RECT, app_fill, app_bdr, 8.0, 2.0 if _dirty else 1.3)
	draw_string(font, Vector2(APPLY_RECT.position.x, APPLY_RECT.position.y + 24), "应用 *" if _dirty else "应用", HORIZONTAL_ALIGNMENT_CENTER, APPLY_RECT.size.x, 15, app_col)

	# 底栏操作提示
	var hint = "按任意键完成绑定   [Esc] 取消本次改键" if _listening_action != "" else (
		"[WASD] 选择   [点击/Enter] 改键   [Tab] 切页   [Esc] 返回" if _tab == 0 else
		"[W/S] 选择   [拖拽/点击/A/D] 调节   [Tab] 切页   [Esc] 返回"
	)
	draw_string(font, Vector2(WIN_RECT.position.x + 32, WIN_RECT.end.y - 26), hint, HORIZONTAL_ALIGNMENT_LEFT, 420.0, 13, SpineUITheme.TEXT_MUTED)

func _draw_keybind_tab(font: Font) -> void:
	_action_rects.clear()
	var actions = SettingsManager.REBINDABLE_ACTIONS
	var pulse = 0.5 + 0.5 * sin(_anim_t * 8.0)

	for i in range(actions.size()):
		var col_i = i % 2
		var row_i = i >> 1
		var base_r = Rect2(252.0 + float(col_i) * 394.0, 186.0 + float(row_i) * 42.0, 382.0, 36.0)
		_action_rects.append(base_r)

		var act = str(actions[i]["action"])
		var lbl = str(actions[i]["label"])
		var is_listening = (_listening_action == act)
		var is_focus = (_kb_idx == i)

		var r = SpineUITheme.draw_selectable_card(self, base_r, is_focus or is_listening, 7.0)
		draw_string(font, Vector2(r.position.x + 16, r.position.y + 23), lbl, HORIZONTAL_ALIGNMENT_LEFT, 190.0, 14, SpineUITheme.TEXT_PRIMARY if (is_focus or is_listening) else SpineUITheme.TEXT_SECONDARY)

		if is_listening:
			var wait_txt = "请按新键..."
			var w_col = Color(1.0, 0.85, 0.24, 0.65 + 0.35 * pulse)
			draw_string(font, Vector2(r.end.x - 140, r.position.y + 23), wait_txt, HORIZONTAL_ALIGNMENT_RIGHT, 122.0, 14, w_col)
		else:
			var k_code = int(_draft_keybinds.get(act, SettingsManager.get_action_keycode(act)))
			var k_lbl = SettingsManager.format_keycode(k_code)
			var kw = maxf(42.0, font.get_string_size(k_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16.0)
			SpineUITheme.draw_keycap(self, font, Vector2(r.end.x - kw - 12.0, r.position.y + 6.0), k_lbl, SpineUITheme.SELECT_GOLD if is_focus else SpineUITheme.INTERACT_CYAN, 13, is_focus)

	# 恢复默认按钮（监听态淡化提示不可点）
	var rst_confirm = _confirm_reset_timer > 0.0
	var rst_col = SpineUITheme.DANGER_RED if rst_confirm else (SpineUITheme.TEXT_MUTED if _listening_action != "" else SpineUITheme.TEXT_SECONDARY)
	var rst_bdr = SpineUITheme.DANGER_RED if rst_confirm else SpineUITheme.BORDER_DIM
	SpineUITheme.draw_chamfer_panel(self, RESET_RECT, SpineUITheme.BG_CARD, rst_bdr, 8.0, 1.3)
	var rst_txt = "确认恢复默认？[R]" if rst_confirm else "[R] 恢复默认按键"
	draw_string(font, Vector2(RESET_RECT.position.x, RESET_RECT.position.y + 24), rst_txt, HORIZONTAL_ALIGNMENT_CENTER, RESET_RECT.size.x, 14, rst_col)

func _draw_basic_tab(font: Font) -> void:
	# 1. 全屏切换
	var fs_sel = (_basic_idx == 0)
	var fs_r = SpineUITheme.draw_selectable_card(self, FULLSCREEN_CARD, fs_sel, 10.0)
	draw_string(font, Vector2(fs_r.position.x + 24, fs_r.position.y + 44), "显示模式", HORIZONTAL_ALIGNMENT_LEFT, 200.0, 17, SpineUITheme.TEXT_PRIMARY)
	var mode_txt = "全屏" if _draft_fullscreen else "窗口化 (1280×720)"
	var mode_col = SpineUITheme.CLEAR_GREEN if _draft_fullscreen else SpineUITheme.INTERACT_CYAN
	draw_string(font, Vector2(fs_r.end.x - 240, fs_r.position.y + 44), "◀  %s  ▶" % mode_txt, HORIZONTAL_ALIGNMENT_RIGHT, 214.0, 16, mode_col)

	# 2. 主音量滑条（支持鼠标拖拽与点击）
	var vol_sel = (_basic_idx == 1 or _dragging_volume)
	var vol_r = SpineUITheme.draw_selectable_card(self, VOLUME_CARD, vol_sel, 10.0)
	draw_string(font, Vector2(vol_r.position.x + 24, vol_r.position.y + 52), "主音量", HORIZONTAL_ALIGNMENT_LEFT, 160.0, 17, SpineUITheme.TEXT_PRIMARY)

	draw_rect(VOLUME_BAR, Color(0.03, 0.04, 0.065, 0.95))
	draw_rect(VOLUME_BAR, SpineUITheme.BORDER_LIGHT if vol_sel else SpineUITheme.BORDER_DIM, false, 1.3)
	var fill_w = VOLUME_BAR.size.x * _draft_volume
	if fill_w > 1.0:
		draw_rect(Rect2(VOLUME_BAR.position, Vector2(fill_w, VOLUME_BAR.size.y)), SpineUITheme.SELECT_GOLD if vol_sel else SpineUITheme.INTERACT_CYAN)
	var knob_x = VOLUME_BAR.position.x + fill_w
	var knob_r = 11.0 if _dragging_volume else 9.0
	draw_circle(Vector2(knob_x, VOLUME_BAR.get_center().y), knob_r, SpineUITheme.SELECT_GOLD if _dragging_volume else SpineUITheme.TEXT_PRIMARY)

	var pct_txt = "静音" if _draft_volume <= 0.001 else "%d%%" % int(round(_draft_volume * 100.0))
	draw_string(font, Vector2(vol_r.end.x - 96, vol_r.position.y + 52), pct_txt, HORIZONTAL_ALIGNMENT_RIGHT, 72.0, 16, SpineUITheme.TEXT_PRIMARY)
