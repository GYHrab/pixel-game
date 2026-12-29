extends Node2D

const DummyScript = preload("res://entities/TestDummy.gd")
const HealthScript = preload("res://components/HealthComponent.gd")
const DoorScript = preload("res://entities/BreakableDoor.gd")
const RopeScript = preload("res://entities/ClimbableRope.gd")
const BarrelScript = preload("res://entities/ExplosiveBarrel.gd")
const PropScript = preload("res://entities/ThrowableProp.gd")
const LaserScript = preload("res://entities/LaserGate.gd")
const HazardScript = preload("res://entities/HazardPool.gd")
const ChestScript = preload("res://entities/EquipChest.gd")

@onready var player: CharacterBody2D = $Player
@onready var status_label: Label = $HUD/StatusLabel
@onready var banner_label: Label = $HUD/BannerLabel
@onready var prompt_label: Label = $HUD/PromptLabel
@onready var dev_panel: DevPanel = $HUD/DevPanel
@onready var loadout_ui: LoadoutUI = $HUD/LoadoutUI

var _tech_text: String = ""
var _tech_timer: float = 0.0
var _banner_timer: float = 2.8

var _elapsed: float = 0.0
var _total_enemies: int = 0
var _kills: int = 0
var _is_dead: bool = false
var _is_cleared: bool = false

# 建筑剖面渲染数据（让整栋 4 层+地下室大楼的房间、墙体、镂空铁网一眼清晰！）
var _rooms: Array = []          # [{rect: Rect2, col: Color, name: String, revealed: bool, fog: float}]
var _solid_walls: Array = []    # [Rect2]
var _oneway_grates: Array = []  # [Rect2]
var _fog_layer: Node2D = null   # 高层级房间战争迷雾遮罩（盖住未进入房间里的怪与道具）

# 4F 终点逃生电梯（底边紧贴 y=-380 地板）
var _exit_pos: Vector2 = Vector2(3150, -416)
var _exit_size: Vector2 = Vector2(46, 72)

# 3.3 激活的 4 个实体插件补给箱点位（开局附近放 1 个，方便立刻上手体验构筑！）
var _chest_spawns: Array[Vector2] = [
	Vector2(290, 332),    # 1F 病房出口旁（出门即可装第 1 件，触发 000 号台词！）
	Vector2(780, 532),    # B1 地下毒液密室
	Vector2(420, 112),    # 2F 激光手术室深处
	Vector2(750, -148),   # 3F 监控连环廊尽头
]
var _active_chest: Node2D = null

func _ready() -> void:
	player.sandbox_auto_heal = false
	_build_cross_section_building()
	_spawn_interactive_props()
	_spawn_tactical_enemies()
	_setup_room_fog_layer()
	dev_panel.setup(player.movement, player.combat, player.parry, player.innate_skill)
	loadout_ui.setup(player.loadout)
	loadout_ui.item_chosen.connect(_on_chest_item_chosen)
	player.tech_triggered.connect(_on_tech_triggered)
	player.player_died.connect(_on_player_died)

	banner_label.text = "[警告：B-000 镇静剂输液中断]  //  赤巢隔离病区（W抓钢索 / E捡投掷瓶 / 砍红罐引爆）"
	banner_label.modulate = Color(1.0, 0.28, 0.35, 1.0)
	banner_label.visible = true
	prompt_label.visible = false
	queue_redraw()

func _on_tech_triggered(tech_name: String) -> void:
	_tech_text = tech_name
	_tech_timer = 1.2

func _on_player_died() -> void:
	_is_dead = true
	banner_label.text = "[生命体征中断]  已击杀 %d/%d   用时 %.1fs\n按 [R] 从 B-000 隔离病房重开   |   [F2] 切练功沙盒" % [_kills, _total_enemies, _elapsed]
	banner_label.modulate = Color(1.0, 0.25, 0.35, 1.0)
	banner_label.visible = true

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("restart"):
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()
		return
	if Input.is_action_just_pressed("switch_scene"):
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file("res://scenes/Sandbox.tscn")
		return

	if not _is_dead and not _is_cleared:
		_elapsed += delta
		if _banner_timer > 0.0:
			_banner_timer -= delta
			if _banner_timer <= 0.0:
				banner_label.visible = false

	if _tech_timer > 0.0:
		_tech_timer = max(0.0, _tech_timer - delta)
		if _tech_timer <= 0.0:
			_tech_text = ""

	var alive_enemies = get_tree().get_nodes_in_group("enemies").size()
	_kills = _total_enemies - alive_enemies
	_update_room_fog(delta)

	var near_exit = not _is_dead and not _is_cleared and player.global_position.distance_to(_exit_pos) <= 58.0
	var near_chest = _find_nearby_chest()
	if near_exit:
		prompt_label.visible = true
		prompt_label.text = "[E] 启动逃生电梯 — 前往安全屋「老扳手」"
		if Input.is_action_just_pressed("interact"):
			_trigger_stage_clear()
	elif near_chest != null and not loadout_ui.is_modal_open():
		prompt_label.visible = true
		prompt_label.text = "[E] 开启皮下插件箱（3 选 1 装入脊柱槽位）"
		if Input.is_action_just_pressed("interact"):
			_active_chest = near_chest
			var choices = EquipmentDB.roll_choices(player.loadout.get_equipped_ids(), 3)
			loadout_ui.open_draft(choices)
	else:
		prompt_label.visible = false

	var combo_txt = "满蓄反击!" if player.combat.is_counter_ready() else ("第3段!" if player.combat.is_heavy_ready() else "%d/2" % player.combat.hit_combo_count)
	var dash_txt = "就绪" if player.movement.get_dash_cd() <= 0.0 else "%.1fs" % player.movement.get_dash_cd()
	var i_txt = "就绪" if player.innate_skill.is_ready() else "%.1fs" % player.innate_skill.get_cd_remaining()
	var slot_txt = "%d/6(赛%d血%d)" % [player.loadout.get_filled_count(), player.loadout.cyber_count, player.loadout.flesh_count]
	var shield_txt = " 盾:%d" % player.loadout.shield_charges if player.loadout.shield_charges > 0 else ""
	var hold_txt = " 手持:[%s]" % player.held_prop.prop_label if is_instance_valid(player.held_prop) else ""
	var tech_part = ("   ★ " + _tech_text) if _tech_text != "" else ""
	var room_name = _get_current_room_name(player.global_position)

	status_label.text = "[000号·%s] HP:%d/%d%s 槽:%s 杀:%d/%d 冲:%s I斩:%s 连:%s%s%s\n[Tab]六槽 [F1]调参 [F2]沙盒 [R]重开 | E开箱/捡丢  S穿网  Shift+S瞬身慢放  W抓绳  点/长按J斩蓄" % [
		room_name, player.health.hp, player.health.max_hp, shield_txt, slot_txt, _kills, _total_enemies, dash_txt, i_txt, combo_txt, hold_txt, tech_part
	]
	queue_redraw()

func _find_nearby_chest() -> Node2D:
	if _is_dead or _is_cleared:
		return null
	for ch in get_tree().get_nodes_in_group("chests"):
		if is_instance_valid(ch) and ch.has_method("can_open") and ch.can_open(player.global_position):
			return ch
	return null

func _on_chest_item_chosen(item_id: String, replace_slot: int) -> void:
	if player.loadout.equip_item(item_id, replace_slot):
		if is_instance_valid(_active_chest) and _active_chest.has_method("mark_opened"):
			_active_chest.mark_opened()
		var d = EquipmentDB.get_item(item_id)
		if not d.is_empty():
			_on_tech_triggered("已插装 [%s]!" % d["name"])
	_active_chest = null

func _trigger_stage_clear() -> void:
	_is_cleared = true
	player.movement.set_locked(true)
	player.velocity = Vector2.ZERO
	prompt_label.visible = false
	var clear_rank = "全清屠戮" if _kills >= _total_enemies else ("高烈度突破" if _kills >= int(_total_enemies * 0.6) else "极速突围")
	banner_label.text = "[已脱离赤巢隔离大楼 — %s]  用时 %.2fs  击杀 %d/%d  剩余HP %d/%d\n按 [R] 刷新速通纪录   |   [F2] 切练功沙盒" % [
		clear_rank, _elapsed, _kills, _total_enemies, player.health.hp, player.health.max_hp
	]
	banner_label.modulate = Color(0.25, 1.0, 0.85, 1.0)
	banner_label.visible = true
	JuiceManager.spawn_shockwave(self, _exit_pos, 80.0, 6.0, Color(0.25, 1.0, 0.85), 0.35)
	JuiceManager.play_parry_sfx(true)

func _get_current_room_name(p: Vector2) -> String:
	for r in _rooms:
		if r["rect"].has_point(p):
			return r["name"]
	return "隔离大楼通道"

func _build_cross_section_building() -> void:
	# 1. 定义 8 个风格、配色、节奏迥异的连通区域（4F 走出大楼成为开阔雨夜霓虹天台！）
	_rooms = [
		{"rect": Rect2(0, 140, 380, 200),    "col": Color(0.08, 0.11, 0.12), "style": "ward",     "name": "1F B-000隔离病房",   "revealed": true,  "fog": 0.0},
		{"rect": Rect2(380, 140, 860, 200),  "col": Color(0.11, 0.08, 0.10), "style": "corridor", "name": "1F 血腥窄长廊",      "revealed": false, "fog": 0.88},
		{"rect": Rect2(700, 360, 840, 180),  "col": Color(0.06, 0.10, 0.08), "style": "acid",     "name": "B1 毒液废料坑",      "revealed": false, "fog": 0.90},
		{"rect": Rect2(1240, -120, 920, 460),"col": Color(0.07, 0.09, 0.14), "style": "atrium",   "name": "1F-2F 巨型钢索中庭", "revealed": false, "fog": 0.88},
		{"rect": Rect2(340, -120, 900, 240), "col": Color(0.10, 0.07, 0.13), "style": "laser",    "name": "2F 激光封锁手术室",  "revealed": false, "fog": 0.88},
		{"rect": Rect2(2160, -620, 360, 960),"col": Color(0.06, 0.07, 0.10), "style": "shaft",    "name": "东翼纯蹬墙竖井",     "revealed": false, "fog": 0.88},
		{"rect": Rect2(680, -360, 1480, 220),"col": Color(0.08, 0.10, 0.15), "style": "security", "name": "3F 暗影连环破门廊",  "revealed": false, "fog": 0.88},
		{"rect": Rect2(2520, -620, 740, 240),"col": Color(0.04, 0.06, 0.12), "style": "rooftop",  "name": "4F 雨夜赛博停机坪",  "revealed": false, "fog": 0.85},
	]

	# =========================================================================
	# 2. 实心建筑楼板与承重隔墙（Layer 1：严格围合每个房间，门洞高 76px）
	# =========================================================================
	_solid_walls = [
		# --- 外围巨型承重墙 ---
		Rect2(-60, 120, 60, 240),       # 1F 病房左墙
		Rect2(-60, 120, 400, 20),       # 1F 病房顶板
		Rect2(320, -140, 20, 280),      # 2F 西翼左墙
		Rect2(320, -140, 360, 20),      # 2F 西翼顶板（左侧留 440..560 为单向穿层口？不，留 680 以上连通 3F）
		Rect2(660, -380, 20, 260),      # 3F 监控廊左墙
		Rect2(660, -380, 1500, 20),     # 3F 顶板（至东楼梯井左壁）
		Rect2(2140, -640, 20, 280),     # 东楼梯井 4F 左壁
		Rect2(2140, -640, 1180, 20),    # 4F 顶层总天花板
		Rect2(3260, -640, 60, 280),     # 4F 逃生电梯右壁
		Rect2(2520, -380, 800, 20),     # 4F 电梯厅主地板 (y=-380)
		Rect2(2520, -360, 24, 720),     # 东楼梯井 1F~3F 右封墙

		# --- B1 地下密室封壳 (x: 700..1540, y: 360..540) ---
		Rect2(680, 340, 20, 220),       # B1 左墙
		Rect2(680, 540, 880, 24),       # B1 地板 (y=540)
		Rect2(1540, 340, 20, 224),      # B1 右墙

		# --- 1F 主地板 (y=340，厚 20px；在 x:940..1080 与 x:1340..1460 留出两个单向铁网下穿口进出 B1！) ---
		Rect2(-60, 340, 1000, 20),      # 病房+走廊前段地板 (x: -60..940)
		Rect2(1080, 340, 260, 20),      # 走廊末段地板 (x: 1080..1340)
		Rect2(1460, 340, 1084, 20),     # 中央大厅+东楼梯井底层地板 (x: 1460..2544)

		# --- 1F/2F 之间的实心楼板 (y=120..140) ---
		Rect2(340, 120, 900, 20),       # 1F 走廊天花板 / 2F 西翼地板 (在中央大厅 x:1240..2160 彻底挑空!)

		# --- 2F/3F 之间的实心楼板 (y=-140..-120；在 x:720..840 留出单向穿层井连通 2F 西翼与 3F 西翼!) ---
		Rect2(840, -140, 1320, 20),     # 2F 顶板 / 3F 地板 (x: 840..2160)

		# --- 房间之间的隔墙（底部严丝合缝留出 76px 高门洞装可破门！） ---
		# 门 #1 (x=380, 1F y=340 -> 门洞 y=264..340, 上墙 y=140..264)
		Rect2(370, 140, 20, 124),
		# 门 #2 (x=800, 1F y=340 -> 门洞 y=264..340, 上墙 y=140..264)
		Rect2(790, 140, 20, 124),
		# 1F 走廊 -> 中央大厅隔墙 (x=1240, 底层留 90px 大拱门通道 y=250..340，2F 留 76px 门洞装门 #3!)
		Rect2(1230, 140, 20, 110),      # 1F 拱门上墙
		Rect2(1230, -120, 20, 164),     # 2F 门 #3 上墙 (y=-120..44, 门洞 y=44..120)
		# 中央大厅 -> 东翼楼梯间隔墙 (x=2160)
		Rect2(2150, 140, 20, 110),      # 1F 通道上墙 (底层留 90px 通道 y=250..340)
		Rect2(2150, -120, 20, 164),     # 2F 门 #4 上墙 (门洞 y=44..120)
		Rect2(2150, -360, 20, 144),     # 3F 监控廊右出口上墙 (留 76px 门洞 y=-216..-140 装门 #5!)
		# 3F 连环破门隔墙：门 #6 (x=1660) & 门 #7 (x=1160)
		Rect2(1650, -360, 20, 144),
		Rect2(1150, -360, 20, 144),
		# 东楼梯井 -> 4F 逃生电梯厅隔墙 (x=2520，留 76px 门洞 y=-456..-380 装门 #8!)
		Rect2(2510, -620, 20, 164),
	]

	for b in _solid_walls:
		_add_solid_collider(b)

	# =========================================================================
	# 3. 单向穿透钢架平台（垂直间距严控在 52~56px，单跳即可丝滑连上，二段跳可直接跨两层！）
	# =========================================================================
	_oneway_grates = [
		# 1F(340) <-> B1(540) 两个可下穿/单跳爬出的铁网井（每级差 ~50px）
		Rect2(940, 340, 140, 8),        # 1F 走廊下穿口
		Rect2(1340, 340, 120, 8),       # 大厅下穿口
		Rect2(945, 392, 130, 8),        # B1 西井第 3 级
		Rect2(945, 442, 130, 8),        # B1 西井第 2 级
		Rect2(945, 490, 130, 8),        # B1 西井第 1 级
		Rect2(1340, 392, 120, 8),       # B1 东井第 3 级
		Rect2(1340, 442, 120, 8),       # B1 东井第 2 级
		Rect2(1340, 490, 120, 8),       # B1 东井第 1 级

		# 1F 医疗走廊观察架 (距 340 仅 56px，单跳直上)
		Rect2(490, 284, 210, 8),

		# 1F-2F 中央复式大厅（每级差 55px：340 -> 285 -> 230 -> 175 -> 120 -> 65 -> 10）
		Rect2(1300, 285, 220, 8),
		Rect2(1620, 285, 220, 8),
		Rect2(1920, 285, 190, 8),
		Rect2(1460, 230, 200, 8),
		Rect2(1780, 230, 200, 8),
		Rect2(1300, 175, 220, 8),
		Rect2(1620, 175, 220, 8),
		Rect2(1920, 175, 190, 8),
		Rect2(1260, 120, 280, 8),       # 2F 左侧桥接钢架（平通门 #3）
		Rect2(1640, 120, 200, 8),       # 2F 中央钢架
		Rect2(1920, 120, 230, 8),       # 2F 右侧桥接钢架（平通门 #4）
		Rect2(1420, 65, 220, 8),
		Rect2(1760, 65, 220, 8),
		Rect2(1520, 10, 360, 8),        # 大厅顶层狙击长架

		# 2F 西翼手术夹层(120) + 西翼穿层井通往 3F(-140)（每级差 ~52px）
		Rect2(460, 65, 220, 8),
		Rect2(880, 65, 240, 8),
		Rect2(700, 66, 130, 8),
		Rect2(700, 14, 130, 8),
		Rect2(700, -38, 130, 8),
		Rect2(700, -90, 130, 8),
		Rect2(700, -140, 140, 8),       # 2F <-> 3F 西翼连通口！

		# 东翼垂直楼梯间（340 一路单跳丝滑爬到 -380，每级严控 55px！）
		Rect2(2200, 285, 135, 8),
		Rect2(2355, 230, 135, 8),
		Rect2(2200, 175, 135, 8),
		Rect2(2355, 120, 135, 8),       # 2F 门 #4 出口平齐
		Rect2(2200, 65, 135, 8),
		Rect2(2355, 10, 135, 8),
		Rect2(2200, -45, 135, 8),
		Rect2(2355, -95, 135, 8),
		Rect2(2200, -140, 145, 8),      # 3F 门 #5 出口平齐
		Rect2(2355, -195, 135, 8),
		Rect2(2200, -250, 135, 8),
		Rect2(2355, -305, 135, 8),
		Rect2(2200, -345, 135, 8),
		Rect2(2355, -380, 155, 8),      # 4F 门 #8 前平台

		# 3F 连环破门监控廊室内钢架 (距 -140 仅 56px)
		Rect2(1760, -196, 220, 8),
		Rect2(1290, -196, 220, 8),
		Rect2(870, -196, 190, 8),

		# 4F 顶层逃生电梯厅双层钢架 (距 -380 仅 56px)
		Rect2(2620, -436, 190, 8),
		Rect2(2890, -436, 190, 8),
		Rect2(2755, -492, 190, 8),
	]

	for g in _oneway_grates:
		_add_oneway_collider(g)

	# =========================================================================
	# 4. 8 扇可踹爆工业门（冲刺/挥刀/瞬移斩踹爆 -> 门板砸晕门后敌人！）
	# =========================================================================
	var doors = [
		Vector2(380, 302),    # 门 #1：病房出口（门后立刻站着 1 只守卫给你踹晕！）
		Vector2(800, 302),    # 门 #2：1F 走廊中段
		Vector2(1240, 82),    # 门 #3：中央大厅 -> 2F 西翼
		Vector2(2160, 82),    # 门 #4：中央大厅 -> 东楼梯间
		Vector2(2160, -178),  # 门 #5：东楼梯间 -> 3F 监控廊
		Vector2(1660, -178),  # 门 #6：3F 连环破门室 2
		Vector2(1160, -178),  # 门 #7：3F 连环破门室 3
		Vector2(2520, -418),  # 门 #8：4F 最终逃生大厅入口！
	]
	for dpos in doors:
		var door = StaticBody2D.new()
		door.set_script(DoorScript)
		door.position = dpos
		add_child(door)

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
	body.collision_layer = 8  # Layer 4 (bit 8)：专用于单向穿透平台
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
	# 1. 垂吊工业钢索（W 抓取上下滑爬，空格甩跳刷新空中冲刺！）
	var ropes = [
		{"pos": Vector2(1570, -110), "len": 410.0},  # 中央大厅左长索
		{"pos": Vector2(1890, -110), "len": 410.0},  # 中央大厅右长索
		{"pos": Vector2(765, -135),  "len": 230.0},  # 西翼穿层井速爬索
		{"pos": Vector2(2265, -370), "len": 670.0},  # 东翼楼梯间贯穿高速钢索！
		{"pos": Vector2(2435, -605), "len": 420.0},  # 东翼高层钢索
		{"pos": Vector2(1010, 345),  "len": 175.0},  # 1F -> B1 密室垂降索
	]
	for rc in ropes:
		var r = Node2D.new()
		r.set_script(RopeScript)
		r.position = rc["pos"]
		r.rope_length = rc["len"]
		add_child(r)

	# 2. 医疗高爆氧气罐（挥刀/蓄力/瞬移斩/投掷瓶/反杀子弹均可引爆，支持链式爆破！）
	var barrels = [
		Vector2(640, 329),    # 1F 走廊怪堆
		Vector2(1060, 329),   # 1F 重装怪旁
		Vector2(1040, 529),   # B1 地下密室
		Vector2(1700, 329),   # 中央大厅底层
		Vector2(1690, -1),    # 中央大厅顶架
		Vector2(1460, -151),  # 3F 监控连环破门室 2
		Vector2(2920, -391),  # 4F 最终逃生防线！
	]
	for bp in barrels:
		var b = Node2D.new()
		b.set_script(BarrelScript)
		b.position = bp
		add_child(b)

	# 3. 《武士零》式可拾取投掷物（E 捡起 -> E 甩出砸晕敌人或远程引爆油桶）
	var props = [
		{"pos": Vector2(220, 333),  "label": "镇静剂瓶"},  # 出生病房门前，出门即可体验 E 拾取+破门甩瓶！
		{"pos": Vector2(540, 277),  "label": "手术刀"},
		{"pos": Vector2(1340, 333), "label": "玻璃瓶"},
		{"pos": Vector2(1520, 113), "label": "手术刀"},
		{"pos": Vector2(1060, 113), "label": "镇静剂瓶"},
		{"pos": Vector2(1980, -147),"label": "金属扳手"},
		{"pos": Vector2(2660, -387),"label": "高能电池"},
	]
	for pc in props:
		var pr = Node2D.new()
		pr.set_script(PropScript)
		pr.position = pc["pos"]
		pr.prop_label = pc["label"]
		add_child(pr)

	# 4. 2F 西翼高压激光封锁闸门（高台砍爆断电终端关闭，或直接 Shift+S 瞬身无敌穿激光触发慢放！）
	var laser1 = Node2D.new()
	laser1.set_script(LaserScript)
	laser1.position = Vector2(920, 72)
	laser1.gate_height = 96.0
	laser1.switch_offset = Vector2(90, -56)
	add_child(laser1)

	var laser2 = Node2D.new()
	laser2.set_script(LaserScript)
	laser2.position = Vector2(1890, -188)
	laser2.gate_height = 96.0
	laser2.switch_offset = Vector2(-50, -58)
	add_child(laser2)

	# 5. B1 地下毒液废料池（逼迫玩家靠钢索、铁网与空中下劈凌空决斗！）
	var acid1 = Node2D.new()
	acid1.set_script(HazardScript)
	acid1.position = Vector2(880, 524)
	acid1.pool_size = Vector2(410, 16)
	add_child(acid1)

	# 6. 3.3 实体皮下插件补给箱（按 E 开启 3 选 1 装入六槽！）
	for cp in _chest_spawns:
		var ch = Node2D.new()
		ch.set_script(ChestScript)
		ch.position = cp
		add_child(ch)

func _setup_room_fog_layer() -> void:
	_fog_layer = Node2D.new()
	_fog_layer.z_index = 20  # 盖在敌人与道具上方，未进入的房间笼罩暗影迷雾
	_fog_layer.draw.connect(_draw_room_fog)
	add_child(_fog_layer)

func _update_room_fog(delta: float) -> void:
	var p = player.global_position
	var dirty = false
	for r in _rooms:
		var rect: Rect2 = r["rect"]
		# 玩家踏入房间（略微扩边 16px，破门瞬间即开始点亮）
		var inside = rect.grow(16.0).has_point(p)
		if inside and not r["revealed"]:
			r["revealed"] = true
		# 当前房间 0.0 全亮；已探索但不在其中的房间微暗 0.42；未探索房间深暗 0.88
		var target_fog = 0.0 if inside else (0.42 if r["revealed"] else 0.88)
		if abs(r["fog"] - target_fog) > 0.005:
			r["fog"] = lerpf(r["fog"], target_fog, 7.5 * delta)
			dirty = true
	if dirty and is_instance_valid(_fog_layer):
		_fog_layer.queue_redraw()

func _draw_room_fog() -> void:
	for r in _rooms:
		var a: float = r["fog"]
		if a > 0.01:
			_fog_layer.draw_rect(r["rect"], Color(0.02, 0.025, 0.04, a))

func _spawn_tactical_enemies() -> void:
	# 70 只高密度战术编排敌人（门后伏兵 + 油桶怪堆 + 多层钢架交叉火力，全程停不下来！）
	var configs = [
		# --- 1F 走廊前段 (7 只，门 #1 踹开先砸晕 2 只！) ---
		{"pos": Vector2(420, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(455, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(530, 260), "heavy": false, "ranged": true},
		{"pos": Vector2(610, 260), "heavy": false, "ranged": false},
		{"pos": Vector2(615, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(665, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(735, 315), "heavy": false, "ranged": true},

		# --- 1F 走廊后段 (7 只，门 #2 后连环伏兵 + 红罐怪堆) ---
		{"pos": Vector2(845, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(885, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(960, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(1025, 315), "heavy": true, "ranged": false},
		{"pos": Vector2(1095, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(1145, 315), "heavy": false, "ranged": true},
		{"pos": Vector2(1195, 315), "heavy": false, "ranged": true},

		# --- B1 地下废料密室 (8 只，铁网空降混战 + 油桶炸团！) ---
		{"pos": Vector2(835, 515), "heavy": true, "ranged": false},
		{"pos": Vector2(910, 515), "heavy": false, "ranged": false},
		{"pos": Vector2(990, 515), "heavy": false, "ranged": false},
		{"pos": Vector2(1075, 515), "heavy": false, "ranged": false},
		{"pos": Vector2(1155, 515), "heavy": true, "ranged": false},
		{"pos": Vector2(1245, 515), "heavy": false, "ranged": true},
		{"pos": Vector2(1340, 515), "heavy": false, "ranged": false},
		{"pos": Vector2(1445, 515), "heavy": false, "ranged": true},

		# --- 1F-2F 中央复式大厅 (16 只，四层钢架超高密度立体大混战！) ---
		{"pos": Vector2(1480, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(1590, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(1670, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(1755, 315), "heavy": true, "ranged": false},
		{"pos": Vector2(1890, 315), "heavy": false, "ranged": false},
		{"pos": Vector2(2020, 315), "heavy": false, "ranged": true},
		{"pos": Vector2(1380, 260), "heavy": false, "ranged": false},
		{"pos": Vector2(1720, 260), "heavy": false, "ranged": true},
		{"pos": Vector2(2000, 260), "heavy": false, "ranged": false},
		{"pos": Vector2(1530, 206), "heavy": false, "ranged": true},
		{"pos": Vector2(1860, 206), "heavy": false, "ranged": false},
		{"pos": Vector2(1410, 152), "heavy": false, "ranged": true},
		{"pos": Vector2(1990, 152), "heavy": false, "ranged": true},
		{"pos": Vector2(1730, 95),  "heavy": true, "ranged": false},
		{"pos": Vector2(1610, -14), "heavy": false, "ranged": true},
		{"pos": Vector2(1780, -14), "heavy": true, "ranged": false},

		# --- 2F 西翼手术夹层 (8 只，门 #3 踹开清场！) ---
		{"pos": Vector2(1180, 95),  "heavy": false, "ranged": false},
		{"pos": Vector2(1135, 95),  "heavy": false, "ranged": false},
		{"pos": Vector2(980, 95),   "heavy": true, "ranged": false},
		{"pos": Vector2(960, 42),   "heavy": false, "ranged": true},
		{"pos": Vector2(1040, 42),  "heavy": false, "ranged": false},
		{"pos": Vector2(640, 95),   "heavy": true, "ranged": false},
		{"pos": Vector2(560, 95),   "heavy": false, "ranged": false},
		{"pos": Vector2(540, 42),   "heavy": false, "ranged": true},

		# --- 东翼垂直楼梯间 (5 只，攀爬拦截) ---
		{"pos": Vector2(2260, 260), "heavy": false, "ranged": false},
		{"pos": Vector2(2410, 96),  "heavy": false, "ranged": true},
		{"pos": Vector2(2260, -68), "heavy": false, "ranged": false},
		{"pos": Vector2(2260, -164),"heavy": false, "ranged": false},
		{"pos": Vector2(2410, -328),"heavy": false, "ranged": true},

		# --- 3F 监控连环破门廊 (11 只，3 间房连环破门爽杀！) ---
		{"pos": Vector2(2100, -165),"heavy": false, "ranged": false},
		{"pos": Vector2(2040, -165),"heavy": false, "ranged": false},
		{"pos": Vector2(1870, -220),"heavy": false, "ranged": true},
		{"pos": Vector2(1780, -165),"heavy": true, "ranged": false},
		{"pos": Vector2(1600, -165),"heavy": false, "ranged": false},
		{"pos": Vector2(1545, -165),"heavy": false, "ranged": false},
		{"pos": Vector2(1420, -165),"heavy": true, "ranged": false},
		{"pos": Vector2(1370, -220),"heavy": false, "ranged": true},
		{"pos": Vector2(1100, -165),"heavy": false, "ranged": false},
		{"pos": Vector2(1030, -165),"heavy": true, "ranged": false},
		{"pos": Vector2(940, -220), "heavy": false, "ranged": true},

		# --- 4F 顶层逃生电梯最终防线 (8 只精英群！) ---
		{"pos": Vector2(2575, -405),"heavy": false, "ranged": false},
		{"pos": Vector2(2625, -405),"heavy": false, "ranged": false},
		{"pos": Vector2(2700, -460),"heavy": false, "ranged": true},
		{"pos": Vector2(2770, -405),"heavy": true, "ranged": false},
		{"pos": Vector2(2840, -516),"heavy": false, "ranged": true},
		{"pos": Vector2(2880, -405),"heavy": false, "ranged": false},
		{"pos": Vector2(2960, -460),"heavy": false, "ranged": true},
		{"pos": Vector2(3025, -405),"heavy": true, "ranged": false},
	]
	_total_enemies = configs.size()
	for c in configs:
		var d = CharacterBody2D.new()
		d.set_script(DummyScript)
		d.position = c["pos"]
		d.is_heavy = c["heavy"]
		d.is_ranged = c["ranged"]
		d.auto_respawn = false
		d.collision_layer = 2
		d.collision_mask = 9  # Layer 1(实墙) + Layer 4(单向钢架)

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

func _draw() -> void:
	var font = ThemeDB.fallback_font

	# 1. 按区域主题差异化绘制每个房间内部（告别千篇一律的方块网格！）
	var ms = Time.get_ticks_msec()
	for r in _rooms:
		var rect: Rect2 = r["rect"]
		var col: Color = r["col"]
		var style: String = r["style"]
		draw_rect(rect, col)

		if style == "rooftop":
			# 4F 雨夜赛博天台：远景巨塔剪影 + 霓虹招牌 + 动态斜雨丝！
			var towers = [
				Rect2(rect.position.x + 40, rect.position.y + 40, 70, 200),
				Rect2(rect.position.x + 150, rect.position.y + 15, 95, 225),
				Rect2(rect.position.x + 310, rect.position.y + 55, 80, 185),
				Rect2(rect.position.x + 460, rect.position.y + 20, 110, 220),
				Rect2(rect.position.x + 610, rect.position.y + 45, 90, 195),
			]
			for tw in towers:
				draw_rect(tw, Color(0.02, 0.03, 0.07, 0.95))
				draw_rect(Rect2(tw.position.x + 10, tw.position.y + 14, tw.size.x - 20, 3), Color(0.25, 0.88, 1.0, 0.45))
				draw_rect(Rect2(tw.position.x + 14, tw.position.y + 38, tw.size.x - 28, 2), Color(1.0, 0.25, 0.65, 0.4))
			# 动态斜落像素雨丝
			var rain_offset = fmod(ms * 0.35, 240.0)
			for i in range(28):
				var rx = rect.position.x + fmod(float(i) * 43.0 + rain_offset * 0.2, rect.size.x)
				var ry = rect.position.y + fmod(float(i) * 29.0 + rain_offset, rect.size.y)
				draw_line(Vector2(rx, ry), Vector2(rx - 4.0, ry + 14.0), Color(0.55, 0.85, 1.0, 0.28), 1.0)
		elif style == "ward":
			# 1F 隔离病房：闪烁红警灯 + 破败病床/输液架剪影
			var alarm = 0.14 + 0.16 * (0.5 + 0.5 * sin(ms * 0.008))
			draw_rect(Rect2(rect.position.x + 150, rect.position.y + 2, 60, 4), Color(1.0, 0.18, 0.22, alarm * 2.5))
			draw_rect(Rect2(rect.position.x + 120, rect.position.y + 6, 120, rect.size.y - 6), Color(1.0, 0.15, 0.2, alarm * 0.45))
			# 病床与输液架背景剪影
			draw_rect(Rect2(rect.position.x + 42, rect.end.y - 22, 68, 8), Color(0.22, 0.26, 0.30, 0.7))
			draw_rect(Rect2(rect.position.x + 116, rect.end.y - 54, 3, 54), Color(0.32, 0.38, 0.42, 0.7))
		elif style == "acid":
			# B1 毒废池：垂直排污巨管 + 毒绿雾气
			var px = rect.position.x + 70.0
			while px < rect.end.x - 40.0:
				draw_rect(Rect2(px, rect.position.y, 18, rect.size.y), Color(0.04, 0.07, 0.05, 0.75))
				px += 160.0
			draw_rect(Rect2(rect.position.x, rect.end.y - 45, rect.size.x, 45), Color(0.2, 0.85, 0.25, 0.08))
		elif style == "atrium":
			# 中央巨型钢索中庭：大型斜撑钢结构桁架（极强工业空间感）
			var tx = rect.position.x
			while tx < rect.end.x - 140.0:
				draw_line(Vector2(tx, rect.position.y), Vector2(tx + 180.0, rect.end.y), Color(0.22, 0.30, 0.42, 0.18), 3.0)
				draw_line(Vector2(tx + 180.0, rect.position.y), Vector2(tx, rect.end.y), Color(0.22, 0.30, 0.42, 0.18), 3.0)
				tx += 230.0
		elif style == "laser":
			# 2F 激光手术室：紫红警示斜纹带
			draw_rect(Rect2(rect.position.x, rect.position.y + 42, rect.size.x, 12), Color(0.95, 0.2, 0.55, 0.12))
		elif style == "shaft":
			# 东翼竖井：电梯导轨竖纹
			draw_line(Vector2(rect.position.x + 90, rect.position.y), Vector2(rect.position.x + 90, rect.end.y), Color(0.3, 0.45, 0.55, 0.22), 2.0)
			draw_line(Vector2(rect.end.x - 90, rect.position.y), Vector2(rect.end.x - 90, rect.end.y), Color(0.3, 0.45, 0.55, 0.22), 2.0)
		else:
			# 走廊/监控廊：冷暖顶灯 + 竖向金属板缝
			var gx = rect.position.x + 80.0
			while gx < rect.end.x:
				draw_line(Vector2(gx, rect.position.y), Vector2(gx, rect.end.y), Color(1.0, 1.0, 1.0, 0.045), 1.0)
				gx += 80.0
			var lamp_col = Color(0.25, 0.85, 0.98, 0.28) if style == "security" else Color(0.95, 0.30, 0.42, 0.25)
			var lx = rect.position.x + 55.0
			while lx < rect.end.x - 55.0:
				draw_rect(Rect2(lx, rect.position.y + 2.0, 48.0, 3.0), lamp_col)
				lx += 160.0

		if font:
			draw_string(font, rect.position + Vector2(12, 22), r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.88, 1.0, 0.36))

	# 2. 绘制实心建筑墙体与楼板（深暗混凝土主体 + 清晰轮廓边，一眼区分实墙与房间）
	for w in _solid_walls:
		draw_rect(w, Color(0.035, 0.04, 0.055))
		draw_rect(w, Color(0.22, 0.27, 0.36, 0.85), false, 1.5)
		# 顶面霓虹防滑条（提示可站立面）
		if w.size.x >= 40.0 and w.size.y <= 30.0:
			var edge_col = Color(0.25, 0.82, 0.95, 0.65) if w.position.y < -120.0 else Color(0.85, 0.28, 0.40, 0.55)
			draw_rect(Rect2(w.position, Vector2(w.size.x, 2.0)), edge_col)

	# 3. 绘制单向穿透钢架平台（镂空铁网视觉，与厚实心楼板截然不同！）
	for g in _oneway_grates:
		draw_rect(Rect2(g.position, Vector2(g.size.x, 3.0)), Color(0.35, 0.95, 0.92, 0.9))
		draw_rect(Rect2(g.position + Vector2(0, 6.0), Vector2(g.size.x, 1.5)), Color(0.25, 0.65, 0.72, 0.55))
		var sx = g.position.x + 8.0
		while sx < g.end.x - 4.0:
			draw_line(Vector2(sx, g.position.y + 2.0), Vector2(sx, g.position.y + 7.0), Color(0.3, 0.8, 0.85, 0.55), 1.0)
			sx += 12.0

	# 4. 绘制终点逃生电梯门
	var pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
	var gate_rect = Rect2(_exit_pos - _exit_size * 0.5, _exit_size)
	draw_rect(gate_rect, Color(0.08, 0.22, 0.28, 0.92))
	draw_rect(gate_rect, Color(0.25, 0.98, 0.85, 0.65 + pulse * 0.35), false, 2.5)
	if font:
		draw_string(font, _exit_pos + Vector2(-28, -44), "逃生电梯 [E]", HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color(0.35, 1.0, 0.9))
