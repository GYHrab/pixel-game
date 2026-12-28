extends CharacterBody2D

signal tech_triggered(tech_name: String)

@onready var movement: MovementComponent = $MovementComponent
@onready var camera: Camera2D = $Camera2D

var body_size: Vector2 = Vector2(14, 22)
var visual_scale: Vector2 = Vector2.ONE
var visual_tilt: float = 0.0
var _cam_lookahead: Vector2 = Vector2.ZERO

func _ready() -> void:
	JuiceManager.register_camera(camera)
	movement.jumped.connect(_on_jumped)
	movement.bhopped.connect(_on_bhopped)
	movement.wall_jumped.connect(_on_wall_jumped)
	movement.dashed.connect(_on_dashed)
	movement.dash_jumped.connect(_on_dash_jumped)
	movement.landed.connect(_on_landed)

func _physics_process(delta: float) -> void:
	var input_x = Input.get_axis("move_left", "move_right")
	var jump_pressed = Input.is_action_just_pressed("jump")
	var jump_held = Input.is_action_pressed("jump")
	var dash_pressed = Input.is_action_just_pressed("dash")

	movement.tick(delta, input_x, jump_pressed, jump_held, dash_pressed)

	# 弹性回正 + 速度前倾姿态
	visual_scale = visual_scale.lerp(Vector2.ONE, 16.0 * delta)
	var target_tilt = clamp(velocity.x / 1800.0, -0.22, 0.22)
	visual_tilt = lerpf(visual_tilt, target_tilt, 18.0 * delta)

	# 镜头顺着速度方向微微前移，高速跑图视野更舒服
	var target_ahead = Vector2(clamp(velocity.x * 0.14, -55.0, 55.0), clamp(velocity.y * 0.05, -20.0, 25.0))
	_cam_lookahead = _cam_lookahead.lerp(target_ahead, 6.0 * delta)
	camera.position = _cam_lookahead

	queue_redraw()

func _on_jumped(is_double: bool) -> void:
	visual_scale = Vector2(0.74, 1.32)
	var col = Color(0.4, 0.95, 1.0) if is_double else Color(0.85, 0.92, 1.0)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 10), Vector2.DOWN, col, 6, 0.18)

func _on_bhopped(_speed: float) -> void:
	visual_scale = Vector2(0.7, 1.38)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 10), Vector2.DOWN, Color(1.0, 0.9, 0.25), 10, 0.22)
	JuiceManager.shake(2.0)
	emit_signal("tech_triggered", "连跳保速 B-HOP!")

func _on_wall_jumped(normal: Vector2, is_boosted: bool) -> void:
	visual_scale = Vector2(0.7, 1.35)
	var col = Color(1.0, 0.85, 0.25) if is_boosted else Color(0.3, 1.0, 0.85)
	JuiceManager.spawn_burst(get_parent(), global_position - normal * 6.0, normal, col, 10 if is_boosted else 7, 0.22)
	if is_boosted:
		JuiceManager.shake(2.5)
		emit_signal("tech_triggered", "超速蹬墙 WALL BOOST!")

func _on_dashed(dir: Vector2) -> void:
	visual_scale = Vector2(1.42, 0.68)
	JuiceManager.spawn_burst(get_parent(), global_position, -dir, Color(0.2, 0.95, 1.0), 8, 0.2)

func _on_dash_jumped(dir: Vector2) -> void:
	visual_scale = Vector2(1.45, 0.68)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 10), -dir + Vector2.UP, Color(1.0, 0.95, 0.35), 12, 0.24)
	JuiceManager.shake(2.8)
	emit_signal("tech_triggered", "冲刺跳 DASH JUMP!")

func _on_landed(impact_speed: float) -> void:
	var squash = clamp(impact_speed / 500.0, 0.12, 0.35)
	visual_scale = Vector2(1.0 + squash, 1.0 - squash * 0.8)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 11), Vector2.UP, Color(0.7, 0.8, 0.9), 5, 0.14)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, visual_tilt, Vector2.ONE)
	var sz = Vector2(body_size.x * visual_scale.x, body_size.y * visual_scale.y)
	var top_left = Vector2(-sz.x * 0.5, body_size.y * 0.5 - sz.y)
	# 白盒主体
	var body_col = Color(0.22, 0.25, 0.36) if movement.is_overdrive() else Color(0.16, 0.19, 0.28)
	draw_rect(Rect2(top_left, sz), body_col)
	# 朝向围巾/眼带（超速时泛金光）
	var scarf_col = Color(1.0, 0.85, 0.25) if movement.is_overdrive() else Color(0.2, 0.95, 1.0)
	var eye_offset = 3.0 * movement.facing
	draw_rect(Rect2(top_left.x, top_left.y + 5.0, sz.x, 4.0), scarf_col)
	draw_rect(Rect2(eye_offset - 1.5, top_left.y + 6.0, 3.0, 2.0), Color(1.0, 1.0, 1.0))
