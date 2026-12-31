extends Node2D

const DummyScript = preload("res://entities/TestDummy.gd")
const HealthScript = preload("res://components/HealthComponent.gd")
const RopeScript = preload("res://entities/ClimbableRope.gd")
const ModStationScript = preload("res://entities/ModStation.gd")
const LoadoutUIScript = preload("res://ui/LoadoutUI.gd")
const SkillTreeUIScript = preload("res://ui/SkillTreeUI.gd")
const PauseMenuUIScript = preload("res://ui/PauseMenuUI.gd")
const MoveListUIScript = preload("res://ui/MoveListUI.gd")

@onready var player: CharacterBody2D = $Player
@onready var minimal_hud: MinimalHUD = $HUD/MinimalHUD
@onready var dev_panel: DevPanel = $HUD/DevPanel

var _grates: Array[Rect2] = []
var _test_station: Node2D = null
var _evo_pillar_pos: Vector2 = Vector2(146, 286)
var _loadout_ui: LoadoutUI = null
var _skill_tree_ui: SkillTreeUI = null
var _pause_menu: PauseMenuUI = null
var _move_list_ui: MoveListUI = null
var _backup_ep: int = 0
var _backup_nodes: Array[String] = []
var _backup_k: String = ""
var _backup_slots: Array[String] = []
var _backup_stash: Array[String] = []
var _backup_weapons: Array[String] = []
var _backup_weapon_bag: Array[String] = []
var _backup_heart_broken: bool = false

func _ready() -> void:
	# 开启沙盒写盘隔离锁：沙盒内加 EP、点技能、换锤子/长枪、试装备绝不写盘污染主流程！
	SaveManager.freeze_disk_writes = true
	_backup_ep = SaveManager.evo_points
	_backup_nodes = SaveManager.unlocked_nodes.duplicate()
	_backup_k = SaveManager.equipped_k_skill
	_backup_slots = RunState.equipped_slots.duplicate()
	_backup_stash = RunState.stash_items.duplicate()
	_backup_weapons = RunState.equipped_weapons.duplicate()
	_backup_weapon_bag = RunState.weapon_bag.duplicate()
	_backup_heart_broken = RunState.native_heart_broken

	_build_sandbox_geometry()
	_spawn_test_dummies()
	RunState.apply_to_player(player)
	player.combat.add_weapon("hammer", false)  # 沙盒默认带第 2 把练切手，不抢初始主手
	player.combat.add_weapon("spear", false)   # 沙盒默认带满 3 把武器便于测试 1/2/3 与 Q
	dev_panel.setup(player.movement, player.combat, player.parry, player.innate_skill)

	# 沙盒专属【全图鉴自由改装台】+【全武器背包】+【翡翠进化树测试柱】
	_loadout_ui = LoadoutUIScript.new()
	_loadout_ui.sandbox_all_weapons = true
	$HUD.add_child(_loadout_ui)
	_loadout_ui.setup(player.loadout)

	_skill_tree_ui = SkillTreeUIScript.new()
	$HUD.add_child(_skill_tree_ui)
	_pause_menu = PauseMenuUIScript.new()
	_pause_menu.confirm_on_leave = false
	_pause_menu.scene_subtitle = "赤巢实战模拟舱（退出自动还原）"
	_pause_menu.can_open_callback = func() -> bool:
		return (_loadout_ui == null or not _loadout_ui.is_modal_open()) and (_skill_tree_ui == null or not _skill_tree_ui.is_open()) and (_move_list_ui == null or not _move_list_ui.is_open())
	_pause_menu.on_before_leave = func() -> void:
		_restore_save_snapshot()
	$HUD.add_child(_pause_menu)
	_move_list_ui = MoveListUIScript.new()
	_move_list_ui.setup(player)
	_move_list_ui.can_open_callback = func() -> bool:
		return (_loadout_ui == null or not _loadout_ui.is_modal_open()) and (_skill_tree_ui == null or not _skill_tree_ui.is_open()) and (_pause_menu == null or not _pause_menu.is_open())
	$HUD.add_child(_move_list_ui)

	_test_station = Node2D.new()
	_test_station.set_script(ModStationScript)
	_test_station.position = Vector2(74, 286)
	_test_station.station_title = "测试改装台"
	_test_station.accent_color = Color(0.32, 1.0, 0.82)
	add_child(_test_station)

	minimal_hud.setup(player)
	minimal_hud.set_zone_info("赤巢实战模拟舱", "[B]全武器  [F2]返航")
	player.tech_triggered.connect(func(txt: String): minimal_hud.show_toast(txt, Color(1.0, 0.88, 0.35), 1.6))
	player.loadout.synergy_triggered.connect(func(txt: String): minimal_hud.show_toast(txt, Color(0.32, 1.0, 0.85), 2.2))
	queue_redraw()

func _restore_save_snapshot() -> void:
	SaveManager.evo_points = _backup_ep
	SaveManager.unlocked_nodes = _backup_nodes.duplicate()
	SaveManager.equipped_k_skill = _backup_k
	RunState.equipped_slots = _backup_slots.duplicate()
	RunState.stash_items = _backup_stash.duplicate()
	RunState.equipped_weapons = _backup_weapons.duplicate()
	RunState.weapon_bag = _backup_weapon_bag.duplicate()
	RunState.native_heart_broken = _backup_heart_broken
	SaveManager.freeze_disk_writes = false
	SaveManager.emit_signal("save_changed")

func _exit_tree() -> void:
	if SaveManager.freeze_disk_writes:
		_restore_save_snapshot()

func _process(_delta: float) -> void:
	if (_loadout_ui and _loadout_ui.is_modal_open()) or (_skill_tree_ui and _skill_tree_ui.is_open()) or (_pause_menu != null and _pause_menu.is_open()) or (_move_list_ui != null and _move_list_ui.is_open()):
		minimal_hud.set_prompt("")
		return
	if Input.is_action_just_pressed("restart"):
		_restore_save_snapshot()
		get_viewport().set_input_as_handled()
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()
		return
	if Input.is_action_just_pressed("switch_scene"):
		_restore_save_snapshot()
		get_viewport().set_input_as_handled()
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file("res://scenes/Safehouse.tscn")
		return
	var near_evo = player.global_position.distance_to(_evo_pillar_pos) <= 36.0
	if near_evo:
		minimal_hud.set_prompt("[E] 打开进化树测试柱（可点 +10测试EP 试全分支，退出自动还原）")
		if Input.is_action_just_pressed("interact"):
			_skill_tree_ui.open_tree(true)
	elif is_instance_valid(_test_station) and _test_station.can_interact(player.global_position):
		minimal_hud.set_prompt("[E] 打开全图鉴测试改装台（自由搭配 1核心+1装备+3饰品）")
		if Input.is_action_just_pressed("interact"):
			_loadout_ui.open_workstation("全图鉴测试改装台（自由搭配 · 不影响主存档）", true)
	else:
		minimal_hud.set_prompt("")

func _spawn_test_dummies() -> void:
	var configs = [
		{"pos": Vector2(240, 275), "heavy": false, "ranged": false},
		{"pos": Vector2(430, 150), "heavy": false, "ranged": true},
		{"pos": Vector2(540, 275), "heavy": true, "ranged": false},
		{"pos": Vector2(665, 150), "heavy": false, "ranged": true},
		{"pos": Vector2(890, 95),  "heavy": true, "ranged": false},
	]
	for c in configs:
		var d = CharacterBody2D.new()
		d.set_script(DummyScript)
		d.position = c["pos"]
		d.is_heavy = c["heavy"]
		d.is_ranged = c["ranged"]
		d.collision_layer = 2
		d.collision_mask = 9

		var h = Node.new()
		h.name = "HealthComponent"
		h.set_script(HealthScript)
		d.add_child(h)

		var col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		var shape = RectangleShape2D.new()
		shape.size = Vector2(20, 28) if c["heavy"] else Vector2(14, 22)
		col.shape = shape
		d.add_child(col)

		add_child(d)

func _build_sandbox_geometry() -> void:
	var blocks = [
		Rect2(-40, 300, 1400, 40),
		Rect2(-40, -200, 40, 540),
		Rect2(1320, -200, 40, 540),
		Rect2(-40, -200, 1400, 30),
		Rect2(830, 120, 150, 14),
		Rect2(1050, 20, 20, 220),
		Rect2(1170, 60, 20, 240),
		Rect2(1030, -20, 180, 14),
	]
	for b in blocks:
		var body = StaticBody2D.new()
		body.collision_layer = 1
		var col = CollisionShape2D.new()
		var shape = RectangleShape2D.new()
		shape.size = b.size
		col.shape = shape
		col.position = b.position + b.size * 0.5
		body.add_child(col)

		var vis = ColorRect.new()
		vis.position = b.position
		vis.size = b.size
		vis.color = Color(0.11, 0.13, 0.19)
		body.add_child(vis)

		var edge = ColorRect.new()
		edge.position = b.position
		edge.size = Vector2(b.size.x, 2)
		edge.color = Color(0.25, 0.8, 0.95, 0.75)
		body.add_child(edge)

		add_child(body)

	# 单向穿透青色铁网平台（沙盒也能同步练 S 下穿与 Shift+S 铁网瞬身！）
	_grates = [
		Rect2(170, 244, 130, 8),
		Rect2(365, 186, 135, 8),
		Rect2(600, 186, 135, 8),
	]
	for g in _grates:
		var gb = StaticBody2D.new()
		gb.collision_layer = 8
		var gc = CollisionShape2D.new()
		var gs = RectangleShape2D.new()
		gs.size = g.size
		gc.shape = gs
		gc.position = g.position + g.size * 0.5
		gc.one_way_collision = true
		gc.one_way_collision_margin = 6.0
		gb.add_child(gc)
		add_child(gb)

	# 练功钢索绳（沙盒内随时练冲刺抓绳与 80% 切向甩跳！）
	var rope = Node2D.new()
	rope.set_script(RopeScript)
	rope.position = Vector2(765, -40)
	rope.rope_length = 240.0
	add_child(rope)

func _draw() -> void:
	for g in _grates:
		draw_rect(Rect2(g.position, Vector2(g.size.x, 3.0)), Color(0.35, 0.95, 0.92, 0.9))
		draw_rect(Rect2(g.position + Vector2(0, 6.0), Vector2(g.size.x, 1.5)), Color(0.25, 0.65, 0.72, 0.55))

	# 翡翠进化树测试柱
	var ep = _evo_pillar_pos
	draw_rect(Rect2(ep.x - 10, ep.y - 24, 20, 38), Color(0.06, 0.14, 0.13, 0.95))
	draw_rect(Rect2(ep.x - 10, ep.y - 24, 20, 38), Color(0.32, 0.98, 0.78, 0.9), false, 1.6)
	draw_rect(Rect2(ep.x - 4, ep.y - 16, 8, 20), Color(0.32, 0.98, 0.78, 0.55))
	var font = ThemeDB.fallback_font
	if font:
		SpineUITheme.draw_world_label(self, font, Vector2(ep.x, ep.y - 30), "进化树 [E]", 8, Color(0.38, 1.0, 0.82), true)
