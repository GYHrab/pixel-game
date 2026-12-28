extends CharacterBody2D
class_name TestDummy

@export var is_heavy: bool = false
@export var respawn_delay: float = 2.0

@onready var health: HealthComponent = $HealthComponent

var spawn_pos: Vector2 = Vector2.ZERO
var body_size: Vector2 = Vector2(14, 22)
var _respawn_timer: float = 0.0
var _hitstun_timer: float = 0.0
var _patrol_dir: float = 1.0
var _patrol_timer: float = 0.0

const GRAVITY: float = 1100.0

func _ready() -> void:
	add_to_group("enemies")
	spawn_pos = global_position
	if is_heavy:
		body_size = Vector2(20, 28)
		health.max_hp = 6
		health.knockback_resist = 1.45
	else:
		body_size = Vector2(14, 22)
		health.max_hp = 3
		health.knockback_resist = 1.0
	health.reset()
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	queue_redraw()

func get_health() -> HealthComponent:
	return health

func _on_damaged(_amount: int, knockback: Vector2, is_heavy_hit: bool) -> void:
	velocity = knockback
	_hitstun_timer = 0.28 if is_heavy_hit else 0.18
	queue_redraw()

func _on_died(_pos: Vector2) -> void:
	visible = false
	$CollisionShape2D.set_deferred("disabled", true)
	_respawn_timer = respawn_delay

func _physics_process(delta: float) -> void:
	if health.is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			global_position = spawn_pos
			velocity = Vector2.ZERO
			health.reset()
			visible = true
			$CollisionShape2D.disabled = false
			JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(0.5, 0.9, 1.0), 8, 0.2)
		return

	if not is_on_floor():
		velocity.y += GRAVITY * delta

	if _hitstun_timer > 0.0:
		_hitstun_timer -= delta
		var fric = 650.0 if is_on_floor() else 140.0
		velocity.x = move_toward(velocity.x, 0.0, fric * delta)
	else:
		# 轻微左右巡逻，方便测试追击和连招
		_patrol_timer += delta
		if _patrol_timer > 1.8 or is_on_wall():
			_patrol_dir = -_patrol_dir
			_patrol_timer = 0.0
		var spd = 25.0 if is_heavy else 45.0
		velocity.x = move_toward(velocity.x, _patrol_dir * spd, 420.0 * delta)

	move_and_slide()
	queue_redraw()

func _draw() -> void:
	if health.is_dead:
		return
	var sc = health.visual_scale
	var sz = Vector2(body_size.x * sc.x, body_size.y * sc.y)
	var top_left = Vector2(-sz.x * 0.5, body_size.y * 0.5 - sz.y)

	# 普通怪不画血条；用受击闪白 + 残血微暗色提示受伤
	var col = Color(1.0, 0.48, 0.16) if is_heavy else Color(0.95, 0.22, 0.42)
	if health.hp_ratio() <= 0.4:
		col = col.darkened(0.28)
	if health.is_flashing():
		col = Color(1.0, 1.0, 1.0)

	draw_rect(Rect2(top_left, sz), col)
	# 眼睛
	var eye_x = 2.5 * _patrol_dir
	var eye_col = Color(1.0, 0.2, 0.2) if health.is_flashing() else Color(0.08, 0.08, 0.12)
	draw_rect(Rect2(Vector2(eye_x - 2.0, top_left.y + 6.0), Vector2(4.0, 3.0)), eye_col)

	# 仅 Boss 开启 show_hp_bar 时才绘制血条
	if health.show_hp_bar:
		var bar_w = sz.x + 8.0
		draw_rect(Rect2(-bar_w * 0.5, top_left.y - 8.0, bar_w, 3.0), Color(0.15, 0.15, 0.2))
		draw_rect(Rect2(-bar_w * 0.5, top_left.y - 8.0, bar_w * health.hp_ratio(), 3.0), Color(1.0, 0.3, 0.35))
