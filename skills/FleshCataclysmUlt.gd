extends UltimateBase
class_name FleshCataclysmUlt

# 重型拆解锤专属 U 键终极大招：「赤巢震岳 · 巨神三连崩山」（总时长 2.85s · 全程可按 A/D 操控飞跃落点！）
# 彻底停用太刀的 UltimateVfx 斜斩黑边！改用专属多边形渲染器实时绘制：
# - 主角身后凝聚 4 倍巨大的【赤红机械巨神战锤】实体多边形，随三连跳劈从头顶狠狠抡砸地面！
# - 玩家在每次跃起期间可自由按 A / D 控制横向飞跃追杀下一堆怪！
# - 第 1 锤（0.62s）：震地聚怪（7伤 + 260px 破盾震飞）
# - 第 2 锤（1.48s）：裂地焚城（9伤 + 300px 地面撕开锯齿状沸腾熔岩裂谷）
# - 第 3 锤（2.36s）：灭世核爆锤（16伤 + 400px 全屏 8 根巨型冲天岩浆火柱多边形喷发！三锤总伤 32，整房重装与杂兵尽数粉碎，最高回 4 HP！）

const SpectacleScript = preload("res://vfx/SkillSpectacleVfx.gd")
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

var _body: CharacterBody2D = null
var _world: Node = null
var _vis: _TitanHammerCanvas = null
var _elapsed: float = 0.0
var _slam_stage: int = 0       # 0 -> 第1锤途中, 1 -> 第2锤途中, 2 -> 第3锤途中, 3 -> 余波收招
var _leap_start: Vector2 = Vector2.ZERO
var _leap_apex_h: float = 64.0
var _facing: float = 1.0
var _hit_enemies: Dictionary = {}
var _base_cam_zoom: Vector2 = Vector2.ONE

func _ready() -> void:
	ult_name = "赤巢震岳·三连崩山"

func _begin_cast(ctx: Dictionary) -> void:
	_body = ctx.get("body", null)
	if _body == null:
		_finish_cast()
		return
	_world = _body.get_parent()
	_elapsed = 0.0
	_slam_stage = 0
	_hit_enemies.clear()
	var aim: Vector2 = ctx.get("aim", Vector2.RIGHT)
	_facing = sign(aim.x) if abs(aim.x) > 0.05 else (_body.movement.facing if ("movement" in _body and _body.movement) else 1.0)

	if _body.has_method("grant_invuln"):
		_body.grant_invuln(3.15)
	if "movement" in _body and _body.movement:
		_body.movement.set_locked(true)
	_body.velocity = Vector2.ZERO
	if "camera" in _body and _body.camera:
		_base_cam_zoom = _body.camera.zoom

	if is_instance_valid(_vis):
		_vis.queue_free()
	_vis = _TitanHammerCanvas.new()
	_world.add_child(_vis)

	_prepare_leap(0, 62.0)
	SpectacleScript.spawn_ult_banner(_world, "赤巢震岳 · 三连崩山", "TITAN CATACLYSM // TRIPLE EARTHSHAKER", Color(1.0, 0.42, 0.14))
	JuiceManager.play_charge_ready_sfx(2)
	JuiceManager.shake(5.5)

func _prepare_leap(stage_idx: int, desired_h: float) -> void:
	_leap_start = _body.global_position
	if _body.has_method("play_hero_anim"):
		_body.play_hero_anim("hammer_meteor", 0.65, true)
	JuiceManager.spawn_afterimage(_world, _leap_start, Vector2(16, 22), Color(1.0, 0.45, 0.14), 0.26)
	var space = _body.get_world_2d().direct_space_state
	var up_q = PhysicsRayQueryParameters2D.create(_leap_start, _leap_start + Vector2(0, -desired_h - 20.0), 1)
	up_q.exclude = [_body]
	var up_hit = space.intersect_ray(up_q)
	_leap_apex_h = desired_h if up_hit.is_empty() else max(22.0, _leap_start.y - up_hit.position.y - 18.0)
	JuiceManager.spawn_shockwave(_world, _leap_start + Vector2(0, 10), 48.0 + float(stage_idx) * 14.0, 4.5, Color(1.0, 0.45, 0.14), 0.20)

func _tick_cast(real_delta: float) -> void:
	if _body == null or not is_instance_valid(_body):
		_cleanup_and_finish()
		return
	_elapsed += real_delta

	# 三锤各自的时间区间：[起跳..砸地]
	# 第 1 锤: 0.00 ~ 0.62s | 第 2 锤: 0.74 ~ 1.48s | 第 3 锤: 1.62 ~ 2.40s | 收招余震: 2.40 ~ 2.85s
	if _slam_stage == 0:
		_drive_leap_and_hammer(0.00, 0.62, 1.0, real_delta)
		if _elapsed >= 0.62:
			_slam_stage = 1
			_detonate_titan_slam(1, 260.0, 7)
	elif _slam_stage == 1:
		if _elapsed >= 0.74:
			if abs(_elapsed - 0.74) <= real_delta * 1.5:
				_prepare_leap(1, 76.0)
				JuiceManager.play_charge_ready_sfx(2)
			_drive_leap_and_hammer(0.74, 1.48, 1.22, real_delta)
		if _elapsed >= 1.48:
			_slam_stage = 2
			_detonate_titan_slam(2, 310.0, 9)
	elif _slam_stage == 2:
		if _elapsed >= 1.62:
			if abs(_elapsed - 1.62) <= real_delta * 1.5:
				_prepare_leap(2, 96.0)
				JuiceManager.play_charge_ready_sfx(3)
			_drive_leap_and_hammer(1.62, 2.40, 1.55, real_delta)
		if _elapsed >= 2.40:
			_slam_stage = 3
			_detonate_titan_slam(3, 410.0, 16)
	else:
		# 收招熔岩余威（2.40 ~ 2.85s）
		if "camera" in _body and _body.camera:
			_body.camera.zoom = _body.camera.zoom.lerp(_base_cam_zoom, min(1.0, real_delta * 7.0))
		if is_instance_valid(_vis):
			_vis.hammer_alpha = max(0.0, _vis.hammer_alpha - real_delta * 2.5)
			_vis.queue_redraw()
		if _elapsed >= 2.85:
			_cleanup_and_finish()

func _drive_leap_and_hammer(t0: float, t1: float, scale_mult: float, dt: float) -> void:
	var p = clamp((_elapsed - t0) / max(0.05, t1 - t0), 0.0, 1.0)
	# 玩家可全程按 A / D 实时操控巨锤跳劈的横向推进方向！
	var steer_x = Input.get_axis("move_left", "move_right")
	if abs(steer_x) > 0.05:
		_facing = sign(steer_x)
		if "movement" in _body and _body.movement:
			_body.movement.facing = _facing
	else:
		steer_x = _facing * 0.45

	# 横向防穿墙滑移
	var move_dx = steer_x * (185.0 if p < 0.72 else 80.0) * dt
	_body.move_and_collide(Vector2(move_dx, 0.0))

	# 纵向抛物线：前 68% 蓄势升空举巨锤，后 32% 狂暴加速垂直砸落地面！
	if p < 0.68:
		var up_p = p / 0.68
		var target_y = _leap_start.y - sin(up_p * PI * 0.5) * _leap_apex_h
		var dy = target_y - _body.global_position.y
		_body.move_and_collide(Vector2(0.0, dy))
		if "visual_scale" in _body:
			_body.visual_scale = Vector2(0.84, 1.24)
	else:
		var dn_p = (p - 0.68) / 0.32
		_body.move_and_collide(Vector2(0.0, (540.0 + dn_p * 620.0) * dt))
		if "visual_scale" in _body:
			_body.visual_scale = Vector2(1.32, 0.74)

	# 镜头随三锤逐步拉远展现巨锤与满屏岩浆火柱！
	if "camera" in _body and _body.camera:
		var target_z = _base_cam_zoom * (0.94 if scale_mult < 1.2 else (0.88 if scale_mult < 1.4 else 0.82))
		_body.camera.zoom = _body.camera.zoom.lerp(target_z, min(1.0, dt * 8.0))

	# 更新巨神战锤多边形角度：从背后 -135° 高举 -> 砸向正前方 +22°！
	if is_instance_valid(_vis):
		_vis.origin = _body.global_position
		_vis.facing = _facing
		_vis.hammer_scale = scale_mult
		_vis.hammer_alpha = 0.95
		var swing_t = 0.0 if p < 0.58 else pow((p - 0.58) / 0.42, 2.2)
		_vis.hammer_angle = lerpf(-2.25, 0.32, swing_t)
		_vis.sky_heat = 0.22 + 0.16 * scale_mult
		_vis.queue_redraw()

func _detonate_titan_slam(stage: int, radius: float, dmg: int) -> void:
	# 吸附落到正下方坚实地面上
	var space = _body.get_world_2d().direct_space_state
	var dq = PhysicsRayQueryParameters2D.create(_body.global_position, _body.global_position + Vector2(0, 140.0), 9)
	dq.exclude = [_body]
	var dhit = space.intersect_ray(dq)
	if not dhit.is_empty():
		_body.global_position.y = dhit.position.y - 11.0
	var impact = _body.global_position + Vector2(_facing * 26.0, 10.0)
	if _body.has_method("play_hero_anim"):
		_body.play_hero_anim("hammer_quake_slam", 0.28, true)

	if "visual_scale" in _body:
		_body.visual_scale = Vector2(1.62, 0.48)

	if is_instance_valid(_vis):
		_vis.add_slam_crater(impact, radius, stage)

	# 像素逐帧三连砸地：多层叠加 hammer_quake 岩浆火柱阵 + hammer_slam 像素喷泉与灼痕
	var q_sc: float = clampf(radius / 112.0, 0.95, 2.1)
	PixelVfxScript.play(_world, "hammer_quake", impact + Vector2(0.0, 1.0 - 36.0 * q_sc), 0.0, false, q_sc, Color.WHITE, 1.0, 0.82, 0.0, 8)
	if stage >= 2:
		var off_x: float = _facing * 46.0
		PixelVfxScript.play(_world, "hammer_quake", impact + Vector2(off_x, 1.0 - 30.0 * q_sc * 0.8), 0.0, false, q_sc * 0.8, Color(1.0, 0.92, 0.8, 1.0), 1.08, 0.75, 0.0, 7)
	PixelVfxScript.play(_world, "hammer_slam", impact + Vector2(0.0, 11.0 - 30.0 * 1.15), 0.0, false, 1.15, Color.WHITE, 1.0, 0.78, 0.0, 8)
	JuiceManager.spawn_hit_cross(_world, impact, 0.0, 44.0 + float(stage) * 10.0, Color(1.0, 0.90, 0.40), 0.25)
	JuiceManager.spawn_burst(_world, impact, Vector2.UP, Color(1.0, 0.68, 0.22), 20 + stage * 8, 0.38, 1.55)
	JuiceManager.play_door_break_sfx()
	JuiceManager.play_charge_release_sfx(stage, stage >= 3)
	JuiceManager.hitstop(0.07 + float(stage) * 0.03)
	JuiceManager.shake(9.0 + float(stage) * 2.5)

	for proj in _body.get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(proj) and proj.global_position.distance_to(impact) <= radius:
			proj.queue_free()
	for door in _body.get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash") and door.global_position.distance_to(impact) <= radius:
			door.smash(sign(door.global_position.x - impact.x))
	for barrel in _body.get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded and barrel.global_position.distance_to(impact) <= radius:
			barrel.detonate()

	var loadout: LoadoutComponent = _body.loadout if ("loadout" in _body) else null
	for enemy in _body.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		var rel = enemy.global_position - impact
		if abs(rel.x) <= radius and abs(rel.y) <= (125.0 if stage < 3 else 210.0):
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(impact, true)
			_hit_enemies[enemy] = true
			var dx = sign(rel.x) if abs(rel.x) > 4.0 else _facing
			# 第 1、2 锤把怪往前方聚拢挑飞，方便第 3 锤一锤核爆全收！
			var kb = Vector2(_facing * 150.0, -250.0) if stage < 3 else Vector2(dx * 440.0, -340.0)
			var killed = h.take_damage(dmg, kb, true)
			JuiceManager.spawn_flesh_hit(_world, enemy.global_position, Vector2(dx, -0.6), 3, killed)
			if killed:
				if loadout:
					loadout.on_heavy_or_skill_kill()
				if _body.has_method("notify_enemy_killed"):
					_body.notify_enemy_killed()
			elif enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.4 + float(stage) * 0.35, Vector2(dx, 0.0))
			JuiceManager.spawn_burst(_world, enemy.global_position, Vector2(dx, -0.7), Color(1.0, 0.45, 0.16), 16, 0.30, 1.4)

func _cleanup_and_finish() -> void:
	var unique_hits = _hit_enemies.size()
	if unique_hits > 0 and _body and is_instance_valid(_body) and "health" in _body and _body.health:
		var heal = min(4, unique_hits)
		_body.health.hp = min(_body.health.hp + heal, _body.health.max_hp)
		JuiceManager.spawn_shockwave(_world, _body.global_position, 60.0, 4.5, Color(0.35, 1.0, 0.55), 0.25)
	if is_instance_valid(_vis):
		_vis.queue_free()
	if _body and is_instance_valid(_body):
		if "camera" in _body and _body.camera:
			_body.camera.zoom = _base_cam_zoom
		if "movement" in _body and _body.movement:
			_body.movement.set_locked(false)
	_finish_cast()

# ===== 像素巨神战锤渲染器：vfx_titan_hammer.png 旋转贴图 + 像素岩浆火柱由 PixelVfxSprite 播放 =====
class _TitanHammerCanvas extends Node2D:
	const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")
	var origin: Vector2 = Vector2.ZERO
	var facing: float = 1.0
	var hammer_angle: float = -1.8
	var hammer_scale: float = 1.0
	var hammer_alpha: float = 0.0
	var sky_heat: float = 0.0
	var _hammer_tex: Texture2D = null
	var _craters: Array = []

	func _ready() -> void:
		z_index = 12
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_hammer_tex = PixelVfxScript.get_texture("titan_hammer")

	func add_slam_crater(pos: Vector2, radius: float, stage: int) -> void:
		# 像素地裂由 hammer_quake / hammer_slam 序列帧表现；这里登记用于余波淡出计时
		_craters.append({"pos": pos, "radius": radius, "stage": stage, "life": 0.65, "max_life": 0.65})

	func _process(delta: float) -> void:
		var dirty = false
		for i in range(_craters.size() - 1, -1, -1):
			_craters[i]["life"] -= delta
			dirty = true
			if _craters[i]["life"] <= 0.0:
				_craters.remove_at(i)
		if dirty:
			queue_redraw()

	func _draw() -> void:
		# 像素巨神战锤（96x96，握把在贴图底部、锤头在顶部）：随蓄势/砸地角度围绕主角旋转
		if hammer_alpha > 0.02 and _hammer_tex != null:
			var dir = Vector2(cos(hammer_angle) * facing, sin(hammer_angle)).normalized()
			var grip = origin + Vector2(-facing * 4.0, -6.0)
			var sc: float = hammer_scale * 1.18
			var center: Vector2 = grip + dir * (40.0 * sc)
			var tex_ang: float = dir.angle() + PI * 0.5
			draw_set_transform(center, tex_ang, Vector2(sc, sc))
			draw_texture_rect(_hammer_tex, Rect2(-48.0, -48.0, 96.0, 96.0), false, Color(1.0, 1.0, 1.0, clampf(hammer_alpha, 0.0, 1.0)))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
