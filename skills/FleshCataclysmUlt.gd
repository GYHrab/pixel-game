extends UltimateBase
class_name FleshCataclysmUlt

# 重型拆解锤专属 U 键终极大招：「赤巢震岳 · 巨神三连崩山」（总时长 2.85s · 全程可按 A/D 操控飞跃落点！）
# 彻底停用太刀的 UltimateVfx 斜斩黑边！改用专属多边形渲染器实时绘制：
# - 主角身后凝聚 4 倍巨大的【赤红机械巨神战锤】实体多边形，随三连跳劈从头顶狠狠抡砸地面！
# - 玩家在每次跃起期间可自由按 A / D 控制横向飞跃追杀下一堆怪！
# - 第 1 锤（0.62s）：震地聚怪（7伤 + 260px 破盾震飞）
# - 第 2 锤（1.48s）：裂地焚城（9伤 + 300px 地面撕开锯齿状沸腾熔岩裂谷）
# - 第 3 锤（2.36s）：灭世核爆锤（16伤 + 400px 全屏 8 根巨型冲天岩浆火柱多边形喷发！三锤总伤 32，整房重装与杂兵尽数粉碎，最高回 4 HP！）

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
	JuiceManager.play_charge_ready_sfx(2)
	JuiceManager.shake(5.5)

func _prepare_leap(stage_idx: int, desired_h: float) -> void:
	_leap_start = _body.global_position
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

	if "visual_scale" in _body:
		_body.visual_scale = Vector2(1.62, 0.48)

	if is_instance_valid(_vis):
		_vis.add_slam_crater(impact, radius, stage)

	JuiceManager.spawn_shockwave(_world, impact, radius * 0.82, 8.0 + float(stage) * 2.0, Color(1.0, 0.36, 0.12), 0.34)
	JuiceManager.spawn_shockwave(_world, impact, radius * 0.48, 5.5, Color(1.0, 0.92, 0.38), 0.24)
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


# ===== 专属多边形渲染器：赤红机械巨神战锤 + 沸腾熔岩裂谷 + 冲天岩浆火柱（零复用太刀特效！） =====
class _TitanHammerCanvas extends Node2D:
	var origin: Vector2 = Vector2.ZERO
	var facing: float = 1.0
	var hammer_angle: float = -1.8
	var hammer_scale: float = 1.0
	var hammer_alpha: float = 0.0
	var sky_heat: float = 0.0
	var _craters: Array = []  # [{pos, radius, stage, life, max_life}]
	var _pillars: Array = []  # [{pos, w, h, life, max_life}]

	func _ready() -> void:
		z_index = 12

	func add_slam_crater(pos: Vector2, radius: float, stage: int) -> void:
		_craters.append({"pos": pos, "radius": radius, "stage": stage, "life": 0.65, "max_life": 0.65})
		var count = 4 if stage == 1 else (6 if stage == 2 else 10)
		for i in range(count):
			var frac = (float(i) / float(max(1, count - 1))) * 2.0 - 1.0
			var px = pos.x + frac * radius * 0.85
			var ph = (68.0 + float(stage) * 38.0) * (1.0 - abs(frac) * 0.35)
			var pw = 14.0 + float(stage) * 5.0
			_pillars.append({"pos": Vector2(px, pos.y), "w": pw, "h": ph, "life": 0.48, "max_life": 0.48})

	func _process(delta: float) -> void:
		var dirty = false
		for i in range(_craters.size() - 1, -1, -1):
			_craters[i]["life"] -= delta
			dirty = true
			if _craters[i]["life"] <= 0.0:
				_craters.remove_at(i)
		for j in range(_pillars.size() - 1, -1, -1):
			_pillars[j]["life"] -= delta
			dirty = true
			if _pillars[j]["life"] <= 0.0:
				_pillars.remove_at(j)
		if dirty:
			queue_redraw()

	func _draw() -> void:
		# 1. 炙热赤红天幕暗晕（围绕主角 900px 范围染色，非黑边电影框！）
		if sky_heat > 0.01 and hammer_alpha > 0.05:
			draw_rect(Rect2(origin - Vector2(600, 420), Vector2(1200, 840)), Color(0.22, 0.03, 0.02, sky_heat * hammer_alpha * 0.55))

		# 2. 地面沸腾熔岩裂谷
		for c in _craters:
			var t = clamp(c["life"] / c["max_life"], 0.0, 1.0)
			var p: Vector2 = c["pos"]
			var r: float = c["radius"] * 0.85
			draw_line(p - Vector2(r, 0), p + Vector2(r, 0), Color(1.0, 0.32, 0.08, t * 0.9), 6.0 * t + 2.0)
			draw_line(p - Vector2(r * 0.8, 0), p + Vector2(r * 0.8, 0), Color(1.0, 0.94, 0.55, t), 2.5 * t + 1.0)

		# 3. 冲天梯形岩浆火柱多边形（宽厚震撼的实体火柱，绝非单薄细线！）
		for pl in _pillars:
			var t = clamp(pl["life"] / pl["max_life"], 0.0, 1.0)
			var grow = sin(min(1.0, (1.0 - t) * 3.2) * PI * 0.5)
			var bp: Vector2 = pl["pos"]
			var hw: float = pl["w"] * 0.5 * t
			var hh: float = pl["h"] * grow
			var outer = PackedVector2Array([
				bp + Vector2(-hw * 1.25, 0),
				bp + Vector2(-hw * 0.45, -hh),
				bp + Vector2(0, -hh - 14.0),
				bp + Vector2(hw * 0.45, -hh),
				bp + Vector2(hw * 1.25, 0),
			])
			draw_colored_polygon(outer, Color(1.0, 0.30, 0.08, 0.88 * t))
			var inner = PackedVector2Array([
				bp + Vector2(-hw * 0.55, 0),
				bp + Vector2(0, -hh * 0.92),
				bp + Vector2(hw * 0.55, 0),
			])
			draw_colored_polygon(inner, Color(1.0, 0.95, 0.55, 0.95 * t))

		# 4. 3~4 倍巨大的【赤红机械巨神战锤】实体多边形！
		if hammer_alpha > 0.02:
			var dir = Vector2(cos(hammer_angle) * facing, sin(hammer_angle)).normalized()
			var perp = Vector2(-dir.y, dir.x)
			var shaft_len = 56.0 * hammer_scale
			var grip = origin + Vector2(-facing * 4.0, -6.0)
			var head_c = grip + dir * shaft_len
			# 巨锤长柄
			draw_line(grip - dir * 10.0, head_c, Color(0.95, 0.62, 0.25, hammer_alpha * 0.9), 4.5 * hammer_scale)
			# 巨型装甲锤头多边形 + 金白熔岩炉芯
			var hw2 = 22.0 * hammer_scale
			var hl2 = 14.0 * hammer_scale
			var head_poly = PackedVector2Array([
				head_c - dir * hl2 - perp * hw2,
				head_c + dir * hl2 - perp * (hw2 * 1.12),
				head_c + dir * (hl2 * 1.25) + perp * (hw2 * 1.12),
				head_c - dir * hl2 + perp * hw2,
			])
			draw_colored_polygon(head_poly, Color(1.0, 0.26, 0.10, hammer_alpha * 0.92))
			var core_poly = PackedVector2Array([
				head_c - dir * (hl2 * 0.45) - perp * (hw2 * 0.55),
				head_c + dir * (hl2 * 0.65) - perp * (hw2 * 0.55),
				head_c + dir * (hl2 * 0.65) + perp * (hw2 * 0.55),
				head_c - dir * (hl2 * 0.45) + perp * (hw2 * 0.55),
			])
			draw_colored_polygon(core_poly, Color(1.0, 0.94, 0.48, hammer_alpha))
