extends CharacterBody2D

signal tech_triggered(tech_name: String)

@onready var movement: MovementComponent = $MovementComponent
@onready var combat: CombatComponent = $CombatComponent
@onready var parry: ParryComponent = $ParryComponent
@onready var health: HealthComponent = $HealthComponent
@onready var camera: Camera2D = $Camera2D
@onready var col_shape: CollisionShape2D = $CollisionShape2D

var body_size: Vector2 = Vector2(14, 22)
var visual_scale: Vector2 = Vector2.ONE
var visual_tilt: float = 0.0
var _cam_lookahead: Vector2 = Vector2.ZERO
var _swing_flash: float = 0.0
var _hurt_invuln: float = 0.0
var _current_aim: Vector2 = Vector2.RIGHT

func _ready() -> void:
	add_to_group("player")
	JuiceManager.register_camera(camera)
	health.max_hp = 5
	health.reset()

	movement.jumped.connect(_on_jumped)
	movement.bhopped.connect(_on_bhopped)
	movement.wall_jumped.connect(_on_wall_jumped)
	movement.dashed.connect(_on_dashed)
	movement.phase_dashed.connect(_on_phase_dashed)
	movement.phase_evaded.connect(_on_phase_evaded)
	movement.dash_jumped.connect(_on_dash_jumped)
	movement.landed.connect(_on_landed)
	combat.attack_started.connect(_on_attack_started)
	combat.pogo_bounced.connect(_on_pogo_bounced)
	parry.parry_started.connect(_on_parry_started)
	parry.parry_normal.connect(_on_parry_normal)
	parry.parry_perfect.connect(_on_parry_perfect)
	health.died.connect(_on_player_died)

func try_parry_incoming(kind: String, source: Node) -> String:
	return parry.evaluate_incoming(kind, source)

func try_phase_evade() -> bool:
	if not movement.is_phase_evading():
		return false
	movement.trigger_phase_evade()
	return true

func receive_enemy_hit(amount: int, knockback: Vector2) -> void:
	if _hurt_invuln > 0.0:
		return
	_hurt_invuln = 0.65
	health.take_damage(amount, knockback, true)
	velocity = knockback
	JuiceManager.hitstop(0.06)
	JuiceManager.shake(6.5)
	JuiceManager.play_hit_sfx(1, false)
	emit_signal("tech_triggered", "受击! HP: %d/%d" % [max(health.hp, 0), health.max_hp])

func _on_player_died(_pos: Vector2) -> void:
	# 练习场自动回满血，不打断手感调试
	health.reset()
	_hurt_invuln = 0.8
	emit_signal("tech_triggered", "练习场自动回满血")

func _physics_process(delta: float) -> void:
	_hurt_invuln = max(0.0, _hurt_invuln - delta)

	var input_x = Input.get_axis("move_left", "move_right")
	var down_held = Input.is_action_pressed("aim_down")
	var jump_pressed = Input.is_action_just_pressed("jump")
	var jump_held = Input.is_action_pressed("jump")
	var dash_pressed = Input.is_action_just_pressed("dash")
	var attack_pressed = Input.is_action_just_pressed("attack")
	var parry_pressed = Input.is_action_just_pressed("parry")

	_current_aim = _get_keyboard_aim(input_x)

	if parry_pressed:
		parry.try_parry()
	parry.tick(delta)

	combat.tick(delta, attack_pressed, _current_aim)
	movement.tick(delta, input_x, down_held, jump_pressed, jump_held, dash_pressed)

	# 同步下蹲碰撞箱高度（脚底紧贴地面）
	var rect_shape = col_shape.shape as RectangleShape2D
	if rect_shape:
		if movement.is_crouching:
			rect_shape.size = Vector2(14, 13)
			col_shape.position = Vector2(0, 4.5)
		else:
			rect_shape.size = Vector2(14, 22)
			col_shape.position = Vector2.ZERO

	_swing_flash = max(0.0, _swing_flash - delta)
	var target_scale = Vector2(1.22, 0.58) if movement.is_crouching else (Vector2(0.84, 1.18) if movement.is_fast_falling else Vector2.ONE)
	visual_scale = visual_scale.lerp(target_scale, 18.0 * delta)
	var target_tilt = clamp(velocity.x / 1800.0, -0.22, 0.22)
	visual_tilt = lerpf(visual_tilt, target_tilt, 18.0 * delta)

	var target_ahead = Vector2(clamp(velocity.x * 0.14, -55.0, 55.0), clamp(velocity.y * 0.05, -20.0, 25.0))
	_cam_lookahead = _cam_lookahead.lerp(target_ahead, 6.0 * delta)
	camera.position = _cam_lookahead

	queue_redraw()

func _get_keyboard_aim(input_x: float) -> Vector2:
	if Input.is_action_pressed("aim_up"):
		return Vector2.UP
	if Input.is_action_pressed("aim_down") and not is_on_floor():
		return Vector2.DOWN
	var dir_x = sign(input_x) if input_x != 0.0 else movement.facing
	return Vector2(dir_x, 0.0)

func _on_parry_started() -> void:
	visual_scale = Vector2(1.18, 0.9)

func _on_parry_normal(_kind: String, _source: Node) -> void:
	visual_scale = Vector2(1.3, 0.78)
	JuiceManager.hitstop(0.06)
	JuiceManager.shake(4.5)
	JuiceManager.spawn_shockwave(get_parent(), global_position, 34.0, 3.5, Color(0.35, 0.95, 1.0), 0.18)
	JuiceManager.spawn_burst(get_parent(), global_position, _current_aim, Color(0.5, 0.98, 1.0), 10, 0.2)
	JuiceManager.play_parry_sfx(false)
	emit_signal("tech_triggered", "普通弹反 GUARD!")

func _on_parry_perfect(_kind: String, _source: Node) -> void:
	# 精准弹反超高正反馈：满重斩 + 刷新空中机动 + 强顿帧 + 金色冲击波 + 清亮金属“叮！”
	visual_scale = Vector2(1.48, 0.68)
	combat.grant_heavy_ready()
	movement.refresh_air_mobility()
	JuiceManager.hitstop(0.13)
	JuiceManager.shake(9.5)
	JuiceManager.spawn_shockwave(get_parent(), global_position, 56.0, 6.0, Color(1.0, 0.9, 0.25), 0.25)
	JuiceManager.spawn_burst(get_parent(), global_position, _current_aim, Color(1.0, 0.92, 0.3), 18, 0.3, 1.35)
	JuiceManager.play_parry_sfx(true)
	emit_signal("tech_triggered", "精准弹反 PERFECT! (重斩就绪!)")

func _on_attack_started(combo_step: int, _aim: Vector2) -> void:
	_swing_flash = 0.09
	visual_scale = Vector2(1.38, 0.72) if combo_step == 3 else Vector2(1.22, 0.84)
	if combo_step == 3:
		emit_signal("tech_triggered", "三段重斩!")

func _on_pogo_bounced() -> void:
	movement.refresh_air_mobility()
	visual_scale = Vector2(0.72, 1.38)
	emit_signal("tech_triggered", "下劈弹跳 POGO!")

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

func _on_phase_dashed(dir: Vector2) -> void:
	visual_scale = Vector2(1.55, 0.52)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 6), -dir, Color(0.7, 0.38, 1.0), 10, 0.22)

func _on_phase_evaded() -> void:
	JuiceManager.hitstop(0.045)
	JuiceManager.shake(3.0)
	JuiceManager.spawn_shockwave(get_parent(), global_position, 32.0, 3.0, Color(0.75, 0.4, 1.0), 0.16)
	JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(0.75, 0.5, 1.0), 12, 0.22)
	JuiceManager.play_phase_sfx()
	emit_signal("tech_triggered", "极限瞬身 PHASE EVADE! (冲刺CD-50%)")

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

	var body_col = Color(0.22, 0.25, 0.36) if movement.is_overdrive() else Color(0.16, 0.19, 0.28)
	if movement.is_phase_evading():
		body_col = Color(0.55, 0.35, 1.0, 0.48)
	if health.is_flashing():
		body_col = Color(1.0, 0.35, 0.4)
	draw_rect(Rect2(top_left, sz), body_col)

	var scarf_col = Color(0.8, 0.55, 1.0) if movement.is_phase_evading() else (Color(1.0, 0.85, 0.25) if movement.is_overdrive() else Color(0.2, 0.95, 1.0))
	var eye_offset = 3.0 * movement.facing
	draw_rect(Rect2(top_left.x, top_left.y + 5.0, sz.x, 4.0), scarf_col)
	draw_rect(Rect2(eye_offset - 1.5, top_left.y + 6.0, 3.0, 2.0), Color(1.0, 1.0, 1.0))

	# 弹反光环（金色=精准窗口，青色=普通窗口）
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if parry.is_active():
		var ring_col = Color(1.0, 0.92, 0.25, 0.9) if parry.is_in_perfect_window() else Color(0.3, 0.9, 1.0, 0.65)
		draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 24, ring_col, 2.5 if parry.is_in_perfect_window() else 1.8, false)

	# 指向当前攻击方向的武士刀轮廓（重斩就绪时刀身泛品红光）
	var heavy_glow = combat.is_heavy_ready() or (_swing_flash > 0.0 and combat.combo_step == 3)
	var blade_col = Color(1.0, 0.35, 0.85) if heavy_glow else Color(0.85, 0.98, 1.0)
	draw_line(_current_aim * 4.0, _current_aim * (20.0 if heavy_glow else 18.0), blade_col, 2.5 if heavy_glow else 2.0)
