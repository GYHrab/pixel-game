extends Node
class_name UltimateBase

# 终极大招统一基类（U 键 100% 过载能量释放）
# 所有角色的大招继承此类即可插拔替换，视觉演出全部交由独立 UltimateVfx 模块，后续换美术零耦合。

signal energy_changed(current: float, max_energy: float)
signal ultimate_ready()
signal ultimate_started(ult_name: String)
signal ultimate_finished()

@export var ult_name: String = "终极过载"
@export var max_energy: float = 100.0
@export var hit_energy_gain: float = 4.0
@export var heavy_energy_gain: float = 10.0
@export var kill_energy_gain: float = 14.0
@export var perfect_parry_gain: float = 22.0
@export var normal_parry_gain: float = 8.0
@export var phase_evade_gain: float = 18.0

var energy: float = 0.0
var is_casting: bool = false
var _was_ready: bool = false

func is_ready() -> bool:
	return (not is_casting) and energy >= max_energy

func get_ratio() -> float:
	return clamp(energy / max(max_energy, 1.0), 0.0, 1.0)

func add_energy(amount: float) -> void:
	if is_casting or amount <= 0.0:
		return
	var prev = energy
	energy = clamp(energy + amount, 0.0, max_energy)
	if energy != prev:
		emit_signal("energy_changed", energy, max_energy)
	if energy >= max_energy and not _was_ready:
		_was_ready = true
		JuiceManager.play_charge_ready_sfx(3)
		emit_signal("ultimate_ready")

func reset_energy() -> void:
	energy = 0.0
	_was_ready = false
	emit_signal("energy_changed", energy, max_energy)

func try_cast(ctx: Dictionary) -> bool:
	if not is_ready():
		return false
	energy = 0.0
	_was_ready = false
	is_casting = true
	emit_signal("energy_changed", energy, max_energy)
	emit_signal("ultimate_started", ult_name)
	_begin_cast(ctx)
	return true

func tick(delta: float) -> void:
	if is_casting:
		_tick_cast(delta)

# 子类重写以下两个方法实现具体大招时间轴
func _begin_cast(_ctx: Dictionary) -> void:
	_finish_cast()

func _tick_cast(_delta: float) -> void:
	pass

func _finish_cast() -> void:
	is_casting = false
	emit_signal("ultimate_finished")
