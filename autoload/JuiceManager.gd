extends Node

const VfxNodeScript = preload("res://vfx/VfxNode.gd")

var _camera: Camera2D = null
var _shake_strength: float = 0.0
var _shake_decay: float = 36.0
var _hitstop_timer: float = 0.0

func register_camera(cam: Camera2D) -> void:
	_camera = cam

func hitstop(duration: float, time_scale: float = 0.06) -> void:
	if duration <= 0.0:
		return
	Engine.time_scale = time_scale
	_hitstop_timer = max(_hitstop_timer, duration)

func shake(amount: float) -> void:
	_shake_strength = max(_shake_strength, amount)

func spawn_afterimage(parent: Node, pos: Vector2, size: Vector2, col: Color, duration: float = 0.16) -> void:
	if not is_instance_valid(parent):
		return
	var vfx = VfxNodeScript.new()
	vfx.setup_afterimage(pos, size, col, duration)
	parent.add_child(vfx)

func spawn_burst(parent: Node, pos: Vector2, dir: Vector2, col: Color, count: int = 8, duration: float = 0.22) -> void:
	if not is_instance_valid(parent):
		return
	var vfx = VfxNodeScript.new()
	vfx.setup_burst(pos, dir, col, count, duration)
	parent.add_child(vfx)

func _process(delta: float) -> void:
	if _hitstop_timer > 0.0:
		var real_delta = delta / max(Engine.time_scale, 0.01)
		_hitstop_timer -= real_delta
		if _hitstop_timer <= 0.0:
			Engine.time_scale = 1.0

	if is_instance_valid(_camera):
		if _shake_strength > 0.0:
			_camera.offset = Vector2(
				randf_range(-_shake_strength, _shake_strength),
				randf_range(-_shake_strength, _shake_strength)
			)
			_shake_strength = move_toward(_shake_strength, 0.0, _shake_decay * delta)
		else:
			_camera.offset = Vector2.ZERO
