extends Node
class_name ParryComponent

signal parry_started()
signal parry_normal(kind: String, source: Node)
signal parry_perfect(kind: String, source: Node)
signal parry_whiffed()

# 两档弹反参数（全部外置给 @export 与 F1 开发者面板）
@export var perfect_window: float = 0.14   # 精准弹反窗口（前 0.14s）
@export var normal_window: float = 0.30    # 普通弹反总窗口（0.14s ~ 0.30s 为普通格挡）
@export var whiff_cooldown: float = 0.42   # 弹空后摇冷却（防无脑狂按）
@export var parry_radius: float = 42.0     # 弹反判定半径

var active_elapsed: float = -1.0  # < 0 表示未处于弹反态
var cooldown_timer: float = 0.0
var _succeeded_this_cast: bool = false

func is_active() -> bool:
	return active_elapsed >= 0.0

func get_effective_perfect_window() -> float:
	var bonus = 0.04 if SaveManager.has_evo_node("cyber_1") else 0.0
	return perfect_window + bonus

func is_in_perfect_window() -> bool:
	return active_elapsed >= 0.0 and active_elapsed <= get_effective_perfect_window()

func try_parry() -> bool:
	if is_active() or cooldown_timer > 0.0:
		return false
	active_elapsed = 0.0
	_succeeded_this_cast = false
	emit_signal("parry_started")
	return true

func tick(delta: float) -> void:
	if cooldown_timer > 0.0:
		cooldown_timer = max(0.0, cooldown_timer - delta)
	if active_elapsed >= 0.0:
		active_elapsed += delta
		if active_elapsed >= normal_window:
			active_elapsed = -1.0
			if not _succeeded_this_cast:
				cooldown_timer = whiff_cooldown
				emit_signal("parry_whiffed")

# 统一供外部攻击/子弹调用的弹反结算接口：返回 "perfect" / "normal" / "none"
func evaluate_incoming(kind: String, source: Node) -> String:
	if not is_active():
		return "none"
	var tier = "perfect" if active_elapsed <= get_effective_perfect_window() else "normal"
	_succeeded_this_cast = true
	# 成功弹反立刻结束当前窗口并清零冷却，支持连续弹反连击！
	active_elapsed = -1.0
	cooldown_timer = 0.0
	if tier == "perfect":
		emit_signal("parry_perfect", kind, source)
	else:
		emit_signal("parry_normal", kind, source)
	return tier
