extends Node2D

const DummyScript = preload("res://entities/TestDummy.gd")
const HealthScript = preload("res://components/HealthComponent.gd")
const DoorScript = preload("res://entities/BreakableDoor.gd")
const RopeScript = preload("res://entities/ClimbableRope.gd")
const BarrelScript = preload("res://entities/ExplosiveBarrel.gd")
const PropScript = preload("res://entities/ThrowableProp.gd")
const HazardScript = preload("res://entities/HazardPool.gd")
const ModStationScript = preload("res://entities/ModStation.gd")
const PickupScript = preload("res://entities/ImplantPickup.gd")
const RackScript = preload("res://entities/WeaponRack.gd")
const RunResultScript = preload("res://ui/RunResultUI.gd")
const PauseMenuUIScript = preload("res://ui/PauseMenuUI.gd")
const MoveListUIScript = preload("res://ui/MoveListUI.gd")
const OnboardingHUDScript = preload("res://ui/OnboardingHUD.gd")

@onready var player: CharacterBody2D = $Player
@onready var minimal_hud: MinimalHUD = $HUD/MinimalHUD
@onready var dev_panel: DevPanel = $HUD/DevPanel
@onready var loadout_ui: LoadoutUI = $HUD/LoadoutUI
var result_ui: RunResultUI = null
var _pause_menu: PauseMenuUI = null
var _move_list_ui: MoveListUI = null
var _onboarding_hud: OnboardingHUD = null

# 《死亡细胞》式反雕网格地牢参数（1格 = 28px，单层走廊净高 4 格 = 112px，楼板厚 2 格 = 56px！）
# 在 1.68x 镜头下，一屏同时框住厚重顶板 + 紧凑当前走廊 + 厚重地板 + 上下层可偷窥的相邻密室！
const TILE: float = 28.0
const GRID_W: int = 138
const GRID_H: int = 38

var _grid: Array = []            # _grid[row][col]: 1 = 实心厚重岩墙, 0 = 雕空可通行内部空间
var _rooms: Array = []           # [{rect: Rect2, col: Color, style: String, name: String, revealed: bool, fog: float}]
var _solid_walls: Array = []     # 自动合并后的实心碰撞与渲染矩形
var _oneway_grates: Array = []   # 单向穿透青色铁网平台
var _static_layer: Node2D = null # 静态墙体/砖纹/局部光源/铁网单次缓存层（零额外 FPS 损耗）
var _fog_layer: Node2D = null    # 高层级房间战争迷雾遮罩

var _clear_return_timer: float = 0.0
var _elapsed: float = 0.0
var _total_enemies: int = 0
var _kills: int = 0
var _is_dead: bool = false
var _is_cleared: bool = false
var _gate_unlocked: bool = false
var _gatekeepers: Array = []
var _gatekeepers_max_hp: int = 0
var _gatekeepers_engaged: bool = false

# 4F 终点逃生电梯（停机坪地板 y = 10 * 28 = 280，电梯底边紧贴 y=280）
var _exit_pos: Vector2 = Vector2(131.0 * TILE, 10.0 * TILE - 36.0)
var _exit_size: Vector2 = Vector2(46.0, 72.0)

# 2F 废弃黑诊所专属【神经改装手术台】（floor y = 22 * 28 = 616）
var _mod_station_pos: Vector2 = Vector2(33.5 * TILE, 22.0 * TILE - 16.0)

# 全图 10 处散落插件胶囊锚点（从 B1 最底层一路向上铺至 3F 暗库，每局随机洗牌填入，死亡掉落重洗）
var _implant_anchors: Array[Vector2] = [
	Vector2(20.5 * TILE, 34.0 * TILE - 8.0),   # B1 排污前巷
	Vector2(26.5 * TILE, 34.0 * TILE - 8.0),   # B1 毒液暗渠左干地
	Vector2(21.0 * TILE, 28.0 * TILE - 8.0),   # 1F 断尾储藏岔道
	Vector2(50.5 * TILE, 28.0 * TILE - 8.0),   # 1F 黑市封锁前廊
	Vector2(65.5 * TILE, 20.0 * TILE - 8.0),   # 中庭顶层高架
	Vector2(72.5 * TILE, 24.0 * TILE - 8.0),   # 中庭东侧铁网
	Vector2(26.5 * TILE, 22.0 * TILE - 8.0),   # 2F 黑诊所手术室
	Vector2(46.0 * TILE, 22.0 * TILE - 8.0),   # 2F 黑诊所东廊
	Vector2(50.0 * TILE, 16.0 * TILE - 8.0),   # 3F 曜石监控中段
	Vector2(101.0 * TILE, 16.0 * TILE - 8.0),  # 3F-东隐藏精英暗库
]

# 全图 6 处候选武器架点位（B1 -> 3F 随机抽取尚未拥有的武器刷新点）
var _weapon_rack_anchors: Array[Vector2] = [
	Vector2(31.8 * TILE, 32.0 * TILE - 8.0),   # B1 毒液暗渠浮桥
	Vector2(24.5 * TILE, 28.0 * TILE - 8.0),   # 1F 断尾储藏岔道深处
	Vector2(42.0 * TILE, 28.0 * TILE - 8.0),   # 1F 黑市封锁前廊中段
	Vector2(58.5 * TILE, 22.0 * TILE - 8.0),   # 中庭 2F 西口
	Vector2(40.5 * TILE, 22.0 * TILE - 8.0),   # 2F 黑诊所长廊
	Vector2(67.0 * TILE, 16.0 * TILE - 8.0),   # 3F 曜石监控廊东侧
]

func _ready() -> void:
	player.sandbox_auto_heal = false
	# 严格从最底层 B1 废料排口进入第一关，逐层向上突围至 4F 停机坪！
	player.global_position = Vector2(5.5 * TILE, 34.0 * TILE - 12.0)
	$Background.visible = false
	_build_honeycomb_dungeon()
	_setup_level_parallax()
	_setup_static_building_layer()
	_spawn_interactive_props()
	_spawn_tactical_enemies()
	_setup_room_fog_layer()

	RunState.apply_to_player(player)
	dev_panel.setup(player.movement, player.combat, player.parry, player.innate_skill)
	loadout_ui.setup(player.loadout)
	minimal_hud.setup(player)
	minimal_hud.set_minimap_data(_rooms, _exit_pos, _mod_station_pos)
	result_ui = RunResultScript.new()
	$HUD.add_child(result_ui)
	_pause_menu = PauseMenuUIScript.new()
	_pause_menu.confirm_on_leave = true
	_pause_menu.scene_subtitle = "赤巢底层 · 断尾封锁区"
	_pause_menu.can_open_callback = func() -> bool:
		return not _is_dead and not _is_cleared and not loadout_ui.is_modal_open() and (_move_list_ui == null or not _move_list_ui.is_open())
	_pause_menu.on_before_leave = func() -> void:
		if not _is_dead and not _is_cleared:
			RunState.on_run_death()
	$HUD.add_child(_pause_menu)
	_onboarding_hud = OnboardingHUDScript.new()
	_onboarding_hud.setup(player, "ward")
	$HUD.add_child(_onboarding_hud)
	_move_list_ui = MoveListUIScript.new()
	_move_list_ui.setup(player)
	_move_list_ui.can_open_callback = func() -> bool:
		return not _is_dead and not _is_cleared and not loadout_ui.is_modal_open() and (_pause_menu == null or not _pause_menu.is_open())
	_move_list_ui.movelist_opened.connect(_onboarding_hud.mark_movelist_opened)
	$HUD.add_child(_move_list_ui)
	player.tech_triggered.connect(_on_tech_triggered)
	player.player_died.connect(_on_player_died)

	minimal_hud.show_toast("赤巢底层 · 断尾封锁区  —  冲破顶部升层封锁闸", SpineUITheme.CYBER_CYAN, 2.6)
	queue_redraw()

func _on_tech_triggered(txt: String) -> void:
	minimal_hud.show_toast(txt, Color(1.0, 0.88, 0.35), 1.6)

func _on_player_died() -> void:
	_is_dead = true
	# 死亡瞬间立即清空本局全部装备与地图拾取的额外武器，仅保留结算后的进化点 EP！
	RunState.on_run_death()
	RunState.last_run_kills = _kills
	RunState.last_run_total = _total_enemies
	RunState.last_run_time = _elapsed
	var gained_ep = SaveManager.settle_run_ep(_kills, _total_enemies, false)
	var cause = str(player.last_damage_source) if "last_damage_source" in player else "未知伤害"
	if minimal_hud:
		minimal_hud.set_suppressed(true)
	if result_ui:
		result_ui.show_death(cause, _kills, _total_enemies, _elapsed, gained_ep, SaveManager.evo_points)

func _process(delta: float) -> void:
	if _onboarding_hud != null:
		_onboarding_hud.set_suppressed(_is_dead or _is_cleared or loadout_ui.is_modal_open() or (_pause_menu != null and _pause_menu.is_open()) or (_move_list_ui != null and _move_list_ui.is_open()))
	if (_pause_menu != null and _pause_menu.is_open()) or (_move_list_ui != null and _move_list_ui.is_open()):
		minimal_hud.set_prompt("")
		return
	if _is_dead and Input.is_action_just_pressed("restart"):
		# 绝不可再调 sync_from_player(player)，否则会把死者身上的装备/副武器写回 RunState！
		get_viewport().set_input_as_handled()
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()
		return
	if OS.is_debug_build() and Input.is_action_just_pressed("switch_scene"):
		if not _is_dead:
			RunState.sync_from_player(player)
		get_viewport().set_input_as_handled()
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file("res://scenes/Sandbox.tscn")
		return

	if _is_dead:
		minimal_hud.set_prompt("")
		if Input.is_action_just_pressed("interact"):
			get_viewport().set_input_as_handled()
			Engine.time_scale = 1.0
			get_tree().change_scene_to_file("res://scenes/Safehouse.tscn")
		return

	if not _is_cleared and not loadout_ui.is_modal_open() and Input.is_action_just_pressed("restart"):
		# 存活中手动按 R 放弃本局重开：同样按阵亡规则清空临时装备与额外武器，防刷装！
		RunState.on_run_death()
		get_viewport().set_input_as_handled()
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()
		return

	if _is_cleared:
		_clear_return_timer -= delta
		if _clear_return_timer <= 0.0:
			Engine.time_scale = 1.0
			get_tree().change_scene_to_file("res://scenes/Safehouse.tscn")
		return

	_elapsed += delta

	var alive_enemies = get_tree().get_nodes_in_group("enemies").size()
	_kills = _total_enemies - alive_enemies
	var gatekeepers_left = _count_alive_gatekeepers()
	if not _gate_unlocked and gatekeepers_left == 0:
		_gate_unlocked = true
		minimal_hud.show_toast("4F 守关精英已肃清 — 升层货运梯解锁!", SpineUITheme.CLEAR_GREEN, 2.4)
		JuiceManager.play_parry_sfx(true)
	_update_room_fog(delta)

	var room_name = _get_current_room_name(player.global_position)
	var room_idx: int = _get_current_room_index(player.global_position)
	minimal_hud.set_zone_info(room_name, "清剿 %d/%d" % [_kills, _total_enemies])
	_update_gatekeeper_elite_hud(room_idx)
	if _onboarding_hud != null:
		_onboarding_hud.set_ward_room_index(room_idx)

	if loadout_ui.is_modal_open():
		minimal_hud.set_prompt("")
		return

	var near_exit = player.global_position.distance_to(_exit_pos) <= 58.0
	var near_station = _find_nearby_station()
	var near_rack = _find_nearby_rack()
	var near_pickup = _find_nearby_pickup()

	if near_exit:
		if gatekeepers_left > 0:
			minimal_hud.set_prompt("升层货运梯已封锁 — 请先肃清 4F 守关精英小队（剩余 %d 名）" % gatekeepers_left)
		else:
			minimal_hud.set_prompt("[E] 强启「赤巢升层货运梯」— 结算返航安全屋")
			if Input.is_action_just_pressed("interact"):
				_trigger_stage_clear()
	elif near_station != null:
		minimal_hud.set_prompt("[E] 使用 %s（装卸五槽插件）" % near_station.station_title)
		if Input.is_action_just_pressed("interact"):
			loadout_ui.open_workstation(near_station.station_title)
	elif near_rack != null:
		var w = WeaponDB.get_weapon(near_rack.weapon_id)
		var k_e = SettingsManager.get_key_label("interact")
		var k_q = SettingsManager.get_key_label("switch_weapon")
		var k_b = "B"
		var is_full = player.combat.weapons.size() >= RunState.MAX_EQUIPPED_WEAPONS
		var bag_hint = "（手持已满，将收入背包按 %s 替换）" % k_b if is_full else "（拾取后直接上手）"
		minimal_hud.set_prompt("[%s] 拾取武器【%s】%s" % [k_e, w["name"], bag_hint])
		if Input.is_action_just_pressed("interact"):
			var res = player.combat.add_weapon(near_rack.weapon_id, true)
			if res == "equipped" or res == "bag":
				near_rack.mark_taken()
				RunState.record_run_weapon(near_rack.weapon_id, res == "bag")
				RunState.sync_from_player(player)
				if res == "equipped":
					var slot_num = player.combat.active_idx + 1
					minimal_hud.show_toast("已上手【%s】（槽 %d）— 按 %s 切回上一把" % [w["name"], slot_num, k_q], Color(0.32, 0.98, 1.0), 2.2)
				else:
					minimal_hud.show_toast("手持已满(%d/%d)，【%s】已收入背包（按 %s 替换）" % [RunState.MAX_EQUIPPED_WEAPONS, RunState.MAX_EQUIPPED_WEAPONS, w["name"], k_b], Color(1.0, 0.88, 0.35), 2.4)
	elif near_pickup != null:
		var pd = EquipmentDB.get_item(near_pickup.item_id)
		var ftag = "赛博" if pd.get("faction", "") == "cyber" else "血肉"
		minimal_hud.set_prompt("[E] 回收 [%s] %s（带往 2F 手术台 / 安全屋插装）" % [ftag, pd.get("name", "")])
		if Input.is_action_just_pressed("interact"):
			var got = near_pickup.collect()
			if not got.is_empty():
				minimal_hud.show_toast("+ 已回收 [%s]（可在 2F 手术台或安全屋插装）" % got["name"], Color(0.35, 1.0, 0.72), 2.2)
	else:
		minimal_hud.set_prompt("")

	queue_redraw()

func _find_nearby_rack() -> Node2D:
	for wr in get_tree().get_nodes_in_group("weapon_racks"):
		if is_instance_valid(wr) and wr.has_method("can_take") and wr.can_take(player.global_position):
			return wr
	return null

func _find_nearby_station() -> Node2D:
	for st in get_tree().get_nodes_in_group("mod_stations"):
		if is_instance_valid(st) and st.has_method("can_interact") and st.can_interact(player.global_position):
			return st
	return null

func _find_nearby_pickup() -> Node2D:
	for pk in get_tree().get_nodes_in_group("implant_pickups"):
		if is_instance_valid(pk) and pk.has_method("can_collect") and pk.can_collect(player.global_position):
			return pk
	return null

func _count_alive_gatekeepers() -> int:
	var n = 0
	for gk in get_tree().get_nodes_in_group("exit_gatekeepers"):
		if is_instance_valid(gk) and "health" in gk and gk.health and not gk.health.is_dead:
			n += 1
	return n

func _update_gatekeeper_elite_hud(room_idx: int) -> void:
	if minimal_hud == null:
		return
	if _gatekeepers_max_hp <= 0:
		var total_max: int = 0
		for gk in _gatekeepers:
			if is_instance_valid(gk) and "health" in gk and gk.health:
				total_max += gk.health.max_hp
		_gatekeepers_max_hp = total_max
	var cur_hp: int = 0
	var in_rooftop: bool = (room_idx >= 0 and room_idx < _rooms.size() and str(_rooms[room_idx].get("style", "")) == "rooftop")
	var any_triggered: bool = in_rooftop or (player.global_position.x >= 112.5 * TILE)
	for gk in _gatekeepers:
		if not is_instance_valid(gk) or not ("health" in gk) or gk.health == null:
			continue
		if not gk.health.is_dead:
			cur_hp += maxi(0, gk.health.hp)
		if gk.health.hp < gk.health.max_hp or ("_alerted" in gk and gk._alerted):
			any_triggered = true
	if any_triggered:
		_gatekeepers_engaged = true
	minimal_hud.update_elite_bar(_gatekeepers_engaged, "赤巢升层闸 · 守关精英", cur_hp, _gatekeepers_max_hp)

func _trigger_stage_clear() -> void:
	if _is_cleared:
		return
	_is_cleared = true
	_clear_return_timer = 1.4
	player.movement.set_locked(true)
	player.velocity = Vector2.ZERO
	minimal_hud.set_prompt("")
	RunState.sync_from_player(player)
	RunState.on_run_clear()
	RunState.last_run_kills = _kills
	RunState.last_run_total = _total_enemies
	RunState.last_run_time = _elapsed
	var gained_ep = SaveManager.settle_run_ep(_kills, _total_enemies, true)
	SaveManager.record_stage_clear(_elapsed)

	var clear_rank = "全清屠戮" if _kills >= _total_enemies else ("高烈度突破" if _kills >= int(_total_enemies * 0.8) else "突围撤离")
	if minimal_hud:
		minimal_hud.set_suppressed(true)
	if result_ui:
		result_ui.show_clear(clear_rank, _kills, _total_enemies, _elapsed, gained_ep, SaveManager.evo_points)
	JuiceManager.spawn_shockwave(self, _exit_pos, 80.0, 6.0, Color(0.25, 1.0, 0.85), 0.35)
	JuiceManager.play_parry_sfx(true)

func _get_current_room_name(p: Vector2) -> String:
	for r in _rooms:
		if r["rect"].has_point(p):
			return r["name"]
	return "蜂窝通道"

func _get_current_room_index(p: Vector2) -> int:
	for i in range(_rooms.size()):
		if _rooms[i]["rect"].has_point(p):
			return i
	return 99

# =========================================================================
# 《死亡细胞》式反雕网格建筑生成器（先填满实心厚岩体，再精准雕空走廊、竖井与暗室！）
# =========================================================================
func _init_solid_grid() -> void:
	_grid.clear()
	for r in range(GRID_H):
		var row: Array = []
		row.resize(GRID_W)
		row.fill(1)
		_grid.append(row)

func _carve_cells(c0: int, r0: int, c1: int, r1: int) -> void:
	for r in range(max(1, r0), min(GRID_H - 1, r1 + 1)):
		for c in range(max(1, c0), min(GRID_W - 1, c1 + 1)):
			_grid[r][c] = 0

func _fill_cells(c0: int, r0: int, c1: int, r1: int) -> void:
	for r in range(max(1, r0), min(GRID_H - 1, r1 + 1)):
		for c in range(max(1, c0), min(GRID_W - 1, c1 + 1)):
			_grid[r][c] = 1

func _cell_rect(c0: int, r0: int, c1: int, r1: int) -> Rect2:
	return Rect2(c0 * TILE, r0 * TILE, (c1 - c0 + 1) * TILE, (r1 - r0 + 1) * TILE)

func _add_room_zone(c0: int, r0: int, c1: int, r1: int, col: Color, style: String, rname: String, revealed: bool = false) -> void:
	_carve_cells(c0, r0, c1, r1)
	_rooms.append({
		"rect": _cell_rect(c0, r0, c1, r1),
		"col": col,
		"style": style,
		"name": rname,
		"revealed": revealed,
		"fog": 0.0 if revealed else 0.88
	})

func _build_honeycomb_dungeon() -> void:
	_init_solid_grid()
	_rooms.clear()
	_solid_walls.clear()
	_oneway_grates.clear()

	# ----- 1. 雕空 12 个由最底层 B1 逐层攀升至 4F 升层闸的蜂窝战区（B1 -> 1F -> 2F -> 3F -> 4F） -----
	# [0] B1 最底层起点：赤巢废料排口 (cols 2..10, rows 30..33, floor y=952)
	_add_room_zone(2, 30, 10, 33, Color(0.06, 0.10, 0.12), "ward", "B1 赤巢·废料排口", true)
	# [1] B1 首次接敌热身巷 (cols 11..23, rows 30..33, floor y=952)
	_add_room_zone(11, 30, 23, 33, Color(0.09, 0.08, 0.11), "corridor", "B1 底层·排污前巷")
	# [2] B1 毒液排污暗渠 + 东端升 1F 竖井 (cols 24..40, rows 30..33, floor y=952)
	_add_room_zone(24, 30, 40, 33, Color(0.05, 0.10, 0.08), "acid", "B1 毒液排污暗渠")
	_carve_cells(36, 28, 39, 29)  # B1 -> 1F 攀升井口

	# [3] 1F 西侧奖励支线：断尾储藏岔道 (cols 18..34, rows 24..27, floor y=784)
	_add_room_zone(18, 24, 34, 27, Color(0.10, 0.08, 0.10), "corridor", "1F 断尾储藏岔道")
	# [4] 1F 主干走廊：黑市封锁前廊 (cols 35..54, rows 24..27, floor y=784)
	_add_room_zone(35, 24, 54, 27, Color(0.11, 0.08, 0.11), "corridor", "1F 黑市封锁前廊")

	# [5] 1F-2F 赤巢货运吊索井 (cols 55..76, rows 18..27)
	_add_room_zone(55, 18, 76, 27, Color(0.07, 0.09, 0.15), "atrium", "赤巢·货运吊索井")

	# [6] 2F 地下黑诊所手术室 (cols 24..54, rows 18..21, floor y=616)
	_add_room_zone(24, 18, 54, 21, Color(0.10, 0.07, 0.13), "clinic", "2F 地下黑诊所")
	_carve_cells(27, 16, 30, 17)

	# [7] 3F 曜石断尾监控廊 (cols 24..76, rows 12..15, floor y=448)
	_add_room_zone(24, 12, 76, 15, Color(0.07, 0.10, 0.15), "security", "3F 曜石·断尾监控廊")

	# [8] 3F-4F 东翼升层检修井 (cols 77..87, rows 6..15)
	_add_room_zone(77, 6, 87, 15, Color(0.06, 0.07, 0.11), "shaft", "东翼·升层检修井")

	# [9] 4F 断尾高压封锁桥 (cols 88..112, rows 6..9, floor y=280)
	_add_room_zone(88, 6, 112, 9, Color(0.08, 0.07, 0.13), "skybridge", "4F 断尾·高压封锁桥")

	# [10] 3F-东 地下武装走私暗库 (cols 91..107, rows 12..15, floor y=448)
	_add_room_zone(91, 12, 107, 15, Color(0.11, 0.08, 0.09), "vault", "3F 走私武装暗库")
	_carve_cells(94, 10, 97, 11)

	# [11] 4F 赤巢升层封锁闸 · 终局防线 (cols 113..134, rows 5..9, floor y=280)
	_add_room_zone(113, 5, 134, 9, Color(0.04, 0.06, 0.12), "rooftop", "4F 赤巢·升层封锁闸")

	# ----- 2. 在房间之间补上顶部 1 格门楣（下方留 3 格=84px 门洞装可踹爆工业门） -----
	var door_cols_and_floors = [
		{"col": 11, "top_r": 30, "floor_r": 34},  # 门 #1: B1 废料排口 -> B1 排污前巷
		{"col": 24, "top_r": 30, "floor_r": 34},  # 门 #2: B1 排污前巷 -> B1 毒液暗渠
		{"col": 35, "top_r": 24, "floor_r": 28},  # 门 #3: 1F 封锁前廊 -> 1F 西侧储藏岔道
		{"col": 55, "top_r": 24, "floor_r": 28},  # 门 #4: 1F 封锁前廊 -> 中庭底层
		{"col": 55, "top_r": 18, "floor_r": 22},  # 门 #5: 中庭 2F -> 黑诊所东廊
		{"col": 39, "top_r": 18, "floor_r": 22},  # 门 #6: 黑诊所东廊 -> 手术台间
		{"col": 42, "top_r": 12, "floor_r": 16},  # 门 #7: 3F 监控廊 1->2
		{"col": 59, "top_r": 12, "floor_r": 16},  # 门 #8: 3F 监控廊 2->3
		{"col": 77, "top_r": 12, "floor_r": 16},  # 门 #9: 3F -> 东竖井
		{"col": 88, "top_r": 6,  "floor_r": 10},  # 门 #10: 东竖井 -> 4F 天桥
		{"col": 100,"top_r": 6,  "floor_r": 10},  # 门 #11: 4F 天桥中段隔门
		{"col": 113,"top_r": 6,  "floor_r": 10},  # 门 #12: 4F 天桥 -> 4F 停机坪终战
	]
	for dm in door_cols_and_floors:
		# 门洞上方 1 格实心厚门楣 (28px)，下方 3 格 (84px) 装可踹爆门
		_fill_cells(int(dm["col"]), int(dm["top_r"]), int(dm["col"]), int(dm["top_r"]))

	# 几个小型实心战术掩体矮箱（1 格高=28px，可挡红线狙击也能一步跃过）
	_fill_cells(17, 33, 18, 33)   # B1 排污前巷掩体箱
	_fill_cells(45, 27, 46, 27)   # 1F 前廊掩体箱
	_fill_cells(64, 27, 65, 27)   # 中庭底层货运箱
	_fill_cells(50, 15, 51, 15)   # 3F 监控掩体台
	_fill_cells(121, 9, 122, 9)   # 4F 停机坪配电箱掩体

	# ----- 3. 贪心合并实心网格为极简 Rect2 碰撞体（100% 无缝、零卡墙、极速渲染！） -----
	_build_merged_solid_rects()
	for w in _solid_walls:
		_add_solid_collider(w)

	# ----- 4. 铺设单向穿透青色铁网（严格 2 格 = 56px 垂直步进，单跳直上、按 S 丝滑下穿！） -----
	_oneway_grates = [
		# B1 毒池上方浮桥 + B1 -> 1F 攀升井三级踏板
		Rect2(29.2 * TILE, 32.0 * TILE, 5.2 * TILE, 8.0),
		Rect2(36.0 * TILE, 32.0 * TILE, 4.0 * TILE, 8.0),
		Rect2(36.0 * TILE, 30.0 * TILE, 4.0 * TILE, 8.0),
		Rect2(36.0 * TILE, 28.0 * TILE, 4.0 * TILE, 8.0),

		# 1F-2F 垂直吊索中庭交错钢架（每级严控 2 格 = 56px！）
		Rect2(57.0 * TILE, 26.0 * TILE, 6.0 * TILE, 8.0),
		Rect2(67.0 * TILE, 26.0 * TILE, 7.0 * TILE, 8.0),
		Rect2(62.0 * TILE, 24.0 * TILE, 7.0 * TILE, 8.0),
		Rect2(56.0 * TILE, 22.0 * TILE, 8.0 * TILE, 8.0),  # 平接 2F 门 #4 入口！
		Rect2(68.0 * TILE, 22.0 * TILE, 7.0 * TILE, 8.0),
		Rect2(61.0 * TILE, 20.0 * TILE, 9.0 * TILE, 8.0),  # 中庭高台狙击架

		# 2F <-> 3F 西翼穿层井（cols 27..30，每级 56px）
		Rect2(27.0 * TILE, 20.0 * TILE, 4.0 * TILE, 8.0),
		Rect2(27.0 * TILE, 18.0 * TILE, 4.0 * TILE, 8.0),
		Rect2(27.0 * TILE, 16.0 * TILE, 4.0 * TILE, 8.0),  # 平接 3F 地板！

		# 东翼爬升竖井（cols 77..87，专接 3F(16) 一路单跳爬到 4F(10)，每级严格 56px！）
		Rect2(78.0 * TILE, 14.0 * TILE, 4.5 * TILE, 8.0),
		Rect2(82.5 * TILE, 12.0 * TILE, 4.5 * TILE, 8.0),
		Rect2(78.0 * TILE, 10.0 * TILE, 9.0 * TILE, 8.0),  # 平接 4F 门 #9！

		# 4F 天桥 -> 3F 隐藏精英暗库垂降井（cols 94..97）
		Rect2(94.0 * TILE, 10.0 * TILE, 4.0 * TILE, 8.0),
		Rect2(94.0 * TILE, 12.0 * TILE, 4.0 * TILE, 8.0),
		Rect2(94.0 * TILE, 14.0 * TILE, 4.0 * TILE, 8.0),

		# 4F 雨夜停机坪双层空中钢架
		Rect2(116.0 * TILE, 8.0 * TILE, 6.0 * TILE, 8.0),
		Rect2(124.0 * TILE, 8.0 * TILE, 6.0 * TILE, 8.0),
	]
	for g in _oneway_grates:
		_add_oneway_collider(g)

	# ----- 5. 生成 11 扇可踹爆工业门 -----
	for dm in door_cols_and_floors:
		var door = StaticBody2D.new()
		door.set_script(DoorScript)
		door.position = Vector2((float(dm["col"]) + 0.5) * TILE, float(dm["floor_r"]) * TILE - 38.0)
		add_child(door)

func _build_merged_solid_rects() -> void:
	# 先按行合并连续实心格子，再把上下相邻同 x/w 的行合并成厚实整块 Rect2
	var row_runs: Array = []
	for r in range(GRID_H):
		var c = 0
		while c < GRID_W:
			if _grid[r][c] == 1:
				var c_start = c
				while c < GRID_W and _grid[r][c] == 1:
					c += 1
				row_runs.append(Rect2(c_start * TILE, r * TILE, (c - c_start) * TILE, TILE))
			else:
				c += 1

	# 纵向合并同 x 与同 width 的相邻行块，显著减少物理体与绘制矩形数
	var merged: Array = []
	for rect in row_runs:
		var did_merge = false
		for i in range(merged.size() - 1, -1, -1):
			var prev: Rect2 = merged[i]
			if abs(prev.position.x - rect.position.x) < 0.5 and abs(prev.size.x - rect.size.x) < 0.5 and abs(prev.end.y - rect.position.y) < 0.5:
				merged[i] = Rect2(prev.position.x, prev.position.y, prev.size.x, prev.size.y + rect.size.y)
				did_merge = true
				break
		if not did_merge:
			merged.append(rect)
	_solid_walls = merged

func _add_solid_collider(r: Rect2) -> void:
	var body = StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var col = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = r.size
	col.shape = shape
	col.position = r.position + r.size * 0.5
	body.add_child(col)
	add_child(body)

func _add_oneway_collider(r: Rect2) -> void:
	var body = StaticBody2D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	var col = CollisionShape2D.new()
	var shape = RectangleShape2D.new()
	shape.size = r.size
	col.shape = shape
	col.position = r.position + r.size * 0.5
	col.one_way_collision = true
	col.one_way_collision_margin = 6.0
	body.add_child(col)
	add_child(body)

func _spawn_interactive_props() -> void:
	# 1. 垂吊钢索（紧贴攀升口边缘垂下，还原铁链井手感）
	var ropes = [
		{"pos": Vector2(38.0 * TILE, 25.4 * TILE), "len": 7.6 * TILE},  # B1 -> 1F 攀升钢索
		{"pos": Vector2(61.0 * TILE, 18.4 * TILE), "len": 8.8 * TILE},  # 中庭左长索
		{"pos": Vector2(71.0 * TILE, 18.4 * TILE), "len": 8.8 * TILE},  # 中庭右长索
		{"pos": Vector2(29.0 * TILE, 14.2 * TILE), "len": 7.2 * TILE},  # 2F <-> 3F 西井速爬索
		{"pos": Vector2(82.0 * TILE, 6.8 * TILE),  "len": 7.6 * TILE},  # 东翼 3F -> 4F 爬升钢索
		{"pos": Vector2(96.0 * TILE, 8.2 * TILE),  "len": 7.0 * TILE},  # 4F 天桥 -> 3F 暗库垂降索
	]
	for rc in ropes:
		var r = Node2D.new()
		r.set_script(RopeScript)
		r.position = rc["pos"]
		r.rope_length = rc["len"]
		add_child(r)

	# 2. 高爆红罐
	var barrels = [
		Vector2(15.5 * TILE, 34.0 * TILE - 11.0),
		Vector2(26.0 * TILE, 34.0 * TILE - 11.0),
		Vector2(28.0 * TILE, 28.0 * TILE - 11.0),
		Vector2(48.5 * TILE, 28.0 * TILE - 11.0),
		Vector2(68.0 * TILE, 28.0 * TILE - 11.0),
		Vector2(47.0 * TILE, 16.0 * TILE - 11.0),
		Vector2(66.0 * TILE, 16.0 * TILE - 11.0),
		Vector2(105.0 * TILE, 10.0 * TILE - 11.0),
		Vector2(124.0 * TILE, 10.0 * TILE - 11.0),
	]
	for bp in barrels:
		var b = Node2D.new()
		b.set_script(BarrelScript)
		b.position = bp
		add_child(b)

	# 3. 可拾取投掷物
	var props = [
		{"pos": Vector2(8.5 * TILE, 34.0 * TILE - 7.0),   "label": "镇静剂瓶"},
		{"pos": Vector2(41.0 * TILE, 28.0 * TILE - 7.0),  "label": "手术刀"},
		{"pos": Vector2(58.0 * TILE, 28.0 * TILE - 7.0),  "label": "玻璃瓶"},
		{"pos": Vector2(43.0 * TILE, 22.0 * TILE - 7.0),  "label": "手术刀"},
		{"pos": Vector2(36.0 * TILE, 16.0 * TILE - 7.0),  "label": "金属扳手"},
		{"pos": Vector2(92.0 * TILE, 10.0 * TILE - 7.0),  "label": "高能电池"},
	]
	for pc in props:
		var pr = Node2D.new()
		pr.set_script(PropScript)
		pr.position = pc["pos"]
		pr.prop_label = pc["label"]
		add_child(pr)

	# 4. B1 毒液暗渠排污池（位于 cols 28.5..35.0，左右均留出宽敞干地）
	var acid1 = Node2D.new()
	acid1.set_script(HazardScript)
	acid1.position = Vector2(28.5 * TILE, 34.0 * TILE - 16.0)
	acid1.pool_size = Vector2(6.5 * TILE, 16.0)
	add_child(acid1)

	# 5. 2F 黑诊所专属【神经改装手术台】
	var station = Node2D.new()
	station.set_script(ModStationScript)
	station.position = _mod_station_pos
	station.station_title = "废弃黑诊所 · 神经改装台"
	station.accent_color = Color(0.25, 0.92, 1.0)
	add_child(station)

	# 6. 随机洗牌刷新 10 个实体插件胶囊（每局不同房间拿到不同装备）
	var loot_pool: Array[String] = []
	for iid in EquipmentDB.get_all_ids():
		var s_id = str(iid)
		if s_id != "native_heart":
			loot_pool.append(s_id)
	loot_pool.shuffle()
	var anchors_shuffled = _implant_anchors.duplicate()
	anchors_shuffled.shuffle()
	var spawn_cnt = min(loot_pool.size(), anchors_shuffled.size())
	for i in range(spawn_cnt):
		var pk = Node2D.new()
		pk.set_script(PickupScript)
		pk.position = anchors_shuffled[i]
		pk.item_id = loot_pool[i]
		add_child(pk)

	# 7. 随机刷新尚未拥有的武器（已获得的武器死亡不掉落，不再重复刷出）
	var drop_weapons: Array[String] = []
	for wid in WeaponDB.WEAPONS.keys():
		var w_str = str(wid)
		if w_str != RunState.STARTER_WEAPON and not RunState.has_weapon(w_str):
			drop_weapons.append(w_str)
	drop_weapons.shuffle()
	var rack_spots = _weapon_rack_anchors.duplicate()
	rack_spots.shuffle()
	for wi in range(min(drop_weapons.size(), rack_spots.size())):
		var rack = Node2D.new()
		rack.set_script(RackScript)
		rack.weapon_id = drop_weapons[wi]
		rack.position = rack_spots[wi] + Vector2(randf_range(-14.0, 14.0), 0.0)
		add_child(rack)

func _setup_room_fog_layer() -> void:
	_fog_layer = Node2D.new()
	_fog_layer.z_index = 20
	_fog_layer.draw.connect(_draw_room_fog)
	add_child(_fog_layer)

func _update_room_fog(delta: float) -> void:
	var p = player.global_position
	var dirty = false
	for r in _rooms:
		var rect: Rect2 = r["rect"]
		var inside = rect.grow(20.0).has_point(p)
		if inside and not r["revealed"]:
			r["revealed"] = true
		# 相邻已探索房间保持微亮（0.34），即使隔着厚楼板也能偷窥上下层动静！
		var target_fog = 0.0 if inside else (0.34 if r["revealed"] else 0.84)
		if abs(r["fog"] - target_fog) > 0.005:
			r["fog"] = lerpf(r["fog"], target_fog, 7.5 * delta)
			dirty = true
	if dirty and is_instance_valid(_fog_layer):
		_fog_layer.queue_redraw()

func is_point_in_unrevealed_fog(pt: Vector2) -> bool:
	for r in _rooms:
		if r["rect"].has_point(pt):
			return not bool(r["revealed"])
	return false

func _draw_room_fog() -> void:
	for r in _rooms:
		var a: float = r["fog"]
		if a > 0.01:
			var rect: Rect2 = r["rect"]
			# 中心实雾 + 边缘三阶软过渡羽化带，彻底消除硬边黑矩形假感！
			var core = rect.grow(-12.0)
			if core.size.x > 0 and core.size.y > 0:
				_fog_layer.draw_rect(core, Color(0.015, 0.020, 0.035, a))
			for step in [0, 1, 2]:
				var shrink = float(step) * 4.0
				var band_a = a * (0.28 if step == 0 else (0.22 if step == 1 else 0.16))
				_fog_layer.draw_rect(rect.grow(-shrink), Color(0.015, 0.020, 0.035, band_a), false, 4.5)

func _spawn_tactical_enemies() -> void:
	# 按楼层递增血量与追击节奏（B1->1F 偏脆慢追击 2~3 刀清，2F 适中，3F->4F 逐步增厚）
	var room_pools = [
		# 1. B1 排污前巷（tier=1）：2 只偏脆慢速刀手热身（0 盾 0 狙，3 HP）
		{"tier": 1, "count": 2, "guaranteed_heavy": 0, "guaranteed_sniper": 0, "anchors": [
			Vector2(14.5 * TILE, 33.2 * TILE), Vector2(20.2 * TILE, 33.2 * TILE), Vector2(22.0 * TILE, 33.2 * TILE)
		]},
		# 2. B1 毒液排污暗渠（tier=1）：3 只（首次引入 1 慢速持盾 + 2 刀手）
		{"tier": 1, "count": 3, "guaranteed_heavy": 1, "guaranteed_sniper": 0, "anchors": [
			Vector2(26.8 * TILE, 33.2 * TILE), Vector2(31.8 * TILE, 31.2 * TILE),
			Vector2(36.8 * TILE, 33.2 * TILE), Vector2(39.0 * TILE, 33.2 * TILE)
		]},
		# 3. 1F 断尾储藏岔道（tier=2）：2 只 1F 刀手（4 HP，2~3 刀清）
		{"tier": 2, "count": 2, "guaranteed_heavy": 0, "guaranteed_sniper": 0, "anchors": [
			Vector2(21.5 * TILE, 27.2 * TILE), Vector2(27.0 * TILE, 27.2 * TILE), Vector2(31.8 * TILE, 27.2 * TILE)
		]},
		# 4. 1F 黑市封锁前廊（tier=2）：3 只（1 持盾 + 2 刀手）
		{"tier": 2, "count": 3, "guaranteed_heavy": 1, "guaranteed_sniper": 0, "anchors": [
			Vector2(42.0 * TILE, 27.2 * TILE), Vector2(48.8 * TILE, 27.2 * TILE), Vector2(52.0 * TILE, 27.2 * TILE)
		]},
		# 5. 1F-2F 货运吊索井（tier=3）：3 只（首次引入 1 狙击 + 1 持盾 + 1 刀手，适中血量）
		{"tier": 3, "count": 3, "guaranteed_heavy": 1, "guaranteed_sniper": 1, "anchors": [
			Vector2(59.0 * TILE, 27.2 * TILE), Vector2(69.5 * TILE, 27.2 * TILE),
			Vector2(65.0 * TILE, 23.2 * TILE), Vector2(71.0 * TILE, 21.2 * TILE), Vector2(65.5 * TILE, 19.2 * TILE)
		]},
		# 6. 2F 地下黑诊所（tier=3）：3 只（1 持盾 + 2 刀手，适中血量）
		{"tier": 3, "count": 3, "guaranteed_heavy": 1, "guaranteed_sniper": 0, "anchors": [
			Vector2(49.5 * TILE, 21.2 * TILE), Vector2(43.5 * TILE, 21.2 * TILE),
			Vector2(36.0 * TILE, 21.2 * TILE), Vector2(29.0 * TILE, 21.2 * TILE)
		]},
		# 7. 3F 曜石监控连廊（tier=4）：4 只混合小队（1 狙击 + 1 持盾 + 2 刀手）
		{"tier": 4, "count": 4, "guaranteed_heavy": 1, "guaranteed_sniper": 1, "anchors": [
			Vector2(35.0 * TILE, 15.2 * TILE), Vector2(46.0 * TILE, 15.2 * TILE),
			Vector2(54.5 * TILE, 15.2 * TILE), Vector2(64.0 * TILE, 15.2 * TILE), Vector2(71.5 * TILE, 15.2 * TILE)
		]},
		# 8. 东翼爬升竖井（tier=4）：2 只刀手（3F -> 4F 爬升截击）
		{"tier": 4, "count": 2, "guaranteed_heavy": 0, "guaranteed_sniper": 0, "anchors": [
			Vector2(80.5 * TILE, 15.2 * TILE), Vector2(84.5 * TILE, 11.2 * TILE), Vector2(80.5 * TILE, 9.2 * TILE)
		]},
		# 9. 3F-东 走私武装暗库（tier=4）：2 只（1 持盾 + 1 刀手）
		{"tier": 4, "count": 2, "guaranteed_heavy": 1, "guaranteed_sniper": 0, "anchors": [
			Vector2(98.5 * TILE, 15.2 * TILE), Vector2(103.5 * TILE, 15.2 * TILE)
		]},
		# 10. 4F 高压封锁桥（tier=5）：2 只高阶混编（1 狙击 + 1 刀手）
		{"tier": 5, "count": 2, "guaranteed_heavy": 0, "guaranteed_sniper": 1, "anchors": [
			Vector2(93.0 * TILE, 9.2 * TILE), Vector2(104.5 * TILE, 9.2 * TILE), Vector2(109.5 * TILE, 9.2 * TILE)
		]},
		# 11. 4F 雨夜停机坪终战（tier=5 + gatekeeper）：3 只压轴守关精英（清完即解锁电梯）
		{"tier": 5, "count": 3, "guaranteed_heavy": 1, "guaranteed_sniper": 1, "gatekeeper": true, "anchors": [
			Vector2(117.5 * TILE, 9.2 * TILE), Vector2(120.0 * TILE, 7.2 * TILE),
			Vector2(126.5 * TILE, 9.2 * TILE), Vector2(127.0 * TILE, 7.2 * TILE)
		]},
	]

	var configs: Array = []
	for pool in room_pools:
		var anchors: Array = pool["anchors"].duplicate()
		anchors.shuffle()
		var n = min(int(pool["count"]), anchors.size())
		var roles: Array = []
		for _s in range(int(pool["guaranteed_sniper"])):
			if roles.size() < n:
				roles.append("sniper")
		for _h in range(int(pool["guaranteed_heavy"])):
			if roles.size() < n:
				roles.append("heavy")
		while roles.size() < n:
			roles.append("rusher")
		roles.shuffle()
		var is_gk = bool(pool.get("gatekeeper", false))
		var tier_val: int = int(pool.get("tier", 4))
		for i in range(n):
			var pos: Vector2 = anchors[i] + Vector2(randf_range(-10.0, 10.0), 0.0)
			var role = roles[i]
			configs.append({"pos": pos, "heavy": (role == "heavy"), "ranged": (role == "sniper"), "gatekeeper": is_gk, "tier": tier_val})

	_total_enemies = configs.size()
	_gatekeepers.clear()
	_gatekeepers_max_hp = 0
	_gatekeepers_engaged = false
	for c in configs:
		var d = CharacterBody2D.new()
		d.set_script(DummyScript)
		d.position = c["pos"]
		d.is_heavy = c["heavy"]
		d.is_ranged = c["ranged"]
		d.floor_tier = int(c.get("tier", 4))
		d.is_gatekeeper = bool(c.get("gatekeeper", false))
		d.auto_respawn = false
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

		if bool(c.get("gatekeeper", false)):
			d.add_to_group("exit_gatekeepers")
			_gatekeepers.append(d)

		add_child(d)

func _setup_level_parallax() -> void:
	# 远景 0.16x 蓝雾高塔群 + 对岸半尺寸货运电梯尺度参照（透过竖井、天桥、楼顶与走廊观察窗可见）
	var far_p = Parallax2D.new()
	far_p.scroll_scale = Vector2(0.16, 0.12)
	far_p.z_index = -8
	var far_c = Node2D.new()
	far_c.draw.connect(func():
		far_c.draw_rect(Rect2(-300, -300, 4600, 1800), Color(0.032, 0.048, 0.082, 1.0))
		for i in range(22):
			var tx = -120.0 + float(i) * 190.0
			var th = 620.0 + float((i * 73) % 340)
			var ty = 980.0 - th
			far_c.draw_rect(Rect2(tx, ty, 88.0 + float((i * 29) % 46), th), Color(0.048, 0.070, 0.118, 0.90))
			if i % 3 == 1:
				# 对岸远景缩小版货运电梯门（近大远小参照尺）
				var er = Rect2(tx + 32.0, ty + 140.0, 22.0, 36.0)
				far_c.draw_line(Vector2(er.get_center().x - 4, ty), Vector2(er.get_center().x - 4, ty + th), Color(0.16, 0.28, 0.40, 0.40), 1.0)
				far_c.draw_line(Vector2(er.get_center().x + 4, ty), Vector2(er.get_center().x + 4, ty + th), Color(0.16, 0.28, 0.40, 0.40), 1.0)
				far_c.draw_rect(er, Color(0.06, 0.11, 0.17, 0.92))
				far_c.draw_rect(er, Color(0.22, 0.62, 0.72, 0.45), false, 1.0)
	)
	far_p.add_child(far_c)
	add_child(far_p)
	far_c.queue_redraw()

	# 中景 0.42x 巨型跨楼层管道与钢架
	var mid_p = Parallax2D.new()
	mid_p.scroll_scale = Vector2(0.42, 0.28)
	mid_p.z_index = -5
	var mid_c = Node2D.new()
	mid_c.draw.connect(func():
		for gx in range(0, 3900, 260):
			mid_c.draw_rect(Rect2(gx, -100, 16, 1300), Color(0.038, 0.048, 0.072, 0.88))
			mid_c.draw_line(Vector2(gx + 16, 120), Vector2(gx + 260, 480), Color(0.07, 0.10, 0.15, 0.55), 3.0)
	)
	mid_p.add_child(mid_c)
	add_child(mid_p)
	mid_c.queue_redraw()

	# 前景 1.15x 稀疏掠过电缆与钢梁剪影（z_index=14 位于迷雾层之下，绝不挡战斗与交互）
	var fg_p = Parallax2D.new()
	fg_p.scroll_scale = Vector2(1.15, 1.04)
	fg_p.z_index = 14
	var fg_c = Node2D.new()
	fg_c.draw.connect(func():
		for cx in range(280, 4200, 460):
			fg_c.draw_rect(Rect2(cx, 40, 10, 1020), Color(0.010, 0.013, 0.022, 0.52))
			var cpts = PackedVector2Array()
			for s in range(7):
				var t = float(s) / 6.0
				cpts.append(Vector2(cx + 90.0 + sin(t * PI) * 18.0, 140.0 + t * 180.0))
			fg_c.draw_polyline(cpts, Color(0.012, 0.016, 0.026, 0.60), 2.2, true)
	)
	fg_p.add_child(fg_c)
	add_child(fg_p)
	fg_c.queue_redraw()

func _setup_static_building_layer() -> void:
	_static_layer = Node2D.new()
	_static_layer.z_index = -2
	_static_layer.draw.connect(_draw_static_architecture)
	add_child(_static_layer)
	_static_layer.queue_redraw()

func _draw_static_architecture() -> void:
	var font = ThemeDB.fallback_font
	# 1. 绘制雕空房间背景 + 拱门剪影 + 暖黄/冷青局部光源池（《死亡细胞》地牢质感）
	for r in _rooms:
		var rect: Rect2 = r["rect"]
		var col: Color = r["col"]
		var style: String = r["style"]
		var open_vista = style in ["rooftop", "skybridge", "atrium", "shaft"]
		var bg_fill = Color(col.r, col.g, col.b, 0.22 if open_vista else 0.78)
		_static_layer.draw_rect(rect, bg_fill)

		# 暗色石砖横向层纹 + 顶部暗影
		_static_layer.draw_rect(Rect2(rect.position, Vector2(rect.size.x, min(26.0, rect.size.y * 0.25))), Color(0.01, 0.015, 0.025, 0.48))
		var by = rect.position.y + 28.0
		while by < rect.end.y - 8.0:
			_static_layer.draw_line(Vector2(rect.position.x, by), Vector2(rect.end.x, by), Color(1.0, 1.0, 1.0, 0.03), 1.0)
			by += 28.0

		if style == "rooftop":
			var towers = [
				Rect2(rect.position.x + 30, rect.position.y + 15, 64, rect.size.y - 15),
				Rect2(rect.position.x + 140, rect.position.y + 4, 88, rect.size.y - 4),
				Rect2(rect.position.x + 280, rect.position.y + 22, 74, rect.size.y - 22),
				Rect2(rect.position.x + 410, rect.position.y + 8, 96, rect.size.y - 8),
			]
			for tw in towers:
				_static_layer.draw_rect(tw, Color(0.02, 0.03, 0.07, 0.92))
				_static_layer.draw_rect(Rect2(tw.position.x + 8, tw.position.y + 12, tw.size.x - 16, 3), Color(0.25, 0.88, 1.0, 0.42))
		else:
			# 拱形铁栅栏背景门洞 + 交替暖黄壁灯 / 冷青火把柔光晕
			var ax = rect.position.x + 68.0
			var l_idx = 0
			while ax < rect.end.x - 56.0:
				# 背景拱门剪影（紧贴地板）
				var arch_h = min(64.0, rect.size.y - 24.0)
				_static_layer.draw_rect(Rect2(ax - 22.0, rect.end.y - arch_h, 44.0, arch_h), Color(0.02, 0.03, 0.05, 0.46))
				for bar_i in range(-1, 2):
					_static_layer.draw_line(
						Vector2(ax + float(bar_i) * 10.0, rect.end.y - arch_h + 6.0),
						Vector2(ax + float(bar_i) * 10.0, rect.end.y),
						Color(0.18, 0.25, 0.34, 0.30), 1.2
					)
				# 局部光源（暖黄灯 / 冷青火把交替）
				var lx = ax + 56.0
				if lx < rect.end.x - 36.0:
					var ly = rect.end.y - min(54.0, rect.size.y * 0.5)
					var lcol = Color(1.0, 0.62, 0.18) if (l_idx % 2 == 0) else Color(0.18, 0.94, 0.88)
					_static_layer.draw_circle(Vector2(lx, ly), 48.0, Color(lcol.r, lcol.g, lcol.b, 0.045))
					_static_layer.draw_circle(Vector2(lx, ly), 24.0, Color(lcol.r, lcol.g, lcol.b, 0.10))
					_static_layer.draw_rect(Rect2(lx - 2.0, ly - 2.0, 4.0, 4.0), Color(lcol.r, lcol.g, lcol.b, 0.92))
				ax += 150.0
				l_idx += 1

		if font:
			SpineUITheme.draw_world_label(_static_layer, font, rect.position + Vector2(10, 16), r["name"], 8, Color(0.75, 0.88, 1.0, 0.38), false)

	# 2. 绘制厚重暗色砖石实墙体（深暗厚重基岩 + 顶面块状石砖接缝）
	for w in _solid_walls:
		_static_layer.draw_rect(w, Color(0.018, 0.022, 0.036))
		_static_layer.draw_rect(w, Color(0.14, 0.20, 0.30, 0.72), false, 1.2)
		if w.size.x >= 28.0:
			var edge_col = Color(0.25, 0.82, 0.95, 0.55) if w.position.y < 16.0 * TILE else Color(0.78, 0.28, 0.40, 0.48)
			_static_layer.draw_rect(Rect2(w.position, Vector2(w.size.x, 2.0)), edge_col)
			var bx = w.position.x + 28.0
			while bx < w.end.x - 8.0:
				_static_layer.draw_line(Vector2(bx, w.position.y + 2.0), Vector2(bx, w.position.y + min(w.size.y, 12.0)), Color(0.10, 0.15, 0.23, 0.65), 1.0)
				bx += 28.0

	# 3. 绘制单向穿透青色铁网平台
	for g in _oneway_grates:
		_static_layer.draw_rect(Rect2(g.position, Vector2(g.size.x, 3.0)), Color(0.35, 0.95, 0.92, 0.92))
		_static_layer.draw_rect(Rect2(g.position + Vector2(0, 6.0), Vector2(g.size.x, 1.5)), Color(0.25, 0.65, 0.72, 0.55))
		var sx = g.position.x + 8.0
		while sx < g.end.x - 4.0:
			_static_layer.draw_line(Vector2(sx, g.position.y + 2.0), Vector2(sx, g.position.y + 7.0), Color(0.3, 0.8, 0.85, 0.55), 1.0)
			sx += 12.0

func _draw() -> void:
	var font = ThemeDB.fallback_font
	var ms = Time.get_ticks_msec()
	for r in _rooms:
		var rect: Rect2 = r["rect"]
		var style: String = r["style"]
		if style == "rooftop" and r["revealed"]:
			var rain_offset = fmod(ms * 0.35, 180.0)
			for i in range(24):
				var rx = rect.position.x + fmod(float(i) * 39.0 + rain_offset * 0.2, rect.size.x)
				var ry = rect.position.y + fmod(float(i) * 23.0 + rain_offset, rect.size.y)
				draw_line(Vector2(rx, ry), Vector2(rx - 4.0, ry + 12.0), Color(0.55, 0.85, 1.0, 0.28), 1.0)
		elif style == "ward" and player.global_position.x < 12.0 * TILE:
			var alarm = 0.14 + 0.16 * (0.5 + 0.5 * sin(ms * 0.008))
			draw_rect(Rect2(rect.position.x + 74, rect.position.y + 2, 52, 4), Color(1.0, 0.18, 0.22, alarm * 2.5))
			draw_rect(Rect2(rect.position.x + 52, rect.position.y + 6, 96, rect.size.y - 6), Color(1.0, 0.15, 0.2, alarm * 0.40))

	var pulse = 0.5 + 0.5 * sin(ms * 0.006)
	var gate_rect = Rect2(_exit_pos - _exit_size * 0.5, _exit_size)
	var gk_left = _count_alive_gatekeepers()
	if gk_left > 0:
		draw_rect(gate_rect, Color(0.20, 0.06, 0.08, 0.92))
		draw_rect(gate_rect, Color(1.0, 0.22, 0.32, 0.65 + pulse * 0.35), false, 2.5)
		if font:
			SpineUITheme.draw_world_label(self, font, _exit_pos + Vector2(0, -44), "货运梯封锁 [余 %d 守卫]" % gk_left, 9, Color(1.0, 0.32, 0.40), true)
	else:
		draw_rect(gate_rect, Color(0.06, 0.22, 0.18, 0.92))
		draw_rect(gate_rect, Color(0.22, 0.94, 0.62, 0.65 + pulse * 0.35), false, 2.5)
		if font:
			SpineUITheme.draw_world_label(self, font, _exit_pos + Vector2(0, -44), "升层货运梯 [E]", 9, Color(0.22, 0.94, 0.62), true)
