extends Control
class_name LoadoutUI

# 《脊城》脊柱六槽改装台界面 + Tab 极简总览（彻底删除廉价 3 选 1 弹窗！）
# 仅在特定【神经改装台】（安全屋老扳手工作台 / 2F 废弃黑诊所手术台）开启装卸操作。

signal workstation_closed()

var _loadout: LoadoutComponent = null
var _tab_panel: PanelContainer = null
var _tab_body: VBoxContainer = null

var _station_panel: PanelContainer = null
var _station_title_lbl: Label = null
var _slots_box: VBoxContainer = null
var _stash_box: VBoxContainer = null
var _synergy_lbl: Label = null
var _station_name: String = "神经改装手术台"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_panels()

func setup(loadout: LoadoutComponent) -> void:
	_loadout = loadout
	if not _loadout.loadout_changed.is_connected(_refresh_all):
		_loadout.loadout_changed.connect(_refresh_all)
	_refresh_all()

func is_modal_open() -> bool:
	return _station_panel != null and _station_panel.visible

func open_workstation(station_title: String = "神经改装手术台") -> void:
	_station_name = station_title
	_tab_panel.visible = false
	_station_panel.visible = true
	get_tree().paused = true
	_refresh_station()

func close_workstation() -> void:
	if _station_panel == null or not _station_panel.visible:
		return
	_station_panel.visible = false
	get_tree().paused = false
	if _loadout and _loadout.get_parent():
		RunState.sync_from_player(_loadout.get_parent())
	emit_signal("workstation_closed")

func _unhandled_input(event: InputEvent) -> void:
	if _station_panel.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_ESCAPE or event.is_action_pressed("interact") or event.is_action_pressed("toggle_loadout"):
				close_workstation()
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
	left_hdr.text = "【脊柱原生六槽】点击已装项可安全卸下"
	left_hdr.add_theme_font_size_override("font_size", 9)
	left_hdr.add_theme_color_override("font_color", Color(0.75, 0.85, 0.92))
	left_col.add_child(left_hdr)

	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 4)
	left_col.add_child(_slots_box)

	# 右栏：已回收插件库
	var right_col = VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 4)
	cols.add_child(right_col)

	var right_hdr = Label.new()
	right_hdr.text = "【可用插件库存】点击插入空槽（地图探索回收更多）"
	right_hdr.add_theme_font_size_override("font_size", 9)
	right_hdr.add_theme_color_override("font_color", Color(0.75, 0.85, 0.92))
	right_col.add_child(right_hdr)

	_stash_box = VBoxContainer.new()
	_stash_box.add_theme_constant_override("separation", 4)
	right_col.add_child(_stash_box)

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
	title.text = "SPINE INTERFACE  %d/6  (仅可在改装台装卸)" % _loadout.get_filled_count()
	title.add_theme_font_size_override("font_size", 9)
	title.add_theme_color_override("font_color", Color(0.28, 0.95, 1.0))
	_tab_body.add_child(title)

	var syn = _build_synergy_text()
	var stat = Label.new()
	stat.text = syn
	stat.add_theme_font_size_override("font_size", 8)
	stat.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35))
	_tab_body.add_child(stat)

	for i in range(LoadoutComponent.MAX_SLOTS):
		var id = _loadout.slots[i]
		var lbl = Label.new()
		lbl.add_theme_font_size_override("font_size", 8)
		if id == "":
			lbl.text = "0%d // [ 空槽 ]" % (i + 1)
			lbl.add_theme_color_override("font_color", Color(0.45, 0.50, 0.58))
		else:
			var d = EquipmentDB.get_item(id)
			var tag = "赛博" if d["faction"] == "cyber" else "血肉"
			lbl.text = "0%d // [%s] %s — %s" % [i + 1, tag, d["name"], d["desc"]]
			lbl.add_theme_color_override("font_color", Color(0.35, 0.92, 1.0) if d["faction"] == "cyber" else Color(1.0, 0.42, 0.55))
		_tab_body.add_child(lbl)

func _build_synergy_text() -> String:
	var parts: Array[String] = [
		"赛博 %d" % _loadout.cyber_count,
		"血肉 %d" % _loadout.flesh_count
	]
	if _loadout.has_rejection:
		parts.append("排异: -2HP / +1重伤")
	if _loadout.cyber_count >= 2:
		parts.append("赛博共振: CD+25%")
	if _loadout.flesh_count >= 2:
		parts.append("血肉共振: HP+3 蓄力+20%")
	if _loadout.has_combo_blackout:
		parts.append("★断电反杀已激活")
	return "  |  ".join(parts)

func _refresh_station() -> void:
	if _loadout == null:
		return
	_station_title_lbl.text = "// %s   [脊柱插槽 %d/6]" % [_station_name, _loadout.get_filled_count()]
	_synergy_lbl.text = _build_synergy_text()

	for c in _slots_box.get_children():
		c.queue_free()
	for c in _stash_box.get_children():
		c.queue_free()

	# 渲染 6 个槽位
	for i in range(LoadoutComponent.MAX_SLOTS):
		var id = _loadout.slots[i]
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(260, 28)
		if id == "":
			btn.text = "槽位 0%d  —  [ 空槽位 ]" % (i + 1)
			btn.disabled = true
			_style_button(btn, Color(0.35, 0.40, 0.48))
		else:
			var d = EquipmentDB.get_item(id)
			var is_cyber = d["faction"] == "cyber"
			var col = Color(0.28, 0.95, 1.0) if is_cyber else Color(1.0, 0.36, 0.52)
			btn.text = "0%d [%s] %s  (点击卸下)\n%s" % [i + 1, "赛博" if is_cyber else "血肉", d["name"], d["desc"]]
			btn.add_theme_color_override("font_color", col)
			_style_button(btn, col)
			var slot_idx = i
			btn.pressed.connect(func():
				_loadout.unequip_slot(slot_idx)
				RunState.sync_from_player(_loadout.get_parent())
				JuiceManager.play_swing_sfx(false)
			)
		_slots_box.add_child(btn)

	# 渲染未装库存
	var avail = RunState.get_available_unequipped_items()
	if avail.is_empty():
		var empty_lbl = Label.new()
		empty_lbl.text = "暂无未插装插件。\n前往赤巢封锁区回收散落插件胶囊，\n即可回安全屋或 2F 手术台插装。"
		empty_lbl.add_theme_font_size_override("font_size", 9)
		empty_lbl.add_theme_color_override("font_color", Color(0.55, 0.62, 0.70))
		_stash_box.add_child(empty_lbl)
	else:
		var full = _loadout.get_filled_count() >= LoadoutComponent.MAX_SLOTS
		for id in avail:
			var d = EquipmentDB.get_item(id)
			var is_cyber = d["faction"] == "cyber"
			var col = Color(0.28, 0.95, 1.0) if is_cyber else Color(1.0, 0.36, 0.52)
			var btn = Button.new()
			btn.custom_minimum_size = Vector2(260, 32)
			btn.disabled = full
			btn.text = "[%s] %s (%s)  %s\n%s" % [
				"赛博" if is_cyber else "血肉",
				d["name"],
				d["slot_tag"],
				"[槽位已满]" if full else "[点击插装]",
				d["desc"]
			]
			btn.add_theme_color_override("font_color", col)
			_style_button(btn, col)
			var item_id = id
			btn.pressed.connect(func():
				if _loadout.equip_item(item_id):
					RunState.sync_from_player(_loadout.get_parent())
					JuiceManager.play_charge_ready_sfx(2)
			)
			_stash_box.add_child(btn)
