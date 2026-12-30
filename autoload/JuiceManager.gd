extends Node

const VfxNodeScript = preload("res://vfx/VfxNode.gd")

# 全局打击感开关与倍率（可由 F1 开发者面板实时调整）
var hitstop_mult: float = 1.0
var shake_mult: float = 1.0
var camera_zoom: float = 1.48:
	set(v):
		camera_zoom = v
		if is_instance_valid(_camera):
			_camera.zoom = Vector2(v, v)
var show_damage_numbers: bool = false
var sfx_enabled: bool = true

var _camera: Camera2D = null
var _trauma: float = 0.0
const MAX_SHAKE_OFFSET: float = 8.4   # 震屏幅度较旧版线性抖动收敛 ~40%，搭配 Trauma² 平方衰减厚重不晕屏
const TRAUMA_DECAY: float = 2.65
var _hitstop_timer: float = 0.0
var _slowmo_timer: float = 0.0
var _slowmo_scale: float = 0.28

# VFX 对象池（消除高频残影/火花每帧 new + queue_free 的 GC 抖动！）
var _vfx_pool: Array[Node2D] = []
const MAX_VFX_POOL: int = 96

# 纯代码合成的分层音效缓存（低频重击 + 中频碎裂 + 高频刀风 + 金属弹反）
var _sfx_swing: AudioStreamWAV = null
var _sfx_hit_light: AudioStreamWAV = null
var _sfx_hit_heavy: AudioStreamWAV = null
var _sfx_kill: AudioStreamWAV = null
var _sfx_parry_normal: AudioStreamWAV = null
var _sfx_parry_perfect: AudioStreamWAV = null
var _sfx_phase_evade: AudioStreamWAV = null
var _sfx_charge_ready: AudioStreamWAV = null
var _sfx_charge_release: AudioStreamWAV = null
var _sfx_blink_slash: AudioStreamWAV = null
var _sfx_door_break: AudioStreamWAV = null
var _audio_pool: Array[AudioStreamPlayer] = []
var _audio_idx: int = 0

func _ready() -> void:
	_build_procedural_sfx()
	for i in range(12):
		var p = AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		_audio_pool.append(p)

func _acquire_vfx() -> Node2D:
	while not _vfx_pool.is_empty():
		var n = _vfx_pool.pop_back()
		if is_instance_valid(n):
			n.visible = true
			n.set_process(true)
			n.z_index = 0
			return n
	var fresh = VfxNodeScript.new()
	fresh.pooled = true
	return fresh

func recycle_vfx(node: Node2D) -> void:
	if not is_instance_valid(node):
		return
	if node.get_parent():
		node.get_parent().remove_child(node)
	if _vfx_pool.size() < MAX_VFX_POOL:
		node.visible = false
		node.set_process(false)
		_vfx_pool.append(node)
	else:
		node.queue_free()

func register_camera(cam: Camera2D) -> void:
	_camera = cam
	if is_instance_valid(_camera):
		camera_zoom = _camera.zoom.x

func hitstop(duration: float, time_scale: float = 0.05) -> void:
	var eff = duration * hitstop_mult
	if eff <= 0.001:
		return
	Engine.time_scale = time_scale
	_hitstop_timer = max(_hitstop_timer, eff)

func trigger_slowmo(duration: float = 0.42, scale_val: float = 0.28) -> void:
	_slowmo_scale = scale_val
	_slowmo_timer = max(_slowmo_timer, duration)
	if _hitstop_timer <= 0.0:
		Engine.time_scale = _slowmo_scale

func is_in_hitstop() -> bool:
	return _hitstop_timer > 0.0

func is_in_slowmo() -> bool:
	return _slowmo_timer > 0.0

func shake(amount: float) -> void:
	var eff = amount * shake_mult
	if eff <= 0.0:
		return
	# 将旧版 1..14 强度平滑映射进 0..1 Trauma 空间，采用 Trauma² 平方曲线输出偏移
	var add_t = clamp(eff / 13.5, 0.04, 0.85)
	_trauma = clamp(max(_trauma, add_t * 0.85) + add_t * 0.30, 0.0, 1.0)

func spawn_afterimage(parent: Node, pos: Vector2, size: Vector2, col: Color, duration: float = 0.16) -> void:
	if not is_instance_valid(parent):
		return
	var vfx = _acquire_vfx()
	vfx.setup_afterimage(pos, size, col, duration)
	parent.add_child(vfx)

func spawn_burst(parent: Node, pos: Vector2, dir: Vector2, col: Color, count: int = 8, duration: float = 0.22, speed_mult: float = 1.0) -> void:
	if not is_instance_valid(parent):
		return
	var vfx = _acquire_vfx()
	vfx.setup_burst(pos, dir, col, count, duration, speed_mult)
	parent.add_child(vfx)

func spawn_shockwave(parent: Node, pos: Vector2, max_r: float, width: float, col: Color, duration: float = 0.18) -> void:
	if not is_instance_valid(parent):
		return
	var vfx = _acquire_vfx()
	vfx.setup_shockwave(pos, max_r, width, col, duration)
	parent.add_child(vfx)

func spawn_damage_number(parent: Node, pos: Vector2, amount: int, is_heavy: bool) -> void:
	if not show_damage_numbers or not is_instance_valid(parent):
		return
	var vfx = _acquire_vfx()
	var col = Color(1.0, 0.85, 0.25) if is_heavy else Color(1.0, 1.0, 1.0)
	vfx.setup_floating_text(pos, str(amount), col, 14 if is_heavy else 11, 0.45)
	parent.add_child(vfx)

func play_swing_sfx(combo_step: int) -> void:
	if not sfx_enabled or _sfx_swing == null:
		return
	var base_pitch = 1.15 if combo_step < 3 else 0.82
	_play_stream(_sfx_swing, base_pitch + randf_range(-0.08, 0.08), -11.0)

func play_hit_sfx(combo_step: int, is_kill: bool) -> void:
	if not sfx_enabled:
		return
	if is_kill and _sfx_kill != null:
		_play_stream(_sfx_kill, 1.0 + randf_range(-0.08, 0.08), -5.0)
	elif combo_step >= 3 and _sfx_hit_heavy != null:
		_play_stream(_sfx_hit_heavy, 1.0 + randf_range(-0.07, 0.07), -6.0)
	elif _sfx_hit_light != null:
		_play_stream(_sfx_hit_light, 1.05 + randf_range(-0.09, 0.09), -8.0)

func play_parry_sfx(is_perfect: bool) -> void:
	if not sfx_enabled:
		return
	if is_perfect and _sfx_parry_perfect != null:
		_play_stream(_sfx_parry_perfect, 1.0 + randf_range(-0.04, 0.05), -4.0)
	elif _sfx_parry_normal != null:
		_play_stream(_sfx_parry_normal, 1.0 + randf_range(-0.06, 0.06), -7.0)

func play_phase_sfx() -> void:
	if not sfx_enabled or _sfx_phase_evade == null:
		return
	_play_stream(_sfx_phase_evade, 1.0 + randf_range(-0.06, 0.08), -6.0)

func play_charge_ready_sfx(tier: int = 1) -> void:
	if not sfx_enabled or _sfx_charge_ready == null:
		return
	var pitches = [0.85, 1.15, 1.48]
	var p = pitches[clamp(tier - 1, 0, 2)]
	var vol = -9.0 + float(tier) * 1.8
	_play_stream(_sfx_charge_ready, p, vol)

func play_charge_release_sfx(tier: int, is_perfect: bool) -> void:
	if not sfx_enabled or _sfx_charge_release == null:
		return
	var p = 1.12 if is_perfect else (1.18 - float(tier) * 0.1)
	var vol = -3.5 if is_perfect else (-8.5 + float(tier) * 1.5)
	_play_stream(_sfx_charge_release, p, vol)

func play_blink_slash_sfx() -> void:
	if not sfx_enabled or _sfx_blink_slash == null:
		return
	_play_stream(_sfx_blink_slash, 1.0 + randf_range(-0.05, 0.06), -4.0)

func play_door_break_sfx() -> void:
	if not sfx_enabled or _sfx_door_break == null:
		return
	_play_stream(_sfx_door_break, 1.0 + randf_range(-0.08, 0.08), -4.5)

func _play_stream(stream: AudioStreamWAV, pitch: float, vol_db: float) -> void:
	if _audio_pool.is_empty():
		return
	var p = _audio_pool[_audio_idx]
	_audio_idx = (_audio_idx + 1) % _audio_pool.size()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.play()

func _process(delta: float) -> void:
	var real_delta = delta / max(Engine.time_scale, 0.01)
	if _hitstop_timer > 0.0:
		_hitstop_timer = max(0.0, _hitstop_timer - real_delta)
	if _slowmo_timer > 0.0:
		_slowmo_timer = max(0.0, _slowmo_timer - real_delta)

	if _hitstop_timer > 0.0:
		Engine.time_scale = 0.05
	elif _slowmo_timer > 0.0:
		Engine.time_scale = _slowmo_scale
	elif Engine.time_scale != 1.0:
		Engine.time_scale = 1.0

	if is_instance_valid(_camera):
		if _trauma > 0.0:
			var mag = (_trauma * _trauma) * MAX_SHAKE_OFFSET
			_camera.offset = Vector2(
				randf_range(-mag, mag),
				randf_range(-mag, mag)
			)
			_trauma = move_toward(_trauma, 0.0, TRAUMA_DECAY * real_delta)
		elif _camera.offset != Vector2.ZERO:
			_camera.offset = Vector2.ZERO

# ===== 纯代码生成分层打击音效（低频重击 + 中频碎裂 + 高频风声） =====
func _build_procedural_sfx() -> void:
	_sfx_swing = _make_wav(0.11, func(t: float, dur: float) -> float:
		var env = sin(PI * (t / dur))
		return randf_range(-1.0, 1.0) * env * 0.45
	)
	_sfx_hit_light = _make_wav(0.12, func(t: float, dur: float) -> float:
		var env = pow(1.0 - t / dur, 2.2)
		var low = sin(TAU * lerpf(170.0, 55.0, t / dur) * t) * 0.65
		var mid = randf_range(-1.0, 1.0) * 0.45
		return clamp((low + mid) * env, -1.0, 1.0)
	)
	_sfx_hit_heavy = _make_wav(0.20, func(t: float, dur: float) -> float:
		var env = pow(1.0 - t / dur, 1.8)
		var low = sin(TAU * lerpf(145.0, 38.0, t / dur) * t) * 0.85
		var crack = randf_range(-1.0, 1.0) * (0.65 if t < 0.05 else 0.25)
		return clamp((low + crack) * env, -1.0, 1.0)
	)
	_sfx_kill = _make_wav(0.26, func(t: float, dur: float) -> float:
		var env = pow(1.0 - t / dur, 1.6)
		var low = sin(TAU * lerpf(120.0, 30.0, t / dur) * t) * 0.85
		var chime = sin(TAU * 680.0 * t) * pow(1.0 - t / dur, 3.5) * 0.35
		var crack = randf_range(-1.0, 1.0) * 0.45
		return clamp((low + chime + crack) * env, -1.0, 1.0)
	)
	_sfx_parry_normal = _make_wav(0.16, func(t: float, dur: float) -> float:
		var env = pow(1.0 - t / dur, 2.0)
		var clang = sin(TAU * 720.0 * t) * 0.5 + sin(TAU * 1080.0 * t) * 0.3
		var thud = sin(TAU * 160.0 * t) * 0.4
		return clamp((clang + thud) * env, -1.0, 1.0)
	)
	_sfx_parry_perfect = _make_wav(0.32, func(t: float, dur: float) -> float:
		var env = pow(1.0 - t / dur, 1.5)
		# 清亮双频金属“叮——！”共鸣 + 瞬态重击
		var ding = sin(TAU * 1320.0 * t) * 0.55 + sin(TAU * 1980.0 * t) * 0.35 + sin(TAU * 2640.0 * t) * 0.18
		var punch = sin(TAU * lerpf(210.0, 55.0, min(t * 10.0, 1.0)) * t) * (0.65 if t < 0.07 else 0.0)
		return clamp((ding * env + punch), -1.0, 1.0)
	)
	_sfx_phase_evade = _make_wav(0.18, func(t: float, dur: float) -> float:
		var env = sin(PI * (t / dur))
		# 虚空瞬身滑音（高频下扫 + 丝滑风声）
		var sweep = sin(TAU * lerpf(980.0, 320.0, t / dur) * t) * 0.45
		var air = randf_range(-1.0, 1.0) * 0.25
		return clamp((sweep + air) * env, -1.0, 1.0)
	)
	_sfx_charge_ready = _make_wav(0.14, func(t: float, dur: float) -> float:
		var env = pow(1.0 - t / dur, 2.0)
		return clamp((sin(TAU * 1560.0 * t) * 0.45 + sin(TAU * 2340.0 * t) * 0.25) * env, -1.0, 1.0)
	)
	_sfx_charge_release = _make_wav(0.28, func(t: float, dur: float) -> float:
		var env = pow(1.0 - t / dur, 1.4)
		var boom = sin(TAU * lerpf(190.0, 36.0, t / dur) * t) * 0.85
		var slash = randf_range(-1.0, 1.0) * (0.65 if t < 0.08 else 0.2)
		var ring = sin(TAU * 920.0 * t) * pow(1.0 - t / dur, 3.0) * 0.35
		return clamp((boom + slash + ring) * env, -1.0, 1.0)
	)
	_sfx_blink_slash = _make_wav(0.24, func(t: float, dur: float) -> float:
		var env = pow(1.0 - t / dur, 1.5)
		# 高速拔刀空间撕裂音：高频利刃拉啸 + 低频瞬闪爆音
		var zip_wave = sin(TAU * lerpf(1850.0, 420.0, t / dur) * t) * 0.52
		var thump = sin(TAU * lerpf(160.0, 42.0, min(t * 9.0, 1.0)) * t) * (0.75 if t < 0.06 else 0.15)
		var air = randf_range(-1.0, 1.0) * 0.38
		return clamp((zip_wave + thump + air) * env, -1.0, 1.0)
	)
	_sfx_door_break = _make_wav(0.24, func(t: float, dur: float) -> float:
		var env = pow(1.0 - t / dur, 1.7)
		var crash = randf_range(-1.0, 1.0) * (0.85 if t < 0.09 else 0.35)
		var boom = sin(TAU * lerpf(135.0, 34.0, t / dur) * t) * 0.85
		return clamp((crash + boom) * env, -1.0, 1.0)
	)

func _make_wav(duration: float, sample_fn: Callable) -> AudioStreamWAV:
	var rate = 22050
	var count = int(rate * duration)
	var bytes = PackedByteArray()
	bytes.resize(count * 2)
	for i in range(count):
		var t = float(i) / float(rate)
		var val = int(clamp(sample_fn.call(t, duration), -1.0, 1.0) * 32767.0)
		bytes[i * 2] = val & 0xFF
		bytes[i * 2 + 1] = (val >> 8) & 0xFF
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	return wav
