extends Node
class_name SkillBase

signal skill_cast(skill_name: String)
signal cooldown_changed(remaining: float, max_cd: float)

# 所有角色 I 原生技能与 K 进化路线技能的统一基类（乐高式插拔，绝不耦合底层）
@export var skill_name: String = "未命名技能"
@export var base_cooldown: float = 5.0
@export var kill_cd_refund: float = 1.5
@export var parry_cd_refund: float = 1.5

var cooldown_remaining: float = 0.0

func is_ready() -> bool:
	return cooldown_remaining <= 0.0

func get_cd_remaining() -> float:
	return cooldown_remaining

func get_cd_ratio() -> float:
	if base_cooldown <= 0.01:
		return 0.0
	return clamp(cooldown_remaining / base_cooldown, 0.0, 1.0)

func tick(delta: float) -> void:
	if cooldown_remaining > 0.0:
		cooldown_remaining = max(0.0, cooldown_remaining - delta)
		emit_signal("cooldown_changed", cooldown_remaining, base_cooldown)

func reduce_cooldown(seconds: float) -> void:
	if cooldown_remaining <= 0.0 or seconds <= 0.0:
		return
	cooldown_remaining = max(0.0, cooldown_remaining - seconds)
	emit_signal("cooldown_changed", cooldown_remaining, base_cooldown)

func on_enemy_killed() -> void:
	reduce_cooldown(kill_cd_refund)

func on_perfect_parry() -> void:
	reduce_cooldown(parry_cd_refund)

# 子类重写 _execute(ctx) 实现具体技能逻辑，返回 true 代表释放成功并进入冷却
func try_cast(ctx: Dictionary) -> bool:
	if not is_ready():
		return false
	if _execute(ctx):
		cooldown_remaining = base_cooldown
		emit_signal("skill_cast", skill_name)
		emit_signal("cooldown_changed", cooldown_remaining, base_cooldown)
		return true
	return false

func _execute(_ctx: Dictionary) -> bool:
	return false
