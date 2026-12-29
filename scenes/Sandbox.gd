extends Node2D

const DummyScript = preload("res://entities/TestDummy.gd")
const HealthScript = preload("res://components/HealthComponent.gd")

@onready var player: CharacterBody2D = $Player
@onready var status_label: Label = $HUD/StatusLabel
@onready var dev_panel: DevPanel = $HUD/DevPanel

var _tech_text: String = ""
var _tech_timer: float = 0.0

func _ready() -> void:
	_build_sandbox_geometry()
	_spawn_test_dummies()
	player.combat.add_weapon("hammer")  # 练功沙盒默认双持断刃 + 重型拆解锤，随时按 Q 练搓招！
	dev_panel.setup(player.movement, player.combat, player.parry, player.innate_skill)
	player.tech_triggered.connect(_on_tech_triggered)

func _on_tech_triggered(tech_name: String) -> void:
	_tech_text = tech_name
	_tech_timer = 1.2

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()
		return
	if Input.is_action_just_pressed("switch_scene"):
		get_tree().change_scene_to_file("res://scenes/Level1_Ward.tscn")
		return

	if _tech_timer > 0.0:
		_tech_timer = max(0.0, _tech_timer - delta)
		if _tech_timer <= 0.0:
			_tech_text = ""

	var spd = int(player.velocity.length())
	var combo_txt = "满蓄反击!" if player.combat.is_counter_ready() else ("第3段!" if player.combat.is_heavy_ready() else "%d/2" % player.combat.hit_combo_count)
	var dash_txt = "就绪" if player.movement.get_dash_cd() <= 0.0 else "%.1fs" % player.movement.get_dash_cd()
	var dj_txt = "就绪" if player.movement.get_double_jump_cd() <= 0.0 else "%.1fs" % player.movement.get_double_jump_cd()
	var i_txt = "就绪" if player.innate_skill.is_ready() else "%.1fs" % player.innate_skill.get_cd_remaining()
	var k_txt = "0/6空槽" if player.evo_skill == null else ("就绪" if player.evo_skill.is_ready() else "%.1fs" % player.evo_skill.get_cd_remaining())
	var u_txt = "就绪!" if (player.ultimate and player.ultimate.is_ready()) else ("%d%%" % int(player.ultimate.energy) if player.ultimate else "0%")
	var tech_part = ("   ★ " + _tech_text) if _tech_text != "" else ""
	status_label.text = "[000号] HP:%d/%d 冲:%s I斩:%s U大招:%s K进化:%s 连:%s%s [F1]\nA/D移 S速降 Shift+S瞬身 空格跳 点/长按J斩蓄 L弹反 I瞬移斩 Q切武器 U终极大招(沙盒快充)" % [
		player.health.hp, player.health.max_hp, dash_txt, i_txt, u_txt, k_txt, combo_txt, tech_part
	]

func _spawn_test_dummies() -> void:
	var configs = [
		{"pos": Vector2(240, 275), "heavy": false, "ranged": false},
		{"pos": Vector2(430, 150), "heavy": false, "ranged": true},
		{"pos": Vector2(520, 275), "heavy": true, "ranged": false},
		{"pos": Vector2(660, 150), "heavy": false, "ranged": true},
		{"pos": Vector2(880, 95), "heavy": true, "ranged": false},
	]
	for c in configs:
		var d = CharacterBody2D.new()
		d.set_script(DummyScript)
		d.position = c["pos"]
		d.is_heavy = c["heavy"]
		d.is_ranged = c["ranged"]
		d.collision_layer = 2
		d.collision_mask = 1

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
		Rect2(180, 230, 120, 14),
		Rect2(370, 175, 130, 14),
		Rect2(600, 175, 130, 14),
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
		vis.color = Color(0.12, 0.14, 0.20)
		body.add_child(vis)

		var edge = ColorRect.new()
		edge.position = b.position
		edge.size = Vector2(b.size.x, 2)
		edge.color = Color(0.25, 0.8, 0.95, 0.75)
		body.add_child(edge)

		add_child(body)
