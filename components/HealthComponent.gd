extends Node
class_name HealthComponent

signal damaged(amount: int, knockback: Vector2, is_heavy: bool)
signal died(pos: Vector2)

@export var max_hp: int = 3
@export var show_hp_bar: bool = false  # 普通小怪默认关闭，仅 Boss 开启
@export var flash_duration: float = 0.10
@export var knockback_resist: float = 1.0

var hp: int = 3
var flash_timer: float = 0.0
var visual_scale: Vector2 = Vector2.ONE
var is_dead: bool = false

func _ready() -> void:
	hp = max_hp

func reset() -> void:
	hp = max_hp
	flash_timer = 0.0
	visual_scale = Vector2.ONE
	is_dead = false

func is_flashing() -> bool:
	return flash_timer > 0.0

func get_flash_stage() -> int:
	# 3 = 纯白第一帧, 2 = 亮红过渡, 1 = 深红血肉余闪, 0 = 正常（3 段受击闪）
	if flash_timer <= 0.0:
		return 0
	var r: float = flash_timer / maxf(flash_duration, 0.001)
	if r > 0.66:
		return 3
	if r > 0.33:
		return 2
	return 1

func hp_ratio() -> float:
	return clamp(float(hp) / float(max(max_hp, 1)), 0.0, 1.0)

func _process(delta: float) -> void:
	# 用真实时间驱动受击白闪，确保顿帧/卡肉期间敌人依然锐利白闪！
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	if flash_timer > 0.0:
		flash_timer = maxf(0.0, flash_timer - real_dt)
	visual_scale = visual_scale.lerp(Vector2.ONE, minf(1.0, 16.0 * real_dt))

func take_damage(amount: int, knockback: Vector2, is_heavy: bool = false) -> bool:
	if is_dead:
		return false
	hp -= amount
	flash_timer = flash_duration
	# 压扁形变（重击形变更大）
	visual_scale = Vector2(1.55, 0.55) if is_heavy else Vector2(1.35, 0.68)

	var parent_node = get_parent()
	if parent_node is Node2D:
		JuiceManager.spawn_damage_number(parent_node.get_parent(), parent_node.global_position, amount, is_heavy)
		# 登记最近受击目标，供局部顿帧只冻结攻受双方
		JuiceManager.mark_hit_actor(parent_node)

	var applied_kb = knockback / max(knockback_resist, 0.1)
	emit_signal("damaged", amount, applied_kb, is_heavy)

	if hp <= 0:
		is_dead = true
		var pos = parent_node.global_position if parent_node is Node2D else Vector2.ZERO
		emit_signal("died", pos)
		return true
	return false
