extends UltimateBase
class_name CyberOverdriveUlt

# 脊柱穿刺枪专属 U 键终极大招：「曜石天罚 · 苍穹万枪齐射」（总时长 2.90s）
# 彻底停用太刀的 UltimateVfx 斜斩黑边！改用专属多边形空天枪阵渲染器：
# 0.00s ~ 0.52s : 掷枪升空！头顶展开翠青全息轨道列阵，18 把实体翠金能量战矛在天顶逐一具现悬浮，地面铺开 460px 全息雷达锁定全部敌人（强行破盾+电磁麻痹！）
# 0.52s ~ 1.88s : 1.36 秒狂暴【暴雨枪林洗地】！18 把实体战矛以凌厉倾角化作流星雨接连轰扎进全屏地面与敌人躯体（插在地上高频颤动发光，每枪扎地爆开电浆菱形火花，洗地累计 8~12 伤！）
# 1.88s ~ 2.28s : 云层裂开巨型金青十字轨道准星，收束锁定全场中心！
# 2.28s ~ 2.90s : 【弑神轨道主矛】一枪贯天坠落（38px 宽巨型实体神矛多边形直插大地）+ 引爆全场插地的 18 把战矛同时连锁炸裂（终结爆炸 16 伤，全屏 460px 总伤 24+ 大片清场 + 清零 I/K/冲刺全部 CD + 1.0s 超频子弹时间！）

const SpectacleScript = preload("res://vfx/SkillSpectacleVfx.gd")
const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")

var _body: CharacterBody2D = null
var _world: Node = null
var _armada: _SpearArmadaCanvas = null
var _origin_pos: Vector2 = Vector2.ZERO
var _elapsed: float = 0.0
var _spawned_count: int = 0
var _launched_count: int = 0
var _crosshair_shown: bool = false
var _skylance_dropped: bool = false
var _base_cam_zoom: Vector2 = Vector2.ONE

const TOTAL_SPEARS: int = 18
@export var arena_radius: float = 460.0
@export var rain_hit_damage: int = 1
@export var skylance_detonate_damage: int = 18

func _ready() -> void:
	ult_name = "曜石天罚·万枪齐射"

func _begin_cast(ctx: Dictionary) -> void:
	_body = ctx.get("body", null)
	if _body == null:
		_finish_cast()
		return
	_world = _body.get_parent()
	_origin_pos = _body.global_position
	_elapsed = 0.0
	_spawned_count = 0
	_launched_count = 0
	_crosshair_shown = false
	_skylance_dropped = false

	if _body.has_method("grant_invuln"):
		_body.grant_invuln(3.15)
	if _body.has_method("play_hero_anim"):
		_body.play_hero_anim("spear_sky_cast", 2.30, true)
	JuiceManager.spawn_afterimage(_world, _origin_pos, Vector2(16, 22), Color(0.24, 1.0, 0.84), 0.30)
	if "movement" in _body and _body.movement:
		_body.movement.set_locked(true)
	_body.velocity = Vector2.ZERO
	if "visual_scale" in _body:
		_body.visual_scale = Vector2(0.82, 1.26)
	if "camera" in _body and _body.camera:
		_base_cam_zoom = _body.camera.zoom

	if is_instance_valid(_armada):
		_armada.queue_free()
	_armada = _SpearArmadaCanvas.new()
	_armada.center = _origin_pos
	_world.add_child(_armada)

	# 扫描并电磁麻痹全屏 460px 内所有敌人 + 强行破盾 + 清空敌方子弹！
	for proj in _body.get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(proj) and proj.global_position.distance_to(_origin_pos) <= arena_radius:
			proj.queue_free()
	for enemy in _body.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		if enemy.global_position.distance_to(_origin_pos) <= arena_radius:
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(_origin_pos, true)
			if enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(2.5, Vector2.ZERO)
			_armada.locked_targets.append(enemy)

	JuiceManager.spawn_shockwave(_world, _origin_pos + Vector2(0, -18), 96.0, 5.0, Color(0.24, 1.0, 0.84), 0.28)
	SpectacleScript.spawn_ult_banner(_world, "曜石天罚 · 万枪齐射", "ORBITAL ARMADA // 18-LANCE BARRAGE", Color(0.24, 1.0, 0.84))
	JuiceManager.play_charge_ready_sfx(3)
	JuiceManager.shake(5.5)

func _tick_cast(real_delta: float) -> void:
	if _body == null or not is_instance_valid(_body):
		_cleanup_and_finish()
		return
	_elapsed += real_delta
	_body.velocity = Vector2.ZERO

	# 镜头拉远俯瞰整片万枪齐射战场！
	if "camera" in _body and _body.camera:
		var want_z = _base_cam_zoom * (0.82 if _elapsed < 2.45 else 1.0)
		_body.camera.zoom = _body.camera.zoom.lerp(want_z, min(1.0, real_delta * 6.5))

	# 阶段 1（0.04 ~ 0.50s）：天顶依次具现 18 把悬浮战矛多边形！
	while _spawned_count < TOTAL_SPEARS and _elapsed >= 0.04 + float(_spawned_count) * 0.024:
		_spawn_hover_spear(_spawned_count)
		_spawned_count += 1

	# 阶段 2（0.52 ~ 1.88s）：18 把战矛化作暴雨流星接连轰扎进全屏敌人与地面！
	while _launched_count < _spawned_count and _elapsed >= 0.52 + float(_launched_count) * 0.072:
		_launch_spear_strike(_launched_count)
		_launched_count += 1

	# 阶段 3（1.90s）：天穹巨型轨道十字准星收束锁定！
	if not _crosshair_shown and _elapsed >= 1.90:
		_crosshair_shown = true
		if is_instance_valid(_armada):
			_armada.crosshair_active = true
			_armada.skylance_target = _pick_skylance_center()
		JuiceManager.play_parry_sfx(true)

	# 阶段 4（2.28s）：巨型【弑神轨道主矛】贯天坠落 + 引爆全场 18 把插地战矛！
	if not _skylance_dropped and _elapsed >= 2.28:
		_skylance_dropped = true
		_detonate_orbital_skylance()

	if _elapsed >= 2.90:
		_cleanup_and_finish()

func _spawn_hover_spear(idx: int) -> void:
	if not is_instance_valid(_armada):
		return
	var frac = (float(idx) / float(TOTAL_SPEARS - 1)) * 2.0 - 1.0
	var hover_p = _origin_pos + Vector2(frac * 235.0, -135.0 - abs(frac) * 22.0 + sin(float(idx) * 1.7) * 10.0)
	_armada.add_spear(hover_p)
	if idx % 3 == 0:
		JuiceManager.play_swing_sfx(1)

func _launch_spear_strike(idx: int) -> void:
	if not is_instance_valid(_armada):
		return
	# 优先锁定视野内存活敌人，穿插覆盖全屏地面高低平台！
	var alive_targets: Array = []
	for enemy in _body.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.has_method("get_health") and not enemy.get_health().is_dead:
			if enemy.global_position.distance_to(_origin_pos) <= arena_radius:
				alive_targets.append(enemy)

	var target_p: Vector2
	if not alive_targets.is_empty() and (idx % 2 == 0 or alive_targets.size() >= 2):
		var chosen: Node2D = alive_targets[idx % alive_targets.size()]
		target_p = chosen.global_position + Vector2(randf_range(-10.0, 10.0), 8.0)
	else:
		var spread = ((float(idx) / float(TOTAL_SPEARS - 1)) * 2.0 - 1.0) * 270.0 + randf_range(-18.0, 18.0)
		var probe_start = _origin_pos + Vector2(spread, -90.0)
		var space = _body.get_world_2d().direct_space_state
		var rq = PhysicsRayQueryParameters2D.create(probe_start, probe_start + Vector2(0, 260.0), 9)
		rq.exclude = [_body]
		var rhit = space.intersect_ray(rq)
		target_p = rhit.position if not rhit.is_empty() else (_origin_pos + Vector2(spread, 10.0))

	_armada.fire_spear(idx, target_p, Callable(self, "_on_single_spear_landed"))
	JuiceManager.play_blink_slash_sfx()

func _on_single_spear_landed(land_pos: Vector2) -> void:
	if _body == null or not is_instance_valid(_body):
		return
	# 落地像素音爆圈 + 像素飙血（替代代码多边形冲击波）
	PixelVfxScript.play(_world, "spear_mach_ring", land_pos, 0.0, false, 1.15, Color.WHITE, 1.0, 0.78, 0.0, 8)
	PixelVfxScript.play(_world, "hit_flesh_blood", land_pos, Vector2.UP.angle(), false, 1.1, Color.WHITE, 1.0, 0.65, 0.0, 8)
	JuiceManager.spawn_burst(_world, land_pos, Vector2.UP, Color(0.28, 1.0, 0.84), 8, 0.22, 1.2)
	JuiceManager.shake(3.6)

	for barrel in _body.get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded:
			if barrel.global_position.distance_to(land_pos) <= 48.0:
				barrel.detonate()

	for enemy in _body.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		if enemy.global_position.distance_to(land_pos) <= 58.0:
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(land_pos, true)
			# 暴雨枪林负责削血 + 把怪死死钉在原地颤动（严格保底留 1 血不提前打死，把全屏轰杀高潮留给最后一发弑神主矛连锁引爆！）
			if enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(1.2, Vector2.ZERO)
			if h.hp > 1:
				var dmg_tick = min(rain_hit_damage, h.hp - 1)
				h.take_damage(dmg_tick, Vector2(0, -18.0), false)

func _pick_skylance_center() -> Vector2:
	var best_p = _origin_pos + Vector2((_body.movement.facing if "movement" in _body else 1.0) * 75.0, 10.0)
	var max_hp_left = -1
	for enemy in _body.get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.has_method("get_health") and not enemy.get_health().is_dead:
			if enemy.global_position.distance_to(_origin_pos) <= arena_radius:
				var hp_now = enemy.get_health().hp
				if hp_now > max_hp_left:
					max_hp_left = hp_now
					best_p = enemy.global_position + Vector2(0, 10.0)
	return best_p

func _detonate_orbital_skylance() -> void:
	var strike_p = _armada.skylance_target if is_instance_valid(_armada) else _origin_pos
	if _body and _body.has_method("play_hero_anim"):
		_body.play_hero_anim("spear_slash_3", 0.55, true)
	if is_instance_valid(_armada):
		_armada.trigger_skylance_explosion()

	# 像素雷爆：多层 spear_mach_ring 音爆圈 + 像素九连枪阵
	for k in range(4):
		PixelVfxScript.play(_world, "spear_mach_ring", strike_p, float(k) * 0.58, false, 3.4 - 0.6 * k,
			Color(1.0, 0.96, 0.48) if k % 2 == 0 else Color(0.35, 0.98, 1.0), 0.9, 0.82, 0.0, 9)
	PixelVfxScript.play(_world, "spear_flurry", strike_p, -PI * 0.5, false, 1.5, Color(0.86, 1.0, 0.92), 0.95, 0.82, 0.0, 8)
	JuiceManager.spawn_burst(_world, strike_p, Vector2.UP, Color(1.0, 0.96, 0.50), 32, 0.42, 1.65)
	JuiceManager.play_door_break_sfx()
	JuiceManager.play_charge_release_sfx(3, true)
	JuiceManager.hitstop(0.14)
	JuiceManager.shake(15.0)

	for door in _body.get_tree().get_nodes_in_group("doors"):
		if is_instance_valid(door) and door.has_method("smash") and door.global_position.distance_to(_origin_pos) <= arena_radius * 0.85:
			door.smash(sign(door.global_position.x - strike_p.x))
	for barrel in _body.get_tree().get_nodes_in_group("barrels"):
		if is_instance_valid(barrel) and barrel.has_method("detonate") and not barrel.is_exploded and barrel.global_position.distance_to(_origin_pos) <= arena_radius:
			barrel.detonate()

	# 主矛 + 地上 18 把光矛同时连锁引爆：全屏 460px 内所有敌人吃满 16 点终结轰炸（配合枪雨总伤 24+，大片清屏！）
	var loadout: LoadoutComponent = _body.loadout if ("loadout" in _body) else null
	var extra = loadout.get_attack_bonus_damage(true, true) if loadout else 0
	for enemy in _body.get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or not enemy.has_method("get_health"):
			continue
		var h: HealthComponent = enemy.get_health()
		if h == null or h.is_dead:
			continue
		if enemy.global_position.distance_to(_origin_pos) <= arena_radius:
			if enemy.has_method("check_front_shield"):
				enemy.check_front_shield(strike_p, true)
			var dir = (enemy.global_position - strike_p).normalized()
			if dir.length() < 0.1:
				dir = Vector2.UP
			var killed = h.take_damage(skylance_detonate_damage + extra, dir * 420.0 + Vector2(0, -270.0), true)
			JuiceManager.spawn_flesh_hit(_world, enemy.global_position, dir, 3, true)
			JuiceManager.spawn_hit_cross(_world, enemy.global_position, dir.angle(), 38.0, Color(0.36, 1.0, 0.86), 0.24)
			PixelVfxScript.play(_world, "spear_mach_ring", enemy.global_position, dir.angle(), false, 1.5, Color(0.86, 1.0, 0.92), 1.0, 0.75, 0.0, 8)
			JuiceManager.spawn_burst(_world, enemy.global_position, Vector2.UP, Color(1.0, 0.95, 0.45), 20, 0.34, 1.45)
			if killed:
				if loadout:
					loadout.on_heavy_or_skill_kill()
				if _body.has_method("notify_enemy_killed"):
					_body.notify_enemy_killed()
			elif enemy.has_method("apply_parry_stun"):
				enemy.apply_parry_stun(2.2, dir)

func _cleanup_and_finish() -> void:
	if is_instance_valid(_armada):
		_armada.queue_free()
	if _body and is_instance_valid(_body):
		if "camera" in _body and _body.camera:
			_body.camera.zoom = _base_cam_zoom
		if "movement" in _body and _body.movement:
			_body.movement.set_locked(false)
			_body.movement.refresh_air_mobility()
		if "innate_skill" in _body and _body.innate_skill:
			_body.innate_skill.reduce_cooldown(99.0)
		if "evo_skill" in _body and _body.evo_skill:
			_body.evo_skill.reduce_cooldown(99.0)
	_finish_cast()


# ===== 专属多边形渲染器：18 把悬浮/飞行/插地颤动能量战矛 + 全息战术雷达 + 巨型弑神轨道主矛 =====
class _SpearArmadaCanvas extends Node2D:
	const PixelVfxScript = preload("res://vfx/PixelVfxSprite.gd")
	var center: Vector2 = Vector2.ZERO
	var locked_targets: Array = []
	var spears: Array = []  # [{start, pos, target, angle, state: 0=hover, 1=fly, 2=impaled, 3=exploded, t, cb}]
	var crosshair_active: bool = false
	var crosshair_t: float = 0.0
	var skylance_target: Vector2 = Vector2.ZERO
	var skylance_life: float = 0.0
	var arena_alpha: float = 0.0
	var _spear_tex: Texture2D = null

	func _ready() -> void:
		z_index = 12
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_spear_tex = PixelVfxScript.get_texture("energy_spear")

	func add_spear(hover_pos: Vector2) -> void:
		spears.append({
			"start": hover_pos,
			"pos": hover_pos,
			"target": hover_pos + Vector2(0, 140),
			"angle": PI * 0.5,
			"state": 0,
			"t": 0.0,
			"cb": Callable()
		})

	func fire_spear(idx: int, target_pos: Vector2, on_land: Callable) -> void:
		if idx < 0 or idx >= spears.size():
			return
		var s = spears[idx]
		s["target"] = target_pos
		s["angle"] = (target_pos - s["pos"]).angle()
		s["state"] = 1
		s["t"] = 0.0
		s["cb"] = on_land

	func trigger_skylance_explosion() -> void:
		skylance_life = 0.62
		for s in spears:
			s["state"] = 3
			s["t"] = 0.0

	func _process(delta: float) -> void:
		arena_alpha = min(1.0, arena_alpha + delta * 3.5)
		if crosshair_active:
			crosshair_t += delta
		if skylance_life > 0.0:
			skylance_life = max(0.0, skylance_life - delta)
		for s in spears:
			if s["state"] == 0:
				s["t"] += delta
				s["pos"].y = s["start"].y + sin(s["t"] * 9.0) * 3.0
			elif s["state"] == 1:
				s["t"] = min(1.0, s["t"] + delta * 9.5)
				s["pos"] = s["start"].lerp(s["target"], s["t"])
				if s["t"] >= 1.0:
					s["state"] = 2
					s["t"] = 0.0
					var cb: Callable = s["cb"]
					if cb.is_valid():
						cb.call(s["target"])
			elif s["state"] == 2 or s["state"] == 3:
				s["t"] += delta
		queue_redraw()

	func _draw_spear_poly(tip_pos: Vector2, ang: float, scale_s: float, col: Color, core_col: Color) -> void:
		# 像素能量战矛（vfx_energy_spear.png 64x16，枪尖在 +x 端）：旋转贴图替代多边形
		if _spear_tex == null:
			return
		var dir = Vector2(cos(ang), sin(ang))
		var center = tip_pos - dir * (32.0 * scale_s)
		draw_set_transform(center, ang, Vector2(scale_s, scale_s))
		draw_texture_rect(_spear_tex, Rect2(-32.0, -8.0, 64.0, 16.0), false, Color(1.0, 1.0, 1.0, clampf(col.a, 0.0, 1.0)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw() -> void:
		# 1. 曜石翠青全息战术天幕与地面扫描网格（绝非黑边电影框！）
		draw_rect(Rect2(center - Vector2(560, 380), Vector2(1120, 760)), Color(0.01, 0.12, 0.14, 0.34 * arena_alpha))
		draw_line(center + Vector2(-340, -135), center + Vector2(340, -135), Color(0.24, 1.0, 0.85, 0.45 * arena_alpha), 1.5)

		# 被锁定的所有敌人身上绘制旋转全息菱形准星！
		var rot_t = Time.get_ticks_msec() * 0.005
		for e in locked_targets:
			if is_instance_valid(e) and e.has_method("get_health") and not e.get_health().is_dead:
				var ep: Vector2 = e.global_position
				draw_arc(ep, 18.0, rot_t, rot_t + PI * 1.4, 16, Color(0.26, 1.0, 0.86, 0.75), 1.6)
				draw_arc(ep, 18.0, -rot_t, -rot_t + PI * 0.8, 12, Color(1.0, 0.95, 0.45, 0.85), 1.6)

		# 2. 绘制 18 把悬浮 / 流星俯冲 / 插地颤动 / 连锁引爆的实体能量战矛！
		for s in spears:
			var st: int = s["state"]
			if st == 0:
				draw_circle(s["pos"], 9.0, Color(0.24, 1.0, 0.84, 0.20))
				_draw_spear_poly(s["pos"] + Vector2(0, 14), PI * 0.5, 1.0, Color(0.28, 1.0, 0.84, 0.95), Color(1.0, 1.0, 1.0, 0.95))
			elif st == 1:
				draw_line(s["start"], s["pos"], Color(0.28, 1.0, 0.84, 0.55), 3.0)
				_draw_spear_poly(s["pos"], s["angle"], 1.15, Color(1.0, 0.96, 0.48, 1.0), Color(1.0, 1.0, 1.0, 1.0))
			elif st == 2:
				var vib = sin(s["t"] * 55.0) * exp(-s["t"] * 3.0) * 0.08
				_draw_spear_poly(s["pos"], s["angle"] + vib, 1.0, Color(0.26, 1.0, 0.84, 0.92), Color(1.0, 0.96, 0.55, 0.95))
			elif st == 3:
				pass  # 连锁爆裂由 PixelVfxSprite(spear_mach_ring / star_glint) 像素序列帧表现

		# 3. 轨道主矛收束十字巨型准星
		if crosshair_active and skylance_life <= 0.0:
			var r_c = lerpf(110.0, 28.0, clamp(crosshair_t / 0.36, 0.0, 1.0))
			draw_arc(skylance_target, r_c, 0.0, TAU, 28, Color(1.0, 0.95, 0.45, 0.90), 2.5)
			draw_line(skylance_target + Vector2(-r_c - 18, 0), skylance_target + Vector2(r_c + 18, 0), Color(0.26, 1.0, 0.86, 0.85), 1.8)
			draw_line(skylance_target + Vector2(0, -260), skylance_target + Vector2(0, 24), Color(1.0, 0.95, 0.45, 0.65), 1.8)

		# 4. 贯天彻地的【巨型弑神轨道主矛】实体多边形 + 冲天激光光柱！
		if skylance_life > 0.0:
			var t_s = clamp(skylance_life / 0.62, 0.0, 1.0)
			# 像素战矛贴图放大 3.4 倍作为贯天弑神主矛
			_draw_spear_poly(skylance_target + Vector2(0, 8), PI * 0.5, 3.2 * sqrt(t_s), Color(1.0, 0.95, 0.45, t_s), Color(1.0, 1.0, 1.0, t_s))
