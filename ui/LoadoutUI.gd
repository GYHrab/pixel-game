extends Control
class_name LoadoutUI

# =============================================================================
# 《脊城》（SPINE CITY）1280×720 极简高可读改装台 & 合并暂停整备页
# -----------------------------------------------------------------------------
# 1) Tab 与 B 合二为一：统一打开暂停态【随身整备页】（大招演出中与 Boss 战中禁止打开防逃招）。
#    - 上半区：主/副手武器双槽（标明真实攻速秒数 / 满蓄伤害 / 射程）+ 仅显示背包未装备的备用武器（彻底去重！）
#    - 下半区：5 枚脊柱插槽横向速览卡，光标选中即显词条，少记一个键！
# 2) 神经改装手术台：
#    - 清掉伪英文装饰与长废话，红框不再乱当普通底框（统一深灰蓝底 + 菱形◆/三角▲角标，仅选中框亮金并放大）。
#    - 核心新增【换装前后数值差预览】（生命上限 8→10、冷却效率 100%→115%、冲刺CD、共鸣激活/排异预警一目了然）。
# =============================================================================

signal workstation_closed()

var _loadout: LoadoutComponent = null
var _combat: CombatComponent = null
var sandbox_all_weapons: bool = false

# "" | "station" (改装手术台) | "bag" (Tab/B 合并随身整备页)
var _modal_mode: String = ""
var _station_name: String = "神经改装台"
var _sandbox_free_mode: bool = false

# 改装台光标：_st_pane 0=左5槽(0..4), 1=右待装网格(0..N-1)
var _st_pane: int = 0
var _st_slot_idx: int = 0
var _st_grid_idx: int = 0
var _trinket_swap_cursor: int = 2
var _confirm_unequip_heart: bool = false
var _confirm_replace_heart_id: String = ""

# 合并整备页光标：_bag_section 0=主副武器槽(0..1), 1=备用武器列表, 2=下方5脊柱槽查看(0..4)
var _bag_section: int = 0
var _bag_target_slot: int = 0
var _bag_spare_idx: int = 0
var _bag_spine_idx: int = 0

var _close_rect: Rect2 = Rect2()
var _slot_rects: Array[Rect2] = []
var _grid_rects: Array[Rect2] = []
var _bag_slot_rects: Array[Rect2] = [Rect2(), Rect2(), Rect2()]
var _bag_spare_rects: Array[Rect2] = []
var _bag_spine_rects: Array[Rect2] = []

const WEAPON_META: Dictionary = {
	"katana": {"i": "瞬移斩", "u": "零号裁决", "spd_txt": "0.14s 极快", "pwr_txt": "满蓄 6伤", "rng_txt": "射程 108", "spd": 0.95, "pwr": 0.58, "rng": 0.50},
	"hammer": {"i": "裂地震", "u": "赤巢震岳", "spd_txt": "0.42s 重型", "pwr_txt": "满蓄 10伤", "rng_txt": "射程 152", "spd": 0.36, "pwr": 1.00, "rng": 0.74},
	"spear":  {"i": "疾风突", "u": "轨炮龙枪", "spd_txt": "0.24s 中速", "pwr_txt": "满蓄 8+1伤", "rng_txt": "射程 212", "spd": 0.66, "pwr": 0.82, "rng": 1.00},
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SpineUITheme.setup_hd_control(self, true)

func setup(loadout: LoadoutComponent) -> void:
	_loadout = loadout
	SpineUITheme.setup_hd_control(self, true)
	if _loadout and _loadout.get_parent() and "combat" in _loadout.get_parent():
		_combat = _loadout.get_parent().combat
	if _loadout and not _loadout.loadout_changed.is_connected(_on_loadout_changed):
		_loadout.loadout_changed.connect(_on_loadout_changed)
	queue_redraw()

func _on_loadout_changed() -> void:
	queue_redraw()

func is_modal_open() -> bool:
	return _modal_mode != ""

func _can_open_pause_gear() -> bool:
	if _combat == null or _loadout == null:
		return false
	var p = _loadout.get_parent()
	if p != null:
		if "health" in p and p.health and p.health.is_dead:
			return false
		# 大招演出期间严禁打开暂停页
		if "ultimate" in p and p.ultimate and p.ultimate.is_casting:
			return false
	# Boss 战交战期间严禁暂停换装逃招
	for b in get_tree().get_nodes_in_group("bosses"):
		if is_instance_valid(b):
			if p != null and p.has_signal("tech_triggered"):
				p.emit_signal("tech_triggered", "Boss 交战中无法打开整备!")
			return false
	return true

func open_weapon_bag() -> void:
	if not _can_open_pause_gear():
		return
	_modal_mode = "bag"
	var spares = _get_unequipped_spare_weapons()
	_bag_target_slot = 1 if _combat.weapons.size() >= 2 else 0
	_bag_section = 1 if not spares.is_empty() else 0
	_bag_spare_idx = 0
	_bag_spine_idx = 0
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_tree().paused = true
	queue_redraw()

func close_weapon_bag() -> void:
	if _modal_mode != "bag":
		return
	_modal_mode = ""
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	if not sandbox_all_weapons and _loadout and _loadout.get_parent():
		RunState.sync_from_player(_loadout.get_parent())
	queue_redraw()

func open_workstation(station_title: String = "神经改装台", sandbox_free_mode: bool = false) -> void:
	_station_name = station_title
	_sandbox_free_mode = sandbox_free_mode
	_confirm_unequip_heart = false
	_confirm_replace_heart_id = ""
	_modal_mode = "station"
	var avail = _get_available_stash_list()
	if not avail.is_empty():
		_st_pane = 1
		_st_grid_idx = clampi(_st_grid_idx, 0, avail.size() - 1)
	else:
		_st_pane = 0
		_st_slot_idx = 0
	mouse_filter = Control.MOUSE_FILTER_STOP
	get_tree().paused = true
	queue_redraw()

func close_workstation() -> void:
	if _modal_mode != "station":
		return
	_confirm_unequip_heart = false
	_confirm_replace_heart_id = ""
	_modal_mode = ""
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	if not _sandbox_free_mode and _loadout and _loadout.get_parent():
		RunState.sync_from_player(_loadout.get_parent())
	queue_redraw()
	emit_signal("workstation_closed")

func _get_available_stash_list() -> Array[String]:
	var out: Array[String] = []
	if _loadout == null:
		return out
	var src: Array = EquipmentDB.get_all_ids() if _sandbox_free_mode else RunState.stash_items
	for raw_id in src:
		var sid = str(raw_id)
		if not _loadout.slots.has(sid):
			out.append(sid)
	return out

# 只返回【尚未装备在槽 1 / 2 / 3】的背包备用武器，彻底消除重复罗列！
func _get_unequipped_spare_weapons() -> Array[String]:
	var out: Array[String] = []
	if _combat == null:
		return out
	var src: Array = WeaponDB.WEAPONS.keys() if sandbox_all_weapons else RunState.weapon_bag
	for w in src:
		var wid = str(w)
		if not _combat.weapons.has(wid) and not out.has(wid):
			out.append(wid)
	return out

# =============================================================================
# 换装前后数值差与共鸣模拟器（装之前一眼看清变强多少 / 是否触发排异！）
# =============================================================================
func _simulate_metrics(sim_slots: Array[String]) -> Dictionary:
	var c_fac = str(EquipmentDB.get_item(sim_slots[0]).get("faction", "")) if sim_slots[0] != "" else ""
	var g_fac = str(EquipmentDB.get_item(sim_slots[1]).get("faction", "")) if sim_slots[1] != "" else ""
	var cg_syn = c_fac if (c_fac in ["cyber", "flesh"] and c_fac == g_fac) else ""

	var tc = 0
	var tf = 0
	for i in range(2, 5):
		if sim_slots[i] != "":
			var f = str(EquipmentDB.get_item(sim_slots[i]).get("faction", ""))
			if f == "cyber":
				tc += 1
			elif f == "flesh":
				tf += 1
	var tr_syn = "cyber" if tc == 3 else ("flesh" if tf == 3 else "")

	var rej_n = 0
	if c_fac in ["cyber", "flesh"]:
		for i in range(1, 5):
			if sim_slots[i] != "":
				var sf = str(EquipmentDB.get_item(sim_slots[i]).get("faction", ""))
				if sf in ["cyber", "flesh"] and sf != c_fac:
					rej_n += 1

	var hp_max = LoadoutComponent.DEFAULT_BASE_MAX_HP
	if cg_syn == "flesh":
		hp_max += 2
	if sim_slots.has("flesh_marrow"):
		hp_max += 2

	var cd_pct = 100 + (15 if cg_syn == "cyber" else 0) - min(20, rej_n * 5)
	var dash_cd = 0.70 - (0.15 if sim_slots.has("cyber_coil") else 0.0)

	return {
		"hp": hp_max,
		"cd_pct": cd_pct,
		"dash_cd": dash_cd,
		"cg_syn": cg_syn,
		"tr_syn": tr_syn,
		"rej_n": rej_n,
	}

func _preview_target_slot_for(item_id: String) -> int:
	var t = _loadout.find_target_slot(item_id)
	if t >= 0:
		return t
	var d = EquipmentDB.get_item(item_id)
	if str(d.get("slot_type", "")) == "trinket":
		return _trinket_swap_cursor
	return -1

# =============================================================================
# 鼠标与纯键盘交互
# =============================================================================
func _gui_input(event: InputEvent) -> void:
	if _modal_mode == "":
		return
	if event is InputEventMouseMotion:
		var mp: Vector2 = event.position
		if _modal_mode == "station":
			for i in range(_slot_rects.size()):
				if _slot_rects[i].has_point(mp):
					_st_pane = 0
					_st_slot_idx = i
					queue_redraw()
					return
			for j in range(_grid_rects.size()):
				if _grid_rects[j].has_point(mp):
					_st_pane = 1
					_st_grid_idx = j
					queue_redraw()
					return
		elif _modal_mode == "bag":
			for s in range(2):
				if _bag_slot_rects[s].has_point(mp):
					_bag_section = 0
					_bag_target_slot = s
					queue_redraw()
					return
			for k in range(_bag_spare_rects.size()):
				if _bag_spare_rects[k].has_point(mp):
					_bag_section = 1
					_bag_spare_idx = k
					queue_redraw()
					return
			for sp in range(_bag_spine_rects.size()):
				if _bag_spine_rects[sp].has_point(mp):
					_bag_section = 2
					_bag_spine_idx = sp
					queue_redraw()
					return
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp: Vector2 = event.position
		if _close_rect.has_point(mp):
			if _modal_mode == "station":
				close_workstation()
			else:
				close_weapon_bag()
			accept_event()
			return
		if _modal_mode == "station":
			for i in range(_slot_rects.size()):
				if _slot_rects[i].has_point(mp):
					_st_pane = 0
					_st_slot_idx = i
					_activate_station_selection()
					accept_event()
					return
			for j in range(_grid_rects.size()):
				if _grid_rects[j].has_point(mp):
					_st_pane = 1
					_st_grid_idx = j
					_activate_station_selection()
					accept_event()
					return
		elif _modal_mode == "bag":
			for s in range(2):
				if _bag_slot_rects[s].has_point(mp):
					_bag_section = 0
					_bag_target_slot = s
					_swap_active_weapons_if_two()
					accept_event()
					return
			for k in range(_bag_spare_rects.size()):
				if _bag_spare_rects[k].has_point(mp):
					_bag_section = 1
					_bag_spare_idx = k
					_equip_spare_weapon()
					accept_event()
					return
			for sp in range(_bag_spine_rects.size()):
				if _bag_spine_rects[sp].has_point(mp):
					_bag_section = 2
					_bag_spine_idx = sp
					JuiceManager.play_swing_sfx(1)
					queue_redraw()
					accept_event()
					return

func _unhandled_input(event: InputEvent) -> void:
	if _modal_mode == "station":
		if event is InputEventKey and event.pressed and not event.echo:
			var avail = _get_available_stash_list()
			if event.physical_keycode == KEY_ESCAPE or event.is_action_pressed("interact") or event.is_action_pressed("toggle_loadout"):
				close_workstation()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("move_left"):
				if _st_pane == 1:
					if _st_grid_idx % 2 == 1:
						_st_grid_idx -= 1
					else:
						_st_pane = 0
						_st_slot_idx = clampi(_st_grid_idx >> 1, 0, 4)
					_clear_heart_confirms()
					JuiceManager.play_swing_sfx(1)
					queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("move_right"):
				if _st_pane == 0 and not avail.is_empty():
					_st_pane = 1
					_st_grid_idx = clampi(_st_slot_idx * 2, 0, avail.size() - 1)
					_clear_heart_confirms()
					JuiceManager.play_swing_sfx(1)
					queue_redraw()
				elif _st_pane == 1 and (_st_grid_idx % 2 == 0) and (_st_grid_idx + 1 < avail.size()):
					_st_grid_idx += 1
					_clear_heart_confirms()
					JuiceManager.play_swing_sfx(1)
					queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("aim_up"):
				if _st_pane == 0:
					_st_slot_idx = (_st_slot_idx - 1 + 5) % 5
				elif not avail.is_empty():
					_st_grid_idx = max(0, _st_grid_idx - 2) if _st_grid_idx >= 2 else (avail.size() - 1)
				_clear_heart_confirms()
				JuiceManager.play_swing_sfx(1)
				queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("aim_down"):
				if _st_pane == 0:
					_st_slot_idx = (_st_slot_idx + 1) % 5
				elif not avail.is_empty():
					_st_grid_idx = (_st_grid_idx + 2) if (_st_grid_idx + 2 < avail.size()) else 0
				_clear_heart_confirms()
				JuiceManager.play_swing_sfx(1)
				queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("jump") or event.is_action_pressed("attack") or event.is_action_pressed("ui_accept"):
				_activate_station_selection()
				get_viewport().set_input_as_handled()
		return

	if _modal_mode == "bag":
		if event is InputEventKey and event.pressed and not event.echo:
			var spares = _get_unequipped_spare_weapons()
			if event.physical_keycode == KEY_ESCAPE or event.physical_keycode == KEY_B or event.is_action_pressed("toggle_loadout"):
				close_weapon_bag()
				get_viewport().set_input_as_handled()
			elif event.physical_keycode == KEY_1 or event.is_action_pressed("weapon_slot_1"):
				_bag_target_slot = 0
				JuiceManager.play_swing_sfx(1)
				queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.physical_keycode == KEY_2 or event.is_action_pressed("weapon_slot_2"):
				_bag_target_slot = 1
				JuiceManager.play_swing_sfx(1)
				queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.physical_keycode == KEY_3 or event.is_action_pressed("weapon_slot_3"):
				_bag_target_slot = 2
				JuiceManager.play_swing_sfx(1)
				queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("move_left"):
				if _bag_section == 2:
					_bag_spine_idx = (_bag_spine_idx - 1 + 5) % 5
				else:
					_bag_target_slot = (_bag_target_slot - 1 + 3) % 3
				JuiceManager.play_swing_sfx(1)
				queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("move_right"):
				if _bag_section == 2:
					_bag_spine_idx = (_bag_spine_idx + 1) % 5
				else:
					_bag_target_slot = (_bag_target_slot + 1) % 3
				JuiceManager.play_swing_sfx(1)
				queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("aim_up"):
				if _bag_section == 2:
					_bag_section = 1 if not spares.is_empty() else 0
				elif _bag_section == 1:
					if _bag_spare_idx > 0:
						_bag_spare_idx -= 1
					else:
						_bag_section = 0
				JuiceManager.play_swing_sfx(1)
				queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("aim_down"):
				if _bag_section == 0:
					_bag_section = 1 if not spares.is_empty() else 2
				elif _bag_section == 1:
					if _bag_spare_idx + 1 < spares.size():
						_bag_spare_idx += 1
					else:
						_bag_section = 2
				JuiceManager.play_swing_sfx(1)
				queue_redraw()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("jump") or event.is_action_pressed("attack") or event.is_action_pressed("ui_accept"):
				if _bag_section == 1 and not spares.is_empty():
					_equip_spare_weapon()
				elif _bag_section == 0:
					_swap_active_weapons_if_two()
				get_viewport().set_input_as_handled()
		return

	# Tab 与 B 键统一入口：打开同一个暂停整备页！
	if (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B) or event.is_action_pressed("toggle_loadout"):
		if not get_tree().paused:
			open_weapon_bag()
			get_viewport().set_input_as_handled()

func _clear_heart_confirms() -> void:
	_confirm_unequip_heart = false
	_confirm_replace_heart_id = ""

func _activate_station_selection() -> void:
	if _loadout == null:
		return
	if _st_pane == 0:
		var cur_id = _loadout.slots[_st_slot_idx]
		if cur_id == "":
			JuiceManager.play_parry_sfx(false)
			return
		var will_break = (not _sandbox_free_mode) and (not RunState.native_heart_broken) and _st_slot_idx == 0 and cur_id == "native_heart"
		if will_break and not _confirm_unequip_heart:
			_confirm_unequip_heart = true
			_confirm_replace_heart_id = ""
			JuiceManager.play_parry_sfx(false)
			queue_redraw()
			return
		_clear_heart_confirms()
		var prev_broken = RunState.native_heart_broken
		if _loadout.unequip_slot(_st_slot_idx):
			if _sandbox_free_mode:
				RunState.native_heart_broken = prev_broken
			else:
				RunState.sync_from_player(_loadout.get_parent())
			JuiceManager.play_swing_sfx(2)
	else:
		var avail = _get_available_stash_list()
		if avail.is_empty():
			JuiceManager.play_parry_sfx(false)
			return
		_st_grid_idx = clampi(_st_grid_idx, 0, avail.size() - 1)
		var item_id = avail[_st_grid_idx]
		var target_idx = _loadout.find_target_slot(item_id)
		if target_idx < 0:
			var item_d = EquipmentDB.get_item(item_id)
			if str(item_d.get("slot_type", "")) == "trinket":
				target_idx = _trinket_swap_cursor
				_trinket_swap_cursor = 2 + ((_trinket_swap_cursor - 2 + 1) % 3)
		if target_idx < 0:
			JuiceManager.play_parry_sfx(false)
			return
		var will_break_r = (not _sandbox_free_mode) and (not RunState.native_heart_broken) and target_idx == 0 and _loadout.slots[0] == "native_heart" and item_id != "native_heart"
		if will_break_r and _confirm_replace_heart_id != item_id:
			_confirm_replace_heart_id = item_id
			_confirm_unequip_heart = false
			JuiceManager.play_parry_sfx(false)
			queue_redraw()
			return
		_clear_heart_confirms()
		var prev_b = RunState.native_heart_broken
		if _loadout.equip_item(item_id, target_idx):
			if _sandbox_free_mode:
				RunState.native_heart_broken = prev_b
			else:
				RunState.sync_from_player(_loadout.get_parent())
			var new_avail = _get_available_stash_list()
			if new_avail.is_empty():
				_st_pane = 0
				_st_slot_idx = target_idx
			else:
				_st_grid_idx = clampi(_st_grid_idx, 0, new_avail.size() - 1)
			JuiceManager.play_charge_ready_sfx(2)
	queue_redraw()

func _equip_spare_weapon() -> void:
	var spares = _get_unequipped_spare_weapons()
	if _combat == null or spares.is_empty():
		return
	_bag_spare_idx = clampi(_bag_spare_idx, 0, spares.size() - 1)
	var wid = spares[_bag_spare_idx]
	if _combat.equip_weapon_into_slot(_bag_target_slot, wid):
		if _loadout and _loadout.get_parent() and _loadout.get_parent().has_method("_sync_weapon_skills"):
			_loadout.get_parent()._sync_weapon_skills()
		if not sandbox_all_weapons and _loadout and _loadout.get_parent():
			RunState.sync_from_player(_loadout.get_parent())
		JuiceManager.play_charge_ready_sfx(2)
	queue_redraw()

func _swap_active_weapons_if_two() -> void:
	if _combat and _bag_target_slot < _combat.weapons.size() and _bag_target_slot != _combat.active_idx:
		_combat.last_weapon_index = _combat.active_idx
		_combat.active_idx = _bag_target_slot
		_combat._apply_weapon_stats(_combat.get_active_weapon_id())
		if _loadout and _loadout.get_parent() and _loadout.get_parent().has_method("_sync_weapon_skills"):
			_loadout.get_parent()._sync_weapon_skills()
		JuiceManager.play_swing_sfx(2)
		queue_redraw()

# =============================================================================
# 渲染入口
# =============================================================================
func _draw() -> void:
	var font = ThemeDB.fallback_font
	if font == null or _loadout == null or _modal_mode == "":
		return
	if _modal_mode == "station":
		_draw_workstation_modal(font)
	elif _modal_mode == "bag":
		_draw_merged_tactical_page(font)

# ===== 1. 神经改装手术台（含换装前后实时数值差对比！） =====
func _draw_workstation_modal(font: Font) -> void:
	draw_rect(Rect2(0, 0, SpineUITheme.HD_W, SpineUITheme.HD_H), Color(0.012, 0.016, 0.028, 0.86))

	var win = Rect2(84, 52, 1112, 616)
	SpineUITheme.draw_chamfer_panel(self, win, SpineUITheme.BG_PANEL_DEEP, SpineUITheme.BORDER_LIGHT, 16.0, 1.8)

	# 干净中文顶栏（删掉伪英文抬头）
	draw_string(font, Vector2(114, 94), _station_name, HORIZONTAL_ALIGNMENT_LEFT, 420.0, 22, SpineUITheme.TEXT_PRIMARY)
	_draw_current_synergy_strip(font, Vector2(360, 74))

	_close_rect = Rect2(win.end.x - 148.0, 66.0, 120.0, 36.0)
	SpineUITheme.draw_chamfer_panel(self, _close_rect, SpineUITheme.BG_CARD, SpineUITheme.BORDER_DIM, 8.0, 1.3)
	draw_string(font, Vector2(_close_rect.position.x, _close_rect.position.y + 24.0), "[Esc] 离开", HORIZONTAL_ALIGNMENT_CENTER, _close_rect.size.x, 14, SpineUITheme.TEXT_SECONDARY)

	draw_line(Vector2(110, 116), Vector2(win.end.x - 26, 116), SpineUITheme.LINE_SUBTLE, 1.2)

	# --- 左栏：当前 5 槽脊柱（统一深蓝灰底，仅选中框亮黄放大，绝不用红框冒充报错！） ---
	draw_string(font, Vector2(114, 146), "已装配脊柱槽", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SpineUITheme.TEXT_SECONDARY)
	var spine_x = 132.0
	draw_line(Vector2(spine_x, 184), Vector2(spine_x, 540), Color(0.24, 0.44, 0.58, 0.55), 3.0)

	_slot_rects.clear()
	for i in range(LoadoutComponent.MAX_SLOTS):
		var cy = 160.0 + float(i) * 84.0
		var base_sr = Rect2(160.0, cy, 386.0, 72.0)
		_slot_rects.append(base_sr)
		var item_id = _loadout.slots[i]
		var focused = (_st_pane == 0 and _st_slot_idx == i)
		var slot_lbl = EquipmentDB.get_slot_label(i)

		var d = EquipmentDB.get_item(item_id) if item_id != "" else {}
		var fac = str(d.get("faction", ""))
		var fcol = SpineUITheme.faction_color(fac) if item_id != "" else SpineUITheme.BORDER_DIM

		draw_line(Vector2(spine_x, base_sr.get_center().y), Vector2(base_sr.position.x, base_sr.get_center().y), Color(0.35, 0.52, 0.68, 0.55), 2.0)
		draw_circle(Vector2(spine_x, base_sr.get_center().y), 6.0 if i == 0 else 4.5, SpineUITheme.SELECT_GOLD if focused else fcol)

		var sr = SpineUITheme.draw_selectable_card(self, base_sr, focused, 10.0)
		var ic = Vector2(sr.position.x + 36.0, sr.get_center().y)
		draw_circle(ic, 21.0, Color(0.035, 0.045, 0.070, 0.96))

		if item_id != "":
			SpineUITheme.draw_item_icon(self, ic, 15.0, item_id, fcol)
			# 右上派系【形状+颜色】角标
			SpineUITheme.draw_faction_shape(self, Vector2(sr.end.x - 22.0, sr.position.y + 20.0), 6.0, fac)
			var warn_heart = (i == 0 and _confirm_unequip_heart)
			var t_str = "再按确认破戒卸下!" if warn_heart else str(d.get("name", ""))
			draw_string(font, Vector2(sr.position.x + 68.0, sr.position.y + 30.0), t_str, HORIZONTAL_ALIGNMENT_LEFT, 250.0, 17, SpineUITheme.DANGER_RED if warn_heart else SpineUITheme.TEXT_PRIMARY)
			draw_string(font, Vector2(sr.position.x + 68.0, sr.position.y + 53.0), "%s · %s" % [slot_lbl, SpineUITheme.faction_label(fac)], HORIZONTAL_ALIGNMENT_LEFT, 200.0, 13, SpineUITheme.TEXT_MUTED)
			if focused:
				draw_string(font, Vector2(sr.end.x - 90.0, sr.position.y + 53.0), "[J] 卸下", HORIZONTAL_ALIGNMENT_RIGHT, 74.0, 13, SpineUITheme.SELECT_GOLD)
		else:
			draw_line(ic + Vector2(-5, 0), ic + Vector2(5, 0), SpineUITheme.TEXT_MUTED, 1.5)
			draw_line(ic + Vector2(0, -5), ic + Vector2(0, 5), SpineUITheme.TEXT_MUTED, 1.5)
			draw_string(font, Vector2(sr.position.x + 68.0, sr.position.y + 42.0), "%s · 空槽" % slot_lbl, HORIZONTAL_ALIGNMENT_LEFT, 220.0, 15, SpineUITheme.TEXT_MUTED)

	# --- 右栏上半：库存插件双列卡片 ---
	var avail = _get_available_stash_list()
	draw_string(font, Vector2(582, 146), "背包插件 (%d)" % avail.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SpineUITheme.TEXT_SECONDARY)

	_grid_rects.clear()
	if avail.is_empty():
		var empty_r = Rect2(582, 160, 586, 210)
		SpineUITheme.draw_chamfer_panel(self, empty_r, Color(0.03, 0.04, 0.06, 0.65), SpineUITheme.BORDER_DIM, 10.0, 1.1)
		draw_string(font, Vector2(empty_r.position.x, empty_r.get_center().y + 6), "背包暂无未装插件（封锁区探索拾取）", HORIZONTAL_ALIGNMENT_CENTER, empty_r.size.x, 15, SpineUITheme.TEXT_MUTED)
	else:
		_st_grid_idx = clampi(_st_grid_idx, 0, avail.size() - 1)
		for idx in range(min(avail.size(), 10)):
			var iid = avail[idx]
			var col_i = idx % 2
			var row_i = idx >> 1
			var base_gr = Rect2(582.0 + float(col_i) * 298.0, 160.0 + float(row_i) * 52.0, 286.0, 44.0)
			_grid_rects.append(base_gr)
			var gd = EquipmentDB.get_item(iid)
			var gfac = str(gd.get("faction", ""))
			var gfcol = SpineUITheme.faction_color(gfac)
			var gfocus = (_st_pane == 1 and _st_grid_idx == idx)

			var gr = SpineUITheme.draw_selectable_card(self, base_gr, gfocus, 8.0)
			SpineUITheme.draw_item_icon(self, Vector2(gr.position.x + 24.0, gr.get_center().y), 12.0, iid, gfcol)
			SpineUITheme.draw_faction_shape(self, Vector2(gr.end.x - 18.0, gr.get_center().y), 5.0, gfac)
			var gname = "再按确认破戒!" if (_confirm_replace_heart_id == iid) else str(gd.get("name", ""))
			draw_string(font, Vector2(gr.position.x + 46.0, gr.position.y + 28.0), gname, HORIZONTAL_ALIGNMENT_LEFT, 168.0, 15, SpineUITheme.DANGER_RED if (_confirm_replace_heart_id == iid) else SpineUITheme.TEXT_PRIMARY)
			draw_string(font, Vector2(gr.end.x - 84.0, gr.position.y + 27.0), str(gd.get("slot_tag", "")), HORIZONTAL_ALIGNMENT_RIGHT, 52.0, 12, SpineUITheme.TEXT_MUTED)

	# --- 右栏下半：换装前后数值差预览 + 词条详情（最高价值信息区！） ---
	var insp = Rect2(582, 430, 586, 186)
	SpineUITheme.draw_chamfer_panel(self, insp, SpineUITheme.BG_PANEL, SpineUITheme.BORDER_LIGHT, 12.0, 1.5)
	_draw_before_after_inspector(font, insp, avail)

	draw_string(font, Vector2(114, win.end.y - 18), "[WASD] 选择    [J / 空格] 装卸    [E / Esc] 离开", HORIZONTAL_ALIGNMENT_LEFT, 520.0, 13, SpineUITheme.TEXT_MUTED)

func _draw_current_synergy_strip(font: Font, pos: Vector2) -> void:
	var cur = _simulate_metrics(_loadout.slots)
	var x = pos.x
	if cur["cg_syn"] == "cyber":
		x += _draw_tag(font, Vector2(x, pos.y), "◆ 主槽共鸣：冷却+15%", SpineUITheme.INTERACT_CYAN) + 10.0
	elif cur["cg_syn"] == "flesh":
		x += _draw_tag(font, Vector2(x, pos.y), "▲ 主槽共鸣：生命+2", SpineUITheme.CLEAR_GREEN) + 10.0
	if cur["tr_syn"] == "cyber":
		x += _draw_tag(font, Vector2(x, pos.y), "◆ 三赛博共鸣", SpineUITheme.INTERACT_CYAN) + 10.0
	elif cur["tr_syn"] == "flesh":
		x += _draw_tag(font, Vector2(x, pos.y), "▲ 三血肉共鸣", SpineUITheme.DANGER_RED) + 10.0
	if int(cur["rej_n"]) > 0:
		_draw_tag(font, Vector2(x, pos.y), "排异：冷却-%d%%" % min(20, int(cur["rej_n"]) * 5), SpineUITheme.DANGER_RED)

func _draw_tag(font: Font, pos: Vector2, txt: String, col: Color) -> float:
	var tw = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 20.0
	var r = Rect2(pos.x, pos.y, tw, 26.0)
	draw_rect(r, Color(col.r * 0.14, col.g * 0.16, col.b * 0.20, 0.92))
	draw_rect(r, Color(col.r, col.g, col.b, 0.60), false, 1.1)
	draw_string(font, Vector2(pos.x + 10.0, pos.y + 18.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
	return tw

func _draw_before_after_inspector(font: Font, insp: Rect2, avail: Array[String]) -> void:
	var cur_m = _simulate_metrics(_loadout.slots)
	var sim_slots = _loadout.slots.duplicate()
	var sel_id = ""
	var header_action = ""

	if _st_pane == 0:
		sel_id = _loadout.slots[_st_slot_idx]
		if sel_id != "":
			sim_slots[_st_slot_idx] = ""
			header_action = "卸下预览"
	elif not avail.is_empty():
		sel_id = avail[clampi(_st_grid_idx, 0, avail.size() - 1)]
		var tidx = _preview_target_slot_for(sel_id)
		if tidx >= 0:
			var replaced = sim_slots[tidx]
			sim_slots[tidx] = sel_id
			header_action = ("替换【%s】预览" % EquipmentDB.get_item(replaced).get("name", "")) if replaced != "" else ("装入【%s】预览" % EquipmentDB.get_slot_label(tidx))

	if sel_id == "":
		draw_string(font, insp.position + Vector2(24, 44), "当前选中空槽", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, SpineUITheme.TEXT_MUTED)
		draw_string(font, insp.position + Vector2(24, 80), "核心与装备同系激活【主槽共鸣】；3 件同系饰品激活【饰品共鸣】。", HORIZONTAL_ALIGNMENT_LEFT, 536.0, 15, SpineUITheme.TEXT_SECONDARY)
		return

	var sel_d = EquipmentDB.get_item(sel_id)
	var fac = str(sel_d.get("faction", ""))
	var fcol = SpineUITheme.faction_color(fac)
	var nxt_m = _simulate_metrics(sim_slots)

	# 标题行
	SpineUITheme.draw_item_icon(self, insp.position + Vector2(36, 36), 16.0, sel_id, fcol)
	draw_string(font, insp.position + Vector2(64, 43), str(sel_d.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, 260.0, 19, SpineUITheme.TEXT_PRIMARY)
	draw_string(font, Vector2(insp.end.x - 246, insp.position.y + 41), header_action, HORIZONTAL_ALIGNMENT_RIGHT, 224.0, 14, SpineUITheme.SELECT_GOLD)

	# 【换装前后数值差高亮横条】
	var delta_box = Rect2(insp.position.x + 20.0, insp.position.y + 58.0, insp.size.x - 40.0, 40.0)
	draw_rect(delta_box, Color(0.03, 0.04, 0.065, 0.95))
	draw_rect(delta_box, SpineUITheme.LINE_SUBTLE, false, 1.0)

	var diffs: Array[Dictionary] = []
	if nxt_m["hp"] != cur_m["hp"]:
		var d_hp = int(nxt_m["hp"]) - int(cur_m["hp"])
		var sign_s = "+%d" % d_hp if d_hp > 0 else "%d" % d_hp
		diffs.append({"txt": "生命上限 %d → %d (%s)" % [cur_m["hp"], nxt_m["hp"], sign_s], "col": SpineUITheme.CLEAR_GREEN if d_hp > 0 else SpineUITheme.DANGER_RED})
	if nxt_m["cd_pct"] != cur_m["cd_pct"]:
		var d_cd = int(nxt_m["cd_pct"]) - int(cur_m["cd_pct"])
		var sign_c = "+%d%%" % d_cd if d_cd > 0 else "%d%%" % d_cd
		diffs.append({"txt": "冷却效率 %d%% → %d%% (%s)" % [cur_m["cd_pct"], nxt_m["cd_pct"], sign_c], "col": SpineUITheme.CLEAR_GREEN if d_cd > 0 else SpineUITheme.DANGER_RED})
	if abs(float(nxt_m["dash_cd"]) - float(cur_m["dash_cd"])) > 0.01:
		var faster = float(nxt_m["dash_cd"]) < float(cur_m["dash_cd"])
		diffs.append({"txt": "冲刺CD %.2fs → %.2fs" % [cur_m["dash_cd"], nxt_m["dash_cd"]], "col": SpineUITheme.CLEAR_GREEN if faster else SpineUITheme.DANGER_RED})
	if nxt_m["cg_syn"] != cur_m["cg_syn"]:
		if nxt_m["cg_syn"] != "":
			diffs.append({"txt": "激活主槽共鸣!", "col": SpineUITheme.CLEAR_GREEN})
		else:
			diffs.append({"txt": "失去主槽共鸣", "col": SpineUITheme.DANGER_RED})
	if nxt_m["tr_syn"] != cur_m["tr_syn"]:
		if nxt_m["tr_syn"] != "":
			diffs.append({"txt": "激活三饰品共鸣!", "col": SpineUITheme.CLEAR_GREEN})
		else:
			diffs.append({"txt": "失去三饰品共鸣", "col": SpineUITheme.DANGER_RED})

	if diffs.is_empty():
		draw_string(font, delta_box.position + Vector2(14, 26), "面板生命/冷却无增减  ·  主要变更下方专属机制", HORIZONTAL_ALIGNMENT_LEFT, delta_box.size.x - 28.0, 14, SpineUITheme.TEXT_MUTED)
	else:
		var dx = delta_box.position.x + 14.0
		for df in diffs:
			draw_string(font, Vector2(dx, delta_box.position.y + 26.0), df["txt"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, df["col"])
			dx += font.get_string_size(df["txt"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 24.0

	# 插件自身机制简述
	SpineUITheme.draw_wrapped_text(self, font, insp.position + Vector2(22, 124), str(sel_d.get("desc", "")), insp.size.x - 44.0, 15, 22.0, SpineUITheme.TEXT_SECONDARY)

# ===== 2. Tab / B 合并暂停【随身整备页】（上半双武器去重+数值，下半 5 脊柱槽同屏速览！） =====
func _draw_merged_tactical_page(font: Font) -> void:
	draw_rect(Rect2(0, 0, SpineUITheme.HD_W, SpineUITheme.HD_H), Color(0.012, 0.016, 0.028, 0.86))

	var win = Rect2(140, 56, 1000, 608)
	SpineUITheme.draw_chamfer_panel(self, win, SpineUITheme.BG_PANEL_DEEP, SpineUITheme.BORDER_LIGHT, 16.0, 1.8)

	draw_string(font, Vector2(172, 98), "随身整备", HORIZONTAL_ALIGNMENT_LEFT, 240.0, 22, SpineUITheme.TEXT_PRIMARY)
	_draw_current_synergy_strip(font, Vector2(300, 78))

	_close_rect = Rect2(win.end.x - 166.0, 70.0, 138.0, 36.0)
	SpineUITheme.draw_chamfer_panel(self, _close_rect, SpineUITheme.BG_CARD, SpineUITheme.BORDER_DIM, 8.0, 1.3)
	draw_string(font, Vector2(_close_rect.position.x, _close_rect.position.y + 24.0), "[Tab / Esc] 关闭", HORIZONTAL_ALIGNMENT_CENTER, _close_rect.size.x, 14, SpineUITheme.TEXT_SECONDARY)

	draw_line(Vector2(168, 118), Vector2(win.end.x - 28, 118), SpineUITheme.LINE_SUBTLE, 1.2)

	# --- 上半区：随身 3 武器槽（1/2/3 直切 · Q 切回上次武器） ---
	var k_q = SettingsManager.get_key_label("switch_weapon")
	var k_s1 = SettingsManager.get_key_label("weapon_slot_1")
	var k_s2 = SettingsManager.get_key_label("weapon_slot_2")
	var k_s3 = SettingsManager.get_key_label("weapon_slot_3")
	var slot_keys = [k_s1, k_s2, k_s3]
	draw_string(font, Vector2(172, 148), "随身武器（[%s/%s/%s] 直切 · [%s] 切回上次 · 死亡不掉落）" % [k_s1, k_s2, k_s3, k_q], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SpineUITheme.TEXT_SECONDARY)
	for s in range(3):
		var base_sr = Rect2(172.0 + float(s) * 316.0, 162.0, 304.0, 128.0)
		_bag_slot_rects[s] = base_sr
		var is_sel = (_bag_section != 2 and _bag_target_slot == s)
		var is_holding = (_combat != null and _combat.active_idx == s and s < _combat.weapons.size())
		var wid = _combat.weapons[s] if (_combat and s < _combat.weapons.size()) else ""
		var sr = SpineUITheme.draw_selectable_card(self, base_sr, is_sel, 10.0)

		var hdr = "[%s] 槽 %d" % [slot_keys[s], s + 1]
		if is_holding:
			hdr += " · 手持中"
		if is_sel:
			hdr += " ◀"
		draw_string(font, sr.position + Vector2(14, 24), hdr, HORIZONTAL_ALIGNMENT_LEFT, sr.size.x - 24.0, 12, SpineUITheme.SELECT_GOLD if (is_sel or is_holding) else SpineUITheme.TEXT_MUTED)

		if wid != "":
			var wd = WeaponDB.get_weapon(wid)
			var wm = WEAPON_META.get(wid, WEAPON_META["katana"])
			var ic = sr.position + Vector2(36, 74)
			draw_circle(ic, 22.0, Color(0.03, 0.04, 0.065, 0.96))
			SpineUITheme.draw_weapon_icon(self, ic, 1.05, wid, SpineUITheme.SELECT_GOLD if is_sel else SpineUITheme.TEXT_PRIMARY)
			draw_string(font, sr.position + Vector2(68, 58), str(wd["name"]), HORIZONTAL_ALIGNMENT_LEFT, 224.0, 16, SpineUITheme.TEXT_PRIMARY)
			draw_string(font, sr.position + Vector2(68, 82), "%s | %s" % [wm["spd_txt"], wm["pwr_txt"]], HORIZONTAL_ALIGNMENT_LEFT, 224.0, 12, SpineUITheme.INTERACT_CYAN)
			draw_string(font, sr.position + Vector2(68, 105), "I:%s · U:%s" % [wm["i"], wm["u"]], HORIZONTAL_ALIGNMENT_LEFT, 224.0, 12, SpineUITheme.TEXT_SECONDARY)
		else:
			draw_string(font, Vector2(sr.position.x, sr.position.y + 74), "空槽（武器架拾取直切）", HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, 13, SpineUITheme.TEXT_MUTED)

	# --- 中区：仅显示【未装备的背包备用武器】（彻底去重！） ---
	var spares = _get_unequipped_spare_weapons()
	_bag_spare_rects.clear()
	if spares.is_empty():
		var note_r = Rect2(172, 306, 936, 46)
		SpineUITheme.draw_chamfer_panel(self, note_r, Color(0.03, 0.04, 0.06, 0.55), SpineUITheme.LINE_SUBTLE, 8.0, 1.0)
		draw_string(font, Vector2(note_r.position.x, note_r.position.y + 29), "背包备用武器：无（手持满 3 把后再拾取第 4 把会自动存入此处）", HORIZONTAL_ALIGNMENT_CENTER, note_r.size.x, 14, SpineUITheme.TEXT_MUTED)
	else:
		_bag_spare_idx = clampi(_bag_spare_idx, 0, spares.size() - 1)
		for k in range(spares.size()):
			var swid = spares[k]
			var swd = WeaponDB.get_weapon(swid)
			var swm = WEAPON_META.get(swid, WEAPON_META["katana"])
			var s_focus = (_bag_section == 1 and _bag_spare_idx == k)
			var base_kr = Rect2(172.0, 304.0 + float(k) * 66.0, 936.0, 58.0)
			_bag_spare_rects.append(base_kr)
			var kr = SpineUITheme.draw_selectable_card(self, base_kr, s_focus, 8.0)
			SpineUITheme.draw_weapon_icon(self, Vector2(kr.position.x + 36, kr.get_center().y), 1.0, swid, SpineUITheme.TEXT_PRIMARY)
			draw_string(font, Vector2(kr.position.x + 74, kr.position.y + 35), "备用：" + str(swd["name"]), HORIZONTAL_ALIGNMENT_LEFT, 220.0, 17, SpineUITheme.TEXT_PRIMARY)
			draw_string(font, Vector2(kr.position.x + 300, kr.position.y + 35), "%s  |  %s  |  %s" % [swm["spd_txt"], swm["pwr_txt"], swm["rng_txt"]], HORIZONTAL_ALIGNMENT_LEFT, 380.0, 14, SpineUITheme.TEXT_SECONDARY)
			draw_string(font, Vector2(kr.end.x - 220, kr.position.y + 35), "[J / 点击] 换入槽 %d" % (_bag_target_slot + 1), HORIZONTAL_ALIGNMENT_RIGHT, 200.0, 14, SpineUITheme.SELECT_GOLD if s_focus else SpineUITheme.INTERACT_CYAN)

	# --- 下半区：当前 5 枚脊柱插槽同屏卡片（替代原本废鸡肋的不暂停长文字 Tab 面板！） ---
	var spine_top_y = 382.0 if spares.size() <= 1 else 442.0
	draw_string(font, Vector2(172, spine_top_y), "当前脊柱插件（改装台可换）", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, SpineUITheme.TEXT_SECONDARY)

	_bag_spine_rects.clear()
	for i in range(LoadoutComponent.MAX_SLOTS):
		var bx = 172.0 + float(i) * 190.0
		var base_pr = Rect2(bx, spine_top_y + 14.0, 176.0, 108.0)
		_bag_spine_rects.append(base_pr)
		var p_focus = (_bag_section == 2 and _bag_spine_idx == i)
		var pr = SpineUITheme.draw_selectable_card(self, base_pr, p_focus, 8.0)
		var iid = _loadout.slots[i]
		var slbl = EquipmentDB.get_slot_label(i)
		draw_string(font, pr.position + Vector2(12, 22), slbl, HORIZONTAL_ALIGNMENT_LEFT, 100.0, 12, SpineUITheme.TEXT_MUTED)

		if iid != "":
			var pd = EquipmentDB.get_item(iid)
			var pfac = str(pd.get("faction", ""))
			SpineUITheme.draw_faction_shape(self, Vector2(pr.end.x - 16, pr.position.y + 16), 5.0, pfac)
			SpineUITheme.draw_item_icon(self, Vector2(pr.get_center().x, pr.position.y + 52), 16.0, iid, SpineUITheme.faction_color(pfac))
			draw_string(font, Vector2(pr.position.x + 6, pr.end.y - 14), str(pd.get("name", "")), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x - 12, 14, SpineUITheme.TEXT_PRIMARY)
		else:
			draw_string(font, Vector2(pr.position.x, pr.position.y + 62), "空槽", HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 14, SpineUITheme.TEXT_MUTED)

	# 底部单行详情提示（点哪个槽看哪句话，平时干净利落零字海！）
	var desc_y = spine_top_y + 148.0
	var focus_slot_id = _loadout.slots[clampi(_bag_spine_idx, 0, 4)]
	var bottom_line = "[1/2/3 或 A/D] 选武器槽   [W/S] 上下切换   [Tab / B / Esc] 返回战斗"
	if _bag_section == 2 and focus_slot_id != "":
		var fd = EquipmentDB.get_item(focus_slot_id)
		bottom_line = "【%s】：%s" % [fd.get("name", ""), fd.get("desc", "")]
	draw_string(font, Vector2(172, min(desc_y, win.end.y - 22.0)), bottom_line, HORIZONTAL_ALIGNMENT_LEFT, 936.0, 14, SpineUITheme.SELECT_GOLD if (_bag_section == 2 and focus_slot_id != "") else SpineUITheme.TEXT_MUTED)
