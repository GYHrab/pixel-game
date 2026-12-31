extends Node

# =============================================================================
# 《脊城》（SPINE CITY）全局设置与自定义键位管理器
# -----------------------------------------------------------------------------
# 铁律：配置文件严格保存在游戏本体目录 saves/settings.json，绝不写 C 盘 user://！
# 规则：
# - 去掉双绑与预设，每个动作仅保留单一主键（physical_keycode），全权交给玩家自由改键。
# - 锁死 Esc / F1 / F2 / F5 为系统保留键，不可绑定。
# - 绑定冲突时自动与被占用动作互换按键，防止按键重叠锁死操作。
# =============================================================================

signal settings_changed()

const FORBIDDEN_KEYS: Array[int] = [KEY_ESCAPE, KEY_F1, KEY_F2, KEY_F5]

const REBINDABLE_ACTIONS: Array[Dictionary] = [
	{"action": "move_left",      "label": "向左移动",    "default_key": KEY_A},
	{"action": "move_right",     "label": "向右移动",    "default_key": KEY_D},
	{"action": "aim_up",         "label": "向上 / 抬头", "default_key": KEY_W},
	{"action": "aim_down",       "label": "向下 / 下蹲", "default_key": KEY_S},
	{"action": "jump",           "label": "跳跃",        "default_key": KEY_SPACE},
	{"action": "dash",           "label": "冲刺",        "default_key": KEY_SHIFT},
	{"action": "attack",         "label": "攻击 / 蓄力", "default_key": KEY_J},
	{"action": "parry",          "label": "格挡 / 弹反", "default_key": KEY_L},
	{"action": "skill",          "label": "武器主动技",  "default_key": KEY_I},
	{"action": "evo_skill",      "label": "进化主动技",  "default_key": KEY_K},
	{"action": "ultimate",       "label": "过载大招",    "default_key": KEY_U},
	{"action": "switch_weapon",  "label": "切换上次武器", "default_key": KEY_Q},
	{"action": "weapon_slot_1",  "label": "切换武器槽 1", "default_key": KEY_1},
	{"action": "weapon_slot_2",  "label": "切换武器槽 2", "default_key": KEY_2},
	{"action": "weapon_slot_3",  "label": "切换武器槽 3", "default_key": KEY_3},
	{"action": "interact",       "label": "交互 / 拾取",  "default_key": KEY_E},
	{"action": "toggle_loadout", "label": "随身整备页",   "default_key": KEY_TAB},
]

var keybinds: Dictionary = {}
var master_volume: float = 1.0
var fullscreen: bool = false

func _ready() -> void:
	_init_defaults()
	load_settings()
	apply_all()

func _init_defaults() -> void:
	keybinds.clear()
	for entry in REBINDABLE_ACTIONS:
		keybinds[str(entry["action"])] = int(entry["default_key"])
	master_volume = 1.0
	fullscreen = false

func _get_save_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://saves")
	return OS.get_executable_path().get_base_dir().path_join("saves")

func _get_settings_path() -> String:
	return _get_save_dir().path_join("settings.json")

func _ensure_save_dir() -> void:
	var d = _get_save_dir()
	if not DirAccess.dir_exists_absolute(d):
		DirAccess.make_dir_recursive_absolute(d)

func is_forbidden_key(phys_code: int) -> bool:
	return phys_code == KEY_NONE or FORBIDDEN_KEYS.has(phys_code)

func get_action_label(action: String) -> String:
	for entry in REBINDABLE_ACTIONS:
		if str(entry["action"]) == action:
			return str(entry["label"])
	return action

func get_action_keycode(action: String) -> int:
	if keybinds.has(action):
		return int(keybinds[action])
	for entry in REBINDABLE_ACTIONS:
		if str(entry["action"]) == action:
			return int(entry["default_key"])
	return KEY_NONE

func get_key_label(action: String) -> String:
	return format_keycode(get_action_keycode(action))

func get_movelist_keycode() -> int:
	# 若玩家将 H 改绑给任一战斗/交互动作，则出招表自动回退至 F3 防止按键冲突
	for entry in REBINDABLE_ACTIONS:
		if get_action_keycode(str(entry["action"])) == KEY_H:
			return KEY_F3
	return KEY_H

func get_movelist_key_label() -> String:
	return format_keycode(get_movelist_keycode())

func format_keycode(code: int) -> String:
	match code:
		KEY_SPACE:
			return "SPACE"
		KEY_SHIFT:
			return "SHIFT"
		KEY_CTRL:
			return "CTRL"
		KEY_ALT:
			return "ALT"
		KEY_TAB:
			return "TAB"
		KEY_ENTER, KEY_KP_ENTER:
			return "ENTER"
		KEY_BACKSPACE:
			return "BKSP"
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
		KEY_NONE:
			return "—"
		_:
			var s = OS.get_keycode_string(code).to_upper()
			return s if s != "" else ("#%d" % code)

func set_action_key(action: String, phys_code: int) -> Dictionary:
	if not keybinds.has(action):
		return {"ok": false, "reason": "未知动作"}
	if is_forbidden_key(phys_code):
		return {"ok": false, "reason": "Esc / F1 / F2 / F5 为系统保留键，不可绑定"}

	var old_code: int = int(keybinds[action])
	if old_code == phys_code:
		return {"ok": true, "swapped_with": ""}

	var swapped_action: String = ""
	for other_act in keybinds.keys():
		if str(other_act) != action and int(keybinds[other_act]) == phys_code:
			swapped_action = str(other_act)
			break

	keybinds[action] = phys_code
	_apply_action_to_input_map(action, phys_code)

	var swapped_label: String = ""
	if swapped_action != "":
		keybinds[swapped_action] = old_code
		_apply_action_to_input_map(swapped_action, old_code)
		swapped_label = get_action_label(swapped_action)

	save_settings()
	emit_signal("settings_changed")
	return {"ok": true, "swapped_with": swapped_label}

func reset_keybinds() -> void:
	for entry in REBINDABLE_ACTIONS:
		var act = str(entry["action"])
		var code = int(entry["default_key"])
		keybinds[act] = code
		_apply_action_to_input_map(act, code)
	save_settings()
	emit_signal("settings_changed")

func set_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	_apply_audio()
	save_settings()
	emit_signal("settings_changed")

func preview_master_volume(val: float) -> void:
	var v = clampf(val, 0.0, 1.0)
	var bus_idx = AudioServer.get_bus_index("Master")
	if bus_idx < 0:
		bus_idx = 0
	if v <= 0.001:
		AudioServer.set_bus_mute(bus_idx, true)
	else:
		AudioServer.set_bus_mute(bus_idx, false)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(v))

func set_fullscreen(enabled: bool) -> void:
	fullscreen = enabled
	_apply_display()
	save_settings()
	emit_signal("settings_changed")

func commit_settings(new_keybinds: Dictionary, new_fullscreen: bool, new_volume: float) -> void:
	for entry in REBINDABLE_ACTIONS:
		var act = str(entry["action"])
		if new_keybinds.has(act):
			var code = int(new_keybinds[act])
			if not is_forbidden_key(code):
				keybinds[act] = code
	fullscreen = new_fullscreen
	master_volume = clampf(new_volume, 0.0, 1.0)
	apply_all()
	save_settings()
	emit_signal("settings_changed")

func is_actually_fullscreen() -> bool:
	var m = DisplayServer.window_get_mode()
	if m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		return true
	var win = get_window()
	if win != null and (win.mode == Window.MODE_FULLSCREEN or win.mode == Window.MODE_EXCLUSIVE_FULLSCREEN):
		return true
	return false

func apply_all() -> void:
	for entry in REBINDABLE_ACTIONS:
		var act = str(entry["action"])
		_apply_action_to_input_map(act, get_action_keycode(act))
	_apply_audio()
	_apply_display()

func _apply_action_to_input_map(action: String, phys_code: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	InputMap.action_erase_events(action)
	if phys_code != KEY_NONE:
		var ev = InputEventKey.new()
		ev.physical_keycode = phys_code as Key
		InputMap.action_add_event(action, ev)

func _apply_audio() -> void:
	preview_master_volume(master_volume)

func _apply_display() -> void:
	var win = get_window()
	if fullscreen:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		if win != null and win.mode != Window.MODE_FULLSCREEN and win.mode != Window.MODE_EXCLUSIVE_FULLSCREEN:
			win.mode = Window.MODE_FULLSCREEN
		if not is_actually_fullscreen():
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			if win != null:
				win.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		if win != null:
			win.mode = Window.MODE_WINDOWED
			win.size = Vector2i(1280, 720)
		DisplayServer.window_set_size(Vector2i(1280, 720))
		var scr = DisplayServer.window_get_current_screen()
		var scr_pos = DisplayServer.screen_get_position(scr)
		var scr_size = DisplayServer.screen_get_size(scr)
		var offset = Vector2i((scr_size.x - 1280) >> 1, (scr_size.y - 720) >> 1)
		DisplayServer.window_set_position(scr_pos + offset)

func save_settings() -> void:
	_ensure_save_dir()
	var data = {
		"version": 1,
		"master_volume": snappedf(master_volume, 0.01),
		"fullscreen": fullscreen,
		"keybinds": keybinds.duplicate(),
	}
	var f = FileAccess.open(_get_settings_path(), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()

func load_settings() -> void:
	var path = _get_settings_path()
	if not FileAccess.file_exists(path):
		return
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	master_volume = clampf(float(parsed.get("master_volume", 1.0)), 0.0, 1.0)
	fullscreen = bool(parsed.get("fullscreen", false))

	var saved_kb = parsed.get("keybinds", {})
	if typeof(saved_kb) == TYPE_DICTIONARY:
		for entry in REBINDABLE_ACTIONS:
			var act = str(entry["action"])
			if saved_kb.has(act):
				var code = int(saved_kb[act])
				if not is_forbidden_key(code):
					keybinds[act] = code
