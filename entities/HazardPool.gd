extends Node2D
class_name HazardPool

# 地下废料毒酸池（Step 4.4 双向环境杀 + 0.3s 进毒宽限预警）
@export var pool_size: Vector2 = Vector2(360, 18)
const PLAYER_GRACE_TIME: float = 0.30
const PLAYER_HURT_CD: float = 0.65
const ENEMY_HURT_CD: float = 0.65

var _hurt_cd: float = 0.0
var _player_grace: float = 0.0
var _player_in_pool: bool = false
var _enemy_cds: Dictionary = {}

func _ready() -> void:
	add_to_group("hazard_pools")
	z_index = 4
	queue_redraw()

func get_pool_rect() -> Rect2:
	return Rect2(global_position, pool_size)

func _physics_process(delta: float) -> void:
	_hurt_cd = max(0.0, _hurt_cd - delta)
	var r = get_pool_rect()

	# 1. 玩家判定：先给 0.3s 预警宽限，再跳第一段伤害
	var someone_in = false
	for p in get_tree().get_nodes_in_group("player"):
		if not is_instance_valid(p):
			continue
		if "health" in p and p.health and p.health.is_dead:
			continue
		var foot = p.global_position + Vector2(0, 10)
		if r.has_point(foot):
			someone_in = true
			if not _player_in_pool:
				_player_in_pool = true
				_player_grace = PLAYER_GRACE_TIME
				JuiceManager.spawn_burst(get_parent(), foot, Vector2.UP, Color(0.55, 1.0, 0.35), 6, 0.22, 0.9)
			if _player_grace > 0.0:
				_player_grace = max(0.0, _player_grace - delta)
			elif _hurt_cd <= 0.0:
				_hurt_cd = PLAYER_HURT_CD
				if p.has_method("receive_enemy_hit"):
					p.receive_enemy_hit(1, Vector2(p.velocity.x * 0.4, -390.0), "毒液排污池")
				if p.movement:
					p.movement.refresh_air_mobility()
				JuiceManager.spawn_burst(get_parent(), foot, Vector2.UP, Color(0.35, 1.0, 0.3), 12, 0.26, 1.1)
	if not someone_in:
		_player_in_pool = false
		_player_grace = 0.0

	# 2. 敌人判定（双向环境杀）：怪掉进毒池同样持续扣血
	var to_erase: Array = []
	for eid in _enemy_cds.keys():
		if not is_instance_valid(eid):
			to_erase.append(eid)
		else:
			_enemy_cds[eid] = max(0.0, float(_enemy_cds[eid]) - delta)
	for eid in to_erase:
		_enemy_cds.erase(eid)

	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var half_h = enemy.body_size.y * 0.5 if "body_size" in enemy else 11.0
		var efoot = enemy.global_position + Vector2(0, half_h)
		if r.grow(4.0).has_point(efoot):
			if float(_enemy_cds.get(enemy, 0.0)) <= 0.0:
				_enemy_cds[enemy] = ENEMY_HURT_CD
				h.take_damage(1, Vector2(0.0, -90.0), false)
				JuiceManager.spawn_burst(get_parent(), efoot, Vector2.UP, Color(0.35, 1.0, 0.3), 8, 0.22, 0.9)

	queue_redraw()

func _draw() -> void:
	var t = Time.get_ticks_msec() * 0.005
	var warn = _player_in_pool and _player_grace > 0.0
	var base_col = Color(0.32, 0.92, 0.24, 0.90) if warn else Color(0.14, 0.68, 0.22, 0.82)
	draw_rect(Rect2(Vector2.ZERO, pool_size), base_col)
	var top_col = Color(1.0, 0.95, 0.35, 0.98) if warn else Color(0.45, 1.0, 0.35, 0.95)
	draw_rect(Rect2(Vector2.ZERO, Vector2(pool_size.x, 3.0)), top_col)
	var bx = 18.0
	var idx = 0
	while bx < pool_size.x - 12.0:
		var bob = sin(t + float(idx) * 1.3) * 3.0
		draw_circle(Vector2(bx, 5.0 + bob), 2.2, Color(0.75, 1.0, 0.55, 0.75))
		bx += 34.0
		idx += 1
