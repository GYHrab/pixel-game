extends Node2D

@onready var player: CharacterBody2D = $Player
@onready var status_label: Label = $HUD/StatusLabel
@onready var dev_panel: DevPanel = $HUD/DevPanel

var _tech_text: String = ""
var _tech_timer: float = 0.0

func _ready() -> void:
	_build_sandbox_geometry()
	dev_panel.setup(player.movement)
	player.tech_triggered.connect(_on_tech_triggered)

func _on_tech_triggered(tech_name: String) -> void:
	_tech_text = tech_name
	_tech_timer = 1.2

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("restart"):
		get_tree().reload_current_scene()
		return

	if _tech_timer > 0.0:
		_tech_timer = max(0.0, _tech_timer - delta)
		if _tech_timer <= 0.0:
			_tech_text = ""

	var spd = int(player.velocity.length())
	var hspd = int(abs(player.velocity.x))
	var state = player.movement.get_state_name()
	var tech_part = ("   ★ " + _tech_text) if _tech_text != "" else ""
	status_label.text = "速度: %d (水平 %d)   状态: %s%s   [F1] 调参   [R] 重置\nA/D移动  空格/W跳(轻按小跳/蹬墙刷新冲刺)  Shift冲刺→跳(冲刺跳)→落地瞬间再跳(连跳保速)" % [
		spd, hspd, state, tech_part
	]

func _build_sandbox_geometry() -> void:
	var blocks = [
		Rect2(-40, 300, 1400, 40),   # 地板
		Rect2(-40, -200, 40, 540),   # 左墙
		Rect2(1320, -200, 40, 540),  # 右墙
		Rect2(-40, -200, 1400, 30),  # 天花板
		# 阶梯平台（测二段跳 & 冲刺跳跨度）
		Rect2(180, 230, 120, 14),
		Rect2(370, 175, 130, 14),
		Rect2(600, 175, 130, 14),
		Rect2(830, 120, 150, 14),
		# 蹬墙跳竖井（左右两根立柱）
		Rect2(1050, 20, 20, 220),
		Rect2(1170, 60, 20, 240),
		# 竖井顶部终点台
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
