extends Node2D

# 《脊城》（SPINE CITY）— 安全屋「老扳手」大本营（结构 A 统一枢纽）
# 功能：
# 1) 触发老扳手按角色区分的原版开场白；
# 2) 专属【老扳手·神经改装台】自由插拔六槽赛博/血肉插件；
# 3) 右侧出击闸门进入统一主线第 1 关「赤巢底层·断尾封锁区」；
# 4) 左侧档案终端可切换角色，F2 随时进练功沙盒。

const ModStationScript = preload("res://entities/ModStation.gd")
const SkillTreeUIScript = preload("res://ui/SkillTreeUI.gd")
const PauseMenuUIScript = preload("res://ui/PauseMenuUI.gd")
const MoveListUIScript = preload("res://ui/MoveListUI.gd")
const OnboardingHUDScript = preload("res://ui/OnboardingHUD.gd")

@onready var player: CharacterBody2D = $Player
@onready var minimal_hud: MinimalHUD = $HUD/MinimalHUD
@onready var dev_panel: DevPanel = $HUD/DevPanel
@onready var loadout_ui: LoadoutUI = $HUD/LoadoutUI

var _terminal_pos: Vector2 = Vector2(48, 294)
var _npc_pos: Vector2 = Vector2(158, 294)
var _evo_pos: Vector2 = Vector2(288, 294)
var _station_pos: Vector2 = Vector2(428, 294)
var _deploy_pos: Vector2 = Vector2(582, 272)

const INTERACT_POINTS: Array[Dictionary] = [
	{"id": "term", "pos": Vector2(48, 294), "r": 32.0},
	{"id": "npc", "pos": Vector2(158, 294), "r": 32.0},
	{"id": "evo", "pos": Vector2(288, 294), "r": 34.0},
	{"id": "station", "pos": Vector2(428, 294), "r": 34.0},
	{"id": "deploy", "pos": Vector2(582, 272), "r": 38.0},
]

var _mod_station: Node2D = null
var _skill_tree_ui: SkillTreeUI = null
var _pause_menu: PauseMenuUI = null
var _move_list_ui: MoveListUI = null
var _onboarding_hud: OnboardingHUD = null

func _ready() -> void:
	Engine.time_scale = 1.0
	player.sandbox_auto_heal = true
	# 拓宽安全屋镜头左右行程，让跑动时四层视差（0.16远景深渊 / 0.42中景管道 / 1.0主层 / 1.16前景电缆）充分流动！
	player.camera.zoom = Vector2(1.32, 1.32)
	player.camera.limit_left = -20
	player.camera.limit_right = 660
	_setup_safehouse_parallax()
	_build_safehouse_geometry()

	RunState.apply_to_player(player)
	player.health.reset()

	dev_panel.setup(player.movement, player.combat, player.parry, player.innate_skill)
	loadout_ui.setup(player.loadout)
	_skill_tree_ui = SkillTreeUIScript.new()
	$HUD.add_child(_skill_tree_ui)
	_pause_menu = PauseMenuUIScript.new()
	_pause_menu.confirm_on_leave = false
	_pause_menu.scene_subtitle = "赤巢底层 · 安全屋「老扳手」"
	_pause_menu.can_open_callback = func() -> bool:
		return not loadout_ui.is_modal_open() and (_skill_tree_ui == null or not _skill_tree_ui.is_open()) and (_move_list_ui == null or not _move_list_ui.is_open())
	_pause_menu.on_before_leave = func() -> void:
		RunState.sync_from_player(player)
	$HUD.add_child(_pause_menu)
	_onboarding_hud = OnboardingHUDScript.new()
	_onboarding_hud.setup(player, "safehouse")
	$HUD.add_child(_onboarding_hud)
	_move_list_ui = MoveListUIScript.new()
	_move_list_ui.setup(player)
	_move_list_ui.can_open_callback = func() -> bool:
		return not loadout_ui.is_modal_open() and (_skill_tree_ui == null or not _skill_tree_ui.is_open()) and (_pause_menu == null or not _pause_menu.is_open())
	_move_list_ui.movelist_opened.connect(_onboarding_hud.mark_movelist_opened)
	$HUD.add_child(_move_list_ui)
	minimal_hud.setup(player)
	minimal_hud.set_zone_info("赤巢底层 · 安全屋「老扳手」", "安全区整备")

	player.tech_triggered.connect(func(txt: String): minimal_hud.show_toast(txt, Color(1.0, 0.88, 0.35), 2.4))

	# 首次抵达安全屋：自动触发老扳手剧本原版开场白；通关或阵亡回来则播对应语音反馈
	if RunState.last_run_cleared:
		_show_dialogue("老扳手", "“活着坐货运梯下来了？干掉 %d/%d 个清道夫，用时 %.1f 秒……带出来的零件只要不死就能一直挂着，来我台子上换装吧。”" % [
			RunState.last_run_kills, RunState.last_run_total, RunState.last_run_time
		], 6.5)
		RunState.last_run_cleared = false
	elif RunState.last_run_died:
		_show_dialogue("老扳手", "“命捡回来了就行。楼里捡的破铜烂铁全丢在下面了，不过你脊柱里攒下的进化点（%d EP）还在，去进化柱点亮本事再杀上去！”" % SaveManager.evo_points, 6.8)
		RunState.last_run_died = false
	elif not RunState.old_wrench_greeted:
		RunState.old_wrench_greeted = true
		var meta = RunState.get_character_meta()
		_show_dialogue("老扳手", meta["old_wrench"], 7.0)

	queue_redraw()

func _show_dialogue(speaker: String, text: String, duration: float = 6.0) -> void:
	if minimal_hud:
		minimal_hud.show_dialogue(speaker, text, duration)

func _get_old_wrench_line(meta: Dictionary) -> String:
	var cyber_n = 0
	var flesh_n = 0
	for nid in SaveManager.unlocked_nodes:
		if nid.begins_with("cyber_"):
			cyber_n += 1
		elif nid.begins_with("flesh_"):
			flesh_n += 1
	if cyber_n == 0 and flesh_n == 0:
		return meta["old_wrench"] + "\n“你的原生心脏还跳着呢，进化柱也通着电。去楼里捡零件还是就这么上去，随你。”"
	if cyber_n > 0 and flesh_n > 0:
		return "“呵，同时挂上曜石的铁和赤巢的肉……小心排异烧穿你的神经槽。”\n“不过你要真能扛住，这具 000 号的底子倒是个怪物。”"
	if cyber_n >= 2:
		return "“连神经超频和磁轨炮都唤醒了？你这副手速，比上面曜石集团那些量产货干净多了。”\n“记得多练两刀精准弹反，那才是保命的本钱。”"
	if flesh_n >= 2:
		return "“满身血肉骨刺的气味……赤巢拳场那帮老家伙看见你都得退半步。”\n“重锤砸碎盾牌的时候别收力，越狠越回血。”"
	if cyber_n > 0:
		return "“挑了曜石那边的赛博路子？行，手快就能活，回头再攒点进化点去把磁轨炮点亮。”"
	return "“挑了赤巢这边的血肉路子？够疯。骨甲扛住第一下，剩下的全靠你自己砍。”"

func _process(_delta: float) -> void:
	if OS.is_debug_build() and Input.is_action_just_pressed("switch_scene"):
		RunState.sync_from_player(player)
		get_viewport().set_input_as_handled()
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file("res://scenes/Sandbox.tscn")
		return

	var any_modal = loadout_ui.is_modal_open() or (_skill_tree_ui != null and _skill_tree_ui.is_open()) or (_pause_menu != null and _pause_menu.is_open()) or (_move_list_ui != null and _move_list_ui.is_open())
	if _onboarding_hud != null:
		if _move_list_ui != null and _move_list_ui.is_open():
			_onboarding_hud.mark_movelist_opened()
		_onboarding_hud.set_suppressed(any_modal)
	if any_modal:
		minimal_hud.set_prompt("")
		return

	var ppos = player.global_position
	var best_id: String = ""
	var best_dist: float = 9999.0
	for cand in INTERACT_POINTS:
		var cpos: Vector2 = cand["pos"]
		var d = absf(ppos.x - cpos.x)
		if d <= float(cand["r"]) and absf(ppos.y - cpos.y) <= 44.0 and d < best_dist:
			best_dist = d
			best_id = str(cand["id"])

	match best_id:
		"evo":
			minimal_hud.set_prompt("[E] 接入神经永久进化树（%d EP）" % SaveManager.evo_points)
			if Input.is_action_just_pressed("interact"):
				_skill_tree_ui.open_tree()
		"station":
			minimal_hud.set_prompt("[E] 使用老扳手改装台（装卸五槽插件）")
			if Input.is_action_just_pressed("interact"):
				loadout_ui.open_workstation("老扳手 · 神经插槽工作台")
		"deploy":
			minimal_hud.set_prompt("[E] 开启出击闸门 — 进入「赤巢底层·断尾封锁区」")
			if Input.is_action_just_pressed("interact"):
				RunState.sync_from_player(player)
				RunState.reset_for_run()
				get_viewport().set_input_as_handled()
				Engine.time_scale = 1.0
				get_tree().change_scene_to_file("res://scenes/Level1_Ward.tscn")
				return
		"npc":
			minimal_hud.set_prompt("[E] 与「老扳手」交谈")
			if Input.is_action_just_pressed("interact"):
				var meta = RunState.get_character_meta()
				_show_dialogue("老扳手", _get_old_wrench_line(meta), 6.5)
		"term":
			minimal_hud.set_prompt("[E] 接入主脑档案终端（返回主标题）")
			if Input.is_action_just_pressed("interact"):
				RunState.sync_from_player(player)
				get_viewport().set_input_as_handled()
				Engine.time_scale = 1.0
				get_tree().change_scene_to_file("res://scenes/CharacterSelect.tscn")
				return
		_:
			minimal_hud.set_prompt("")

	queue_redraw()

func _build_safehouse_geometry() -> void:
	# 封闭安全屋地下工坊（宽 640，地板 y=310，天花板 y=108）
	var walls: Array[Rect2] = [
		Rect2(-20, 90, 680, 22),     # 天花板
		Rect2(-20, 310, 680, 60),    # 主地板
		Rect2(-20, 90, 24, 280),     # 左墙
		Rect2(636, 90, 24, 280),     # 右墙
	]
	for r in walls:
		var body = StaticBody2D.new()
		body.collision_layer = 1
		body.position = r.get_center()
		var col = CollisionShape2D.new()
		var sh = RectangleShape2D.new()
		sh.size = r.size
		col.shape = sh
		body.add_child(col)
		add_child(body)

	# 顶部一个二层储物铁网架（单向穿透，方便在安全屋试身法）
	var grate = StaticBody2D.new()
	grate.collision_layer = 8
	grate.position = Vector2(315, 250)
	var gc = CollisionShape2D.new()
	var gs = RectangleShape2D.new()
	gs.size = Vector2(180, 8)
	gc.shape = gs
	gc.one_way_collision = true
	grate.add_child(gc)
	add_child(grate)

	# 专属神经改装工作台
	_mod_station = Node2D.new()
	_mod_station.set_script(ModStationScript)
	_mod_station.position = _station_pos
	_mod_station.station_title = "老扳手 · 改装工作台"
	_mod_station.accent_color = Color(1.0, 0.72, 0.25)
	add_child(_mod_station)

func _setup_safehouse_parallax() -> void:
	# 第 1 层（远景 0.16x + 大气透视蓝灰雾化 + 对岸半尺寸货运电梯尺度参照！）
	var far_p = Parallax2D.new()
	far_p.scroll_scale = Vector2(0.16, 0.10)
	far_p.z_index = -8
	var far_canvas = Node2D.new()
	far_canvas.draw.connect(func():
		far_canvas.draw_rect(Rect2(-240, -80, 1200, 520), Color(0.038, 0.055, 0.092, 1.0))
		# 远景蒙雾巨构深渊立柱（低对比冷蓝灰）
		var pillars = [
			Rect2(40, 20, 74, 360), Rect2(185, -10, 96, 390),
			Rect2(345, 30, 68, 350), Rect2(475, 0, 108, 380)
		]
		for pl in pillars:
			far_canvas.draw_rect(pl, Color(0.055, 0.078, 0.128, 0.92))
			far_canvas.draw_line(Vector2(pl.end.x, pl.position.y), Vector2(pl.end.x, pl.end.y), Color(0.14, 0.22, 0.34, 0.35), 1.0)
		# 近大远小同类尺度参照：对岸高处缩到 0.46 倍的远景货运电梯门 + 升降井缆绳！
		var dist_elev = Rect2(298, 152, 22, 36)
		far_canvas.draw_line(Vector2(305, 40), Vector2(305, 290), Color(0.16, 0.26, 0.38, 0.45), 1.0)
		far_canvas.draw_line(Vector2(313, 40), Vector2(313, 290), Color(0.16, 0.26, 0.38, 0.45), 1.0)
		far_canvas.draw_rect(Rect2(276, 188, 72, 6), Color(0.07, 0.10, 0.16, 0.95))
		far_canvas.draw_rect(dist_elev, Color(0.06, 0.11, 0.17, 0.92))
		far_canvas.draw_rect(dist_elev, Color(0.24, 0.58, 0.68, 0.48), false, 1.0)
		far_canvas.draw_rect(Rect2(305, 147, 8, 3), Color(0.24, 0.78, 0.82, 0.52))
		# 大气雾气渐变柔化层
		far_canvas.draw_rect(Rect2(-240, 210, 1200, 160), Color(0.05, 0.08, 0.13, 0.35))
	)
	far_p.add_child(far_canvas)
	add_child(far_p)
	far_canvas.queue_redraw()

	# 第 2 层（中景 0.42x 工业管道与斜撑桁架）
	var mid_p = Parallax2D.new()
	mid_p.scroll_scale = Vector2(0.42, 0.22)
	mid_p.z_index = -5
	var mid_canvas = Node2D.new()
	mid_canvas.draw.connect(func():
		for px in range(-40, 760, 135):
			mid_canvas.draw_rect(Rect2(px, 80, 14, 250), Color(0.042, 0.052, 0.076, 0.95))
			mid_canvas.draw_line(Vector2(px + 14, 110), Vector2(px + 135, 250), Color(0.08, 0.11, 0.16, 0.65), 3.0)
		mid_canvas.draw_rect(Rect2(-80, 156, 880, 9), Color(0.055, 0.070, 0.10, 0.92))
		mid_canvas.draw_line(Vector2(-80, 157), Vector2(800, 157), Color(0.18, 0.26, 0.36, 0.45), 1.0)
		mid_canvas.draw_rect(Rect2(-80, 216, 880, 6), Color(0.048, 0.060, 0.086, 0.90))
	)
	mid_p.add_child(mid_canvas)
	add_child(mid_p)
	mid_canvas.queue_redraw()

	# 第 4 层（前景 1.18x 极淡边缘柱与顶棚短缆，外移到画面两侧且降透明，绝不挡脸或盖交互设施）
	var fg_p = Parallax2D.new()
	fg_p.scroll_scale = Vector2(1.18, 1.04)
	fg_p.z_index = 14
	var fg_canvas = Node2D.new()
	fg_canvas.draw.connect(func():
		fg_canvas.draw_rect(Rect2(-14, 70, 12, 290), Color(0.012, 0.015, 0.024, 0.26))
		fg_canvas.draw_rect(Rect2(642, 70, 12, 290), Color(0.012, 0.015, 0.024, 0.26))
		for cx in [124.0, 368.0, 610.0]:
			var pts = PackedVector2Array()
			for s in range(7):
				var t = float(s) / 6.0
				pts.append(Vector2(cx + sin(t * PI) * 8.0, 96.0 + t * 34.0))
			fg_canvas.draw_polyline(pts, Color(0.015, 0.020, 0.032, 0.28), 2.0, true)
	)
	fg_p.add_child(fg_canvas)
	add_child(fg_p)
	fg_canvas.queue_redraw()

func _draw() -> void:
	var font = ThemeDB.fallback_font
	var pulse = 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.004)

	# 主层工坊后墙：改成带 3 扇大型深渊镂空观察窗的工业墙体（透出后方 0.16x 与 0.42x 视差深渊！）
	draw_rect(Rect2(-20, 112, 680, 30), Color(0.048, 0.054, 0.072, 1.0))
	draw_rect(Rect2(-20, 254, 680, 56), Color(0.045, 0.050, 0.066, 1.0))
	var pillars_x = [-20.0, 196.0, 372.0, 520.0]
	var pillars_w = [106.0, 58.0, 56.0, 140.0]
	for pi in range(pillars_x.size()):
		var pr = Rect2(pillars_x[pi], 142, pillars_w[pi], 112)
		draw_rect(pr, Color(0.048, 0.054, 0.072, 1.0))
		draw_rect(pr, Color(0.12, 0.16, 0.22, 0.55), false, 1.0)
	# 观察窗护栏竖条与窗沿高光
	for wx in [86.0, 254.0, 428.0]:
		var ww = 110.0 if wx < 400.0 else 92.0
		draw_rect(Rect2(wx, 142, ww, 112), Color(0.16, 0.24, 0.34, 0.65), false, 1.5)
		draw_line(Vector2(wx, 254), Vector2(wx + ww, 254), Color(0.32, 0.52, 0.68, 0.7), 2.0)
		draw_line(Vector2(wx + ww * 0.5, 142), Vector2(wx + ww * 0.5, 254), Color(0.08, 0.11, 0.16, 0.75), 2.0)

	# 去掉原先贴纸式大圆盘光晕，改为真实顶棚工业吊灯 + 柔和梯形光束 + 地面受光斑
	for lx in [158.0, 428.0]:
		var lcol = Color(1.0, 0.74, 0.34) if lx < 300.0 else Color(0.28, 0.88, 1.0)
		draw_rect(Rect2(lx - 14, 112, 28, 5), Color(0.20, 0.24, 0.32))
		draw_rect(Rect2(lx - 10, 117, 20, 3), Color(lcol.r, lcol.g, lcol.b, 0.85))
		draw_colored_polygon(PackedVector2Array([
			Vector2(lx - 10, 120), Vector2(lx + 10, 120),
			Vector2(lx + 68, 310), Vector2(lx - 68, 310)
		]), Color(lcol.r, lcol.g, lcol.b, 0.038))
		draw_rect(Rect2(lx - 48, 308, 96, 3), Color(lcol.r, lcol.g, lcol.b, 0.16))

	# 墙面标牌（干净中文）
	if font:
		SpineUITheme.draw_world_label(self, font, Vector2(90, 131), "老扳手黑市工坊", 8, Color(0.92, 0.76, 0.42, 0.72), false)

	# 地板与天花板实心体（加强近景明暗对比）
	draw_rect(Rect2(-20, 90, 680, 22), Color(0.025, 0.030, 0.044))
	draw_rect(Rect2(-20, 310, 680, 60), Color(0.022, 0.026, 0.038))
	draw_line(Vector2(-20, 310), Vector2(660, 310), Color(0.36, 0.46, 0.58), 2.0)

	# 所有地面设施先画贴地接触暗影（彻底消除平贴一条线的贴纸感！）
	for sh_item in [
		{"x": _terminal_pos.x, "w": 22.0},
		{"x": _npc_pos.x, "w": 34.0},
		{"x": _evo_pos.x, "w": 24.0},
		{"x": _station_pos.x, "w": 34.0},
		{"x": _deploy_pos.x, "w": 32.0},
	]:
		draw_set_transform(Vector2(sh_item["x"], 310.5), 0.0, Vector2(1.0, 0.22))
		draw_circle(Vector2.ZERO, sh_item["w"], Color(0.0, 0.0, 0.0, 0.52))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 二层镂空铁网架
	draw_rect(Rect2(225, 246, 180, 8), Color(0.18, 0.52, 0.60, 0.5))
	draw_line(Vector2(225, 246), Vector2(405, 246), Color(0.32, 0.86, 0.96, 0.85), 1.5)

	# 1) 左侧：主脑档案终端（换角色入口）
	draw_rect(Rect2(_terminal_pos.x - 14, _terminal_pos.y - 26, 28, 42), Color(0.12, 0.15, 0.20))
	draw_rect(Rect2(_terminal_pos.x - 10, _terminal_pos.y - 20, 20, 14), Color(0.08, 0.36, 0.48, 0.85 + 0.15 * pulse))
	draw_rect(Rect2(_terminal_pos.x - 14, _terminal_pos.y - 26, 28, 42), Color(0.32, 0.78, 0.92, 0.75), false, 1.2)
	if font:
		SpineUITheme.draw_world_label(self, font, Vector2(_terminal_pos.x, _terminal_pos.y - 32), "档案终端", 7, Color(0.38, 0.86, 0.98, 0.88), true)

	# 2) 中左：NPC「老扳手」剪影（微驼背机械师 + 暖黄焊灯 + 工具桌）
	draw_rect(Rect2(_npc_pos.x - 26, _npc_pos.y + 2, 52, 14), Color(0.18, 0.15, 0.13))
	draw_rect(Rect2(_npc_pos.x - 26, _npc_pos.y + 2, 52, 14), Color(0.45, 0.36, 0.28), false, 1.0)
	# 老扳手身形
	draw_rect(Rect2(_npc_pos.x - 8, _npc_pos.y - 20, 16, 22), Color(0.36, 0.28, 0.22))
	draw_circle(Vector2(_npc_pos.x, _npc_pos.y - 25), 5.5, Color(0.72, 0.60, 0.50))
	draw_rect(Rect2(_npc_pos.x - 5, _npc_pos.y - 27, 10, 3), Color(1.0, 0.75, 0.25))  # 护目镜
	if font:
		SpineUITheme.draw_world_label(self, font, Vector2(_npc_pos.x, _npc_pos.y - 36), "老扳手", 8, Color(1.0, 0.82, 0.38), true)

	# 2b) 中央：永久神经进化树培养柱（翡翠青光脉冲）
	draw_circle(Vector2(_evo_pos.x, _evo_pos.y - 18), 46.0, Color(0.25, 0.96, 0.72, 0.05 * pulse))
	draw_rect(Rect2(_evo_pos.x - 14, _evo_pos.y - 36, 28, 52), Color(0.08, 0.14, 0.15, 0.95))
	draw_rect(Rect2(_evo_pos.x - 10, _evo_pos.y - 30, 20, 34), Color(0.14, 0.55, 0.48, 0.45 + 0.25 * pulse))
	draw_line(Vector2(_evo_pos.x, _evo_pos.y - 28), Vector2(_evo_pos.x, _evo_pos.y - 2), Color(0.42, 1.0, 0.82, 0.9), 2.0)
	draw_line(Vector2(_evo_pos.x, _evo_pos.y - 18), Vector2(_evo_pos.x - 6, _evo_pos.y - 24), Color(0.28, 0.95, 1.0, 0.85), 1.5)
	draw_line(Vector2(_evo_pos.x, _evo_pos.y - 14), Vector2(_evo_pos.x + 6, _evo_pos.y - 21), Color(1.0, 0.35, 0.52, 0.85), 1.5)
	draw_rect(Rect2(_evo_pos.x - 14, _evo_pos.y - 36, 28, 52), Color(0.35, 0.98, 0.78, 0.8), false, 1.3)
	if font:
		SpineUITheme.draw_world_label(self, font, Vector2(_evo_pos.x, _evo_pos.y - 42), "进化树 [%dEP]" % SaveManager.evo_points, 8, Color(0.40, 1.0, 0.82), true)

	# 3) 右侧：红色封锁出击闸门（通往第 1 关 赤巢底层·断尾封锁区）
	var gate_r = Rect2(_deploy_pos.x - 24, _deploy_pos.y - 38, 48, 76)
	draw_rect(gate_r, Color(0.10, 0.05, 0.07, 0.96))
	draw_rect(gate_r, Color(1.0, 0.24, 0.34, 0.65 + 0.35 * pulse), false, 2.0)
	draw_line(Vector2(_deploy_pos.x, gate_r.position.y), Vector2(_deploy_pos.x, gate_r.end.y), Color(1.0, 0.28, 0.38, 0.5), 1.5)
	draw_rect(Rect2(_deploy_pos.x - 16, gate_r.position.y - 12, 32, 8), Color(1.0, 0.22, 0.32, 0.85 * pulse))
	if font:
		SpineUITheme.draw_world_label(self, font, Vector2(_deploy_pos.x, gate_r.position.y - 18), "出击：断尾封锁区", 8, Color(1.0, 0.42, 0.48), true)

	# 老扳手对话已统一升级至 MinimalHUD 1280x720 高清屏幕空间肖像栏，不再随世界镜头偏移裁剪
