extends Node

const VfxNodeScript = preload("res://vfx/VfxNode.gd")
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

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
const MAX_SHAKE_OFFSET: float = 9.5
const TRAUMA_DECAY: float = 2.65
var _cam_kick: Vector2 = Vector2.ZERO
var _zoom_punch: float = 0.0
var _hitstop_timer: float = 0.0
var _slowmo_timer: float = 0.0
var _slowmo_scale: float = 0.28
# 局部顿帧：只冻结登记的主角与受击敌人（真实时间计时），VFX/粒子/其他单位全速运行
var _hitstop_actors: Dictionary = {}
var _recent_hit_actors: Array = []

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
# 三武器独立材质音效组（断刃割肉 / 重锤碎骨闷雷 / 长枪破风透体）
var _sfx_swing_w: Dictionary = {}
var _sfx_hit_w: Dictionary = {}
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

func hitstop(duration: float, time_scale: float = 0.05, actors: Array = []) -> void:
	var eff = duration * hitstop_mult
	if eff <= 0.001:
		return
	_hitstop_timer = max(_hitstop_timer, eff)
	# 不再把 Engine.time_scale 压成 0.05（那会卡死所有粒子与特效）。
	# 改为逐个登记顿帧对象：显式 actors，或 默认[全部玩家 + 最近受击的敌人]。
	var targets: Array = []
	for a in actors:
		if is_instance_valid(a) and not targets.has(a):
			targets.append(a)
	if not targets.is_empty():
		for p in get_tree().get_nodes_in_group("player"):
			if is_instance_valid(p) and not targets.has(p):
				targets.append(p)
	else:
		for p in get_tree().get_nodes_in_group("player"):
			if is_instance_valid(p):
				targets.append(p)
		for a in _recent_hit_actors:
			if is_instance_valid(a) and not targets.has(a):
				targets.append(a)
	_recent_hit_actors.clear()
	for a in targets:
		var id: int = a.get_instance_id()
		_hitstop_actors[id] = maxf(float(_hitstop_actors.get(id, 0.0)), eff)

func mark_hit_actor(node: Object) -> void:
	if not is_instance_valid(node):
		return
	if node.is_in_group("player"):
		return
	if not _recent_hit_actors.has(node):
		_recent_hit_actors.append(node)

func is_actor_frozen(node: Object) -> bool:
	if not is_instance_valid(node):
		return false
	var id: int = node.get_instance_id()
	return _hitstop_actors.has(id) and float(_hitstop_actors[id]) > 0.0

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
	var add_t = clamp(eff / 13.5, 0.04, 0.85)
	_trauma = clamp(max(_trauma, add_t * 0.85) + add_t * 0.30, 0.0, 1.0)

func kick_camera(dir: Vector2, strength_px: float = 5.5) -> void:
	var d := dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
	_cam_kick = (_cam_kick + d * strength_px * shake_mult).limit_length(11.0)

func punch_zoom(amount: float = 0.055) -> void:
	_zoom_punch = clampf(maxf(_zoom_punch, amount * shake_mult), 0.0, 0.14)

func spawn_flesh_hit(parent: Node, pos: Vector2, hit_dir: Vector2, intensity: int = 1, is_kill: bool = false) -> void:
	if not is_instance_valid(parent):
		return
	var d := hit_dir.normalized() if hit_dir.length() > 0.01 else Vector2.RIGHT
	# 真实像素逐帧飙血精灵表（替代代码多边形血花）
	var sc := 1.0 + 0.22 * float(clampi(intensity, 1, 3) - 1) + (0.25 if is_kill else 0.0)
	PixelVfxScript.play(parent, "hit_flesh_blood", pos, d.angle(), false, sc, Color.WHITE, 1.0, 0.72, 0.0, 8)
	# 向受击后方地面与墙面投射持久血渍（《武士零》式战场留血！）
	if parent is Node2D:
		var n2d := parent as Node2D
		if n2d.get_world_2d() != null:
			var space: PhysicsDirectSpaceState2D = n2d.get_world_2d().direct_space_state
			var splat_count: int = 3 if is_kill else (2 if intensity >= 2 else 1)
			for i in range(splat_count):
				var probe_x: float = pos.x + d.x * randf_range(10.0, 44.0) + randf_range(-10.0, 10.0)
				var rq := PhysicsRayQueryParameters2D.create(Vector2(probe_x, pos.y - 4.0), Vector2(probe_x, pos.y + 72.0), 9)
				var hit: Dictionary = space.intersect_ray(rq)
				if not hit.is_empty():
					var sp = _acquire_vfx()
					sp.setup_blood_splat(hit.position + Vector2(0.0, -0.5), 22.0 if is_kill else 14.0, false, 7.0)
					parent.add_child(sp)
			# 后方实墙溅血
			var wq := PhysicsRayQueryParameters2D.create(pos, pos + d * 48.0, 1)
			var whit: Dictionary = space.intersect_ray(wq)
			if not whit.is_empty():
				var wsp = _acquire_vfx()
				wsp.setup_blood_splat(whit.position - d * 0.5, 18.0 if is_kill else 11.0, true, 7.0)
				parent.add_child(wsp)

func spawn_afterimage(parent: Node, pos: Vector2, size: Vector2, col: Color, duration: float = 0.16) -> void:
	if not is_instance_valid(parent):
		return
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty() and is_instance_valid(players[0]) and players[0].has_method("spawn_pixel_ghost"):
		var p0: Node2D = players[0]
		if pos.distance_to(p0.global_position) <= 260.0:
			p0.spawn_pixel_ghost(parent, pos, col, duration)
			return
	var vfx = _acquire_vfx()
	vfx.setup_afterimage(pos, size, col, duration)
	parent.add_child(vfx)

func spawn_ground_eruption(parent: Node, pos: Vector2, dir_x: float, max_w: float, max_h: float, col: Color, duration: float = 0.28) -> void:
	if not is_instance_valid(parent):
		return
	# 像素岩浆喷泉序列帧（hammer_slam），地面线位于精灵中心下方 30px
	var sc: float = clampf(max_h / 64.0, 0.6, 2.2)
	PixelVfxScript.play(parent, "hammer_slam", pos + Vector2(0.0, -30.0 * sc), 0.0, dir_x < 0.0, sc, col, 1.0, 0.55, 0.0, 6)

func spawn_mach_cone(parent: Node, pos: Vector2, aim: Vector2, radius: float, col: Color, duration: float = 0.20) -> void:
	if not is_instance_valid(parent):
		return
	# 像素透视音爆圈（spear_mach_ring），旋转到与突刺方向垂直
	var sc: float = clampf(radius / 26.0, 0.45, 2.6)
	PixelVfxScript.play(parent, "spear_mach_ring", pos, aim.angle(), false, sc, col, 1.0, 0.65, 0.0, 7)

func spawn_hit_cross(parent: Node, pos: Vector2, angle: float, radius: float, col: Color, duration: float = 0.16) -> void:
	if not is_instance_valid(parent):
		return
	# 像素四角星芒 / 暴击星闪
	var sc: float = clampf(radius / 14.0, 0.7, 2.8)
	PixelVfxScript.play(parent, "star_glint", pos, angle, false, sc, col, 1.0, 0.75, 0.0, 9)

func spawn_burst(parent: Node, pos: Vector2, dir: Vector2, col: Color, count: int = 8, duration: float = 0.22, speed_mult: float = 1.0) -> void:
	if not is_instance_valid(parent):
		return
	var vfx = _acquire_vfx()
	vfx.setup_burst(pos, dir, col, count, duration, speed_mult)
	parent.add_child(vfx)

func spawn_shockwave(parent: Node, pos: Vector2, max_r: float, width: float, col: Color, duration: float = 0.18) -> void:
	if not is_instance_valid(parent):
		return
	# 像素冲击环（spear_mach_ring 序列帧），替代代码多边形圆环
	var sc: float = clampf(max_r / 26.0, 0.4, 4.0)
	PixelVfxScript.play(parent, "spear_mach_ring", pos, 0.0, false, sc, col, 1.0, 0.62, 0.0, 6)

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

# ===== 三武器独立材质音效入口（断刃 / 重锤 / 长枪 完全不同 Foley） =====
func play_swing_sfx_weapon(weapon_id: String, combo_step: int) -> void:
	if not sfx_enabled:
		return
	var wid := weapon_id if _sfx_swing_w.has(weapon_id) else "katana"
	var stream: AudioStreamWAV = _sfx_swing_w.get(wid)
	if stream == null:
		play_swing_sfx(combo_step)
		return
	var pitch := 1.0
	var vol := -10.0
	if wid == "hammer":
		pitch = 0.92 if combo_step >= 3 else 1.0
		vol = -6.0 if combo_step >= 3 else -9.0
	elif wid == "spear":
		pitch = 1.04 if combo_step < 3 else 0.94
		vol = -9.5
	else:
		pitch = 1.12 if combo_step < 3 else 0.88
		vol = -10.5 if combo_step < 3 else -9.0
	_play_stream(stream, pitch + randf_range(-0.06, 0.06), vol)

func play_hit_sfx_weapon(weapon_id: String, combo_step: int, is_kill: bool, is_tipper: bool = false) -> void:
	if not sfx_enabled:
		return
	var wid := weapon_id if _sfx_hit_w.has(weapon_id) else "katana"
	var set: Dictionary = _sfx_hit_w.get(wid, {})
	if set.is_empty():
		play_hit_sfx(combo_step, is_kill)
		return
	var key := "light"
	if is_kill:
		key = "kill"
	elif is_tipper:
		key = "tip"
	elif combo_step >= 3:
		key = "heavy"
	var stream: AudioStreamWAV = set.get(key, set.get("light"))
	if stream == null:
		return
	var pitch := 1.0 + randf_range(-0.05, 0.05)
	var vol := -7.0
	if wid == "hammer":
		vol = -3.0 if key == "kill" else (-4.5 if key == "heavy" else -6.0)
		pitch = 0.92 + randf_range(-0.05, 0.05)
	elif wid == "spear":
		vol = -4.0 if key == "tip" else (-5.0 if key == "kill" else -7.5)
		pitch = 1.0 + randf_range(-0.04, 0.05)
	else:
		vol = -4.5 if key == "kill" else (-6.5 if key == "heavy" else -8.0)
		pitch = 1.0 + randf_range(-0.06, 0.08)
	_play_stream(stream, pitch, vol)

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
	# 局部顿帧对象用真实时间计时；只冻结这些对象的动作/物理，不改 Engine.time_scale
	if not _hitstop_actors.is_empty():
		for id in _hitstop_actors.keys():
			var left: float = float(_hitstop_actors[id]) - real_delta
			if left <= 0.0:
				_hitstop_actors.erase(id)
			else:
				_hitstop_actors[id] = left

	if _slowmo_timer > 0.0:
		Engine.time_scale = _slowmo_scale
	elif Engine.time_scale != 1.0:
		Engine.time_scale = 1.0

	if is_instance_valid(_camera):
		var shake_off := Vector2.ZERO
		if _trauma > 0.0:
			var mag = (_trauma * _trauma) * MAX_SHAKE_OFFSET
			shake_off = Vector2(randf_range(-mag, mag), randf_range(-mag, mag))
			_trauma = move_toward(_trauma, 0.0, TRAUMA_DECAY * real_delta)
		if _cam_kick.length_squared() > 0.01:
			_cam_kick = _cam_kick.lerp(Vector2.ZERO, minf(1.0, real_delta * 20.0))
		else:
			_cam_kick = Vector2.ZERO
		_camera.offset = shake_off + _cam_kick

		if _zoom_punch > 0.001:
			_zoom_punch = lerpf(_zoom_punch, 0.0, minf(1.0, real_delta * 14.0))
			var z_now := camera_zoom + _zoom_punch
			_camera.zoom = Vector2(z_now, z_now)
		elif absf(_camera.zoom.x - camera_zoom) < 0.02 and _camera.zoom.x != camera_zoom:
			_camera.zoom = Vector2(camera_zoom, camera_zoom)

# ===== 纯代码生成多层“打肉感”立体音效（胸腔次低频重锤 + 双瞬态割肉骨裂 + 金属锐锋） =====
func _build_procedural_sfx() -> void:
	_sfx_swing = _make_wav(0.11, func(t: float, dur: float) -> float:
		var p = t / dur
		var env = sin(PI * p)
		var whoosh = (sin(TAU * lerpf(420.0, 140.0, p) * t) * 0.25 + randf_range(-1.0, 1.0) * 0.55)
		return clamp(whoosh * env * 0.72, -1.0, 1.0)
	)
	_sfx_hit_light = _make_wav(0.15, func(t: float, dur: float) -> float:
		var p = t / dur
		# 次低频击肉闷响 (125->36Hz) + 0ms 利刃入肉撕裂 + 16ms 延迟肉体回弹双瞬态！
		var sub = sin(TAU * lerpf(125.0, 36.0, pow(p, 0.65)) * t) * pow(1.0 - p, 1.7) * 0.95
		var wet_cut = randf_range(-1.0, 1.0) * (0.78 if t < 0.024 else 0.18) * pow(1.0 - p, 1.8)
		var crunch2 = randf_range(-1.0, 1.0) * (0.55 if (t >= 0.015 and t < 0.036) else 0.0)
		var meat_body = sin(TAU * 280.0 * t) * exp(-t * 45.0) * 0.42
		return clamp(tanh((sub + wet_cut + crunch2 + meat_body) * 1.45), -1.0, 1.0)
	)
	_sfx_hit_heavy = _make_wav(0.24, func(t: float, dur: float) -> float:
		var p = t / dur
		# 重击碎骨打肉：超强 110->26Hz 饱和次低频 + 0ms/20ms 双重脆裂 + 金属共鸣尾音
		var sub = sin(TAU * lerpf(110.0, 26.0, pow(p, 0.58)) * t) * pow(1.0 - p, 1.35) * 1.25
		var slap = randf_range(-1.0, 1.0) * (0.95 if t < 0.032 else 0.24) * pow(1.0 - p, 1.5)
		var bone_crack = (randf_range(-1.0, 1.0) * 0.72 + sin(TAU * 520.0 * t) * 0.35) if (t >= 0.018 and t < 0.052) else 0.0
		return clamp(tanh((sub + slap + bone_crack) * 1.65), -1.0, 1.0)
	)
	_sfx_kill = _make_wav(0.32, func(t: float, dur: float) -> float:
		var p = t / dur
		# 处决/击杀爆浆：深沉 95->22Hz 胸腔重爆 + 血肉迸裂 + 清冽斩杀高频金属余鸣
		var sub = sin(TAU * lerpf(95.0, 22.0, pow(p, 0.55)) * t) * pow(1.0 - p, 1.25) * 1.30
		var gore = randf_range(-1.0, 1.0) * (0.95 if t < 0.048 else 0.30) * pow(1.0 - p, 1.4)
		var chime = (sin(TAU * 760.0 * t) * 0.32 + sin(TAU * 1140.0 * t) * 0.18) * pow(1.0 - p, 3.0)
		return clamp(tanh((sub + gore) * 1.6) + chime, -1.0, 1.0)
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
	_build_weapon_sfx()

# ===== 三武器独立材质 Foley：断刃割肉 / 重锤碎骨闷雷 / 长枪破风透体 =====
func _build_weapon_sfx() -> void:
	# ---- 断刃：高频钢刃割肉（清脆、利落） ----
	var k_swing := _make_wav(0.09, func(t: float, dur: float) -> float:
		var p = t / dur
		var env = sin(PI * p)
		var wh = sin(TAU * lerpf(1650.0, 520.0, p) * t) * 0.42
		var air = randf_range(-1.0, 1.0) * 0.38
		return clamp((wh + air) * env * 0.78, -1.0, 1.0)
	)
	var k_light := _make_wav(0.12, func(t: float, dur: float) -> float:
		var p = t / dur
		var slice = randf_range(-1.0, 1.0) * (0.95 if t < 0.016 else 0.28) * pow(1.0 - p, 1.7)
		var steel = sin(TAU * 2400.0 * t) * exp(-t * 80.0) * 0.42 + sin(TAU * 3250.0 * t) * exp(-t * 110.0) * 0.22
		var body = sin(TAU * lerpf(220.0, 90.0, p) * t) * pow(1.0 - p, 2.2) * 0.5
		return clamp(tanh((slice + steel + body) * 1.4), -1.0, 1.0)
	)
	var k_heavy := _make_wav(0.20, func(t: float, dur: float) -> float:
		var p = t / dur
		var slice = randf_range(-1.0, 1.0) * (0.98 if t < 0.022 else 0.30) * pow(1.0 - p, 1.6)
		var steel = sin(TAU * 1900.0 * t) * exp(-t * 55.0) * 0.46 + sin(TAU * 2800.0 * t) * exp(-t * 75.0) * 0.26
		var body = sin(TAU * lerpf(190.0, 62.0, p) * t) * pow(1.0 - p, 1.8) * 0.72
		return clamp(tanh((slice + steel + body) * 1.5), -1.0, 1.0)
	)
	var k_kill := _make_wav(0.30, func(t: float, dur: float) -> float:
		var p = t / dur
		var slice = randf_range(-1.0, 1.0) * (1.0 if t < 0.04 else 0.34) * pow(1.0 - p, 1.4)
		var steel = sin(TAU * 1750.0 * t) * exp(-t * 40.0) * 0.40 + sin(TAU * 3600.0 * t) * exp(-t * 58.0) * 0.30
		var body = sin(TAU * lerpf(175.0, 45.0, p) * t) * pow(1.0 - p, 1.5) * 0.85
		return clamp(tanh((slice + steel + body) * 1.6), -1.0, 1.0)
	)
	_sfx_swing_w["katana"] = k_swing
	_sfx_hit_w["katana"] = {"light": k_light, "heavy": k_heavy, "kill": k_kill, "tip": k_heavy}

	# ---- 重锤：90→24Hz 碎骨闷雷（超重、每一锤像砸碎骨头） ----
	var h_swing := _make_wav(0.24, func(t: float, dur: float) -> float:
		var p = t / dur
		var env = sin(PI * p)
		var low = sin(TAU * lerpf(210.0, 56.0, p) * t) * 0.55
		var air = randf_range(-1.0, 1.0) * 0.35
		return clamp((low + air) * env * 0.85, -1.0, 1.0)
	)
	var h_light := _make_wav(0.24, func(t: float, dur: float) -> float:
		var p = t / dur
		var sub = sin(TAU * lerpf(90.0, 24.0, pow(p, 0.6)) * t) * pow(1.0 - p, 1.4) * 1.12
		var slap = randf_range(-1.0, 1.0) * (0.9 if t < 0.028 else 0.22) * pow(1.0 - p, 1.5)
		var crack = (randf_range(-1.0, 1.0) * 0.65 + sin(TAU * 480.0 * t) * 0.30) if (t >= 0.016 and t < 0.05) else 0.0
		return clamp(tanh((sub + slap + crack) * 1.6), -1.0, 1.0)
	)
	var h_heavy := _make_wav(0.32, func(t: float, dur: float) -> float:
		var p = t / dur
		var sub = sin(TAU * lerpf(85.0, 20.0, pow(p, 0.58)) * t) * pow(1.0 - p, 1.3) * 1.25
		var slap = randf_range(-1.0, 1.0) * (0.95 if t < 0.034 else 0.24) * pow(1.0 - p, 1.4)
		var crack = (randf_range(-1.0, 1.0) * 0.72 + sin(TAU * 400.0 * t) * 0.35) if ((t >= 0.02 and t < 0.06) or (t >= 0.11 and t < 0.14)) else 0.0
		var rumble = sin(TAU * 52.0 * t) * pow(1.0 - p, 2.0) * 0.35
		return clamp(tanh((sub + slap + crack + rumble) * 1.75), -1.0, 1.0)
	)
	var h_kill := _make_wav(0.42, func(t: float, dur: float) -> float:
		var p = t / dur
		var sub = sin(TAU * lerpf(95.0, 18.0, pow(p, 0.55)) * t) * pow(1.0 - p, 1.2) * 1.35
		var crash = randf_range(-1.0, 1.0) * (1.0 if t < 0.06 else 0.32) * pow(1.0 - p, 1.35)
		var crack = (randf_range(-1.0, 1.0) * 0.8 + sin(TAU * 360.0 * t) * 0.4) if ((t >= 0.03 and t < 0.09) or (t >= 0.16 and t < 0.21)) else 0.0
		return clamp(tanh((sub + crash + crack) * 1.8), -1.0, 1.0)
	)
	_sfx_swing_w["hammer"] = h_swing
	_sfx_hit_w["hammer"] = {"light": h_light, "heavy": h_heavy, "kill": h_kill, "tip": h_heavy}

	# ---- 长枪：尖锐破风穿刺 + 枪尖金属透体脆响 ----
	var s_swing := _make_wav(0.08, func(t: float, dur: float) -> float:
		var p = t / dur
		var env = sin(PI * p)
		var zip = sin(TAU * lerpf(2600.0, 900.0, p) * t) * 0.46
		var air = randf_range(-1.0, 1.0) * 0.30
		return clamp((zip + air) * env * 0.8, -1.0, 1.0)
	)
	var s_light := _make_wav(0.12, func(t: float, dur: float) -> float:
		var p = t / dur
		var pierce = randf_range(-1.0, 1.0) * (0.95 if t < 0.012 else 0.26) * pow(1.0 - p, 1.9)
		var ring = sin(TAU * 1900.0 * t) * exp(-t * 62.0) * 0.34 + sin(TAU * 2900.0 * t) * exp(-t * 88.0) * 0.24
		var thump = sin(TAU * lerpf(150.0, 58.0, p) * t) * pow(1.0 - p, 2.0) * 0.6
		return clamp(tanh((pierce + ring + thump) * 1.45), -1.0, 1.0)
	)
	var s_heavy := _make_wav(0.18, func(t: float, dur: float) -> float:
		var p = t / dur
		var pierce = randf_range(-1.0, 1.0) * (1.0 if t < 0.02 else 0.32) * pow(1.0 - p, 1.6)
		var ring = sin(TAU * 1750.0 * t) * exp(-t * 45.0) * 0.36 + sin(TAU * 2700.0 * t) * exp(-t * 66.0) * 0.28
		var thump = sin(TAU * lerpf(140.0, 44.0, p) * t) * pow(1.0 - p, 1.7) * 0.8
		return clamp(tanh((pierce + ring + thump) * 1.55), -1.0, 1.0)
	)
	var s_kill := _make_wav(0.28, func(t: float, dur: float) -> float:
		var p = t / dur
		var pierce = randf_range(-1.0, 1.0) * (1.0 if t < 0.03 else 0.34) * pow(1.0 - p, 1.45)
		var ring = sin(TAU * 1600.0 * t) * exp(-t * 34.0) * 0.36 + sin(TAU * 2500.0 * t) * exp(-t * 50.0) * 0.28
		var thump = sin(TAU * lerpf(130.0, 36.0, p) * t) * pow(1.0 - p, 1.5) * 0.9
		return clamp(tanh((pierce + ring + thump) * 1.6), -1.0, 1.0)
	)
	var s_tip := _make_wav(0.20, func(t: float, dur: float) -> float:
		# 枪尖金属透体脆响：极短瞬态 + 高亮金属泛音
		var p = t / dur
		var click = randf_range(-1.0, 1.0) * (1.0 if t < 0.010 else 0.0)
		var ping = sin(TAU * 3400.0 * t) * exp(-t * 34.0) * 0.5 + sin(TAU * 5100.0 * t) * exp(-t * 52.0) * 0.32 + sin(TAU * 2200.0 * t) * exp(-t * 28.0) * 0.22
		var thump = sin(TAU * lerpf(170.0, 52.0, p) * t) * pow(1.0 - p, 2.0) * 0.75
		return clamp(tanh((click + ping + thump) * 1.5), -1.0, 1.0)
	)
	_sfx_swing_w["spear"] = s_swing
	_sfx_hit_w["spear"] = {"light": s_light, "heavy": s_heavy, "kill": s_kill, "tip": s_tip}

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
