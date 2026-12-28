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

func hp_ratio() -> float:
	return clamp(float(hp) / float(max(max_hp, 1)), 0.0, 1.0)

func _process(delta: float) -> void:
	if flash_timer > 0.0:
		flash_timer = max(0.0, flash_timer - delta)
	# 第 4 层反馈：受击压扁后弹性回正
	visual_scale = visual_scale.lerp(Vector2.ONE, 16.0 * delta)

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

	var applied_kb = knockback / max(knockback_resist, 0.1)
	emit_signal("damaged", amount, applied_kb, is_heavy)

	if hp <= 0:
		is_dead = true
		var pos = parent_node.global_position if parent_node is Node2D else Vector2.ZERO
		emit_signal("died", pos)
		return true
	return false
