extends CharacterBody2D

const ZeroJudgementUltScript = preload("res://skills/ZeroJudgementUlt.gd")

signal tech_triggered(tech_name: String)
signal player_died()

@export var sandbox_auto_heal: bool = true

@onready var movement: MovementComponent = $MovementComponent
@onready var combat: CombatComponent = $CombatComponent
@onready var parry: ParryComponent = $ParryComponent
@onready var health: HealthComponent = $HealthComponent
@onready var innate_skill: SkillBase = $InnateSkill
@onready var loadout: LoadoutComponent = $LoadoutComponent
@onready var camera: Camera2D = $Camera2D
@onready var col_shape: CollisionShape2D = $CollisionShape2D

var evo_skill: SkillBase = null      # K 键进化路线技能插槽（3.5b 进化树动态插拔）
var ultimate: UltimateBase = null    # U 键 100% 过载能量终极大招插槽（零耦合替换）
var held_prop: Node2D = null         # E 键拾取的投掷物（《武士零》风格瓶子/飞刃）

var body_size: Vector2 = Vector2(14, 22)
var visual_scale: Vector2 = Vector2.ONE
var visual_tilt: float = 0.0
var _cam_lookahead: Vector2 = Vector2.ZERO
var _swing_flash: float = 0.0
var _hurt_invuln: float = 0.0
var _current_aim: Vector2 = Vector2.RIGHT

func _ready() -> void:
	add_to_group("player")
	set_collision_mask_value(4, true)  # 启用单向穿透平台碰撞层
	JuiceManager.register_camera(camera)
	health.max_hp = 8
	health.reset()
	if loadout:
		loadout.set_base_max_hp(8)
		loadout.first_equip_quote.connect(func(q: String): emit_signal("tech_triggered", q))
		loadout.synergy_triggered.connect(func(s: String): emit_signal("tech_triggered", s))

	movement.jumped.connect(_on_jumped)
	movement.bhopped.connect(_on_bhopped)
	movement.wall_jumped.connect(_on_wall_jumped)
	movement.dashed.connect(_on_dashed)
	movement.phase_dashed.connect(_on_phase_dashed)
	movement.phase_evaded.connect(_on_phase_evaded)
	movement.dash_jumped.connect(_on_dash_jumped)
	movement.landed.connect(_on_landed)
	combat.attack_started.connect(_on_attack_started)
	combat.attack_hit.connect(_on_attack_hit)
	combat.pogo_bounced.connect(_on_pogo_bounced)
	combat.charge_tier_reached.connect(_on_charge_tier_reached)
	combat.charge_released.connect(_on_charge_released)
	combat.charge_expired.connect(_on_charge_expired)
	combat.combo_tech_triggered.connect(func(txt: String): emit_signal("tech_triggered", txt))
	combat.weapon_switched.connect(_on_weapon_switched)
	parry.parry_started.connect(_on_parry_started)
	parry.parry_normal.connect(_on_parry_normal)
	parry.parry_perfect.connect(_on_parry_perfect)
	health.died.connect(_on_player_died)
	if innate_skill:
		innate_skill.skill_cast.connect(_on_skill_cast)

	# 默认装配 000 号终极大招「零号裁决」（U 键满能量释放）
	ultimate = ZeroJudgementUltScript.new()
	add_child(ultimate)
	ultimate.ultimate_ready.connect(func(): emit_signal("tech_triggered", "★ 过载能量 100% — 按 [U] 释放「零号裁决」!"))
	ultimate.ultimate_started.connect(func(n: String): emit_signal("tech_triggered", n))

func set_evo_skill(new_skill: SkillBase) -> void:
	if is_instance_valid(evo_skill):
		evo_skill.queue_free()
	evo_skill = new_skill
	if evo_skill:
		add_child(evo_skill)
		evo_skill.skill_cast.connect(_on_skill_cast)

func notify_enemy_killed() -> void:
	if innate_skill:
		innate_skill.on_enemy_killed()
	if evo_skill:
		evo_skill.on_enemy_killed()

func try_parry_incoming(kind: String, source: Node) -> String:
	return parry.evaluate_incoming(kind, source)

func try_phase_evade() -> bool:
	if not movement.is_phase_evading():
		return false
	movement.trigger_phase_evade()
	return true

func grant_invuln(duration: float) -> void:
	_hurt_invuln = max(_hurt_invuln, duration)

func receive_enemy_hit(amount: int, knockback: Vector2) -> void:
	if _hurt_invuln > 0.0:
		return
	# 电容回充胸甲临时护盾优先抵挡伤害！
	if loadout and loadout.try_absorb_shield():
		_hurt_invuln = 0.45
		JuiceManager.spawn_shockwave(get_parent(), global_position, 34.0, 3.5, Color(0.25, 0.95, 1.0), 0.18)
		JuiceManager.play_parry_sfx(false)
		emit_signal("tech_triggered", "电容护盾抵挡伤害!")
		return
	_hurt_invuln = 0.65
	health.take_damage(amount, knockback, true)
	velocity = knockback
	JuiceManager.hitstop(0.06)
	JuiceManager.shake(6.5)
	JuiceManager.play_hit_sfx(1, false)
	emit_signal("tech_triggered", "受击! HP: %d/%d" % [max(health.hp, 0), health.max_hp])

func _on_player_died(_pos: Vector2) -> void:
	if sandbox_auto_heal:
		# 练习场自动回满血，不打断手感调试
		health.reset()
		_hurt_invuln = 0.8
		emit_signal("tech_triggered", "练习场自动回满血")
	else:
		# 正式关卡真实死亡：锁定移动并通知关卡结算
		movement.set_locked(true)
		combat.cancel_charge()
		velocity = Vector2.ZERO
		visible = false
		JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(1.0, 0.2, 0.35), 24, 0.45, 1.4)
		JuiceManager.hitstop(0.14)
		JuiceManager.shake(10.0)
		emit_signal("player_died")

func _physics_process(delta: float) -> void:
	if health.is_dead and not sandbox_auto_heal:
		return
	_hurt_invuln = max(0.0, _hurt_invuln - delta)

	var input_x = Input.get_axis("move_left", "move_right")
	var up_held = Input.is_action_pressed("aim_up")
	var down_held = Input.is_action_pressed("aim_down")
	var jump_pressed = Input.is_action_just_pressed("jump")
	var jump_held = Input.is_action_pressed("jump")
	var dash_pressed = Input.is_action_just_pressed("dash")
	var attack_pressed = Input.is_action_just_pressed("attack")
	var attack_held = Input.is_action_pressed("attack")
	var parry_pressed = Input.is_action_just_pressed("parry")
	var innate_pressed = Input.is_action_just_pressed("skill")
	var evo_pressed = Input.is_action_just_pressed("evo_skill")
	var switch_pressed = Input.is_action_just_pressed("switch_weapon")
	var ult_pressed = Input.is_action_just_pressed("ultimate")

	# U 键终极大招时间轴更新（大招演出期间暂停普通输入，保证无敌演出完整流畅）
	if ultimate:
		if sandbox_auto_heal and not ultimate.is_ready() and not ultimate.is_casting:
			ultimate.add_energy(22.0 * delta)  # 练功沙盒自动快充，方便随时按 U 爽测大招！
		ultimate.tick(delta)
		if ultimate.is_casting:
			queue_redraw()
			return
		if ult_pressed:
			if ultimate.is_ready():
				combat.cancel_charge()
				movement.cancel_dash_for_action()
				ultimate.try_cast({"body": self, "aim": _current_aim})
				return
			else:
				emit_signal("tech_triggered", "过载能量不足 (%d%%)" % int(ultimate.energy))

	# E 键：拾取或投掷场景道具（不与箱子/武器架冲突）
	if Input.is_action_just_pressed("interact"):
		_handle_prop_interact(input_x)

	_current_aim = _get_keyboard_aim(input_x)

	# 冲刺、弹反、技能或切武器随时可取消蓄力
	if (dash_pressed or parry_pressed or innate_pressed or evo_pressed or switch_pressed) and combat.is_charging:
		combat.cancel_charge()

	if switch_pressed:
		combat.try_switch_weapon(_current_aim)

	if parry_pressed:
		movement.cancel_dash_for_action()
		parry.try_parry()
	parry.tick(delta)

	# I 键原生技能 & K 键进化技能（受赛博 2 件共振冷却加速）
	var cd_mult = loadout.get_cd_speed_mult() if loadout else 1.0
	if innate_skill:
		innate_skill.tick(delta * cd_mult)
		if innate_pressed:
			var aim8 = _get_8dir_aim(input_x)
			if innate_skill.try_cast({"body": self, "aim": aim8}):
				visual_scale = Vector2(1.55, 0.58)
	if evo_skill:
		evo_skill.tick(delta * cd_mult)
		if evo_pressed:
			var aim8 = _get_8dir_aim(input_x)
			if evo_skill.try_cast({"body": self, "aim": aim8}):
				visual_scale = Vector2(1.45, 0.65)
	elif evo_pressed:
		emit_signal("tech_triggered", "K 进化技能槽 [0/6 未装配]")

	combat.tick(delta, attack_pressed, attack_held, _current_aim)
	# 蓄力期间由 MovementComponent 统一限制水平微调与空中缓降
	movement.tick(delta, input_x, up_held, down_held, jump_pressed, jump_held, dash_pressed, combat.is_charging)

	# 同步下蹲碰撞箱高度（脚底紧贴地面）
	var rect_shape = col_shape.shape as RectangleShape2D
	if rect_shape:
		if movement.is_crouching:
			rect_shape.size = Vector2(14, 13)
			col_shape.position = Vector2(0, 4.5)
		else:
			rect_shape.size = Vector2(14, 22)
			col_shape.position = Vector2.ZERO

	_swing_flash = max(0.0, _swing_flash - delta)
	var target_scale = Vector2(1.22, 0.58) if movement.is_crouching else (Vector2(0.84, 1.18) if movement.is_fast_falling else Vector2.ONE)
	visual_scale = visual_scale.lerp(target_scale, 18.0 * delta)
	var target_tilt = -movement.active_rope.sway_angle * 0.9 if is_instance_valid(movement.active_rope) else clamp(velocity.x / 1800.0, -0.22, 0.22)
	visual_tilt = lerpf(visual_tilt, target_tilt, 18.0 * delta)

	var target_ahead = Vector2(clamp(velocity.x * 0.14, -55.0, 55.0), clamp(velocity.y * 0.05, -20.0, 25.0))
	_cam_lookahead = _cam_lookahead.lerp(target_ahead, 6.0 * delta)
	camera.position = _cam_lookahead

	queue_redraw()

func _get_keyboard_aim(input_x: float) -> Vector2:
	# 8 方向精准出刀：支持 W+A/D 斜上斩、空中 S+A/D 斜下劈；地面单按 S 保持水平出刀不砍地板
	var vy = 0.0
	if Input.is_action_pressed("aim_up"):
		vy = -1.0
	elif Input.is_action_pressed("aim_down") and not is_on_floor():
		vy = 1.0
	var vx = sign(input_x) if input_x != 0.0 else (0.0 if vy != 0.0 else movement.facing)
	return Vector2(vx, vy).normalized()

func _get_8dir_aim(input_x: float) -> Vector2:
	var vy = 0.0
	if Input.is_action_pressed("aim_up"):
		vy = -1.0
	elif Input.is_action_pressed("aim_down"):
		vy = 1.0
	var vx = sign(input_x) if input_x != 0.0 else (0.0 if vy != 0.0 else movement.facing)
	return Vector2(vx, vy).normalized()

func _on_attack_hit(_target: Node, combo_step: int, is_kill: bool) -> void:
	if ultimate:
		ultimate.add_energy(ultimate.heavy_energy_gain if combo_step >= 3 else ultimate.hit_energy_gain)
		if is_kill:
			ultimate.add_energy(ultimate.kill_energy_gain)
	if is_kill:
		notify_enemy_killed()

func _on_skill_cast(s_name: String) -> void:
	emit_signal("tech_triggered", "发动 %s!" % s_name)

func _handle_prop_interact(input_x: float) -> void:
	# 站在未开启的插件箱或武器架旁按 E 时优先交互，不误甩手里的投掷瓶
	for ch in get_tree().get_nodes_in_group("chests"):
		if is_instance_valid(ch) and ch.has_method("can_open") and ch.can_open(global_position):
			return
	for wr in get_tree().get_nodes_in_group("weapon_racks"):
		if is_instance_valid(wr) and wr.has_method("can_take") and wr.can_take(global_position):
			return
	if is_instance_valid(held_prop):
		var dir = _get_8dir_aim(input_x)
		held_prop.throw_from(global_position + dir * 10.0, dir)
		held_prop = null
		emit_signal("tech_triggered", "甩出投掷物!")
		return
	var best: Node2D = null
	var best_d: float = 38.0
	for prop in get_tree().get_nodes_in_group("throwables"):
		if is_instance_valid(prop) and not prop.is_held and not prop.is_thrown:
			var d = global_position.distance_to(prop.global_position)
			if d <= best_d:
				best_d = d
				best = prop
	if best != null:
		best.pickup()
		held_prop = best
		emit_signal("tech_triggered", "拾取 [%s] (再按E投掷)" % best.prop_label)

func _on_parry_started() -> void:
	visual_scale = Vector2(1.18, 0.9)

func _on_parry_normal(_kind: String, _source: Node) -> void:
	visual_scale = Vector2(1.3, 0.78)
	if loadout:
		var extra_cd = loadout.on_any_parry()
		if extra_cd > 0.0 and innate_skill:
			innate_skill.reduce_cooldown(extra_cd)
	JuiceManager.hitstop(0.06)
	JuiceManager.shake(4.5)
	JuiceManager.spawn_shockwave(get_parent(), global_position, 34.0, 3.5, Color(0.35, 0.95, 1.0), 0.18)
	JuiceManager.spawn_burst(get_parent(), global_position, _current_aim, Color(0.5, 0.98, 1.0), 10, 0.2)
	JuiceManager.play_parry_sfx(false)
	if ultimate:
		ultimate.add_energy(ultimate.normal_parry_gain)
	emit_signal("tech_triggered", "普通弹反 GUARD!")

func _on_parry_perfect(_kind: String, _source: Node) -> void:
	# 精准弹反超高正反馈：下一次点J直出满蓄力重击 + 刷新冲刺/二段跳 + 强顿帧 + 金色冲击波 + 金属“叮！”
	visual_scale = Vector2(1.48, 0.68)
	combat.grant_perfect_counter()
	movement.refresh_air_mobility()
	if innate_skill:
		innate_skill.on_perfect_parry()
		if loadout:
			var extra_cd = loadout.on_any_parry()
			if extra_cd > 0.0:
				innate_skill.reduce_cooldown(extra_cd)
	elif loadout:
		loadout.on_any_parry()
	if evo_skill:
		evo_skill.on_perfect_parry()
	JuiceManager.hitstop(0.13)
	JuiceManager.shake(9.5)
	JuiceManager.spawn_shockwave(get_parent(), global_position, 56.0, 6.0, Color(1.0, 0.9, 0.25), 0.25)
	JuiceManager.spawn_burst(get_parent(), global_position, _current_aim, Color(1.0, 0.92, 0.3), 18, 0.3, 1.35)
	JuiceManager.play_parry_sfx(true)
	if ultimate:
		ultimate.add_energy(ultimate.perfect_parry_gain)
	emit_signal("tech_triggered", "精准弹反 PERFECT! 点J直出满蓄重击!")

func _on_attack_started(combo_step: int, _aim: Vector2) -> void:
	_swing_flash = 0.09
	visual_scale = Vector2(1.38, 0.72) if combo_step == 3 else Vector2(1.22, 0.84)
	if combo_step == 3:
		emit_signal("tech_triggered", "三段重斩!")

func _on_pogo_bounced() -> void:
	movement.refresh_air_mobility()
	visual_scale = Vector2(0.72, 1.38)
	emit_signal("tech_triggered", "下劈弹跳 POGO!")

func _on_charge_tier_reached(tier: int) -> void:
	visual_scale = Vector2(1.16 + float(tier) * 0.08, 0.88 - float(tier) * 0.06)
	var col = Color(0.3, 0.92, 1.0) if tier == 1 else (Color(1.0, 0.3, 0.85) if tier == 2 else Color(1.0, 0.96, 0.45))
	JuiceManager.spawn_shockwave(get_parent(), global_position, 18.0 + float(tier) * 10.0, 2.0 + float(tier), col, 0.16)
	if tier == 3:
		JuiceManager.shake(2.5)
		emit_signal("tech_triggered", "3段满蓄 MAX! 立刻松开J完美爆发!")
	elif tier == 2:
		emit_signal("tech_triggered", "2段蓄力!")
	else:
		emit_signal("tech_triggered", "1段蓄力")

func _on_charge_released(tier: int, is_perfect: bool, _aim: Vector2) -> void:
	_swing_flash = 0.12 + float(tier) * 0.03
	visual_scale = Vector2(1.32 + float(tier) * 0.1, 0.78 - float(tier) * 0.05)
	if is_perfect:
		emit_signal("tech_triggered", "3段完美爆发斩 PERFECT MAX!")
	else:
		emit_signal("tech_triggered", "%d段蓄力斩!" % tier)

func _on_charge_expired() -> void:
	visual_scale = Vector2(0.9, 1.05)
	emit_signal("tech_triggered", "蓄力超时消散")

func _on_jumped(is_double: bool) -> void:
	visual_scale = Vector2(0.74, 1.32)
	var col = Color(0.4, 0.95, 1.0) if is_double else Color(0.85, 0.92, 1.0)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 10), Vector2.DOWN, col, 6, 0.18)
	if is_double and loadout:
		loadout.trigger_spring_shockwave(get_parent(), global_position)

func _on_bhopped(_speed: float) -> void:
	visual_scale = Vector2(0.7, 1.38)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 10), Vector2.DOWN, Color(1.0, 0.9, 0.25), 10, 0.22)
	JuiceManager.shake(2.0)
	emit_signal("tech_triggered", "连跳保速 B-HOP!")

func _on_wall_jumped(normal: Vector2, is_boosted: bool) -> void:
	visual_scale = Vector2(0.7, 1.35)
	var col = Color(1.0, 0.85, 0.25) if is_boosted else Color(0.3, 1.0, 0.85)
	JuiceManager.spawn_burst(get_parent(), global_position - normal * 6.0, normal, col, 10 if is_boosted else 7, 0.22)
	if loadout:
		loadout.trigger_spring_shockwave(get_parent(), global_position)
	if is_boosted:
		JuiceManager.shake(2.5)
		emit_signal("tech_triggered", "超速蹬墙 WALL BOOST!")

func _on_dashed(dir: Vector2) -> void:
	visual_scale = Vector2(0.72, 1.42) if abs(dir.y) > abs(dir.x) else Vector2(1.42, 0.68)
	combat.notify_dashed()
	JuiceManager.spawn_burst(get_parent(), global_position, -dir, Color(0.2, 0.95, 1.0), 8, 0.2)

func _on_phase_dashed(dir: Vector2) -> void:
	visual_scale = Vector2(1.55, 0.52)
	combat.notify_dashed()
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 6), -dir, Color(0.7, 0.38, 1.0), 10, 0.22)

func _on_weapon_switched(weapon_id: String, is_cancel_entry: bool) -> void:
	visual_scale = Vector2(1.3, 0.8)
	if not is_cancel_entry:
		var w = WeaponDB.get_weapon(weapon_id)
		emit_signal("tech_triggered", "切换武器 [%s]" % w["name"])

func _on_phase_evaded() -> void:
	# Shift+S 极限闪避成功：触发酷炫子弹时间慢放（超频反应眼延长至 0.85s）+ 紫色冲击波 + 返还 50% 冲刺 CD！
	var dur = loadout.get_slowmo_duration() if loadout else 0.42
	JuiceManager.trigger_slowmo(dur, 0.28)
	JuiceManager.shake(3.5)
	JuiceManager.spawn_shockwave(get_parent(), global_position, 38.0, 3.5, Color(0.75, 0.4, 1.0), 0.18)
	JuiceManager.spawn_burst(get_parent(), global_position, Vector2.UP, Color(0.75, 0.5, 1.0), 14, 0.24)
	JuiceManager.play_phase_sfx()
	if ultimate:
		ultimate.add_energy(ultimate.phase_evade_gain)
	emit_signal("tech_triggered", "极限瞬身 慢放! (冲刺CD-50%)")

func _on_dash_jumped(dir: Vector2) -> void:
	visual_scale = Vector2(1.45, 0.68)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 10), -dir + Vector2.UP, Color(1.0, 0.95, 0.35), 12, 0.24)
	JuiceManager.shake(2.8)
	emit_signal("tech_triggered", "冲刺跳 DASH JUMP!")

func _on_landed(impact_speed: float) -> void:
	var squash = clamp(impact_speed / 500.0, 0.12, 0.35)
	visual_scale = Vector2(1.0 + squash, 1.0 - squash * 0.8)
	JuiceManager.spawn_burst(get_parent(), global_position + Vector2(0, 11), Vector2.UP, Color(0.7, 0.8, 0.9), 5, 0.14)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, visual_tilt, Vector2.ONE)
	var sz = Vector2(body_size.x * visual_scale.x, body_size.y * visual_scale.y)
	var top_left = Vector2(-sz.x * 0.5, body_size.y * 0.5 - sz.y)
	var f = movement.facing

	# ===== 000号 剧本剪影（蓝白条纹病号服 + 炸毛遮眼黑发 + 发黄腕带飘带 + 赤脚） =====
	var phase_a = 0.46 if movement.is_phase_evading() else 1.0
	var gown_col = Color(0.76, 0.85, 0.93, phase_a)
	var stripe_col = Color(0.26, 0.46, 0.72, phase_a)
	if movement.is_phase_evading():
		gown_col = Color(0.62, 0.42, 1.0, phase_a)
		stripe_col = Color(0.38, 0.22, 0.78, phase_a)
	elif health.is_flashing():
		gown_col = Color(1.0, 0.35, 0.42, 1.0)
		stripe_col = Color(1.0, 0.75, 0.78, 1.0)

	# 赤脚微步态（奔跑时交替起伏）
	var step = sin(Time.get_ticks_msec() * 0.022) * 1.6 if (is_on_floor() and abs(velocity.x) > 35.0) else 0.0
	var foot_col = Color(0.84, 0.72, 0.66, phase_a)
	draw_rect(Rect2(-4.5, body_size.y * 0.5 - 2.5 + step * 0.5, 3.5, 2.5), foot_col)
	draw_rect(Rect2(1.2, body_size.y * 0.5 - 2.5 - step * 0.5, 3.5, 2.5), foot_col)

	# 病号服躯干 + 两条竖纹
	var torso_h = max(8.0, sz.y - 7.5)
	var torso_y = body_size.y * 0.5 - 2.2 - torso_h
	draw_rect(Rect2(-sz.x * 0.44, torso_y, sz.x * 0.88, torso_h), gown_col)
	draw_line(Vector2(-sz.x * 0.18, torso_y + 1.0), Vector2(-sz.x * 0.18, torso_y + torso_h), stripe_col, 1.4)
	draw_line(Vector2(sz.x * 0.18, torso_y + 1.0), Vector2(sz.x * 0.18, torso_y + torso_h), stripe_col, 1.4)

	# 飘动病历腕带 / 领巾（随速度反向飘曳，超速变金、瞬身变紫、平时发黄/青光）
	var band_col = Color(0.88, 0.78, 0.36, phase_a) if not movement.is_overdrive() else Color(1.0, 0.92, 0.25, phase_a)
	var trail_x = clamp(-velocity.x * 0.032, -13.0, 13.0) - f * 4.5
	var trail_y = clamp(-velocity.y * 0.018, -6.0, 7.0) + sin(Time.get_ticks_msec() * 0.016) * 1.4
	draw_line(Vector2(-f * 2.0, torso_y + 3.0), Vector2(trail_x, torso_y + 3.5 + trail_y), band_col, 2.0)

	# 头部 + 炸毛遮眼黑发 + 冷白微光眼神
	var head_c = Vector2(f * 0.8, torso_y - 3.2)
	draw_circle(head_c, 4.4, Color(0.85, 0.76, 0.72, phase_a))
	var hair_col = Color(0.09, 0.11, 0.16, phase_a)
	draw_circle(head_c + Vector2(-f * 0.6, -1.2), 4.7, hair_col)
	draw_line(head_c + Vector2(-4.5, -3.5), head_c + Vector2(-6.5, -5.5), hair_col, 1.6)
	draw_line(head_c + Vector2(1.0, -4.2), head_c + Vector2(3.5, -6.2), hair_col, 1.6)
	var eye_glow = Color(1.0, 0.92, 0.35) if movement.is_overdrive() else Color(0.32, 0.96, 1.0)
	draw_rect(Rect2(head_c.x + f * 1.6 - 1.0, head_c.y - 0.5, 2.4, 1.5), eye_glow)

	# 电容护盾外环提示（有护盾时泛柔和青蓝护盾圈）
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if loadout and loadout.shield_charges > 0:
		draw_arc(Vector2.ZERO, 17.0, 0.0, TAU, 20, Color(0.25, 0.92, 1.0, 0.55), 1.6, false)

	# 弹反光环（金色=精准窗口，青色=普通窗口）
	if parry.is_active():
		var ring_col = Color(1.0, 0.92, 0.25, 0.9) if parry.is_in_perfect_window() else Color(0.3, 0.9, 1.0, 0.65)
		draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 24, ring_col, 2.5 if parry.is_in_perfect_window() else 1.8, false)

	# 长按 K 三段逐级蓄力光效（0段微光 -> 1段青蓝亮 -> 2段品红双环强光 -> 3段金白爆发辉光）
	if combat.is_charging:
		var r_ratio = combat.get_charge_ratio()
		var tier = combat.charge_tier
		var pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.025)
		if tier == 0:
			draw_arc(Vector2.ZERO, lerpf(28.0, 20.0, r_ratio / 0.28), 0.0, TAU * max(r_ratio, 0.12), 18, Color(0.4, 0.75, 0.95, 0.35), 1.4, false)
		elif tier == 1:
			# 1段：青蓝单环 + 微亮核
			draw_circle(Vector2.ZERO, 14.0, Color(0.25, 0.9, 1.0, 0.12))
			draw_arc(Vector2.ZERO, 20.0, 0.0, TAU, 22, Color(0.3, 0.95, 1.0, 0.75), 2.2, false)
		elif tier == 2:
			# 2段：高亮品红双环 + 较亮光晕
			draw_circle(Vector2.ZERO, 18.0 + pulse * 2.0, Color(1.0, 0.28, 0.85, 0.22))
			draw_arc(Vector2.ZERO, 23.0, 0.0, TAU, 24, Color(1.0, 0.35, 0.88, 0.92), 2.8, false)
			draw_arc(Vector2.ZERO, 15.0, 0.0, TAU, 20, Color(1.0, 0.8, 0.95, 0.75), 1.8, false)
		else:
			# 3段满蓄：耀眼金白爆发辉光 + 外圈脉冲光环（完美窗口额外增亮闪白；临近 2s 超时快闪预警）
			var perf = combat.is_charge_perfect_window()
			var warn_flicker = (not combat.is_charge_expiring_soon()) or (int(Time.get_ticks_msec() / 60) % 2 == 0)
			if warn_flicker:
				var glow_a = (0.42 if perf else 0.30) + pulse * 0.12
				draw_circle(Vector2.ZERO, 24.0 + pulse * 4.0, Color(1.0, 0.94, 0.45, glow_a))
				draw_circle(Vector2.ZERO, 13.0, Color(1.0, 1.0, 1.0, 0.45 if perf else 0.25))
				draw_arc(Vector2.ZERO, 28.0 + pulse * 3.0, 0.0, TAU, 28, Color(1.0, 0.95, 0.35, 1.0), 3.6 if perf else 3.0, false)
				draw_arc(Vector2.ZERO, 18.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.95), 2.2, false)

	# 手里拿着投掷物时在身侧显示亮青色小瓶提示
	if is_instance_valid(held_prop):
		draw_rect(Rect2(Vector2(-movement.facing * 9.0 - 2.5, -2.0), Vector2(5, 8)), Color(0.35, 1.0, 0.92))

	# 指向当前攻击方向的武器轮廓（太刀细刃 vs 重型拆解锤大锤头 + 鬼泣节奏窗口青金闪光！）
	var w_data = combat.get_active_weapon_data()
	var blade_col: Color = w_data["blade_color"]
	var blade_len: float = w_data["blade_len"]
	var blade_w: float = w_data["blade_width"]
	if combat.is_charging:
		if combat.charge_tier == 1:
			blade_col = Color(0.35, 0.98, 1.0)
			blade_len += 3.0
			blade_w += 0.8
		elif combat.charge_tier == 2:
			blade_col = Color(1.0, 0.42, 0.9)
			blade_len += 6.0
			blade_w += 1.4
		elif combat.charge_tier >= 3:
			blade_col = Color(1.0, 1.0, 0.85) if combat.is_charge_perfect_window() else Color(1.0, 0.92, 0.35)
			blade_len += 9.0
			blade_w += 2.2
	elif combat.is_counter_ready():
		var pulse = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.03)
		draw_arc(Vector2.ZERO, 22.0 + pulse * 3.0, 0.0, TAU, 24, Color(1.0, 0.94, 0.35, 0.85), 2.4, false)
		blade_col = Color(1.0, 0.98, 0.65)
		blade_len += 8.0
		blade_w += 1.6
	elif combat.is_pause_combo_window():
		# 鬼泣式节奏停顿窗口闪光提示：此时按 J 出节奏衍生技！
		blade_col = Color(1.0, 0.95, 0.35)
		draw_circle(_current_aim * blade_len, 4.0, Color(1.0, 0.95, 0.35, 0.9))
	elif combat.is_heavy_ready() or (_swing_flash > 0.0 and combat.combo_step == 3):
		blade_col = Color(1.0, 0.35, 0.85)
		blade_len += 2.0
		blade_w += 0.6

	if w_data["is_hammer"]:
		# 重型拆解锤造型：金属长柄 + 厚重矩形大锤头
		draw_line(_current_aim * 4.0, _current_aim * (blade_len - 4.0), Color(0.75, 0.8, 0.86), 2.4)
		var head_center = _current_aim * blade_len
		var perp = Vector2(-_current_aim.y, _current_aim.x)
		draw_line(head_center - perp * 6.5, head_center + perp * 6.5, blade_col, 6.5)
	else:
		draw_line(_current_aim * 4.0, _current_aim * blade_len, blade_col, blade_w)
