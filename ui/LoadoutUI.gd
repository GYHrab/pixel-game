extends Control
class_name LoadoutUI

# 《脊城》脊柱六槽改装台界面 + Tab 极简总览（彻底删除廉价 3 选 1 弹窗！）
# 仅在特定【神经改装台】（安全屋老扳手工作台 / 2F 废弃黑诊所手术台）开启装卸操作。

signal workstation_closed()

var _loadout: LoadoutComponent = null
var _combat: CombatComponent = null
var sandbox_all_weapons: bool = false
var _tab_panel: PanelContainer = null
var _tab_body: VBoxContainer = null
var _bag_panel: PanelContainer = null
var _bag_slots_lbl: Label = null
var _bag_list_box: VBoxContainer = null
var _bag_target_slot: int = 1
var _bag_row: int = 0
var _bag_btns: Array = []

var _station_panel: PanelContainer = null
var _station_title_lbl: Label = null
var _left_scroll: ScrollContainer = null
var _right_scroll: ScrollContainer = null
var _slots_box: VBoxContainer = null
var _stash_box: VBoxContainer = null
var _synergy_lbl: Label = null
var _station_name: String = "神经改装手术台"
var _sandbox_free_mode: bool = false
var _confirm_unequip_heart: bool = false
var _confirm_replace_heart_id: String = ""
var _kb_col: int = 0
var _kb_row: int = 0
var _col_btns: Array = [[], []]  # [slots_btns, stash_btns]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_panels()

func setup(loadout: LoadoutComponent) -> void:
	_loadout = loadout
	if _loadout and _loadout.get_parent() and "combat" in _loadout.get_parent():
		_combat = _loadout.get_parent().combat
	if not _loadout.loadout_changed.is_connected(_refresh_all):
		_loadout.loadout_changed.connect(_refresh_all)
	_refresh_all()

func is_modal_open() -> bool:
	return (_station_panel != null and _station_panel.visible) or (_bag_panel != null and _bag_panel.visible)

func open_weapon_bag() -> void:
	if _bag_panel == null or _combat == null:
		return
	_tab_panel.visible = false
	_station_panel.visible = false
	_bag_panel.visible = true
	get_tree().paused = true
	_refresh_weapon_bag()

func close_weapon_bag() -> void:
	if _bag_panel == null or not _bag_panel.visible:
		return
	_bag_panel.visible = false
	get_tree().paused = false
	if not sandbox_all_weapons and _loadout and _loadout.get_parent():
		RunState.sync_from_player(_loadout.get_parent())

func open_workstation(station_title: String = "神经改装手术台", sandbox_free_mode: bool = false) -> void:
	_station_name = station_title
	_sandbox_free_mode = sandbox_free_mode
	_confirm_unequip_heart = false
	_confirm_replace_heart_id = ""
	_tab_panel.visible = false
	_station_panel.visible = true
	get_tree().paused = true
	_refresh_station()

func close_workstation() -> void:
	if _station_panel == null or not _station_panel.visible:
		return
	_confirm_unequip_heart = false
	_confirm_replace_heart_id = ""
	_station_panel.visible = false
	get_tree().paused = false
	if not _sandbox_free_mode and _loadout and _loadout.get_parent():
		RunState.sync_from_player(_loadout.get_parent())
	emit_signal("workstation_closed")

func _unhandled_input(event: InputEvent) -> void:
	if _station_panel.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_ESCAPE or event.is_action_pressed("interact") or event.is_action_pressed("toggle_loadout"):
				close_workstation()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("move_left"):
				_kb_col = 0
				_kb_row = clampi(_kb_row, 0, max(0, _col_btns[0].size() - 1))
				_refresh_station()
				JuiceManager.play_swing_sfx(1)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("move_right"):
				if not _col_btns[1].is_empty():
					_kb_col = 1
					_kb_row = clampi(_kb_row, 0, max(0, _col_btns[1].size() - 1))
					_refresh_station()
					JuiceManager.play_swing_sfx(1)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("aim_up"):
				var cnt = _col_btns[_kb_col].size()
				if cnt > 0:
					_kb_row = (_kb_row - 1 + cnt) % cnt
					_refresh_station()
					JuiceManager.play_swing_sfx(1)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("aim_down"):
				var cnt = _col_btns[_kb_col].size()
				if cnt > 0:
					_kb_row = (_kb_row + 1) % cnt
					_refresh_station()
					JuiceManager.play_swing_sfx(1)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("jump") or event.is_action_pressed("attack") or event.is_action_pressed("ui_accept"):
				var arr: Array = _col_btns[_kb_col]
				if _kb_row >= 0 and _kb_row < arr.size() and is_instance_valid(arr[_kb_row]) and not arr[_kb_row].disabled:
					arr[_kb_row].emit_signal("pressed")
				else:
					JuiceManager.play_parry_sfx(false)
				get_viewport().set_input_as_handled()
		return

	if _bag_panel and _bag_panel.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_ESCAPE or event.physical_keycode == KEY_B:
				close_weapon_bag()
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("move_left") or event.physical_keycode == KEY_1:
				_bag_target_slot = 0
				_refresh_weapon_bag()
				JuiceManager.play_swing_sfx(1)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("move_right") or event.physical_keycode == KEY_2:
				_bag_target_slot = 1
				_refresh_weapon_bag()
				JuiceManager.play_swing_sfx(1)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("aim_up"):
				if not _bag_btns.is_empty():
					_bag_row = (_bag_row - 1 + _bag_btns.size()) % _bag_btns.size()
					_refresh_weapon_bag()
					JuiceManager.play_swing_sfx(1)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("aim_down"):
				if not _bag_btns.is_empty():
					_bag_row = (_bag_row + 1) % _bag_btns.size()
					_refresh_weapon_bag()
					JuiceManager.play_swing_sfx(1)
				get_viewport().set_input_as_handled()
			elif event.is_action_pressed("jump") or event.is_action_pressed("attack") or event.is_action_pressed("ui_accept"):
				if _bag_row >= 0 and _bag_row < _bag_btns.size() and is_instance_valid(_bag_btns[_bag_row]):
					_bag_btns[_bag_row].emit_signal("pressed")
				get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B:
		if not get_tree().paused:
			open_weapon_bag()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("toggle_loadout"):
		_tab_panel.visible = not _tab_panel.visible
		if _tab_panel.visible:
			_refresh_tab_panel()

func _make_dark_style(border_col: Color, bg_alpha: float = 0.94) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.075, bg_alpha)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _make_btn_style(border_col: Color, bg_col: Color) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb

func _style_button(btn: Button, accent: Color) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", 9)
	btn.add_theme_stylebox_override("normal", _make_btn_style(Color(accent.r, accent.g, accent.b, 0.45), Color(0.07, 0.085, 0.12, 0.92)))
	btn.add_theme_stylebox_override("hover", _make_btn_style(accent, Color(0.11, 0.14, 0.19, 0.98)))
	btn.add_theme_stylebox_override("pressed", _make_btn_style(Color(1, 1, 1), Color(0.16, 0.20, 0.26, 1.0)))

func _build_panels() -> void:
	# 1. Tab 快捷只读面板（左上角简洁呈现）
	_tab_panel = PanelContainer.new()
	_tab_panel.position = Vector2(14, 58)
	_tab_panel.custom_minimum_size = Vector2(276, 150)
	_tab_panel.add_theme_stylebox_override("panel", _make_dark_style(Color(0.25, 0.85, 0.95, 0.65), 0.90))
	_tab_panel.visible = false
	add_child(_tab_panel)

	_tab_body = VBoxContainer.new()
	_tab_body.add_theme_constant_override("separation", 3)
	_tab_panel.add_child(_tab_body)

	# 2. 专属【脊柱六槽改装台】界面（双栏：左侧 6 槽已装 / 右侧背包可插装）
	_station_panel = PanelContainer.new()
	_station_panel.position = Vector2(36, 36)
	_station_panel.custom_minimum_size = Vector2(568, 286)
	_station_panel.add_theme_stylebox_override("panel", _make_dark_style(Color(0.25, 0.92, 1.0, 0.85), 0.96))
	_station_panel.visible = false
	add_child(_station_panel)

	var root_v = VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 6)
	_station_panel.add_child(root_v)

	var top_bar = HBoxContainer.new()
	root_v.add_child(top_bar)

	_station_title_lbl = Label.new()
	_station_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_station_title_lbl.add_theme_font_size_override("font_size", 11)
	_station_title_lbl.add_theme_color_override("font_color", Color(0.28, 0.95, 1.0))
	top_bar.add_child(_station_title_lbl)

	var close_btn = Button.new()
	close_btn.text = "退出改装台 [E / Esc]"
	_style_button(close_btn, Color(0.7, 0.78, 0.88))
	close_btn.pressed.connect(close_workstation)
	top_bar.add_child(close_btn)

	_synergy_lbl = Label.new()
	_synergy_lbl.add_theme_font_size_override("font_size", 9)
	_synergy_lbl.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35))
	root_v.add_child(_synergy_lbl)

	var cols = HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(cols)

	# 左栏：脊柱六槽
	var left_col = VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 4)
	cols.add_child(left_col)

	var left_hdr = Label.new()
	left_hdr.text = "【脊柱五槽：1核心+1装备+3饰品】[W/S/A/D] 选 [J] 卸下"
	left_hdr.add_theme_font_size_override("font_size", 9)
	left_hdr.add_theme_color_override("font_color", Color(0.75, 0.85, 0.92))
	left_col.add_child(left_hdr)

	_left_scroll = ScrollContainer.new()
	_left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(_left_scroll)

	_slots_box = VBoxContainer.new()
	_slots_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slots_box.add_theme_constant_override("separation", 4)
	_left_scroll.add_child(_slots_box)

	# 右栏：已回收插件库
	var right_col = VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 4)
	cols.add_child(right_col)

	var right_hdr = Label.new()
	right_hdr.text = "【可用插件库存】[J/Space] 插装至对应分型槽"
	right_hdr.add_theme_font_size_override("font_size", 9)
	right_hdr.add_theme_color_override("font_color", Color(0.75, 0.85, 0.92))
	right_col.add_child(right_hdr)

	_right_scroll = ScrollContainer.new()
	_right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_col.add_child(_right_scroll)

	_stash_box = VBoxContainer.new()
	_stash_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stash_box.add_theme_constant_override("separation", 4)
	_right_scroll.add_child(_stash_box)

	# 3. B 键【武器背包】弹窗（Q 键仅携 2 把，多出武器自动进背包，随时按 B 替换进槽1/槽2！）
	_bag_panel = PanelContainer.new()
	_bag_panel.position = Vector2(120, 56)
	_bag_panel.custom_minimum_size = Vector2(400, 236)
	_bag_panel.add_theme_stylebox_override("panel", _make_dark_style(Color(1.0, 0.78, 0.28, 0.88), 0.96))
	_bag_panel.visible = false
	add_child(_bag_panel)

	var bag_v = VBoxContainer.new()
	bag_v.add_theme_constant_override("separation", 6)
	_bag_panel.add_child(bag_v)

	var bag_top = HBoxContainer.new()
	bag_v.add_child(bag_top)
	var bag_title = Label.new()
	bag_title.text = "// 武器背包 [Q键随身双槽]"
	bag_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_title.add_theme_font_size_override("font_size", 11)
	bag_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	bag_top.add_child(bag_title)

	var bag_close = Button.new()
	bag_close.text = "关闭 [B / Esc]"
	_style_button(bag_close, Color(0.75, 0.82, 0.90))
	bag_close.pressed.connect(close_weapon_bag)
	bag_top.add_child(bag_close)

	_bag_slots_lbl = Label.new()
	_bag_slots_lbl.add_theme_font_size_override("font_size", 9)
	_bag_slots_lbl.add_theme_color_override("font_color", Color(0.32, 0.95, 1.0))
	bag_v.add_child(_bag_slots_lbl)

	var bag_hint = Label.new()
	bag_hint.text = "[A/D 或 1/2] 选择替换目标槽位   [W/S] 选武器   [J/空格] 装入该槽"
	bag_hint.add_theme_font_size_override("font_size", 8)
	bag_hint.add_theme_color_override("font_color", Color(0.68, 0.76, 0.84))
	bag_v.add_child(bag_hint)

	_bag_list_box = VBoxContainer.new()
	_bag_list_box.add_theme_constant_override("separation", 5)
	bag_v.add_child(_bag_list_box)

func _refresh_weapon_bag() -> void:
	if _bag_panel == null or _combat == null:
		return
	var w0 = WeaponDB.get_weapon(_combat.weapons[0])["name"] if _combat.weapons.size() > 0 else "空"
	var w1 = WeaponDB.get_weapon(_combat.weapons[1])["name"] if _combat.weapons.size() > 1 else "空"
	var s0_mark = "▶[主槽1: %s]" % w0 if _bag_target_slot == 0 else " [主槽1: %s]" % w0
	var s1_mark = "▶[副槽2: %s]" % w1 if _bag_target_slot == 1 else " [副槽2: %s]" % w1
	_bag_slots_lbl.text = "当前 Q 键携带:  %s   |   %s" % [s0_mark, s1_mark]

	_bag_btns.clear()
	for c in _bag_list_box.get_children():
		c.queue_free()

	var pool: Array = WeaponDB.WEAPONS.keys() if sandbox_all_weapons else RunState.weapon_stash
	if pool.is_empty():
		pool = ["katana"]
	_bag_row = clampi(_bag_row, 0, pool.size() - 1)
	for i in range(pool.size()):
		var wid = str(pool[i])
		var wd = WeaponDB.get_weapon(wid)
		var eq_idx = _combat.weapons.find(wid)
		var status_tag = "[已装·槽%d]" % (eq_idx + 1) if eq_idx >= 0 else "[背包待命]"
		var sel = (i == _bag_row)
		var pfx = "▶ " if sel else "  "
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(368, 34)
		var cds: Array = wd.get("combo_cds", [0.2, 0.2, 0.35])
		var cdmgs: Array = wd.get("charge_damages", [2, 4, 5, 6])
		btn.text = "%s%s  %s   [装入槽%d]\n攻速 %.2fs  |  蓄力伤害 %d/%d/%d  |  射程 %dpx" % [
			pfx, wd["name"], status_tag, _bag_target_slot + 1,
			float(cds[0]), int(cdmgs[0]), int(cdmgs[1]), int(cdmgs[2]), int(wd["light_range"])
		]
		var col: Color = Color(1.0, 0.95, 0.45) if sel else wd.get("blade_color", Color(0.85, 0.95, 1.0))
		btn.add_theme_color_override("font_color", col)
		_style_button(btn, Color(1.0, 0.90, 0.30) if sel else col)
		var chosen_id = wid
		btn.pressed.connect(func():
			_combat.equip_weapon_into_slot(_bag_target_slot, chosen_id)
			if not sandbox_all_weapons and _loadout and _loadout.get_parent():
				RunState.sync_from_player(_loadout.get_parent())
			JuiceManager.play_charge_ready_sfx(2)
			_refresh_weapon_bag()
		)
		_bag_list_box.add_child(btn)
		_bag_btns.append(btn)

func _refresh_all() -> void:
	_refresh_tab_panel()
	if _station_panel and _station_panel.visible:
		_refresh_station()

func _refresh_tab_panel() -> void:
	if _loadout == null or _tab_body == null:
		return
	for c in _tab_body.get_children():
		c.queue_free()

	var title = Label.new()
	title.text = "SPINE INTERFACE  %d/5  (1核心+1装备+3饰品 · 武器独立Q键)" % _loadout.get_filled_count()
	title.add_theme_font_size_override("font_size", 9)
	title.add_theme_color_override("font_color", Color(0.28, 0.95, 1.0))
	_tab_body.add_child(title)

	var meta = RunState.get_character_meta()
	var keepsake = str(meta.get("keepsake", ""))
	if keepsake != "":
		var ks_lbl = Label.new()
		ks_lbl.text = "纪念品: %s (零属性)" % keepsake
		ks_lbl.add_theme_font_size_override("font_size", 8)
		ks_lbl.add_theme_color_override("font_color", Color(0.92, 0.84, 0.52))
		_tab_body.add_child(ks_lbl)

	var syn = _build_synergy_text()
	var stat = Label.new()
	stat.text = syn
	stat.add_theme_font_size_override("font_size", 8)
	stat.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35))
	_tab_body.add_child(stat)

	for i in range(LoadoutComponent.MAX_SLOTS):
		var id = _loadout.slots[i]
		var slot_label = EquipmentDB.get_slot_label(i)
		var lbl = Label.new()
		lbl.add_theme_font_size_override("font_size", 8)
		if id == "":
			lbl.text = "%s // [ 空槽 ]" % slot_label
			lbl.add_theme_color_override("font_color", Color(0.45, 0.50, 0.58))
		else:
			var d = EquipmentDB.get_item(id)
			var f = str(d.get("faction", ""))
			var tag = "原生" if f == "native" else ("赛博" if f == "cyber" else "血肉")
			lbl.text = "%s // [%s] %s — %s" % [slot_label, tag, d["name"], d["desc"]]
			var col = Color(0.95, 0.88, 0.55) if f == "native" else (Color(0.35, 0.92, 1.0) if f == "cyber" else Color(1.0, 0.42, 0.55))
			lbl.add_theme_color_override("font_color", col)
		_tab_body.add_child(lbl)

func _build_synergy_text() -> String:
	var parts: Array[String] = []
	if _loadout.has_native_heart:
		parts.append("核心: 原生心脏(零排异)")
	elif _loadout.core_faction == "cyber":
		parts.append("核心: 赛博")
	elif _loadout.core_faction == "flesh":
		parts.append("核心: 血肉")
	else:
		parts.append("核心: 空")
	if _loadout.core_gear_resonance == "cyber":
		parts.append("★核心共鸣(赛博): CD+15%")
	elif _loadout.core_gear_resonance == "flesh":
		parts.append("★核心共鸣(血肉): HP+2")
	if _loadout.trinket_resonance == "cyber":
		parts.append("★3饰品共鸣(赛博): 暴击+1·杀刷冲刺")
	elif _loadout.trinket_resonance == "flesh":
		parts.append("★3饰品共鸣(血肉): 蓄力范围+25%·重击+1伤")
	else:
		parts.append("饰品: 赛%d/血%d (3同系共鸣)" % [_loadout.trinket_cyber_count, _loadout.trinket_flesh_count])
	if _loadout.has_rejection:
		parts.append("排异: CD+%d%%" % int(round(_loadout.rejection_cd_penalty * 100.0)))
	if _loadout.has_combo_blackout:
		parts.append("★断电反杀")
	return "  |  ".join(parts)

func _refresh_station() -> void:
	if _loadout == null:
		return
	_station_title_lbl.text = "// %s   [脊柱插槽 %d/5]" % [_station_name, _loadout.get_filled_count()]
	var meta = RunState.get_character_meta()
	var keepsake = str(meta.get("keepsake", ""))
	var ks_prefix = ("随身: %s  |  " % keepsake) if keepsake != "" else ""
	_synergy_lbl.text = ks_prefix + _build_synergy_text()

	_col_btns = [[], []]
	for c in _slots_box.get_children():
		c.queue_free()
	for c in _stash_box.get_children():
		c.queue_free()

	# 渲染 6 个分型槽位（核心/武器/装备/饰品1..3）
	for i in range(LoadoutComponent.MAX_SLOTS):
		var id = _loadout.slots[i]
		var slot_label = EquipmentDB.get_slot_label(i)
		var kb_sel = (_kb_col == 0 and _kb_row == i)
		var pfx = "▶ " if kb_sel else ""
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(252, 28)
		if id == "":
			btn.text = "%s%s  —  [ 空槽位 ]" % [pfx, slot_label]
			btn.disabled = true
			_style_button(btn, Color(0.95, 0.85, 0.30) if kb_sel else Color(0.35, 0.40, 0.48))
		else:
			var d = EquipmentDB.get_item(id)
			var f = str(d.get("faction", ""))
			var tag = "原生" if f == "native" else ("赛博" if f == "cyber" else "血肉")
			var col = Color(0.95, 0.88, 0.55) if f == "native" else (Color(0.28, 0.95, 1.0) if f == "cyber" else Color(1.0, 0.36, 0.52))
			if id == "native_heart" and not RunState.native_heart_broken:
				if _confirm_unequip_heart:
					var warn_col = Color(1.0, 0.28, 0.32)
					btn.text = "%s%s [警告!] 再按一次确认卸下%s (不可逆破戒!)\n卸下后本存档永久标记为已破戒" % [pfx, slot_label, d["name"]]
					btn.add_theme_color_override("font_color", warn_col)
					_style_button(btn, warn_col)
				else:
					btn.text = "%s%s [%s] %s  (卸下将永久破戒)\n%s" % [pfx, slot_label, tag, d["name"], d["desc"]]
					btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.45) if kb_sel else col)
					_style_button(btn, Color(1.0, 0.92, 0.30) if kb_sel else col)
			elif id == "native_heart" and RunState.native_heart_broken:
				btn.text = "%s%s [%s] %s  (已破戒 · 可卸下)\n%s" % [pfx, slot_label, tag, d["name"], d["desc"]]
				btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.45) if kb_sel else col)
				_style_button(btn, Color(1.0, 0.92, 0.30) if kb_sel else col)
			else:
				btn.text = "%s%s [%s] %s  (可卸下)\n%s" % [pfx, slot_label, tag, d["name"], d["desc"]]
				btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.45) if kb_sel else col)
				_style_button(btn, Color(1.0, 0.92, 0.30) if kb_sel else col)
			var slot_idx = i
			var slot_item_id = id
			btn.pressed.connect(func():
				if not _sandbox_free_mode and slot_item_id == "native_heart" and not RunState.native_heart_broken and not _confirm_unequip_heart:
					_confirm_unequip_heart = true
					_confirm_replace_heart_id = ""
					JuiceManager.play_parry_sfx(false)
					_refresh_station()
					return
				_confirm_unequip_heart = false
				_confirm_replace_heart_id = ""
				var prev_broken = RunState.native_heart_broken
				_loadout.unequip_slot(slot_idx)
				if _sandbox_free_mode:
					RunState.native_heart_broken = prev_broken
				else:
					RunState.sync_from_player(_loadout.get_parent())
				JuiceManager.play_swing_sfx(1)
			)
		_slots_box.add_child(btn)
		_col_btns[0].append(btn)

	# 渲染未装库存（沙盒自由模式直接展示全图鉴所有插件，不影响主存档！）
	var source_pool: Array = EquipmentDB.get_all_ids() if _sandbox_free_mode else RunState.stash_items
	var avail: Array[String] = []
	for sid in source_pool:
		var s_str = str(sid)
		if not _loadout.slots.has(s_str):
			avail.append(s_str)
	if avail.is_empty():
		if _kb_col == 1:
			_kb_col = 0
		var empty_lbl = Label.new()
		empty_lbl.text = "暂无未插装插件。\n前往赤巢封锁区回收散落插件胶囊，\n即可回安全屋或 2F 手术台插装。"
		empty_lbl.add_theme_font_size_override("font_size", 9)
		empty_lbl.add_theme_color_override("font_color", Color(0.55, 0.62, 0.70))
		_stash_box.add_child(empty_lbl)
	else:
		if _kb_col == 1:
			_kb_row = clampi(_kb_row, 0, avail.size() - 1)
		for r_idx in range(avail.size()):
			var id = avail[r_idx]
			var kb_sel_r = (_kb_col == 1 and _kb_row == r_idx)
			var pfx_r = "▶ " if kb_sel_r else ""
			var d = EquipmentDB.get_item(id)
			var f = str(d.get("faction", ""))
			var tag = "原生" if f == "native" else ("赛博" if f == "cyber" else "血肉")
			var col = Color(0.95, 0.88, 0.55) if f == "native" else (Color(0.28, 0.95, 1.0) if f == "cyber" else Color(1.0, 0.36, 0.52))
			var target_idx = _loadout.find_target_slot(id)
			var btn = Button.new()
			btn.custom_minimum_size = Vector2(252, 32)
			var can_fit = target_idx >= 0
			btn.disabled = not can_fit
			var will_break_heart = (not RunState.native_heart_broken) and can_fit and target_idx == 0 and _loadout.slots[0] == "native_heart" and id != "native_heart"
			if will_break_heart and _confirm_replace_heart_id == id:
				var warn_col = Color(1.0, 0.28, 0.32)
				btn.text = "%s[警告!] 再按一次替换原生心脏 (不可逆破戒!)\n[%s] %s (%s)" % [pfx_r, tag, d["name"], d["slot_tag"]]
				btn.add_theme_color_override("font_color", warn_col)
				_style_button(btn, warn_col)
			else:
				var action_txt = "[装入 %s]" % EquipmentDB.get_slot_label(target_idx) if can_fit else "[同类槽位已满]"
				if will_break_heart:
					action_txt = "[替换原生心脏=永久破戒]"
				btn.text = "%s[%s] %s (%s)  %s\n%s" % [
					pfx_r,
					tag,
					d["name"],
					d["slot_tag"],
					action_txt,
					d["desc"]
				]
				btn.add_theme_color_override("font_color", Color(1.0, 0.95, 0.45) if kb_sel_r else col)
				_style_button(btn, Color(1.0, 0.92, 0.30) if kb_sel_r else col)
			var item_id = id
			btn.pressed.connect(func():
				if not _sandbox_free_mode and will_break_heart and _confirm_replace_heart_id != item_id:
					_confirm_replace_heart_id = item_id
					_confirm_unequip_heart = false
					JuiceManager.play_parry_sfx(false)
					_refresh_station()
					return
				_confirm_unequip_heart = false
				_confirm_replace_heart_id = ""
				var prev_broken = RunState.native_heart_broken
				if _loadout.equip_item(item_id):
					if _sandbox_free_mode:
						RunState.native_heart_broken = prev_broken
					else:
						RunState.sync_from_player(_loadout.get_parent())
					JuiceManager.play_charge_ready_sfx(2)
			)
			_stash_box.add_child(btn)
			_col_btns[1].append(btn)
	call_deferred("_ensure_kb_visible")

func _ensure_kb_visible() -> void:
	if _station_panel == null or not _station_panel.visible:
		return
	var arr: Array = _col_btns[_kb_col]
	if _kb_row >= 0 and _kb_row < arr.size() and is_instance_valid(arr[_kb_row]):
		var sc: ScrollContainer = _left_scroll if _kb_col == 0 else _right_scroll
		if sc != null:
			sc.ensure_control_visible(arr[_kb_row])
