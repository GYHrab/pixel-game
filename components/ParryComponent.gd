extends Node
class_name ParryComponent

signal parry_started()
signal parry_normal(kind: String, source: Node)
signal parry_perfect(kind: String, source: Node)
signal parry_whiffed()

# 两档弹反参数（全部外置给 @export 与 F1 开发者面板）
@export var perfect_window: float = 0.13   # 精准弹反窗口（前 0.13s，只有精准弹反才清零冷却支持连弹！）
@export var normal_window: float = 0.24    # 普通弹反总窗口（0.13s ~ 0.24s 为普通格挡，不再清零冷却！）
@export var normal_cooldown: float = 0.38  # 普通格挡后的冷却（防无脑连按 L 无限普通防反！）
@export var whiff_cooldown: float = 0.62   # 弹空后摇冷却（防狂按 L 赖招）
@export var parry_radius: float = 42.0     # 弹反判定半径

var active_elapsed: float = -1.0  # < 0 表示未处于弹反态
var cooldown_timer: float = 0.0
var _succeeded_this_cast: bool = false
var _whiff_streak: int = 0        # 连续弹空次数（只狼式防狂按：连空惩罚拉长冷却、压窄精准窗）
var _whiff_decay_timer: float = 0.0

func is_active() -> bool:
	return active_elapsed >= 0.0

func get_effective_perfect_window() -> float:
	var bonus = 0.04 if SaveManager.has_evo_node("cyber_1") else 0.0
	var base_w = perfect_window + bonus
	# 连续弹空防抖：第 2 次起精准窗逐级缩窄，彻底堵死瞎按 L 碰瓷精准弹反！
	if _whiff_streak >= 2:
		base_w *= 0.55
	elif _whiff_streak == 1:
		base_w *= 0.78
	return base_w

func is_in_perfect_window() -> bool:
	return active_elapsed >= 0.0 and active_elapsed <= get_effective_perfect_window()

func cancel_for_attack() -> void:
	# 普攻打断弹反架势：立刻撤掉弹反盾并按弹空惩罚进冷却，彻底堵死「L+J 边砍边防 / 普攻取消弹反后摇」漏洞！
	if active_elapsed >= 0.0:
		active_elapsed = -1.0
		if not _succeeded_this_cast:
			_whiff_streak = min(_whiff_streak + 1, 3)
			_whiff_decay_timer = 1.6
			cooldown_timer = max(cooldown_timer, whiff_cooldown + float(_whiff_streak - 1) * 0.16)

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
	if _whiff_decay_timer > 0.0:
		_whiff_decay_timer = max(0.0, _whiff_decay_timer - delta)
		if _whiff_decay_timer <= 0.0:
			_whiff_streak = 0
	if active_elapsed >= 0.0:
		active_elapsed += delta
		if active_elapsed >= normal_window:
			active_elapsed = -1.0
			if not _succeeded_this_cast:
				_whiff_streak = min(_whiff_streak + 1, 3)
				_whiff_decay_timer = 1.6
				cooldown_timer = whiff_cooldown + float(_whiff_streak - 1) * 0.16
				emit_signal("parry_whiffed")

# 统一供外部攻击/子弹调用的弹反结算接口：返回 "perfect" / "normal" / "none"
func evaluate_incoming(kind: String, source: Node) -> String:
	if not is_active():
		return "none"
	var tier = "perfect" if active_elapsed <= get_effective_perfect_window() else "normal"
	_succeeded_this_cast = true
	_whiff_streak = 0
	_whiff_decay_timer = 0.0
	active_elapsed = -1.0
	if tier == "perfect":
		# 只有真正的【精准弹反】才清零冷却，奖励高手帅气连弹！
		cooldown_timer = 0.0
		emit_signal("parry_perfect", kind, source)
	else:
		# 普通格挡仍有 0.38s 冷却，彻底堵死狂按 L 无限格挡赖招！
		cooldown_timer = normal_cooldown
		emit_signal("parry_normal", kind, source)
	return tier
