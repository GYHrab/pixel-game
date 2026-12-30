extends Node2D

# 《脊城》（SPINE CITY）— 安全屋「老扳手」大本营（结构 A 统一枢纽）
# 功能：
# 1) 触发老扳手按角色区分的原版开场白；
# 2) 专属【老扳手·神经改装台】自由插拔六槽赛博/血肉插件；
# 3) 右侧出击闸门进入统一主线第 1 关「赤巢底层·断尾封锁区」；
# 4) 左侧档案终端可切换角色，F2 随时进练功沙盒。

const ModStationScript = preload("res://entities/ModStation.gd")
const SkillTreeUIScript = preload("res://ui/SkillTreeUI.gd")

@onready var player: CharacterBody2D = $Player
@onready var minimal_hud: MinimalHUD = $HUD/MinimalHUD
@onready var dev_panel: DevPanel = $HUD/DevPanel
@onready var loadout_ui: LoadoutUI = $HUD/LoadoutUI

var _npc_pos: Vector2 = Vector2(182, 294)
var _evo_pos: Vector2 = Vector2(298, 294)
var _station_pos: Vector2 = Vector2(422, 294)
var _terminal_pos: Vector2 = Vector2(72, 294)
var _deploy_pos: Vector2 = Vector2(560, 272)

var _dialogue_text: String = ""
var _dialogue_speaker: String = ""
var _dialogue_timer: float = 0.0
var _mod_station: Node2D = null
var _skill_tree_ui: SkillTreeUI = null

func _ready() -> void:
	Engine.time_scale = 1.0
	player.sandbox_auto_heal = true
	_build_safehouse_geometry()

	RunState.apply_to_player(player)
	player.health.reset()

	dev_panel.setup(player.movement, player.combat, player.parry, player.innate_skill)
	loadout_ui.setup(player.loadout)
	_skill_tree_ui = SkillTreeUIScript.new()
	$HUD.add_child(_skill_tree_ui)
	minimal_hud.setup(player)
	minimal_hud.set_zone_info("赤巢底层 · 安全屋「老扳手」", "存档%d" % SaveManager.active_slot)

	player.tech_triggered.connect(func(txt: String): minimal_hud.show_toast(txt, Color(1.0, 0.88, 0.35), 2.4))

	# 首次抵达安全屋：自动触发老扳手剧本原版开场白；通关回来则播战绩点评
	if RunState.last_run_cleared:
		_show_dialogue("老扳手", "“活着坐电梯回来了？杀掉 %d/%d 个清道夫，用时 %.1f 秒……行，拿回来的零件放我台子上装吧。”" % [
			RunState.last_run_kills, RunState.last_run_total, RunState.last_run_time
		], 6.5)
		RunState.last_run_cleared = false
	elif not RunState.old_wrench_greeted:
		RunState.old_wrench_greeted = true
		var meta = RunState.get_character_meta()
		_show_dialogue("老扳手", meta["old_wrench"], 7.0)

	queue_redraw()

func _show_dialogue(speaker: String, text: String, duration: float = 6.0) -> void:
	_dialogue_speaker = speaker
	_dialogue_text = text
	_dialogue_timer = duration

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

func _process(delta: float) -> void:
	if _dialogue_timer > 0.0:
		_dialogue_timer = max(0.0, _dialogue_timer - delta)
		if _dialogue_timer <= 0.0 or Input.is_action_just_pressed("ui_cancel"):
			_dialogue_text = ""
			_dialogue_timer = 0.0

	if OS.is_debug_build() and Input.is_action_just_pressed("switch_scene"):
		RunState.sync_from_player(player)
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file("res://scenes/Sandbox.tscn")
		return

	if loadout_ui.is_modal_open() or (_skill_tree_ui != null and _skill_tree_ui.is_open()):
		minimal_hud.set_prompt("")
		return

	var ppos = player.global_position
	var near_station = _mod_station != null and _mod_station.can_interact(ppos)
	var near_evo = ppos.distance_to(_evo_pos) <= 44.0
	var near_npc = ppos.distance_to(_npc_pos) <= 42.0
	var near_deploy = ppos.distance_to(_deploy_pos) <= 52.0
	var near_term = ppos.distance_to(_terminal_pos) <= 44.0

	if near_evo:
		minimal_hud.set_prompt("[E] 接入神经永久进化树（消耗 %d EP 点亮技能 / 装配 K 键）" % SaveManager.evo_points)
		if Input.is_action_just_pressed("interact"):
			_skill_tree_ui.open_tree()
	elif near_station:
		minimal_hud.set_prompt("[E] 使用老扳手改装台（自由装卸六槽赛博 / 血肉插件）")
		if Input.is_action_just_pressed("interact"):
			loadout_ui.open_workstation("老扳手 · 神经插槽工作台")
	elif near_deploy:
		minimal_hud.set_prompt("[E] 开启出击闸门 — 进入「赤巢底层·断尾封锁区」")
		if Input.is_action_just_pressed("interact"):
			RunState.sync_from_player(player)
			RunState.reset_for_run()
			Engine.time_scale = 1.0
			get_tree().change_scene_to_file("res://scenes/Level1_Ward.tscn")
			return
	elif near_npc:
		minimal_hud.set_prompt("[E] 与「老扳手」交谈")
		if Input.is_action_just_pressed("interact"):
			var meta = RunState.get_character_meta()
			_show_dialogue("老扳手", _get_old_wrench_line(meta), 6.5)
	elif near_term:
		minimal_hud.set_prompt("[E] 接入主脑档案终端（返回选人界面）")
		if Input.is_action_just_pressed("interact"):
			RunState.sync_from_player(player)
			Engine.time_scale = 1.0
			get_tree().change_scene_to_file("res://scenes/CharacterSelect.tscn")
			return
	else:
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

func _draw() -> void:
	var font = ThemeDB.fallback_font
	var pulse = 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.004)

	# 地下工坊暗调墙面与结构肋骨
	draw_rect(Rect2(4, 112, 632, 198), Color(0.055, 0.058, 0.072, 1.0))
	for x in range(44, 620, 72):
		draw_rect(Rect2(x, 112, 10, 198), Color(0.04, 0.044, 0.058, 1.0))
		draw_line(Vector2(x + 5, 112), Vector2(x + 5, 310), Color(0.14, 0.16, 0.20, 0.45), 1.0)

	# 顶棚暖黄工作灯晕（安全屋唯一有温度的光）
	draw_circle(Vector2(215, 165), 88.0, Color(1.0, 0.68, 0.28, 0.05))
	draw_circle(Vector2(360, 175), 76.0, Color(0.25, 0.85, 1.0, 0.045))
	draw_circle(Vector2(548, 250), 70.0, Color(1.0, 0.22, 0.32, 0.07 * pulse))

	# 墙面涂鸦标牌
	if font:
		draw_string(font, Vector2(180, 146), "SAFEHOUSE // 老扳手黑市工坊", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.74, 0.36, 0.65))
		draw_string(font, Vector2(180, 160), "B-000 逃生信标已接入  |  安全区无敌意", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.55, 0.60, 0.68, 0.55))

	# 地板与天花板实心体
	draw_rect(Rect2(-20, 90, 680, 22), Color(0.12, 0.13, 0.16))
	draw_rect(Rect2(-20, 310, 680, 60), Color(0.11, 0.12, 0.15))
	draw_line(Vector2(0, 310), Vector2(640, 310), Color(0.32, 0.36, 0.42), 2.0)

	# 二层镂空铁网架
	draw_rect(Rect2(225, 246, 180, 8), Color(0.18, 0.52, 0.60, 0.5))
	draw_line(Vector2(225, 246), Vector2(405, 246), Color(0.32, 0.86, 0.96, 0.85), 1.5)

	# 1) 左侧：主脑档案终端（换角色入口）
	draw_rect(Rect2(_terminal_pos.x - 14, _terminal_pos.y - 26, 28, 42), Color(0.12, 0.15, 0.20))
	draw_rect(Rect2(_terminal_pos.x - 10, _terminal_pos.y - 20, 20, 14), Color(0.08, 0.36, 0.48, 0.85 + 0.15 * pulse))
	draw_rect(Rect2(_terminal_pos.x - 14, _terminal_pos.y - 26, 28, 42), Color(0.32, 0.78, 0.92, 0.75), false, 1.2)
	if font:
		draw_string(font, Vector2(_terminal_pos.x - 24, _terminal_pos.y - 32), "档案终端", HORIZONTAL_ALIGNMENT_CENTER, 48, 8, Color(0.38, 0.86, 0.98, 0.85))

	# 2) 中左：NPC「老扳手」剪影（微驼背机械师 + 暖黄焊灯 + 工具桌）
	draw_rect(Rect2(_npc_pos.x - 26, _npc_pos.y + 2, 52, 14), Color(0.18, 0.15, 0.13))
	draw_rect(Rect2(_npc_pos.x - 26, _npc_pos.y + 2, 52, 14), Color(0.45, 0.36, 0.28), false, 1.0)
	# 老扳手身形
	draw_rect(Rect2(_npc_pos.x - 8, _npc_pos.y - 20, 16, 22), Color(0.36, 0.28, 0.22))
	draw_circle(Vector2(_npc_pos.x, _npc_pos.y - 25), 5.5, Color(0.72, 0.60, 0.50))
	draw_rect(Rect2(_npc_pos.x - 5, _npc_pos.y - 27, 10, 3), Color(1.0, 0.75, 0.25))  # 护目镜
	if font:
		draw_string(font, Vector2(_npc_pos.x - 22, _npc_pos.y - 36), "老扳手", HORIZONTAL_ALIGNMENT_CENTER, 44, 8, Color(1.0, 0.82, 0.38))

	# 2b) 中央：永久神经进化树培养柱（翡翠青光脉冲）
	draw_circle(Vector2(_evo_pos.x, _evo_pos.y - 18), 46.0, Color(0.25, 0.96, 0.72, 0.05 * pulse))
	draw_rect(Rect2(_evo_pos.x - 14, _evo_pos.y - 36, 28, 52), Color(0.08, 0.14, 0.15, 0.95))
	draw_rect(Rect2(_evo_pos.x - 10, _evo_pos.y - 30, 20, 34), Color(0.14, 0.55, 0.48, 0.45 + 0.25 * pulse))
	draw_line(Vector2(_evo_pos.x, _evo_pos.y - 28), Vector2(_evo_pos.x, _evo_pos.y - 2), Color(0.42, 1.0, 0.82, 0.9), 2.0)
	draw_line(Vector2(_evo_pos.x, _evo_pos.y - 18), Vector2(_evo_pos.x - 6, _evo_pos.y - 24), Color(0.28, 0.95, 1.0, 0.85), 1.5)
	draw_line(Vector2(_evo_pos.x, _evo_pos.y - 14), Vector2(_evo_pos.x + 6, _evo_pos.y - 21), Color(1.0, 0.35, 0.52, 0.85), 1.5)
	draw_rect(Rect2(_evo_pos.x - 14, _evo_pos.y - 36, 28, 52), Color(0.35, 0.98, 0.78, 0.8), false, 1.3)
	if font:
		draw_string(font, Vector2(_evo_pos.x - 28, _evo_pos.y - 42), "进化树 [%dEP]" % SaveManager.evo_points, HORIZONTAL_ALIGNMENT_CENTER, 56, 8, Color(0.40, 1.0, 0.82))

	# 3) 右侧：红色封锁出击闸门（通往第 1 关 赤巢底层·断尾封锁区）
	var gate_r = Rect2(_deploy_pos.x - 24, _deploy_pos.y - 38, 48, 76)
	draw_rect(gate_r, Color(0.10, 0.05, 0.07, 0.96))
	draw_rect(gate_r, Color(1.0, 0.24, 0.34, 0.65 + 0.35 * pulse), false, 2.0)
	draw_line(Vector2(_deploy_pos.x, gate_r.position.y), Vector2(_deploy_pos.x, gate_r.end.y), Color(1.0, 0.28, 0.38, 0.5), 1.5)
	draw_rect(Rect2(_deploy_pos.x - 16, gate_r.position.y - 12, 32, 8), Color(1.0, 0.22, 0.32, 0.85 * pulse))
	if font:
		draw_string(font, Vector2(_deploy_pos.x - 42, gate_r.position.y - 18), "出击：断尾封锁区", HORIZONTAL_ALIGNMENT_CENTER, 84, 8, Color(1.0, 0.42, 0.48))

	# 4) 老扳手剧情对话栏（绘制在画面偏下位置，不遮挡操作）
	if _dialogue_text != "" and font:
		var box = Rect2(76, 170, 488, 52)
		draw_rect(box, Color(0.03, 0.035, 0.05, 0.90))
		draw_rect(box, Color(1.0, 0.76, 0.28, 0.8), false, 1.2)
		draw_string(font, Vector2(box.position.x + 10, box.position.y + 15), "// " + _dialogue_speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.80, 0.32))
		var lines = _dialogue_text.split("\n")
		var ly = box.position.y + 30
		for ln in lines:
			draw_string(font, Vector2(box.position.x + 10, ly), ln, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 20, 9, Color(0.92, 0.94, 0.98))
			ly += 14
