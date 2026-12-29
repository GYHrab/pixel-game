extends Control
class_name LoadoutUI

signal item_chosen(item_id: String, replace_slot: int)

var _loadout: LoadoutComponent = null
var _tab_panel: PanelContainer = null
var _tab_body: VBoxContainer = null

var _draft_panel: PanelContainer = null
var _draft_body: VBoxContainer = null
var _current_choices: Array = []
var _pending_replace_item: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_panels()

func setup(loadout: LoadoutComponent) -> void:
	_loadout = loadout
	_loadout.loadout_changed.connect(_refresh_tab_panel)
	_refresh_tab_panel()

func is_modal_open() -> bool:
	return _draft_panel != null and _draft_panel.visible

func open_draft(choices: Array) -> void:
	_current_choices = choices
	_pending_replace_item = ""
	_tab_panel.visible = false
	_draft_panel.visible = true
	get_tree().paused = true
	_render_draft_cards()

func _close_draft() -> void:
	_draft_panel.visible = false
	_current_choices.clear()
	_pending_replace_item = ""
	get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if _draft_panel.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_ESCAPE:
				_close_draft()
				get_viewport().set_input_as_handled()
			elif _pending_replace_item == "":
				if event.physical_keycode == KEY_1 and _current_choices.size() >= 1:
					_select_choice(_current_choices[0])
					get_viewport().set_input_as_handled()
				elif event.physical_keycode == KEY_2 and _current_choices.size() >= 2:
					_select_choice(_current_choices[1])
					get_viewport().set_input_as_handled()
				elif event.physical_keycode == KEY_3 and _current_choices.size() >= 3:
					_select_choice(_current_choices[2])
					get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("toggle_loadout"):
		_tab_panel.visible = not _tab_panel.visible
		if _tab_panel.visible:
			_refresh_tab_panel()

func _build_panels() -> void:
	# 1. Tab 六槽状态面板
	_tab_panel = PanelContainer.new()
	_tab_panel.position = Vector2(14, 52)
	_tab_panel.custom_minimum_size = Vector2(280, 180)
	_tab_panel.visible = false
	add_child(_tab_panel)

	_tab_body = VBoxContainer.new()
	_tab_body.add_theme_constant_override("separation", 3)
	_tab_panel.add_child(_tab_body)

	# 2. 开箱 3 选 1 弹窗（居中暂停选装）
	_draft_panel = PanelContainer.new()
	_draft_panel.position = Vector2(56, 70)
	_draft_panel.custom_minimum_size = Vector2(528, 210)
	_draft_panel.visible = false
	add_child(_draft_panel)

	_draft_body = VBoxContainer.new()
	_draft_body.add_theme_constant_override("separation", 6)
	_draft_panel.add_child(_draft_body)

func _refresh_tab_panel() -> void:
	if _loadout == null or _tab_body == null:
		return
	for c in _tab_body.get_children():
		c.queue_free()

	var title = Label.new()
	title.text = "【六槽原生神经接口】 %d/6  (Tab关闭)" % _loadout.get_filled_count()
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(0.28, 0.95, 1.0))
	_tab_body.add_child(title)

	var stat = Label.new()
	var rej_txt = "排异:-2HP/+1重伤" if _loadout.has_rejection else "无排异"
	stat.text = "赛博:%d  血肉:%d  |  %s  |  护盾:%d  骨刺:%d" % [
		_loadout.cyber_count, _loadout.flesh_count, rej_txt, _loadout.shield_charges, _loadout.bone_stacks
	]
	stat.add_theme_font_size_override("font_size", 9)
	stat.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	_tab_body.add_child(stat)

	var syn_parts: Array[String] = []
	if _loadout.cyber_count >= 2:
		syn_parts.append("赛博共振(CD加速+25%)")
	if _loadout.flesh_count >= 2:
		syn_parts.append("血肉共振(HP+3/蓄力范围+20%)")
	if _loadout.has_combo_blackout:
		syn_parts.append("★断电反杀(慢放满骨刺炸团)")
	if not syn_parts.is_empty():
		var syn_lbl = Label.new()
		syn_lbl.text = "激活: " + " + ".join(syn_parts)
		syn_lbl.add_theme_font_size_override("font_size", 9)
		syn_lbl.add_theme_color_override("font_color", Color(0.35, 1.0, 0.65))
		_tab_body.add_child(syn_lbl)

	for i in range(LoadoutComponent.MAX_SLOTS):
		var id = _loadout.slots[i]
		var lbl = Label.new()
		lbl.add_theme_font_size_override("font_size", 9)
		if id == "":
			lbl.text = "槽位 %d: [ 空槽 ]" % (i + 1)
			lbl.add_theme_color_override("font_color", Color(0.55, 0.6, 0.68))
		else:
			var d = EquipmentDB.get_item(id)
			var tag = "赛博" if d["faction"] == "cyber" else "血肉"
			lbl.text = "槽位 %d: [%s] %s — %s" % [i + 1, tag, d["name"], d["desc"]]
			lbl.add_theme_color_override("font_color", Color(0.35, 0.92, 1.0) if d["faction"] == "cyber" else Color(1.0, 0.42, 0.55))
		_tab_body.add_child(lbl)

func _render_draft_cards() -> void:
	for c in _draft_body.get_children():
		c.queue_free()

	var title = Label.new()
	title.text = "开启皮下插件箱 — 选择 1 件插装进脊柱槽位 (按 1/2/3 或点击，Esc放弃)"
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(1.0, 0.88, 0.3))
	_draft_body.add_child(title)

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_draft_body.add_child(row)

	for i in range(_current_choices.size()):
		var id = _current_choices[i]
		var d = EquipmentDB.get_item(id)
		var is_cyber = d["faction"] == "cyber"
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(166, 138)
		btn.focus_mode = Control.FOCUS_NONE
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", 9)
		var fac_txt = "【赛博义体】" if is_cyber else "【血肉器官】"
		btn.text = "[%d] %s\n%s (%s)\n\n%s" % [i + 1, fac_txt, d["name"], d["slot_tag"], d["desc"]]
		btn.modulate = Color(0.75, 0.98, 1.0) if is_cyber else Color(1.0, 0.72, 0.78)
		btn.pressed.connect(func(): _select_choice(id))
		row.add_child(btn)

	var skip_btn = Button.new()
	skip_btn.text = "暂不插装 (Esc)"
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.add_theme_font_size_override("font_size", 9)
	skip_btn.pressed.connect(_close_draft)
	_draft_body.add_child(skip_btn)

func _select_choice(item_id: String) -> void:
	if _loadout.get_filled_count() < LoadoutComponent.MAX_SLOTS:
		emit_signal("item_chosen", item_id, -1)
		_close_draft()
	else:
		# 6 槽已满：选择要替换的旧槽位
		_pending_replace_item = item_id
		_render_replace_picker()

func _render_replace_picker() -> void:
	for c in _draft_body.get_children():
		c.queue_free()
	var d_new = EquipmentDB.get_item(_pending_replace_item)
	var title = Label.new()
	title.text = "6/6 槽位已满！选择要替换掉的旧插件（装入：%s）" % d_new["name"]
	title.add_theme_font_size_override("font_size", 10)
	title.add_theme_color_override("font_color", Color(1.0, 0.7, 0.3))
	_draft_body.add_child(title)

	for i in range(LoadoutComponent.MAX_SLOTS):
		var old_d = EquipmentDB.get_item(_loadout.slots[i])
		var btn = Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 9)
		btn.text = "替换槽位 %d：%s — %s" % [i + 1, old_d.get("name", ""), old_d.get("desc", "")]
		var slot_idx = i
		btn.pressed.connect(func():
			emit_signal("item_chosen", _pending_replace_item, slot_idx)
			_close_draft()
		)
		_draft_body.add_child(btn)
